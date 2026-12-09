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

import Cometa.TransactionIndex
import Cometa.UTxO

/-! Native spending association/reindexing and deferred payload resolution.
Results are detached: installation and script-data commitments are explicit.
Callbacks see the same immutable draft; partial failures never change the caller's
transaction. No fee convergence, script execution or ledger validity is implied. -/
namespace Cometa.RedeemerPreparation

-- TYPES AND PURE VALIDATORS --------------------------------------------------

/-- Stable spending reference associated with a replaceable-index redeemer. -/
structure SpendingBinding where
  /-- Input whose current canonical position determines the new purpose index. -/
  reference : OutputReference
  /-- Spending redeemer; original index need not match the current draft. -/
  redeemer : Redeemer

/-- Expected post-reindex identity, exact payload and unchanged budget. -/
def reindexedIdentity (index : UInt64) (redeemer : Redeemer) :
    (UInt64 × UInt64) × ByteArray × ExUnits :=
  ((redeemer.tag.toUInt64, index), redeemer.data.toCbor, redeemer.exUnits)

/-- Native reindex observations must preserve data/budgets and match every requested
new pointer, independently of native collection order. -/
def Reindexed (expected : List (UInt64 × Redeemer)) (returned : Redeemers) : Prop :=
  (returned.redeemers.map (fun r => reindexedIdentity r.index r)).Perm
    (expected.map fun (index, r) => reindexedIdentity index r)

instance (expected : List (UInt64 × Redeemer)) (returned : Redeemers) : Decidable (Reindexed expected returned) :=
  inferInstanceAs (Decidable (List.Perm _ _))

/-- Checked reindex observations; does not prove that the native ordering is ledger-correct. -/
structure Indexed (expected : List (UInt64 × Redeemer)) where
  private mk ::
  /-- Native detached redeemers with updated spending indices. -/
  redeemers : Redeemers
  /-- Evidence for the copied requested indices, data and budgets. -/
  valid : Reindexed expected redeemers

/-- Pure validator for native spending-index updates. -/
def checkReindexed (expected : List (UInt64 × Redeemer)) (returned : Redeemers) : Except Error (Indexed expected) :=
  if h : Reindexed expected returned then .ok ⟨returned, h⟩
  else .error (.invalidInput "Native spending reindex changed payload/budget or returned wrong pointers")

/-- Successful validation proves the stated reindex observation relation. -/
theorem checkReindexed_sound (expected : List (UInt64 × Redeemer)) (returned : Redeemers)
    (success : (checkReindexed expected returned).isOk = true) : Reindexed expected returned := by
  unfold checkReindexed at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Immutable callback snapshot, copied from native arguments. -/
structure Draft where
  /-- Enclosing transaction draft; no automatic balancing has been performed here. -/
  transaction : Transaction
  /-- Exactly its spending inputs, resolved and in native canonical input order. -/
  inputs : List UTxO

/-- One deferred payload recipe, detached from the draft witness set. -/
structure Deferred where
  /-- Pointer and declared budget to retain; data is a replaceable placeholder. -/
  redeemer : Redeemer
  /-- Deterministic function of draft plus immutable captures. EIO permits native
  data construction/lookups; do not use mutable state, randomness or external effects.
  A later balancer may invoke this repeatedly. Purity is a caller contract. -/
  payload : Draft → EIO Error EncodedPlutusData

/-- Payload replacement preserves every pointer and declared budget. -/
def Preserved (expected : List Redeemer) (returned : Redeemers) : Prop :=
  (returned.redeemers.map fun r => (r.pointer, r.exUnits)).Perm
    (expected.map fun r => (r.pointer, r.exUnits))

instance (expected : List Redeemer) (returned : Redeemers) : Decidable (Preserved expected returned) :=
  inferInstanceAs (Decidable (List.Perm _ _))

/-- Checked payload-resolution observations. -/
structure Resolved (expected : List Redeemer) where
  private mk ::
  /-- Native detached redeemers containing callback-produced payloads. -/
  redeemers : Redeemers
  /-- Proof about pointer/budget preservation, not callback purity or script success. -/
  valid : Preserved expected redeemers

/-- Pure validator for the fields a deferred callback must not change. -/
def checkPreserved (expected : List Redeemer) (returned : Redeemers) : Except Error (Resolved expected) :=
  if h : Preserved expected returned then .ok ⟨returned, h⟩
  else .error (.invalidInput "Native deferred resolution changed pointers or budgets")

/-- Successful validation establishes pointer and budget preservation. -/
theorem checkPreserved_sound (expected : List Redeemer) (returned : Redeemers)
    (success : (checkPreserved expected returned).isOk = true) : Preserved expected returned := by
  unfold checkPreserved at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

-- SCOPED NATIVE OPERATIONS ---------------------------------------------------

private def node (bytes : ByteArray := ByteArray.empty) (extra : ByteArray := ByteArray.empty)
    (children : List Internal.Component := []) : Internal.Component := .node 0 0 bytes extra "" children
private def unused (_ : Internal.Component) : EIO Error Internal.Component :=
  throw (.invalidInput "Unexpected reindex callback")
private def readResult : Internal.Component → EIO Error Redeemers
  | .node _ _ bytes _ _ _ => Redeemers.ofCbor bytes

/-- Native canonical spending indices paired with requested redeemers. Rejects
non-spending tags, duplicate references and absent inputs. Old pointer collisions
are allowed: stable references disambiguate placeholders before reindexing. -/
def spendingIndices (tx : Transaction) (bindings : List SpendingBinding) : EIO Error (List (UInt64 × Redeemer)) := do
  unless (bindings.map SpendingBinding.reference).Nodup do
    throw (.invalidInput "Duplicate spending redeemer reference")
  bindings.mapM fun binding => do
    unless binding.redeemer.tag == .spend do throw (.invalidInput "Expected spending redeemer")
    let some index ← TransactionIndex.input tx binding.reference
      | throw (.invalidInput "Spending redeemer input absent from draft")
    return (index, binding.redeemer)

/-- Call the actual native input-to-redeemer map and updater. Each association
uses an independent parsed object; the original draft/redeemers remain unchanged.
Returns checked detached redeemers and the expected copied index observations. -/
def reindexSpending (tx : Transaction) (bindings : List SpendingBinding) :
    EIO Error ((expected : List (UInt64 × Redeemer)) × Indexed expected) := do
  let expected ← spendingIndices tx bindings
  let entries ← bindings.mapM fun binding => do
    return node binding.redeemer.toCbor (← binding.reference.toCbor)
  let fields := node tx.toCbor ByteArray.empty [node, node ByteArray.empty ByteArray.empty entries]
  let returned ← readResult (← Internal.prepareRedeemers 0 fields unused)
  return ⟨expected, ← EIO.ofExcept (checkReindexed expected returned)⟩

private def orderedInputs (tx : Transaction) (resolved : List UTxO) : EIO Error (List UTxO) := do
  unless (resolved.map UTxO.reference).Nodup do throw (.invalidInput "Duplicate deferred input resolution")
  (← tx.body).view.inputs.references.mapM fun reference => do
    let some input := resolved.find? (fun input => input.reference == reference)
      | throw (.invalidInput "Missing deferred spending input")
    return input

/-- Execute the actual native deferred list once, in registration order, for all
seven redeemer purposes. Resolved inputs must uniquely cover enclosing spending
inputs; extras are omitted from callbacks. Callbacks see the unchanged draft and
canonical spending UTxOs, never prior callbacks' payload updates. Any error is
returned unchanged and discards all partial native results. Calls are synchronous,
reentrant and call-scoped. The draft need not be balanced; this is preparation,
not automatic reindexing, evaluation or iterative convergence. -/
def resolve (tx : Transaction) (inputs : List UTxO) (entries : List Deferred) :
    EIO Error (Resolved (entries.map Deferred.redeemer)) := do
  unless (entries.map fun entry => entry.redeemer.pointer).Nodup do
    throw (.invalidInput "Duplicate deferred redeemer pointer")
  let ordered ← orderedInputs tx inputs
  let fields := node tx.toCbor ByteArray.empty [node ByteArray.empty ByteArray.empty (ordered.map fun input => node input.toCbor),
    node ByteArray.empty ByteArray.empty (entries.map fun entry => node entry.redeemer.toCbor)]
  let callback := fun fields => do
    let .node _ index bytes _ _ [inputFields] := fields
      | throw (.invalidInput "Invalid deferred callback snapshot")
    let some entry := entries[index.toNat]?
      | throw (.invalidInput "Invalid deferred callback index")
    let .node _ _ _ _ _ inputFields := inputFields
    let transaction ← Transaction.ofCbor bytes
    let inputs ← inputFields.mapM fun | .node _ _ bytes _ _ _ => UTxO.ofCbor bytes
    return node (← entry.payload ⟨transaction, inputs⟩).toCbor
  let returned ← readResult (← Internal.prepareRedeemers 1 fields callback)
  EIO.ofExcept (checkPreserved (entries.map Deferred.redeemer) returned)

end Cometa.RedeemerPreparation
