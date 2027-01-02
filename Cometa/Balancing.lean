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

import Cometa.AddressConstruction
import Cometa.BatchFee
import Cometa.Accounting
import Cometa.CoinSelection
import Cometa.Signers
import Cometa.Internal.Balancing

/-! Bounded native balancing without Plutus redeemers.
Calls the actual native loop with replaceable checked selection. Every result is
checked for conservation and preservation of explicit caller intent. This is not
ledger validation, signing, submission or a proof that witness estimates suffice. -/
namespace Cometa.Balancing

-- REQUESTS AND CHECKED OBSERVATIONS ------------------------------------------

/-- Explicit offline balancing context; all resolved outputs and pool state are
caller assertions. This workflow supports unsigned bodies/batches without
redeemers or collateral fields. Top-level public-key Byron spending inputs have
conservative bootstrap size bounds; change remains a Shelley payment address. -/
structure Request where
  /-- Immutable transaction draft. Its fee is a lower bound for the final fee. -/
  transaction : Transaction
  /-- Unique pool including every spending/reference input at every level.
  Original top-level spending inputs are mandatory preselection. -/
  available : List UTxO
  /-- Destination for all added change outputs. -/
  changeAddress : Address
  /-- Full explicit protocol snapshot. `maxTxSize` must be nonzero. -/
  parameters : ProtocolParameters
  /-- Additional key witness estimate beyond native key-hash discovery. Include
  keys needed by native script alternatives; completeness is caller responsibility. -/
  foreignSignatures : UInt64 := 0
  /-- Latest pool parameters, at most one per operator; pending state preferred.
  Protocol-12 owner exemptions affect witness estimates, never pool deposits. -/
  latestPools : List PoolParameters := []
  /-- Positive native selection-iteration limit, capped at 1000. -/
  maximumIterations : UInt64 := 32
  /-- Resource envelope for draft bytes, total UTxO bytes, and total change bytes
  separately. Positive, at most 16 MiB. Used to bound native fee arithmetic. -/
  maximumBytes : Nat := 1048576

/-- Copied intent identity after erasing only top-level inputs, outputs and fee.
Witnesses, auxiliary bytes, script validity and every other body field are retained. -/
abbrev Intent := ByteArray × ByteArray × Option ByteArray × Bool

/-- Explicit observations used by the pure postcondition validator. -/
structure Observation where
  /-- Native-normalized intent identity. -/
  intent : Intent
  /-- Top-level spending inputs in native order. -/
  inputs : List OutputReference
  /-- Ordinary top-level outputs, including appended change. -/
  outputs : List Output
  /-- Declared fee in lovelace. -/
  fee : Nat
  /-- Native whole-batch fee plus modeled key witnesses and a bootstrap lower bound. -/
  minimumFee : Nat
  /-- Native serialized transaction byte count. -/
  bytes : Nat
  /-- Serialized bytes plus estimated key witnesses and conservative bootstrap
  space, using native discovered key hashes and caller padding. -/
  estimatedSignedBytes : Nat
  /-- Native minimum-ADA/value-size observations, one per ordinary output. -/
  costs : List CoinSelection.ChangeCost
  /-- Whole-batch conservation observation. -/
  balanced : Bool

/-- Pure result relation: intent and original outputs preserved, mandatory inputs
retained, selected inputs available and disjoint from reserved references, change
sent to the requested address, observed costs/size/fee covered, and conservation.
Native cost/ordering correctness and witness sufficiency are not asserted. -/
def Valid (request : Request) (reserved : List OutputReference) (before after : Observation) : Prop :=
  before.intent = after.intent ∧
  after.inputs.Nodup ∧ after.inputs ≠ [] ∧
  (∀ input ∈ before.inputs, input ∈ after.inputs) ∧
  (∀ input ∈ after.inputs, input ∈ request.available.map UTxO.reference ∧ input ∉ reserved) ∧
  after.outputs.length ≥ before.outputs.length ∧
  (after.outputs.take before.outputs.length).map Output.toCbor = before.outputs.map Output.toCbor ∧
  (∀ output ∈ after.outputs.drop before.outputs.length, output.address.toBytes = request.changeAddress.toBytes) ∧
  before.fee ≤ after.fee ∧ after.minimumFee ≤ after.fee ∧
  after.estimatedSignedBytes ≤ request.parameters.view.maxTxSize.toNat ∧
  after.costs.length = after.outputs.length ∧
  (∀ pair ∈ after.outputs.zip after.costs,
    pair.2.minimumAda ≤ (pair.1.value.val.quantity .ada).toNat ∧
    (request.parameters.view.maxValueSize = 0 ∨ pair.2.valueBytes ≤ request.parameters.view.maxValueSize.toNat)) ∧
  after.balanced = true

instance (request : Request) (reserved : List OutputReference) (before after : Observation) :
    Decidable (Valid request reserved before after) :=
  inferInstanceAs (Decidable (_ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _))

/-- Validate copied observations without calling native code. -/
def checkObservations (request : Request) (reserved : List OutputReference) (before after : Observation) :
    Except Error (PLift (Valid request reserved before after)) :=
  if h : Valid request reserved before after then .ok ⟨h⟩
  else .error (.invalidInput "Native balancing violated intent, selection, output, cost, size or conservation constraints")

/-- Successful validation establishes the stated request/result observation relation. -/
theorem checkObservations_sound (request : Request) (reserved : List OutputReference) (before after : Observation)
    (success : (checkObservations request reserved before after).isOk = true) : Valid request reserved before after := by
  unfold checkObservations at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Checked unsigned native balancing result. -/
structure Result (request : Request) where
  private mk ::
  /-- Balanced draft, ready for application review and eventual signing. -/
  transaction : Transaction
  /-- Native selector invocations, including fee-adjustment iterations. -/
  iterations : UInt64
  /-- Input references reserved by top-level references or subtransaction bodies. -/
  reserved : List OutputReference
  /-- Original intent/output/fee observations. -/
  before : Observation
  /-- Returned observations, including native costs. -/
  after : Observation
  /-- Native whole-batch accounting with its own model agreement proof. -/
  accounting : Accounting.BatchResult
  /-- Proof for the copied observations; not a native algorithm correctness theorem. -/
  valid : Valid request reserved before after

-- SAFETY AND NATIVE SNAPSHOTS -------------------------------------------------

private def refs (inputs : Option InputSet) : List OutputReference := (inputs.map InputSet.references).getD []
private def subs (body : TransactionBody) : List SubTransaction :=
  (body.view.subTransactions.map SubTransactions.transactions).getD []
private def reservedInputs (body : TransactionBody) : List OutputReference :=
  refs body.view.referenceInputs ++ (subs body).flatMap (fun sub => sub.body.view.inputs.references ++ refs sub.body.view.referenceInputs)
private def lookup (available : List UTxO) (references : List OutputReference) : Except Error (List UTxO) :=
  references.mapM fun reference => match available.find? (fun item => item.reference == reference) with
    | some item => .ok item
    | none => .error (.invalidInput "Balancing requires complete spending/reference input resolution")
private def unsigned (witnesses : WitnessSet) (declared : Bool := false) : Except Error Unit := do
  unless witnesses.keys.isNone && witnesses.bootstrap.isNone && (declared || witnesses.redeemers.isNone) do
    throw (.unsupported "Balancing currently requires absent key/bootstrap/redeemer witness fields at every level")
private def checkShelley (address : Address) : Except Error Unit := do
  unless address.isPayment && address.toBytes[0]?.any (fun b => b.toNat / 16 < 8) do
    throw (.unsupported "Balancing requires a Shelley payment address")

private def checkSpendingAddress (address : Address) : EIO Error Unit := do
  match ← Address.inspect address with
  | .byron .publicKey _ _ => pure ()
  | .byron _ _ _ => throw (.unsupported "Balancing supports only public-key Byron spending addresses")
  | _ => EIO.ofExcept (checkShelley address)

private def bootstrapCount (inputs : List UTxO) : EIO Error Nat := do
  let mut roots : List (Hash 28 × ByteArray) := []
  for input in inputs do
    let view ← Address.inspect input.output.address
    if let .byron .publicKey root _ := view then
      match roots.find? (fun entry => entry.1 == root) with
      | some (_, addressBytes) =>
        unless addressBytes == input.output.address.toBytes do
          throw (.invalidInput "One Byron root has conflicting address encodings")
      | none => roots := (root, input.output.address.toBytes) :: roots
  return roots.length

-- Native entries cost at least 135 bytes. A 512-byte reserve covers their
-- attributes and container framing with the native 128-byte address limit.
private def bootstrapFeeFloorBytes : Nat := 135
private def bootstrapSizeReserveBytes : Nat := 512

private def absolute (value : Value) : Value := Value.ofList (value.toList.map fun (asset, amount) => (asset, amount.natAbs))
private def magnitude (value : Accounting.Breakdown) : Value :=
  absolute value.inputValue + absolute value.outputValue + absolute value.mintValue + Value.lovelace
    (value.implicitCoin.withdrawals.toNat + value.implicitCoin.refunds.toNat + 2 * value.implicitCoin.deposits.toNat +
      value.fee + value.donation + value.directDeposits)

/-- Preflight supported fields, unique resolution, resource envelope and conservative
signed arithmetic bounds. Extreme representable cases can be rejected. Native
selector funding targets must also be nonnegative; implicit/mint surplus beyond
requested outputs can therefore fail instead of being silently discarded. -/
private def checkRequestWith (request : Request) (declared : Bool) (collateral : List UTxO) : EIO Error Unit := do
  unless request.maximumBytes > 0 && request.maximumBytes ≤ 16777216 &&
      request.maximumIterations > 0 && request.maximumIterations ≤ 1000 &&
      request.foreignSignatures ≤ 1000000 && request.parameters.view.maxTxSize > 0 do
    throw (.invalidInput "Invalid balancing resource/iteration/witness/transaction-size limits")
  unless request.transaction.toCbor.size ≤ request.maximumBytes &&
      ((request.available ++ collateral).map fun item => item.toCbor.size).sum ≤ request.maximumBytes do
    throw (.invalidInput "Balancing draft or input pool exceeds byte envelope")
  let _ ← EIO.ofExcept (checkShelley request.changeAddress)
  unless ((request.available ++ collateral).map UTxO.reference).Nodup &&
      (request.latestPools.map fun pool => pool.view.operatorKeyHash).Nodup do
    throw (.invalidInput "Duplicate balancing input or pool-state operator")
  for item in request.available do
    checkSpendingAddress item.output.address
  for item in collateral do
    let _ ← EIO.ofExcept (checkShelley item.output.address)
  let body ← request.transaction.body
  let _ ← EIO.ofExcept body.toConfig
  let _ ← EIO.ofExcept (unsigned (← request.transaction.witnesses) declared)
  unless body.view.collateral.isNone && body.view.collateralReturn.isNone && body.view.totalCollateral.isNone do
    throw (.unsupported "Non-Plutus balancing requires absent collateral fields")
  let reserved := reservedInputs body
  unless body.view.inputs.references.all (fun input => !reserved.contains input) do
    throw (.invalidInput "Top-level spending inputs overlap reserved batch/reference inputs")
  let allSpent := body.view.inputs.references ++ (subs body).flatMap (fun sub => sub.body.view.inputs.references)
  unless allSpent.Nodup do throw (.invalidInput "Duplicate spending input across batch levels")
  let _ ← EIO.ofExcept (lookup request.available (body.view.inputs.references ++ reserved))
  let mut outputs := body.view.outputs.toList
  for sub in subs body do
    let _ ← EIO.ofExcept (unsigned sub.witnesses declared)
    let _ ← EIO.ofExcept sub.body.toConfig
    for item in ← EIO.ofExcept (lookup request.available sub.body.view.inputs.references) do
      let view ← Address.inspect item.output.address
      if let .byron _ _ _ := view then
        throw (.unsupported "Byron spending inputs are supported only at the top level")
    outputs := outputs ++ sub.body.view.outputs.toList
  for output in outputs do
    let minimum ← Fee.minimumAda output request.parameters.view.adaPerUtxoByte
    unless (output.value.val.quantity .ada).toNat ≥ minimum.value do
      throw (.invalidInput "Requested output is below minimum ADA; balancing does not alter requested outputs")
    let valueBytes ← output.value.val.toOutputCbor
    unless request.parameters.view.maxValueSize == 0 || valueBytes.size ≤ request.parameters.view.maxValueSize.toNat do
      throw (.invalidInput "Requested output exceeds the maximum value size")
  -- Bound serializations and discovered/foreign witness fees well inside Int64.
  -- Add a conservative bound for every possible priced reference script.
  unless collateral.length ≤ request.parameters.view.maxCollateralInputs.toNat do
    throw (.invalidInput "Collateral pool exceeds maximum input count")
  for item in collateral do
    unless item.output.address.toBytes[0]?.any (fun b => [0, 2, 4, 6].contains (b.toNat / 16)) do
      throw (.invalidInput "Collateral requires a Shelley key payment credential")
  let executionBound ← if declared then do pure (← Fee.batchQuote request.transaction request.available request.parameters).execution.value else pure 0
  let referenceBound ← Fee.balancingReferenceBound request.transaction request.available request.parameters
  let byteBound := 4 * request.maximumBytes + 4096
  let witnessBound := 3 * request.maximumBytes + request.foreignSignatures.toNat +
    bootstrapSizeReserveBytes * (← bootstrapCount request.available)
  let feeBound := (byteBound + 101 * witnessBound + 16) * request.parameters.view.minFeeA.toNat + request.parameters.view.minFeeB.toNat + referenceBound + executionBound
  if feeBound > 144115188075855871 ||
      (byteBound + 1024) * request.parameters.view.adaPerUtxoByte.toNat > 144115188075855871 then
    throw (.invalidInput "Balancing fee/minimum-ADA arithmetic exceeds conservative envelope")
  if declared && (max feeBound body.view.fee.value * request.parameters.view.collateralPercentage.toNat + 99) / 100 > 144115188075855871 then
    throw (.invalidInput "Collateral amount exceeds conservative arithmetic envelope")
  let accounting ← Accounting.batch request.transaction request.available request.parameters
  let levels := accounting.topLevel :: accounting.subTransactions
  let total := levels.foldl (fun value level => value + magnitude level.breakdown)
    (CoinSelection.totalInputs (request.available ++ collateral) + Value.lovelace feeBound)
  unless total.toList.all (fun item => item.2 ≤ 144115188075855871) do
    throw (.invalidInput "Balancing aggregate magnitude exceeds Int64 safety margin")

/-- Validate the non-Plutus balancing request before native mutation. -/
def checkRequest (request : Request) : EIO Error Unit := checkRequestWith request false []

private def intent (tx : Transaction) (declared : Bool := false) : EIO Error Intent := do
  let config ← EIO.ofExcept (← tx.body).toConfig
  let empty ← InputSet.ofList []
  let zero ← EIO.ofExcept (Lovelace.ofNat 0)
  let config := if declared then { config with collateral := none, collateralReturn := none, totalCollateral := none } else config
  let fixed ← TransactionBody.create { config with inputs := empty, outputs := #[], fee := zero }
  return (fixed.toCbor, (← tx.witnesses).toCbor, (← tx.auxiliaryData).map AuxiliaryData.toCbor, tx.scriptValidity)
private def observe (request : Request) (tx : Transaction) (balanced : Bool) (declared : Bool := false) (collateral : List UTxO := []) : EIO Error Observation := do
  let body ← tx.body
  let outputs := body.view.outputs.toList
  let costs ← outputs.mapM fun output => do
    return CoinSelection.ChangeCost.mk (← Fee.minimumAda output request.parameters.view.adaPerUtxoByte).value
      (← output.value.val.toOutputCbor).size
  let keys ← Signers.topLevelWithPoolState tx (request.available ++ collateral) request.parameters.view.protocolVersion.major request.latestPools
  let count := keys.hashes.length + request.foreignSignatures.toNat
  let header := if count ≤ 23 then 1 else if count ≤ 255 then 2 else if count ≤ 65535 then 3 else 5
  -- Absent key witnesses become a tagged set: key + tag + list header + entries.
  let witnessBytes := if count == 0 then 0 else 101 * count + 4 + header
  let selected ← EIO.ofExcept (lookup request.available body.view.inputs.references)
  let bootstrap ← bootstrapCount selected
  let bytes := (← Fee.transactionSize tx).toNat
  return ⟨← intent tx declared, body.view.inputs.references, outputs, body.view.fee.value,
    (← Fee.batchQuote tx request.available request.parameters).total.value +
      (witnessBytes + bootstrapFeeFloorBytes * bootstrap) * request.parameters.view.minFeeA.toNat,
    bytes, bytes + witnessBytes + bootstrapSizeReserveBytes * bootstrap, costs, balanced⟩
private def node (bytes : ByteArray := ByteArray.empty) (children : List Internal.Component := []) : Internal.Component :=
  .node 0 0 bytes ByteArray.empty "" children

-- NATIVE BALANCING -----------------------------------------------------------

/-- Run the actual native pool-state-aware balancer with an injected checked
selector (including the native factories). Original inputs are mandatory and
outputs are immutable; change is appended. Every native iteration is bounded and
all results pass conservation/intent/cost checks. Selection errors propagate
unchanged, without retrying another algorithm. The original transaction is never
mutated, even on failure. This is a non-Plutus workflow: no evaluator, deferred
payloads or Byron cost estimation is silently omitted. Native
script witness completeness remains caller-owned via `foreignSignatures`.
Seeded selectors restart their seed on each invocation, including fee iterations. -/
private def runBalance (request : Request) (selector : CoinSelector) (declared : Bool) (collateral : List UTxO) : EIO Error (Result request) := do
  checkRequestWith request declared collateral
  let body ← request.transaction.body
  let reserved := reservedInputs body
  let preselected ← EIO.ofExcept (lookup request.available body.view.inputs.references)
  let references ← EIO.ofExcept (lookup request.available (refs body.view.referenceInputs))
  let available := request.available.filter fun item => !(refs body.view.referenceInputs).contains item.reference
  let fields := Internal.Component.node request.maximumIterations request.foreignSignatures
    request.transaction.toCbor request.changeAddress.toBytes ""
    ([Internal.protocolParametersFields request.parameters, node ByteArray.empty (available.map fun item => node item.toCbor),
      node ByteArray.empty (preselected.map fun item => node item.toCbor),
      node ByteArray.empty (references.map fun item => node item.toCbor),
      node ByteArray.empty (request.latestPools.map fun pool => node pool.toCborGroup)] ++
      (if declared then [node ByteArray.empty (collateral.map fun item => node item.toCbor)] else []))
  let limits : CoinSelection.Request := {
    available := [], target := Value.zero, changeAddress := request.changeAddress, parameters := request.parameters,
    maxInputs := some request.available.length, maxChangeOutputs := some request.maximumBytes }
  let .node _ iterations bytes _ _ _ ← (if declared then Internal.balanceDeclared else Internal.balance) fields
    (Internal.balancingSelection selector limits request.maximumBytes)
  let transaction ← Transaction.ofCbor bytes
  let accounting ← Accounting.batch transaction request.available request.parameters
  let before ← observe request request.transaction false declared collateral
  let after ← observe request transaction accounting.balanced declared collateral
  let proof ← EIO.ofExcept (checkObservations request reserved before after)
  return ⟨transaction, iterations, reserved, before, after, accounting, proof.down⟩

/-- Run bounded native non-Plutus balancing with checked selection and preservation. -/
def balance (request : Request) (selector : CoinSelector := CoinSelector.largestFirst) : EIO Error (Result request) :=
  runBalance request selector false []

end Cometa.Balancing

namespace Cometa.Internal
/-- Internal declared-budget native pass, with collateral fields excluded from
intent identity. The whole-batch builder separately validates collateral and
requires stable preparation/evaluation before exposing a completed result. -/
def declaredBalance (request : Balancing.Request) (collateral : List UTxO) (selector : CoinSelector) :
    EIO Error (Balancing.Result request) := Balancing.runBalance request selector true collateral
end Cometa.Internal
