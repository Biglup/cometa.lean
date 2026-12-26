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

import Cometa.Building
import Cometa.Provider
import Cometa.Signing

/-! Connected preparation, final-body signing and explicit delivery. Provider
observations are non-atomic and do not prove chain truth or ledger acceptance.
Preparation and signing never submit; delivery is an explicit separate operation. -/
namespace Cometa.Workflow

-- REQUESTS AND OBSERVATIONS --------------------------------------------------

/-- Network policy and offline build template to refresh from a provider. -/
structure Request where
  /-- Expected provider network magic, independently selected by the caller. -/
  networkMagic : UInt32
  /-- Expected Shelley address/body network discriminator. -/
  network : Network
  /-- Builder settings and intent. Supplied UTxOs and parameters are refreshed. -/
  build : Building.Request
  /-- Additional funding addresses to query, at most 64 unique addresses. -/
  funding : List Address := []

private def references (tx : Transaction) : EIO Error (List OutputReference) := do
  let body ← tx.body
  let subs := (body.view.subTransactions.map SubTransactions.transactions).getD []
  return (body.view.inputs.references ++
    (body.view.referenceInputs.map InputSet.references).getD [] ++
    (body.view.collateral.map InputSet.references).getD [] ++ subs.flatMap fun sub =>
      sub.body.view.inputs.references ++ (sub.body.view.referenceInputs.map InputSet.references).getD []).eraseDups

private def checkNetwork (magic : UInt32) (provider : Provider) : EIO Error Unit :=
  unless magic == provider.networkMagic do throw (.invalidInput "Workflow provider network magic mismatch")

private def checkAddress (network : Network) (address : Address) : Except Error Unit := do
  let some header := address.toBytes[0]? | throw (.invalidInput "Empty workflow address")
  unless header.toNat / 16 < 8 && header.toNat % 16 == (if network == .mainnet then 1 else 0) do
    throw (.invalidInput "Connected workflow requires Shelley payment addresses on the selected network")

private def checkTransactionNetwork (network : Network) (tx : Transaction) : EIO Error Unit := do
  let body ← tx.body
  unless body.view.network.all (· == network) do throw (.invalidInput "Transaction body network mismatch")
  for output in body.view.outputs do let _ ← EIO.ofExcept (checkAddress network output.address)
  for sub in (body.view.subTransactions.map SubTransactions.transactions).getD [] do
    unless sub.body.view.network.all (· == network) do throw (.invalidInput "Subtransaction network mismatch")
    for output in sub.body.view.outputs do let _ ← EIO.ofExcept (checkAddress network output.address)

private def mergeObservations (before additions : List UTxO) : Except Error (List UTxO) := do
  let mut result := before
  for item in additions do
    match result.find? (·.reference == item.reference) with
    | none => result := result ++ [item]
    | some previous =>
      unless previous.output.toCbor == item.output.toCbor do
        throw (.invalidInput "Provider observations disagree about one resolved output")
  return result

private def checkRewards (network : Network) (provider : Provider) (tx : Transaction) : EIO Error Unit := do
  let body ← tx.body
  let withdrawals := (body.view.withdrawals.map Withdrawals.entries).getD [] ++
    ((body.view.subTransactions.map SubTransactions.transactions).getD []).flatMap fun sub =>
      (sub.body.view.withdrawals.map Withdrawals.entries).getD []
  let accounts := (withdrawals.map fun value => value.account.toBytes).eraseDups
  for entry in withdrawals do
    unless entry.account.network == network do throw (.invalidInput "Withdrawal account network mismatch")
  for account in accounts do
    let entries := withdrawals.filter (fun value => value.account.toBytes == account)
    if let some first := entries.head? then
      let total := entries.foldl (fun total entry => total + entry.amount.value) 0
      unless total ≤ (← provider.getRewards first.account).value do
        throw (.invalidInput "Requested batch withdrawals exceed observed rewards")

/-- A provider-refreshed build and the exact parameters/UTxOs used by it. -/
structure Prepared where
  private mk ::
  /-- Caller-selected network magic. -/
  networkMagic : UInt32
  /-- Caller-selected address/body network. -/
  network : Network
  /-- Refreshed build request. -/
  request : Building.Request
  /-- Stable unsigned build with its existing conservation/evaluation proofs. -/
  built : Building.Result request
  /-- Unique observed outputs, including the dedicated collateral pool. -/
  observed : List UTxO

/-- Fetch parameters, refresh every supplied/required input, query funding,
check observation conflicts/rewards/network, then run the whole-batch builder.
No retries, signing or submission occur. Pool/account state beyond these provider
capabilities remains explicit in the build template. Queries are not atomic.
The evaluator and selector are explicit replaceable dependencies. -/
def prepare (provider : Provider) (request : Request)
    (selector : CoinSelector := CoinSelector.largestFirst)
    (evaluator : TxEvaluator := TxEvaluator.native) : EIO Error Prepared := do
  checkNetwork request.networkMagic provider
  unless request.funding.length ≤ 64 && (request.funding.map Address.toBytes).Nodup do
    throw (.invalidInput "Workflow accepts at most 64 unique funding addresses")
  checkTransactionNetwork request.network request.build.balancing.transaction
  let _ ← EIO.ofExcept (checkAddress request.network request.build.balancing.changeAddress)
  for address in request.funding do let _ ← EIO.ofExcept (checkAddress request.network address)
  let refs := ((← references request.build.balancing.transaction) ++
    (request.build.balancing.available ++ request.build.collateral).map UTxO.reference).eraseDups
  unless refs.length ≤ 4096 do throw (.invalidInput "Workflow input-resolution bound exceeded")
  let parameters ← provider.getParameters
  let mut observed := (← provider.resolveAll (← InputSet.ofList refs)).items
  for address in request.funding do
    observed ← EIO.ofExcept (mergeObservations observed (← provider.getUnspentOutputs address).items)
  for item in observed do let _ ← EIO.ofExcept (checkAddress request.network item.output.address)
  checkRewards request.network provider request.build.balancing.transaction
  let collateralRefs := request.build.collateral.map UTxO.reference
  let collateral := observed.filter (fun item => collateralRefs.contains item.reference)
  let available := observed.filter (fun item => !collateralRefs.contains item.reference)
  let refresh (level : Building.Level) : EIO Error Building.Level := do
    let languages ← level.models.models.mapM fun entry => match entry.1 with
      | 0 => pure PlutusVersion.v1 | 1 => pure PlutusVersion.v2
      | 2 => pure PlutusVersion.v3 | 3 => pure PlutusVersion.v4
      | _ => throw (.unsupported "Unknown workflow commitment language")
    return { level with models := ← parameters.view.costModels.select languages }
  let topLevel ← refresh request.build.topLevel
  let subTransactions ← request.build.subTransactions.mapM refresh
  let build := { request.build with
    balancing := { request.build.balancing with available, parameters }
    collateral, topLevel, subTransactions }
  let result ← Building.build build selector evaluator
  return ⟨request.networkMagic, request.network, build, result, observed⟩

-- FINAL-BODY SIGNING ---------------------------------------------------------

/-- Explicit credentials for each batch level. Native-script alternatives remain
application policy; discovery/size estimates are not proofs of spending authority. -/
structure SigningPlan where
  /-- Credentials for the enclosing transaction after signed subs are installed. -/
  topLevel : List Signing.Credential
  /-- One credential list per subtransaction, in its native order. -/
  subTransactions : List (List Signing.Credential) := []

/-- Check final evaluation consumes no more than any declared redeemer budget.
The evaluator's checked result separately establishes unchanged identity/data. -/
def WithinDeclared (declared observed : Redeemers) : Prop :=
  ∀ actual ∈ observed.redeemers, ∃ budget ∈ declared.redeemers,
    actual.pointer = budget.pointer ∧ actual.exUnits.memory ≤ budget.exUnits.memory ∧
      actual.exUnits.steps ≤ budget.exUnits.steps

instance (declared observed : Redeemers) : Decidable (WithinDeclared declared observed) :=
  inferInstanceAs (Decidable (∀ actual ∈ observed.redeemers, ∃ budget ∈ declared.redeemers,
    actual.pointer = budget.pointer ∧ actual.exUnits.memory ≤ budget.exUnits.memory ∧
      actual.exUnits.steps ≤ budget.exUnits.steps))

/-- Pure final-budget validator. Never increase budgets after signatures exist. -/
def checkDeclared (declared observed : Redeemers) : Except Error (PLift (WithinDeclared declared observed)) :=
  if h : WithinDeclared declared observed then .ok ⟨h⟩
  else .error (.invalidInput "Final signed frame requires larger declared budgets; rebuild and sign again")

/-- Accepted final-budget observations satisfy the copied per-redeemer bound. -/
theorem checkDeclared_sound (declared observed : Redeemers)
    (accepted : (checkDeclared declared observed).isOk = true) : WithinDeclared declared observed := by
  unfold checkDeclared at accepted
  split at accepted <;> simp_all [Except.isOk, Except.toBool]

private def evaluateFinal (prepared : Prepared) (tx : Transaction) (evaluator : TxEvaluator) : EIO Error Unit := do
  let body ← tx.body
  let subs := (body.view.subTransactions.map SubTransactions.transactions).getD []
  let witnesses := (← tx.witnesses) :: subs.map SubTransaction.witnesses
  for (_, index) in witnesses.zipIdx do
    let checked ← evaluator.evaluate {
      transaction := tx, target := if index == 0 then .topLevel else .subTransaction (index - 1).toUInt64
      resolvedInputs := prepared.request.balancing.available, slots := prepared.request.slots
      costModels := prepared.request.balancing.parameters.view.costModels
      protocolMajor := prepared.request.balancing.parameters.view.protocolVersion.major
      maximumExUnits := prepared.request.balancing.parameters.view.maxTxExUnits
      allowNativeDefaults := prepared.request.allowNativeDefaults }
    let _ ← EIO.ofExcept (checkDeclared checked.expected checked.redeemers)

/-- Reviewable signed frame. Construction checks final evaluation, exact requested
signatures, fees and size; it does not establish authority or ledger acceptance. -/
structure Ready where
  private mk ::
  /-- Refresh/build context retained for delivery preflight. -/
  prepared : Prepared
  /-- Exact signed bytes to review and explicitly submit. -/
  transaction : Transaction
  /-- Actual signed whole-batch fee observations. -/
  fee : Fee.BatchQuote

/-- Sign subs first, install them, sign the enclosing body, then evaluate the exact
signed whole frame without mutating it. Increased budgets or inadequate fee/size
fail and require a new build/sign operation. Nothing is submitted. -/
def sign (prepared : Prepared) (plan : SigningPlan) (signer : Signing.Signer)
    (evaluator : TxEvaluator := TxEvaluator.native) : EIO Error Ready := do
  let original := prepared.built.transaction
  let body ← original.body
  let subs := (body.view.subTransactions.map SubTransactions.transactions).getD []
  unless plan.subTransactions.length == subs.length do
    throw (.invalidInput "Signing plan must cover every subtransaction exactly once")
  let signedSubs ← (subs.zip plan.subTransactions).mapM fun (sub, credentials) =>
    Signing.signSubTransaction signer sub credentials
  let mut parent := original
  unless subs.isEmpty do
    let config ← EIO.ofExcept body.toConfig
    let newBody ← TransactionBody.create { config with subTransactions := some (← SubTransactions.ofList signedSubs) }
    parent ← Transaction.withWitnesses newBody (← original.witnesses) prepared.request.topLevel.models
      (← original.auxiliaryData) original.scriptValidity
  let signed ← Signing.signTransaction signer parent plan.topLevel
  checkTransactionNetwork prepared.network signed
  evaluateFinal prepared signed evaluator
  let fee ← Signing.checkFee signed prepared.observed prepared.request.balancing.parameters
  return ⟨prepared, signed, fee⟩

-- EXPLICIT DELIVERY ----------------------------------------------------------

/-- Delivery distinguishes an attempted submission from a preflight failure.
These observations do not prove finality. No branch retries submission. -/
inductive Delivery where
  /-- The provider reported confirmation within the requested timeout. -/
  | confirmed (id : TransactionId)
  /-- Submission returned the expected ID; confirmation timed out/unconfirmed. -/
  | pending (id : TransactionId)
  /-- Submission failed or returned a wrong ID; acceptance may already have occurred. -/
  | submissionUnknown (expected : TransactionId) (reason : Error)
  /-- Submission succeeded, but checking confirmation failed. -/
  | confirmationUnknown (id : TransactionId) (reason : Error)

/-- Refresh selected inputs and protocol fields immediately before submission.
Conflicts/missing outputs/parameter changes fail before any submission callback.
This is still non-atomic and cannot prevent a subsequent chain-state race. -/
def preflight (provider : Provider) (ready : Ready) : EIO Error Unit := do
  checkNetwork ready.prepared.networkMagic provider
  let current ← provider.getParameters
  unless Internal.protocolParametersFields current ==
      Internal.protocolParametersFields ready.prepared.request.balancing.parameters do
    throw (.invalidInput "Protocol parameters changed since preparation; rebuild and sign again")
  let inputs ← InputSet.ofList (← references ready.transaction)
  let resolved ← provider.resolveAll inputs
  for item in resolved.items do
    let some previous := ready.prepared.observed.find? (·.reference == item.reference)
      | throw (.invalidInput "Selected input has no preparation observation")
    unless previous.output.toCbor == item.output.toCbor do
      throw (.invalidInput "Selected input changed since preparation")
  checkRewards ready.prepared.network provider ready.transaction
  let _ ← Signing.checkFee ready.transaction resolved.items current

/-- Explicitly preflight, submit once and confirm once. Submission/confirmation
errors are retained in distinct outcomes, including the expected transaction ID.
Preflight errors throw before submission. The backend owns the timeout semantics;
no automatic retry or claim of finality is made. -/
def submitAndConfirm (provider : Provider) (ready : Ready) (timeoutMs : UInt64) : EIO Error Delivery := do
  preflight provider ready
  match ← (provider.submitTransaction ready.transaction).toBaseIO with
  | .error reason => return .submissionUnknown ready.transaction.id reason
  | .ok id =>
    match ← (provider.confirmTransaction id timeoutMs).toBaseIO with
    | .error reason => return .confirmationUnknown id reason
    | .ok true => return .confirmed id
    | .ok false => return .pending id
end Cometa.Workflow
