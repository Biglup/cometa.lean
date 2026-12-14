/-
Copyright 2026 Biglup Labs
SPDX-License-Identifier: Apache-2.0

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    https://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
-/

import Cometa.Balancing
import Cometa.Evaluation
import Cometa.RedeemerPreparation

/-! Bounded unsigned whole-batch construction. Native balancing retains declared
budgets; preparation and replaceable evaluation are repeated until exact bytes
stabilize. Pure validators check observations, not backend correctness or ledger
acceptance. All chain context is explicit and caller asserted. -/
namespace Cometa.Building

-- REQUESTS -------------------------------------------------------------------

/-- Stable entity whose native draft position determines a redeemer pointer. -/
inductive Purpose where
  /-- Mandatory spending input. -/
  | spend (reference : OutputReference)
  /-- Mint policy, including burns. -/
  | mint (policy : Hash 28)
  /-- First byte-identical certificate in body order. -/
  | certificate (value : Certificate)
  /-- Withdrawal account in native ledger order. -/
  | withdrawal (account : RewardAccount)
  /-- Voter in native ledger order. -/
  | voter (value : Voter)
  /-- First byte-identical proposal in body order. -/
  | proposal (value : Proposal)
  /-- Script guard in the copied native body order. -/
  | guard (credential : Credential)

/-- Immutable deferred callback observations. -/
structure Draft where
  /-- Whole enclosing batch, before any callback updates in this preparation pass. -/
  transaction : Transaction
  /-- Zero means top level, subsequent values are subtransaction position plus one. -/
  level : Nat
  /-- Native projection used for this level's index lookups; fee is zero for subs. -/
  localTransaction : Transaction
  /-- Resolved local spending inputs in native canonical order. -/
  inputs : List UTxO

/-- Complete redeemer recipe; repeated invocation must be deterministic. -/
structure Recipe where
  /-- Stable entity to resolve after input selection. -/
  purpose : Purpose
  /-- Native data construction is allowed; mutable state, randomness and external
  effects violate the repeatable-payload contract. -/
  payload : Draft → EIO Error EncodedPlutusData

/-- Per-level commitment language views, complete redeemer recipes and extra keys. -/
structure Level where
  /-- Explicit executed-language views used to compute script-data commitments. -/
  models : CostModels
  /-- Complete replacement redeemer set; missing script purposes remain evaluator errors. -/
  redeemers : List Recipe := []
  /-- Additional key hashes known by the application beyond native discovery. -/
  extraKeys : List (Hash 28) := []

/-- Offline builder context. No provider, wallet, signing or submission is implicit. -/
structure Request where
  /-- Original outputs/fee floor and mandatory inputs plus native resource bounds. -/
  balancing : Balancing.Request
  /-- Dedicated collateral pool, disjoint from all ordinary available UTxOs.
  Its size cannot exceed maxCollateralInputs. Return uses the change address. -/
  collateral : List UTxO := []
  /-- Top-level language views and recipes. -/
  topLevel : Level
  /-- One plan per subtransaction, in original native collection order. -/
  subTransactions : List Level := []
  /-- Explicit slot-to-time mapping for every evaluation. -/
  slots : Evaluation.SlotConfig
  /-- Opt in to native built-in execution models when protocol models omit languages. -/
  allowNativeDefaults : Bool := false
  /-- Whole-batch preparation/evaluation rounds, positive and at most 64. -/
  maximumRounds : Nat := 16
  /-- Total per-level evaluator calls across the build, positive and at most 4096.
  Native evaluation executes the whole batch for each requested level. -/
  maximumEvaluations : Nat := 256

-- NATIVE LEVEL SNAPSHOTS -----------------------------------------------------

private def children (tx : Transaction) : EIO Error (List SubTransaction) := do
  return ((← tx.body).view.subTransactions.map SubTransactions.transactions).getD []

/-- Project a subtransaction's fields into a native transaction for shared native
index/signer inspection. This is not a submitted frame or a balanced transaction. -/
def project (sub : SubTransaction) : EIO Error Transaction := do
  let c ← EIO.ofExcept sub.body.toConfig
  Transaction.ofBody (← TransactionBody.create {
    inputs := c.inputs, outputs := c.outputs, fee := ← EIO.ofExcept (Lovelace.ofNat 0),
    invalidAfter := c.invalidAfter, invalidBefore := c.invalidBefore, certificates := c.certificates,
    votingProcedures := c.votingProcedures, proposals := c.proposals, withdrawals := c.withdrawals,
    auxiliaryDataHash := c.auxiliaryDataHash, mint := c.mint, scriptDataHash := c.scriptDataHash,
    guards := c.guards, network := c.network, referenceInputs := c.referenceInputs,
    treasuryValue := c.treasuryValue, donation := c.donation, requiredTopLevelGuards := c.requiredTopLevelGuards,
    directDeposits := c.directDeposits, accountBalanceIntervals := c.accountBalanceIntervals })

/-- Resolve all seven purposes using native positions or copied native guard order.
An absent entity is an error; callers never supply a stale numeric pointer. -/
def pointer (tx : Transaction) (purpose : Purpose) : EIO Error (RedeemerTag × UInt64) := do
  let (tag, found) ← match purpose with
    | .spend value => do pure (.spend, ← TransactionIndex.input tx value)
    | .mint value => do pure (.mint, ← TransactionIndex.mintPolicy tx value)
    | .certificate value => do pure (.certifying, ← TransactionIndex.certificate tx value)
    | .withdrawal value => do pure (.reward, ← TransactionIndex.withdrawal tx value)
    | .voter value => do pure (.voting, ← TransactionIndex.voter tx value)
    | .proposal value => do pure (.proposing, ← TransactionIndex.proposal tx value)
    | .guard value => do
      unless match value with | .script _ => true | _ => false do
        throw (.invalidInput "A guarding redeemer requires a script credential")
      let guards := (← tx.body).view.guards.getD []
      pure (.guarding, (guards.zipIdx.find? fun pair => pair.1 == value).map fun pair => pair.2.toUInt64)
  let some index := found | throw (.invalidInput "Redeemer purpose entity absent from its draft level")
  return (tag, index)

private def install (tx : Transaction) (plans : List Level) (values : List Redeemers) : EIO Error Transaction := do
  let some top := plans.head? | throw (.invalidInput "Missing top-level plan")
  let some topValues := values.head? | throw (.invalidInput "Missing top-level redeemers")
  let subs ← children tx
  unless plans.length == subs.length + 1 && values.length == plans.length do
    throw (.invalidInput "Builder level count mismatch")
  let updated ← (subs.zip (plans.drop 1 |>.zip (values.drop 1))).mapM fun (sub, plan, redeemers) => do
    let witnesses ← sub.witnesses.withRedeemers redeemers
    let config ← EIO.ofExcept sub.body.toConfig
    let body ← SubTransactionBody.create { config with scriptDataHash := ← witnesses.scriptDataHash plan.models }
    SubTransaction.create body witnesses plan.models sub.auxiliaryData
  let config ← EIO.ofExcept (← tx.body).toConfig
  let witnesses ← (← tx.witnesses).withRedeemers topValues
  let collection ← if updated.isEmpty then pure none else some <$> SubTransactions.ofList updated
  let body ← TransactionBody.create { config with
    scriptDataHash := ← witnesses.scriptDataHash top.models,
    subTransactions := collection }
  Transaction.withWitnesses body witnesses top.models (← tx.auxiliaryData) tx.scriptValidity

private def prepare (request : Request) (tx : Transaction) (budgets : List (List ExUnits)) : EIO Error Transaction := do
  let plans := request.topLevel :: request.subTransactions
  let locals := tx :: (← (← children tx).mapM project)
  unless locals.length == plans.length && budgets.length == plans.length do
    throw (.invalidInput "Builder plans/budgets do not cover every level")
  let values ← (locals.zip (plans.zip budgets)).zipIdx.mapM fun ((localTx, plan, units), level) => do
    unless units.length == plan.redeemers.length do throw (.invalidInput "Builder recipe/budget count mismatch")
    let entries ← (plan.redeemers.zip units).mapM fun (recipe, budget) => do
      let (tag, index) ← pointer localTx recipe.purpose
      let data ← EncodedPlutusData.ofData (.integer 0)
      let redeemer ← Redeemer.create tag index data budget
      return RedeemerPreparation.Deferred.mk redeemer fun snapshot =>
        recipe.payload ⟨tx, level, snapshot.transaction, snapshot.inputs⟩
    return (← RedeemerPreparation.resolve localTx request.balancing.available entries).redeemers
  install tx plans values

private def evaluate (request : Request) (tx : Transaction) (evaluator : TxEvaluator) :
    EIO Error (Transaction × List (List ExUnits)) := do
  let plans := request.topLevel :: request.subTransactions
  let locals := tx :: (← (← children tx).mapM project)
  let mut values := []
  let mut budgets := []
  for (plan, index) in plans.zipIdx do
    let evaluation : Evaluation.Request := {
      transaction := tx, target := if index == 0 then .topLevel else .subTransaction (index - 1).toUInt64,
      resolvedInputs := request.balancing.available, slots := request.slots,
      costModels := request.balancing.parameters.view.costModels,
      protocolMajor := request.balancing.parameters.view.protocolVersion.major,
      maximumExUnits := request.balancing.parameters.view.maxTxExUnits,
      allowNativeDefaults := request.allowNativeDefaults }
    let result ← evaluator.evaluate evaluation
    let some localTx := locals[index]? | throw (.invalidInput "Missing evaluation level")
    let units ← plan.redeemers.mapM fun recipe => do
      let (tag, index) ← pointer localTx recipe.purpose
      let some r := result.redeemers.redeemers.find? (fun r => r.tag == tag && r.index == index)
        | throw (.invalidInput "Evaluated redeemer absent")
      return r.exUnits
    values := values ++ [result.redeemers]
    budgets := budgets ++ [units]
  let total := values.foldl (fun sums r => let t := Evaluation.totals r; (sums.1 + t.1, sums.2 + t.2)) (0, 0)
  unless total.1 ≤ request.balancing.parameters.view.maxTxExUnits.memory.toNat &&
      total.2 ≤ request.balancing.parameters.view.maxTxExUnits.steps.toNat do
    throw (.invalidInput "Whole-batch execution budget exceeds protocol cap")
  return (← install tx plans values, budgets)

-- WITNESS PLANNING -----------------------------------------------------------

private def nativeKeys : NativeScript → List (Hash 28)
  | .signature key => [key]
  | .all scripts | .any scripts | .atLeast _ scripts => scripts.flatMap nativeKeys
  | _ => []

/-- Conservative key discovery per level. All native-script signature alternatives
are included, plus explicit application keys. This estimates size; it does not
prove script satisfaction or supply private keys. -/
def witnessKeys (request : Request) (tx : Transaction) : EIO Error (List (List (Hash 28))) := do
  let subs ← children tx
  let locals := tx :: (← subs.mapM project)
  let witnesses := (← tx.witnesses) :: subs.map SubTransaction.witnesses
  let plans := request.topLevel :: request.subTransactions
  unless plans.length == locals.length do throw (.invalidInput "Witness plans must cover every batch level")
  -- Dijkstra can supply scripts through another level or a created output.
  -- Include every available native-script alternative conservatively at each level.
  let scripts := witnesses.flatMap (fun ws => ws.scripts.scripts) ++
    request.balancing.available.filterMap (fun u => u.output.referenceScript) ++
    (← tx.body).view.outputs.toList.filterMap Output.referenceScript ++
    subs.flatMap (fun sub => sub.body.view.outputs.toList.filterMap Output.referenceScript)
  (locals.zip (witnesses.zip plans)).mapM fun (localTx, _, plan) => do
    let discovered ← Signers.topLevelWithPoolState localTx (request.balancing.available ++ request.collateral)
      request.balancing.parameters.view.protocolVersion.major request.balancing.latestPools
    let extra := scripts.flatMap fun script => match script.view with | .native script => nativeKeys script | _ => []
    return (discovered.hashes ++ extra ++ plan.extraKeys).eraseDups

private def witnessPadding (request : Request) (tx : Transaction) : EIO Error UInt64 := do
  let keys ← witnessKeys request tx
  let top ← Signers.topLevelWithPoolState tx (request.balancing.available ++ request.collateral)
    request.balancing.parameters.view.protocolVersion.major request.balancing.latestPools
  -- Native top-level discovery is already priced by the loop. Two additional
  -- witness slots per sub conservatively cover its independent tagged-set frame.
  let extra := ((keys.head?.getD []).filter fun key => !top.hashes.contains key).length +
    (keys.drop 1 |>.map List.length).sum + 2 * request.subTransactions.length + request.balancing.foreignSignatures.toNat
  unless extra ≤ 1000000 do throw (.invalidInput "Builder witness estimate exceeds resource limit")
  return extra.toUInt64

-- PURE COLLATERAL AND FIXED-POINT VALIDATION ---------------------------------

/-- Copied collateral observations used by the pure validator. -/
structure Collateral where
  /-- Selected input references. -/
  inputs : List OutputReference
  /-- Sum of selected resolved values. -/
  selected : Value
  /-- Returned value, or zero when no return output exists. -/
  returned : Value
  /-- Declared forfeitable lovelace. -/
  total : Nat
  /-- Whether the observed return meets address, minimum ADA and value-size rules. -/
  returnValid : Bool

/-- Collateral is uniquely selected from the dedicated pool, conserves all assets,
covers the percentage, and respects the protocol input limit and return checks. -/
def CollateralValid (request : Request) (needed : Bool) (fee : Nat) (value : Collateral) : Prop :=
  value.inputs.Nodup ∧
  (∀ reference ∈ value.inputs, reference ∈ request.collateral.map UTxO.reference) ∧
  value.inputs.length ≤ request.balancing.parameters.view.maxCollateralInputs.toNat ∧
  (value.selected.difference (value.returned + Value.lovelace value.total)).isZero = true ∧ value.returnValid = true ∧
  (if needed then value.inputs ≠ [] ∧ (fee * request.balancing.parameters.view.collateralPercentage.toNat + 99) / 100 ≤ value.total
   else value.inputs = [] ∧ value.total = 0)

instance (request : Request) (needed : Bool) (fee : Nat) (value : Collateral) :
    Decidable (CollateralValid request needed fee value) := inferInstanceAs (Decidable (_ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _))

/-- Pure collateral validator, separate from native selection and ledger acceptance. -/
def checkCollateral (request : Request) (needed : Bool) (fee : Nat) (value : Collateral) :
    Except Error (PLift (CollateralValid request needed fee value)) :=
  if h : CollateralValid request needed fee value then .ok ⟨h⟩
  else .error (.invalidInput "Invalid collateral selection, conservation, return or coverage")

/-- Successful collateral checking establishes the copied relation. -/
theorem checkCollateral_sound (request : Request) (needed : Bool) (fee : Nat) (value : Collateral)
    (success : (checkCollateral request needed fee value).isOk = true) : CollateralValid request needed fee value := by
  unfold checkCollateral at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

private def collateralObservation (request : Request) (tx : Transaction) : EIO Error Collateral := do
  let b := (← tx.body).view
  let inputs := (b.collateral.map InputSet.references).getD []
  let resolved ← inputs.mapM fun reference => do
    let some item := request.collateral.find? (fun item => item.reference == reference)
      | throw (.invalidInput "Native collateral absent from dedicated pool")
    return item
  let mut valid := true
  let mut returned := Value.zero
  if let some output := b.collateralReturn then
    returned := output.value.val
    let size ← returned.toOutputCbor
    let minimum ← Fee.minimumAda output request.balancing.parameters.view.adaPerUtxoByte
    valid := output.address.toBytes == request.balancing.changeAddress.toBytes &&
      minimum.value ≤ (returned.quantity .ada).toNat && (match output.datum with | .none => true | _ => false) && output.referenceScript.isNone &&
      (request.balancing.parameters.view.maxValueSize == 0 || size.size ≤ request.balancing.parameters.view.maxValueSize.toNat)
  return ⟨inputs, CoinSelection.totalInputs resolved, returned, (b.totalCollateral.map Lovelace.value).getD 0, valid⟩

private def intent (request : Request) (tx : Transaction) :
    EIO Error (Balancing.Intent × List Balancing.Intent) := do
  let empty ← Redeemers.ofList []
  let subs ← children tx
  unless subs.length == request.subTransactions.length do throw (.invalidInput "Intent level count mismatch")
  -- Compare per-level observations without rebuilding a set of erased bodies:
  -- distinct valid IDs can become identical when only redeemers are erased.
  let subIntents ← (subs.zip request.subTransactions).mapM fun (sub, plan) => do
    let ws ← sub.witnesses.withRedeemers empty
    let c ← EIO.ofExcept sub.body.toConfig
    let body ← SubTransactionBody.create { c with scriptDataHash := ← ws.scriptDataHash plan.models }
    return (body.toCbor, ws.toCbor, sub.auxiliaryData.map AuxiliaryData.toCbor, true)
  let ws ← (← tx.witnesses).withRedeemers empty
  let c ← EIO.ofExcept (← tx.body).toConfig
  let body ← TransactionBody.create { c with
    inputs := ← InputSet.ofList [], outputs := #[], fee := ← EIO.ofExcept (Lovelace.ofNat 0),
    collateral := none, collateralReturn := none, totalCollateral := none, subTransactions := none,
    scriptDataHash := ← ws.scriptDataHash request.topLevel.models }
  return ((body.toCbor, ws.toCbor, (← tx.auxiliaryData).map AuxiliaryData.toCbor, tx.scriptValidity), subIntents)

/-- Completed unsigned draft with stable evaluation and checked conservation. -/
structure Result (request : Request) where
  private mk ::
  /-- Final unsigned native transaction. -/
  transaction : Transaction
  /-- Number of outer preparation/evaluation rounds. -/
  rounds : Nat
  /-- Total native selection iterations across those rounds. -/
  iterations : Nat
  /-- Copied initial and final observations with redeemers/commitments normalized away. -/
  before : Balancing.Observation
  /-- Final cost, size, selection and conservation observations. -/
  after : Balancing.Observation
  /-- Reserved references and subtransaction inputs. -/
  reserved : List OutputReference
  /-- Final native batch accounting. -/
  accounting : Accounting.BatchResult
  /-- Checked preservation and cost relation across the entire build. -/
  valid : Balancing.Valid request.balancing reserved before after
  /-- Original per-subtransaction identities with redeemers/commitments normalized. -/
  originalSubIntents : List Balancing.Intent
  /-- Final per-subtransaction identities in the same native order. -/
  finalSubIntents : List Balancing.Intent
  /-- Every subtransaction's other body, witness and auxiliary fields are preserved. -/
  subIntentsPreserved : originalSubIntents = finalSubIntents
  /-- Whether any level contains a redeemer. -/
  needsCollateral : Bool
  /-- Final collateral observations. -/
  collateral : Collateral
  /-- Checked collateral conservation/coverage relation. -/
  collateralValid : CollateralValid request needsCollateral after.fee collateral
  /-- Bytes after the final preparation and whole-batch evaluation. -/
  evaluatedBytes : ByteArray
  /-- Exact-byte fixed point; backend correctness and callback purity remain assumptions. -/
  stable : evaluatedBytes = transaction.toCbor
  /-- Conservative per-level key-hash estimates for review before signing. -/
  keys : List (List (Hash 28))

-- BOUNDED BUILD --------------------------------------------------------------

/-- Build through native fee/change/collateral passes, native deferred preparation
and replaceable checked evaluation. All levels are evaluated on the same snapshot;
commitments are then installed together. A successful result requires byte-exact
stability and global preservation/cost/collateral checks. Errors discard partial
results; the original immutable request is never changed. -/
def build (request : Request) (selector : CoinSelector := CoinSelector.largestFirst)
    (evaluator : TxEvaluator := TxEvaluator.native) : EIO Error (Result request) := do
  unless request.maximumRounds > 0 && request.maximumRounds ≤ 64 &&
      request.maximumEvaluations > 0 && request.maximumEvaluations ≤ 4096 do
    throw (.invalidInput "Builder requires 1–64 rounds and 1–4096 evaluation calls")
  let original := request.balancing.transaction
  let subs ← children original
  unless subs.length == request.subTransactions.length do throw (.invalidInput "One plan is required per subtransaction")
  let witnesses := (← original.witnesses) :: subs.map SubTransaction.witnesses
  unless witnesses.all (fun ws => ws.keys.isNone && ws.bootstrap.isNone) do
    throw (.invalidInput "Building requires absent signatures at every level")
  let config ← EIO.ofExcept (← original.body).toConfig
  unless config.collateral.isNone && config.collateralReturn.isNone && config.totalCollateral.isNone do
    throw (.invalidInput "Builder selects collateral; original collateral fields must be absent")
  for sub in subs do
    for guard in (sub.body.view.requiredTopLevelGuards.map RequiredGuards.entries).getD [] do
      unless config.guards.getD [] |>.contains guard.credential do
        throw (.invalidInput "Subtransaction requires a missing top-level guard")
  let plans := request.topLevel :: request.subTransactions
  let needed := plans.any (fun plan => !plan.redeemers.isEmpty)
  let mut budgets := plans.map (fun plan => List.replicate plan.redeemers.length (ExUnits.mk 0 0))
  let mut current ← prepare request original budgets
  let initialIntent ← intent request original
  let mut iterations := 0
  for round in List.range request.maximumRounds do
    unless current.toCbor.size ≤ request.balancing.maximumBytes do
      throw (.invalidInput "Builder callback output exceeds byte envelope")
    let c ← EIO.ofExcept (← current.body).toConfig
    -- Retain selected mandatory inputs and the fee floor, but discard prior change
    -- and collateral before another native pass. Original requested outputs remain.
    let body ← TransactionBody.create { c with
      outputs := config.outputs,
      collateral := none, collateralReturn := none, totalCollateral := none }
    let draft ← Transaction.withWitnesses body (← current.witnesses) request.topLevel.models
      (← current.auxiliaryData) current.scriptValidity
    let passRequest := { request.balancing with transaction := draft, foreignSignatures := ← witnessPadding request draft }
    let pass ← Internal.declaredBalance passRequest request.collateral selector
    iterations := iterations + pass.iterations.toNat
    if (round + 1) * plans.length > request.maximumEvaluations then
      throw (.invalidInput "Builder exceeded its evaluator call limit")
    let prepared ← prepare request pass.transaction budgets
    unless prepared.toCbor.size ≤ request.balancing.maximumBytes do
      throw (.invalidInput "Prepared redeemer payloads exceed byte envelope")
    let (evaluated, newBudgets) ← evaluate request prepared evaluator
    budgets := newBudgets
    if stable : evaluated.toCbor = pass.transaction.toCbor then
      let originalBefore := { pass.before with
        intent := initialIntent.1, inputs := config.inputs.references,
        outputs := config.outputs.toList, fee := config.fee.value }
      let finalIntent ← intent request pass.transaction
      let after := { pass.after with intent := finalIntent.1 }
      let subPreserved ← EIO.ofExcept (if h : initialIntent.2 = finalIntent.2 then .ok (PLift.up h)
        else .error (.invalidInput "Builder changed subtransaction intent or ordering"))
      let valid ← EIO.ofExcept (Balancing.checkObservations request.balancing pass.reserved originalBefore after)
      let collateral ← collateralObservation request pass.transaction
      let proof ← EIO.ofExcept (checkCollateral request needed after.fee collateral)
      return ⟨pass.transaction, round + 1, iterations, originalBefore, after, pass.reserved, pass.accounting,
        valid.down, initialIntent.2, finalIntent.2, subPreserved.down, needed, collateral, proof.down, evaluated.toCbor, stable, ← witnessKeys request pass.transaction⟩
    current := evaluated
  throw (.invalidInput "Builder did not reach a preparation/evaluation/fee fixed point within its round limit")

end Cometa.Building
