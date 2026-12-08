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

import Cometa.Transaction
import Cometa.UTxO
import Cometa.Internal.Evaluation

/-! Replaceable transaction evaluation with checked redeemer identity and budget
observations. Native evaluation executes the whole batch, returning only the
selected level. It is not a ledger acceptance, balancing or submission operation. -/
namespace Cometa
namespace Evaluation

-- TYPES ----------------------------------------------------------------------

/-- Level whose redeemer budgets are returned; native execution still covers the batch. -/
inductive Target where
  /-- Return the enclosing transaction's budgets. -/
  | topLevel
  /-- Return budgets at the zero-based position in the ordered subtransaction set. -/
  | subTransaction (index : UInt64)
  deriving BEq, DecidableEq

/-- Explicit linear slot-to-POSIX-time mapping, in milliseconds. -/
structure SlotConfig where
  /-- POSIX milliseconds corresponding to `zeroSlot`. -/
  zeroTime : UInt64
  /-- First slot supported by this mapping. -/
  zeroSlot : UInt64
  /-- Positive milliseconds per slot. -/
  slotLength : UInt64

/-- Complete evaluation input. Resolved outputs are caller assertions, not network evidence. -/
structure Request where
  /-- Exact transaction to evaluate, including every subtransaction. -/
  transaction : Transaction
  /-- Level whose results must be returned. -/
  target : Target := .topLevel
  /-- Unique resolved spending/reference inputs for every level; a superset is allowed. -/
  resolvedInputs : List UTxO
  /-- Explicit time mapping; no network defaults are inferred. -/
  slots : SlotConfig
  /-- Execution cost models; distinct from the language views used for commitments. -/
  costModels : CostModels
  /-- Explicit protocol major version governing native semantics. -/
  protocolMajor : UInt64
  /-- Aggregate cap on the returned level, not the entire batch. -/
  maximumExUnits : ExUnits
  /-- Opt in to rc.7 built-in costs for missing languages. Native evaluation alone
  uses this flag; custom backends own their cost-model semantics. -/
  allowNativeDefaults : Bool := false

/-- Identity of an evaluated redeemer, excluding its replaceable budget. -/
def identity (redeemer : Redeemer) : (UInt64 × UInt64) × ByteArray :=
  (redeemer.pointer, redeemer.data.toCbor)

/-- Exact aggregate memory/CPU sums using unbounded natural arithmetic. -/
def totals (redeemers : Redeemers) : Nat × Nat :=
  redeemers.redeemers.foldl (fun total r =>
    (total.1 + r.exUnits.memory.toNat, total.2 + r.exUnits.steps.toNat)) (0, 0)

/-- Returned budgets preserve all pointers and exact datum encodings and fit both
caller caps. This relation makes no assertion about actual script execution. -/
def Valid (expected returned : Redeemers) (maximum : ExUnits) : Prop :=
  (returned.redeemers.map identity).Perm (expected.redeemers.map identity) ∧
  (totals returned).1 ≤ maximum.memory.toNat ∧ (totals returned).2 ≤ maximum.steps.toNat

instance (expected returned : Redeemers) (maximum : ExUnits) : Decidable (Valid expected returned maximum) :=
  inferInstanceAs (Decidable (_ ∧ _ ∧ _))

/-- Checked backend observations associated with one immutable request. -/
structure Result (request : Request) where
  private mk ::
  /-- Redeemers read from the selected original witness set. -/
  expected : Redeemers
  /-- Returned redeemers with checked pointers, data and aggregate caps. -/
  redeemers : Redeemers
  /-- Proof about the copied observations, not a proof of native execution. -/
  valid : Valid expected redeemers request.maximumExUnits

-- VALIDATION -----------------------------------------------------------------

/-- Pure validator shared by native, provider and custom evaluators. -/
def checkBudgets (expected returned : Redeemers) (maximum : ExUnits) :
    Except Error (PLift (Valid expected returned maximum)) :=
  if h : Valid expected returned maximum then .ok ⟨h⟩
  else .error (.invalidInput "Evaluation changed redeemer identity/data or exceeded aggregate execution budget")

/-- Successful validation proves the stated identity and budget relation. -/
theorem checkBudgets_sound (expected returned : Redeemers) (maximum : ExUnits)
    (success : (checkBudgets expected returned maximum).isOk = true) : Valid expected returned maximum := by
  unfold checkBudgets at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

private def subTransactions (body : TransactionBody) : List SubTransaction :=
  (body.view.subTransactions.map SubTransactions.transactions).getD []

private def selectedWitnesses (request : Request) : EIO Error WitnessSet := do
  match request.target with
  | .topLevel => request.transaction.witnesses
  | .subTransaction index =>
    let some sub := (subTransactions (← request.transaction.body))[index.toNat]?
      | throw (.invalidInput "Evaluation subtransaction index out of range")
    return sub.witnesses

private def checkSlots (slots : SlotConfig) (bounds : List (Option UInt64)) : Except Error Unit := do
  if slots.slotLength == 0 then throw (.invalidInput "Evaluation slot length must be positive")
  for bound in bounds do
    if let some slot := bound then
      if slot < slots.zeroSlot || slots.zeroTime.toNat +
          (slot.toNat - slots.zeroSlot.toNat) * slots.slotLength.toNat > 18446744073709551615 then
        throw (.invalidInput "Evaluation validity bound exceeds safe slot-to-time mapping")

/-- Check target, unique complete input resolution and slot-time arithmetic before
calling any backend. This does not verify output authenticity or ledger validity. -/
def checkRequest (request : Request) : EIO Error Unit := do
  let _ ← selectedWitnesses request
  let body ← request.transaction.body
  let subs := subTransactions body
  let references := body.view.inputs.references ++
    (body.view.referenceInputs.map InputSet.references).getD [] ++
    subs.flatMap (fun sub => sub.body.view.inputs.references ++
      (sub.body.view.referenceInputs.map InputSet.references).getD [])
  let provided := request.resolvedInputs.map UTxO.reference
  unless provided.Nodup && references.all provided.contains do
    throw (.invalidInput "Evaluation requires unique resolved spending/reference inputs for every level")
  EIO.ofExcept (checkSlots request.slots ([body.view.invalidBefore, body.view.invalidAfter] ++
    subs.flatMap fun sub => [sub.body.view.invalidBefore, sub.body.view.invalidAfter]))

private def checkNativeModels (request : Request) : EIO Error Unit := do
  if request.allowNativeDefaults then return
  let body ← request.transaction.body
  let subs := subTransactions body
  let witnesses ← request.transaction.witnesses
  let scripts := witnesses.scripts.scripts ++ subs.flatMap (fun sub => sub.witnesses.scripts.scripts) ++
    request.resolvedInputs.filterMap (fun item => item.output.referenceScript) ++
    body.view.outputs.toList.filterMap Output.referenceScript ++
    subs.flatMap (fun sub => sub.body.view.outputs.toList.filterMap Output.referenceScript)
  for script in scripts do
    if let .plutus version _ := script.view then
      unless request.costModels.models.any (fun model => model.1 == (version.tag - 1).toUInt8) do
        throw (.invalidInput "Native evaluation requires cost models for every available Plutus language, or explicit defaults opt-in")

-- COPIED NATIVE TRANSPORT -----------------------------------------------------

private def node (number : UInt64 := 0) (children : List Internal.Component := []) : Internal.Component :=
  .node 0 number ByteArray.empty ByteArray.empty "" children
private def Request.toNative (request : Request) : Internal.Component :=
  let (kind, index) : UInt64 × UInt64 := match request.target with | .topLevel => (0, 0) | .subTransaction i => (1, i)
  .node kind index request.transaction.toCbor request.costModels.toCbor ""
    [node 0 (request.resolvedInputs.map fun item => .node 0 0 item.toCbor ByteArray.empty "" []),
     node request.slots.zeroTime [node request.slots.zeroSlot, node request.slots.slotLength], node request.protocolMajor]
private def readRequest (original : Request) : Internal.Component → EIO Error Request
  | .node _ _ bytes _ _ [.node _ _ _ _ _ inputs] => do
    let transaction ← Transaction.ofCbor bytes
    let resolvedInputs ← inputs.mapM fun | .node _ _ encoded _ _ _ => UTxO.ofCbor encoded
    return { original with transaction, resolvedInputs }
  | _ => throw (.invalidInput "Invalid native evaluation request snapshot")
private def readResult : Internal.Component → EIO Error Redeemers
  | .node _ _ bytes _ _ _ => Redeemers.ofCbor bytes

end Evaluation

-- EVALUATOR INTERFACE --------------------------------------------------------

/-- Replaceable backend returning untrusted budgets. Use `evaluate` for checked results. -/
structure TxEvaluator where
  /-- Raw backend effect; closures may carry application state. -/
  evaluateRaw : Evaluation.Request → EIO Error Redeemers

namespace TxEvaluator
open Evaluation

/-- Check input resolution and returned identities/caps for any backend. Failure
propagates without retry, fallback, transaction mutation or submission. -/
def evaluate (evaluator : TxEvaluator) (request : Request) : EIO Error (Result request) := do
  checkRequest request
  let witnesses ← selectedWitnesses request
  let expected ← match witnesses.redeemers with
    | some values => pure values
    | none => Redeemers.ofList []
  let returned ← evaluator.evaluateRaw request
  let proof ← EIO.ofExcept (checkBudgets expected returned request.maximumExUnits)
  return ⟨expected, returned, proof.down⟩

/-- Actual rc.7 native top/subtransaction factories. Both execute the entire batch
under a shared hard limit of 100 billion CPU steps and 100 million memory units.
Only the selected level is returned/checked against the caller's cap. Missing
models require explicit opt-in; supplied malformed models remain native errors. -/
def native : TxEvaluator := ⟨fun request => do
  checkRequest request
  checkNativeModels request
  let fields ← Internal.evaluate 0 request.toNative
    (fun _ => throw (.invalidInput "Unexpected native evaluator callback"))
  readResult fields⟩

private def through (mode : UInt8) (evaluator : TxEvaluator) : TxEvaluator := ⟨fun request => do
  checkRequest request
  let callback := fun fields => do
    let observed ← readRequest request fields
    let result ← evaluator.evaluateRaw observed
    return Internal.Component.node 0 0 result.toCbor ByteArray.empty "" []
  let fields ← Internal.evaluate mode request.toNative callback
  readResult fields⟩

/-- Adapt a closure through a real scoped `cardano_tx_evaluator_impl_t`. The native
transaction and UTxOs are copied back to Lean; outer encoding may normalize.
Other request context is captured per call. Errors survive unchanged. Callbacks
are synchronous/reentrant on the calling thread; no handle or cancellation hook escapes. -/
def throughNative (evaluator : TxEvaluator) : TxEvaluator := through 1 evaluator

/-- Adapt evaluation through an evaluation-only native provider and the actual
`cardano_tx_evaluator_from_provider` factory. This has the same scoped callback
contract as `throughNative`; it does not expose provider queries or submission. -/
def throughProvider (evaluator : TxEvaluator) : TxEvaluator := through 2 evaluator

end TxEvaluator

namespace Evaluation

-- EXPLICIT UNSIGNED TRANSACTION UPDATE ---------------------------------------

private def unsigned (witnesses : WitnessSet) : Except Error Unit := do
  unless witnesses.keys.isNone && witnesses.bootstrap.isNone do
    throw (.invalidInput "Applying evaluation budgets requires no key/bootstrap witness fields at any level")

/-- Apply checked budgets to an unsigned transaction and recompute its selected
script-data commitment through native codecs. Supply the selected language views
explicitly. For a subtransaction, also supply enclosing language views so its
unchanged top-level commitment is verified. Any key/bootstrap field anywhere is
rejected. Body/collection framing may normalize and IDs can change. Fees, balance,
script outcomes and signatures must be reconsidered after this explicit update;
this operation does not assert evaluation/balancing convergence. -/
def Result.applyBudgets {request : Request} (result : Result request)
    (targetModels : CostModels) (parentModels : Option CostModels := none) : EIO Error Transaction := do
  let body ← request.transaction.body
  let config ← EIO.ofExcept body.toConfig
  let witnesses ← request.transaction.witnesses
  let subs := subTransactions body
  let _ ← EIO.ofExcept (unsigned witnesses)
  for sub in subs do
    let _ ← EIO.ofExcept (unsigned sub.witnesses)
  let selected ← selectedWitnesses request
  let replacement ← selected.withRedeemers result.redeemers
  let commitment ← replacement.scriptDataHash targetModels
  let auxiliary ← request.transaction.auxiliaryData
  match request.target with
  | .topLevel =>
    let updated ← TransactionBody.create { config with scriptDataHash := commitment }
    Transaction.withWitnesses updated replacement targetModels auxiliary request.transaction.scriptValidity
  | .subTransaction index =>
    let some parentModels := parentModels
      | throw (.invalidInput "Subtransaction budget update requires explicit parent commitment models")
    let some sub := subs[index.toNat]?
      | throw (.invalidInput "Evaluation subtransaction index out of range")
    let subConfig ← EIO.ofExcept sub.body.toConfig
    let subBody ← SubTransactionBody.create { subConfig with scriptDataHash := commitment }
    let updatedSub ← SubTransaction.create subBody replacement targetModels sub.auxiliaryData
    let updatedSubs ← SubTransactions.ofList (subs.zipIdx.map fun (item, i) =>
      if i == index.toNat then updatedSub else item)
    let updated ← TransactionBody.create { config with subTransactions := some updatedSubs }
    Transaction.withWitnesses updated witnesses parentModels auxiliary request.transaction.scriptValidity

end Evaluation
end Cometa
