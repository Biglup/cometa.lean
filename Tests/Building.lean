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

import Cometa

/-! Offline whole-batch builder conformance. UPLC unit/error programs are the
Apache-2.0 pinned native evaluator vectors also used in Tests.Evaluation. -/
namespace Tests.Building
open Cometa

-- FIXTURES -------------------------------------------------------------------

private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def check (value : Bool) (message : String) : IO Unit := unless value do throw (IO.userError message)
private def reject (action : EIO Error α) (message : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError message)
private def keyAddress (n : UInt8 := 1) : EIO Error Address := Address.ofBytes (⟨#[0x60]⟩ ++ ⟨Array.replicate 28 n⟩)
private def reference (index : UInt64) : EIO Error OutputReference := do
  return ⟨← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩), index⟩
private def coin (n : Nat) : EIO Error Lovelace := EIO.ofExcept (Lovelace.ofNat n)
private def fixture (version : PlutusVersion := .v3) (fails : Bool := false) : EIO Error Building.Request := do
  let program := if fails then "450100002601" else
    if version == .v1 || version == .v2 then "46010000222499" else "450100002499"
  let script ← Script.ofPlutus version (← EIO.ofExcept (Hex.toBytes program))
  let scriptAddress ← Address.ofBytes (⟨#[0x70]⟩ ++ script.hash.bytes)
  let data ← EncodedPlutusData.ofData (.integer 42)
  let input ← UTxO.create (← reference 5) (← Output.create scriptAddress (Value.lovelace 5000000)
    (if version == .v1 then .hash data.hash else .inline data))
  let funding ← UTxO.create (← reference 0) (← Output.create (← keyAddress) (Value.lovelace 5000000))
  let collateral ← UTxO.create (← reference 9) (← Output.create (← keyAddress 2) (Value.lovelace 3000000))
  let models ← CostModels.ofList []
  let datums ← if version == .v1 then some <$> DatumSet.ofList [data] else pure none
  let witnesses ← WitnessSet.create { scripts := [script], datums }
  let body ← TransactionBody.create {
    inputs := ← InputSet.ofList [input.reference], outputs := #[← Output.create (← keyAddress 3) (Value.lovelace 6000000)],
    fee := ← coin 0, scriptDataHash := ← witnesses.scriptDataHash models }
  let defaults ← ProtocolParameters.nativeDefaults
  let price ← EIO.ofExcept (NonnegativeRational.ofFraction 1 10)
  let parameters ← ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381, adaPerUtxoByte := 4310, maxTxSize := 16384, maxValueSize := 5000,
    collateralPercentage := 150, maxCollateralInputs := 3, protocolVersion := ⟨if version == .v4 then 12 else 10, 0⟩,
    maxTxExUnits := ⟨100000000, 100000000000⟩, executionCosts := ⟨price, price⟩ }
  return {
    balancing := {
      transaction := ← Transaction.withWitnesses body witnesses models, available := [input, funding],
      changeAddress := ← keyAddress, parameters },
    collateral := [collateral], topLevel := ⟨models, [⟨.spend input.reference, fun _ => pure data⟩], []⟩,
    slots := ⟨0, 0, 1000⟩, allowNativeDefaults := true }

private def batch (onlySub : Bool) : EIO Error Building.Request := do
  let request ← fixture .v4
  let some input := request.balancing.available.head? | throw (.invalidInput "fixture input")
  let childInput ← UTxO.create (← reference 6) input.output
  let body ← SubTransactionBody.create {
    inputs := ← InputSet.ofList [childInput.reference],
    outputs := #[← Output.create (← keyAddress 3) (Value.lovelace 2000000)] }
  let child ← SubTransaction.create body (← request.balancing.transaction.witnesses) request.topLevel.models
  let original ← EIO.ofExcept (← request.balancing.transaction.body).toConfig
  let original := { original with subTransactions := some (← SubTransactions.ofList [child]) }
  let topWitnesses ← if onlySub then WitnessSet.create {} else request.balancing.transaction.witnesses
  let original ← if onlySub then do
    pure { original with inputs := ← InputSet.ofList [], outputs := #[← Output.create (← keyAddress 3) (Value.lovelace 4000000)] }
    else pure original
  let tx ← Transaction.withWitnesses (← TransactionBody.create original) topWitnesses request.topLevel.models
  let data ← EncodedPlutusData.ofData (.integer 7)
  let subPlan : Building.Level := ⟨request.topLevel.models, [⟨.spend childInput.reference, fun _ => pure data⟩], []⟩
  return { request with
    balancing := { request.balancing with
      transaction := tx,
      available := (if onlySub then request.balancing.available.drop 1 else request.balancing.available) ++ [childInput] },
    topLevel := if onlySub then { request.topLevel with redeemers := [] } else request.topLevel,
    subTransactions := [subPlan] }

-- COMPLETE NATIVE WORKFLOW ---------------------------------------------------

/-- Exercise native execution, reindexing, collateral and convergence failures. -/
def run : IO Unit := do
  for version in [PlutusVersion.v1, .v2, .v3, .v4] do
    let request ← native (fixture version)
    let original := request.balancing.transaction.toCbor
    let result ← native (Building.build request)
    check (result.rounds ≥ 2 && result.accounting.balanced) "builder evaluation/fee convergence"
    check (result.transaction.toCbor == result.evaluatedBytes && request.balancing.transaction.toCbor == original) "fixed point and immutable source"
    let ws ← native result.transaction.witnesses
    let some redeemers := ws.redeemers | throw (IO.userError "missing built redeemers")
    let some redeemer := redeemers.redeemers.head? | throw (IO.userError "missing built redeemer")
    check (redeemer.index == 1 && redeemer.exUnits.memory > 0 && redeemer.exUnits.steps > 0) "native shifted input index and evaluated budget"
    check (result.collateral.inputs.length == 1 && result.collateral.total > 0) "native collateral selection"
    reject (EIO.ofExcept (Building.checkCollateral request true result.after.fee
      { result.collateral with total := 0 })) "invalid collateral accepted"
    reject (Building.build { request with maximumRounds := 1 }) "unfinished single round accepted"
  for onlySub in [false, true] do
    let batched ← native (batch onlySub)
    let result ← native (Building.build batched)
    let quote ← native (Fee.batchQuote result.transaction batched.balancing.available batched.balancing.parameters)
    check (quote.exUnits.memory > 0 && result.collateral.inputs.length == 1 && result.keys.length == 2)
      "whole-batch evaluation and collateral including sub-only Plutus"
    reject (Building.build { batched with subTransactions := [] }) "missing subtransaction plan accepted"
  let guarded ← native (fixture .v4)
  let witnesses ← native guarded.balancing.transaction.witnesses
  let some script := witnesses.scripts.scripts.head? | throw (IO.userError "fixture script")
  let mut children := []
  let mut plans := []
  for value in [0, 1] do
    let data ← native (EncodedPlutusData.ofData (.integer value))
    let redeemer ← native (Redeemer.create .guarding 0 data ⟨0, 0⟩)
    let ws ← native (witnesses.withRedeemers (← native (Redeemers.ofList [redeemer])))
    let body ← native (SubTransactionBody.create {
      inputs := ← native (InputSet.ofList []), outputs := #[], guards := some [.script script.hash],
      scriptDataHash := ← native (ws.scriptDataHash guarded.topLevel.models) })
    children := children ++ [← native (SubTransaction.create body ws guarded.topLevel.models)]
    plans := plans ++ [Building.Level.mk guarded.topLevel.models [⟨.guard (.script script.hash), fun _ => pure data⟩] []]
  let c ← native (EIO.ofExcept (← native guarded.balancing.transaction.body).toConfig)
  let body ← native (TransactionBody.create { c with subTransactions := some (← native (SubTransactions.ofList children)) })
  let tx ← native (Transaction.withWitnesses body witnesses guarded.topLevel.models)
  let guarded := { guarded with balancing := { guarded.balancing with transaction := tx }, subTransactions := plans }
  let result ← native (Building.build guarded)
  check (result.originalSubIntents.length == 2 && result.originalSubIntents == result.finalSubIntents)
    "distinct subtransactions differing only in redeemers preserve positional intent"
  let request ← native fixture
  reject (Building.build { request with collateral := [] }) "missing collateral accepted"
  reject (Building.build { request with collateral := request.balancing.available }) "overlapping collateral accepted"
  reject (Building.build { request with maximumEvaluations := 1 }) "evaluation call limit accepted"
  reject (Building.build { request with maximumRounds := 0 }) "zero round limit accepted"
  let failure ← native (fixture .v3 true)
  reject (Building.build failure) "failed script accepted"
  let backend : TxEvaluator := ⟨fun _ => throw (.invalidInput "builder evaluator marker")⟩
  match ← (Building.build request CoinSelector.largestFirst backend).toIO' with
  | .error (.invalidInput text) => check (text == "builder evaluator marker") "original evaluator error preserved"
  | _ => throw (IO.userError "missing original evaluator error")
  let recipe : Building.Recipe := ⟨.spend (← native (reference 5)), fun draft => do
    let fee := (← draft.transaction.body).view.fee.value
    EncodedPlutusData.ofData (.integer fee)⟩
  let deferred := { request with topLevel := { request.topLevel with redeemers := [recipe] } }
  let result ← native (Building.build deferred (CoinSelector.throughNative CoinSelector.largestFirst)
    (TxEvaluator.throughNative TxEvaluator.native))
  let some redeemer := ((← native result.transaction.witnesses).redeemers.map Redeemers.redeemers).getD [] |>.head?
    | throw (IO.userError "missing deferred redeemer")
  check (redeemer.data.toCbor == (← native (EncodedPlutusData.ofData (.integer result.after.fee))).toCbor) "deferred final fee payload"
  let marker : Building.Recipe := ⟨.spend (← native (reference 5)), fun _ => throw (.invalidInput "builder payload marker")⟩
  let bad := { request with topLevel := { request.topLevel with redeemers := [marker] } }
  for _ in List.range 5 do
    match ← (Building.build bad).toIO' with
    | .error (.invalidInput text) => check (text == "builder payload marker") "original deferred error preserved"
    | _ => throw (IO.userError "missing original deferred error")
  let wrong : TxEvaluator := ⟨fun _ => Redeemers.ofList []⟩
  reject (Building.build request CoinSelector.largestFirst wrong) "missing evaluator budgets accepted"
  let lowCap ← native (ProtocolParameters.create { request.balancing.parameters.view with maxTxExUnits := ⟨1, 1⟩ })
  reject (Building.build { request with balancing := { request.balancing with parameters := lowCap } }) "execution cap accepted"
  let calls ← IO.mkRef 0
  let oscillating : TxEvaluator := ⟨fun evaluation => do
    calls.modify (· + 1)
    let count ← calls.get
    let existing := ((← evaluation.transaction.witnesses).redeemers.map Redeemers.redeemers).getD []
    Redeemers.ofList (← existing.mapM fun r => r.withExUnits ⟨(1 + count % 2).toUInt64, 1⟩)⟩
  reject (Building.build { request with maximumRounds := 3 } CoinSelector.largestFirst oscillating) "nonconvergent evaluator accepted"
  check ((← calls.get) == 3) "outer round bound"
  IO.println "Whole-batch building, evaluation, collateral and stable redeemer checks passed"

end Tests.Building
