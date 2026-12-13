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

import Cometa.Fee

/-! Whole-batch native fee inspection and conservative reference-price bounds.
Resolution and component proofs concern copied observations, not C correctness. -/
namespace Cometa.Fee

-- RESOLUTION AND OBSERVATION VALIDATORS --------------------------------------

/-- Each level charges the union of spending and reference inputs. Multiplicity
across levels is retained; extra supplied UTxOs are allowed but never priced. -/
def ResolutionValid (levels : List (List OutputReference)) (supplied priced : List UTxO) : Prop :=
  (supplied.map UTxO.reference).Nodup ∧
  priced.map UTxO.reference = levels.flatMap List.eraseDups ∧
  ∀ item ∈ priced, (item.reference, item.output.toCbor) ∈ supplied.map (fun u => (u.reference, u.output.toCbor))

instance (levels : List (List OutputReference)) (supplied priced : List UTxO) :
    Decidable (ResolutionValid levels supplied priced) :=
  inferInstanceAs (Decidable (_ ∧ _ ∧ _))

/-- Pure validator for complete per-level resolution and unchanged outputs. -/
def checkResolution (levels : List (List OutputReference)) (supplied priced : List UTxO) :
    Except Error (PLift (ResolutionValid levels supplied priced)) :=
  if h : ResolutionValid levels supplied priced then .ok ⟨h⟩
  else .error (.invalidInput "Invalid whole-batch fee resolution")

/-- Successful validation establishes the copied resolution relation. -/
theorem checkResolution_sound (levels : List (List OutputReference)) (supplied priced : List UTxO)
    (success : (checkResolution levels supplied priced).isOk = true) : ResolutionValid levels supplied priced := by
  unfold checkResolution at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Check that separately observed native fee components sum to the total. -/
def checkComponents (linear execution reference total : Nat) : Except Error (PLift (total = linear + execution + reference)) :=
  if h : total = linear + execution + reference then .ok ⟨h⟩
  else .error (.invalidInput "Native batch fee components disagree")

/-- Successful component validation establishes arithmetic agreement only. -/
theorem checkComponents_sound (linear execution reference total : Nat)
    (success : (checkComponents linear execution reference total).isOk = true) : total = linear + execution + reference := by
  unfold checkComponents at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Native fee observations for an immutable transaction and explicit resolution. -/
structure BatchQuote where
  private mk ::
  /-- Copied spending/reference identities, top level first. -/
  levels : List (List OutputReference)
  /-- Unique caller-supplied context, including any unused entries. -/
  supplied : List UTxO
  /-- Charged UTxOs, retaining multiplicity across levels. -/
  priced : List UTxO
  /-- Complete resolution and unchanged resolved output observations. -/
  resolved : ResolutionValid levels supplied priced
  /-- Sum of native script-byte sizes of charged UTxOs. -/
  referenceBytes : Nat
  /-- All declared top/subtransaction execution budgets; no evaluation performed. -/
  exUnits : ExUnits
  /-- Native fee for current serialized bytes, without future witnesses. -/
  linear : Lovelace
  /-- Native price of the aggregate declared execution budget. -/
  execution : Lovelace
  /-- Native tiered reference-script charge. -/
  reference : Lovelace
  /-- Native total fee for these bytes and declarations. -/
  total : Lovelace
  /-- Agreement of the separately observed components. -/
  consistent : total.value = linear.value + execution.value + reference.value

-- NATIVE PRICING -------------------------------------------------------------

private def refs (inputs : Option InputSet) : List OutputReference := (inputs.map InputSet.references).getD []
private def levels (tx : Transaction) : EIO Error (List (List OutputReference)) := do
  let body ← tx.body
  return (refs body.view.referenceInputs ++ body.view.inputs.references) ::
    ((body.view.subTransactions.map SubTransactions.transactions).getD []).map
      (fun sub => refs sub.body.view.referenceInputs ++ sub.body.view.inputs.references)
private def resolve (required : List OutputReference) (available : List UTxO) : Except Error (List UTxO) :=
  required.mapM fun reference => match available.find? (fun item => item.reference == reference) with
    | some item => .ok item
    | none => .error (.invalidInput "Batch fees require complete spending/reference input resolution")
private def bytes (priced : List UTxO) : EIO Error Nat := do
  let sizes ← priced.mapM fun item => do
    match item.output.referenceScript with
    | none => return 0
    | some script => return (← scriptSize script).toNat
  return sizes.sum
private def tierCount (size : Nat) (parameters : ProtocolParameters) : Except Error Nat := do
  let stride := if parameters.view.refScriptCostStride == 0 then 25600 else parameters.view.refScriptCostStride.toNat
  let count := (size + stride - 1) / stride
  unless size ≤ 18446744073709551615 && count ≤ 65536 do
    throw (.invalidInput "Reference pricing exceeds byte or 65536-tier resource limit")
  return count
private def node (bytes : ByteArray := ByteArray.empty) (children : List Internal.Component := []) : Internal.Component :=
  .node 0 0 bytes ByteArray.empty "" children

/-- Quote the whole batch using the native fee functions. Require unique, complete
spending/reference resolution; count a shared UTxO once per body. Tier count is
capped at 65536 and aggregate budgets are checked before native summation. No
ledger limits, input authenticity or future witness sufficiency are asserted. -/
def batchQuote (transaction : Transaction) (available : List UTxO) (parameters : ProtocolParameters) : EIO Error BatchQuote := do
  let required ← levels transaction
  let priced ← EIO.ofExcept (resolve (required.flatMap List.eraseDups) available)
  let proof ← EIO.ofExcept (checkResolution required available priced)
  let size ← bytes priced
  let _ ← EIO.ofExcept (tierCount size parameters)
  let .node memory steps _ _ _ [.node _ a _ _ _ _, .node _ b _ _ _ _, .node _ c _ _ _ _, .node _ d _ _ _ _] ←
    (Internal.fee 11 (node transaction.toCbor
      [node ByteArray.empty (priced.map fun item => node item.toCbor), Internal.protocolParametersFields parameters]))
      |>.adapt (.native "Fee.batchQuote")
    | throw (.invalidInput "Invalid native batch fee result")
  let linear ← EIO.ofExcept (Lovelace.ofNat a.toNat)
  let execution ← EIO.ofExcept (Lovelace.ofNat b.toNat)
  let reference ← EIO.ofExcept (Lovelace.ofNat c.toNat)
  let total ← EIO.ofExcept (Lovelace.ofNat d.toNat)
  let agreement ← EIO.ofExcept (checkComponents linear.value execution.value reference.value total.value)
  return ⟨required, available, priced, proof.down, size, ⟨memory, steps⟩, linear, execution, reference, total, agreement.down⟩

/-- Conservative reference-fee envelope for any top-level selection from the pool
plus fixed subtransaction inputs. Guarantees a representable rounded-up native
fallback by checking its multiplication intermediates. Bounds use arbitrary-precision
naturals and reject extreme prices; this is an audited C safety guard, not a proof
of the native fee implementation. Complete unique resolution is checked separately
by the balancer. -/
def balancingReferenceBound (transaction : Transaction) (available : List UTxO)
    (parameters : ProtocolParameters) : EIO Error Nat := do
  let required ← levels transaction
  let fixed ← EIO.ofExcept (resolve (required.drop 1 |>.flatMap List.eraseDups) available)
  let size ← bytes (available ++ fixed)
  let count ← EIO.ofExcept (tierCount size parameters)
  if size == 0 then return 0
  let rate := parameters.view.refScriptCostPerByte
  let (n, d) := match parameters.view.refScriptCostMultiplier with
    | none => (6, 5)
    | some ratio => (ratio.numerator.toNat, ratio.denominator.toNat)
  let divisor := Nat.gcd n d
  let n := n / divisor
  let d := d / divisor
  let mut price := (rate.numerator.toNat + rate.denominator.toNat - 1) / rate.denominator.toNat
  for _ in List.range (count - 1) do
    unless price * n ≤ 18446744073709551615 do
      throw (.invalidInput "Reference-price fallback multiplication exceeds UInt64")
    price := max price ((price * n + d - 1) / d)
    unless size * price ≤ 144115188075855871 do
      throw (.invalidInput "Reference fee exceeds balancing arithmetic envelope")
  let bound := size * price
  unless bound ≤ 144115188075855871 do
    throw (.invalidInput "Reference fee exceeds balancing arithmetic envelope")
  return bound

end Cometa.Fee
