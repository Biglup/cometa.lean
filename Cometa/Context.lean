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

import Cometa.RewardAccount
import Cometa.Lovelace
import Cometa.PlutusData

/-! Contextual guard requirements and account-balance constraints. These are
explicit assertions to encode; they do not query balances or execute guards. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native exact balance or half-open range, in lovelace. -/
inductive BalanceConstraint where
  /-- Require precisely this amount. -/
  | exact (amount : UInt64)
  /-- Inclusive lower and exclusive upper bounds; at least one must be present.
  Empty or inverted ranges remain representable and simply cannot be satisfied. -/
  | range (lower upper : Option UInt64)
  deriving BEq, Repr

/-- Checked native balance constraint with exact imported bytes. -/
structure AccountBalanceInterval where
  private mk ::
  /-- Native getter snapshot. -/
  view : BalanceConstraint
  private cbor : ByteArray

namespace AccountBalanceInterval

-- DEFINITIONS ----------------------------------------------------------------

/-- Parse one native constraint. A range with both bounds absent is rejected. -/
def ofCbor (bytes : ByteArray) : EIO Error AccountBalanceInterval := do
  let .node kind number _ _ _ children ←
    (Internal.componentDecode 55 bytes).adapt (.native "AccountBalanceInterval.ofCbor")
  let view ← match kind with
    | 0 => pure (.exact number)
    | 1 => pure (.range (some number) none)
    | 2 | 3 => match children with
      | [.node _ upper _ _ _ _] => pure (.range (if kind == 3 then some number else none) (some upper))
      | _ => throw (.invalidInput "Invalid native interval snapshot")
    | _ => throw (.invalidInput "Invalid native interval shape")
  return ⟨view, bytes⟩

/-- Construct with native codecs; unsigned bounds retain the full UInt64 range. -/
def create (view : BalanceConstraint) : EIO Error AccountBalanceInterval := do
  let fields ← match view with
    | .exact amount => pure (Internal.Component.node 0 amount ByteArray.empty ByteArray.empty "" [])
    | .range lower upper => do
      if lower.isNone && upper.isNone then throw (.invalidInput "At least one balance bound is required")
      let kind : UInt64 := (if lower.isSome then 1 else 0) + (if upper.isSome then 2 else 0)
      let children := upper.toList.map fun amount => Internal.Component.node 0 amount ByteArray.empty ByteArray.empty "" []
      pure (Internal.Component.node kind (lower.getD 0) ByteArray.empty ByteArray.empty "" children)
  let bytes ← (Internal.componentEncode 55 fields).adapt (.native "AccountBalanceInterval.create")
  ofCbor bytes

/-- Exact imported or native constructed encoding. -/
def toCbor (interval : AccountBalanceInterval) : ByteArray := interval.cbor

/-- Pure interpretation of the checked getter snapshot, without a ledger query. -/
def accepts (interval : AccountBalanceInterval) (amount : Nat) : Bool :=
  match interval.view with
  | .exact value => amount == value.toNat
  | .range lower upper => lower.all (fun value => value.toNat ≤ amount) &&
      upper.all (fun value => amount < value.toNat)

end AccountBalanceInterval

/-- Balance assertion for one reward account. -/
structure AccountBalanceEntry where
  /-- Account whose balance is constrained. -/
  account : RewardAccount
  /-- Exact or half-open native constraint. -/
  interval : AccountBalanceInterval

/-- One required top-level guard and its optional invocation datum. -/
structure RequiredGuard where
  /-- Required key or script credential. -/
  credential : Credential
  /-- Absent datum encodes null; present bytes retain native Plutus data. -/
  datum : Option EncodedPlutusData := none

/-- Nonempty native map with unique identities and retained imported bytes. -/
structure AccountBalanceIntervals where
  private mk ::
  /-- Entries in native map order. -/
  entries : List AccountBalanceEntry
  /-- No duplicated native identity. -/
  unique : (entries.map fun entry => entry.account.toBytes).Nodup
  private cbor : ByteArray

namespace AccountBalanceIntervals

/-- Parse one native map and validate every copied identity. -/
def ofCbor (bytes : ByteArray) : EIO Error AccountBalanceIntervals := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 56 bytes).adapt (.native "AccountBalanceIntervals.ofCbor")
  let entries ← children.mapM fun | .node _ _ key value _ children => do
    let _ := children
    let account ← RewardAccount.ofBytes key
    let interval ← AccountBalanceInterval.ofCbor value
    pure (AccountBalanceEntry.mk account interval)
  if entries.isEmpty then throw (.invalidInput "AccountBalanceIntervals must be nonempty")
  if unique : (entries.map fun entry => entry.account.toBytes).Nodup then
    return ⟨entries, unique, bytes⟩
  else throw (.invalidInput "Duplicate AccountBalanceIntervals identity")

/-- Construct a nonempty native map; duplicate identities are rejected before insertion. -/
def ofList (entries : List AccountBalanceEntry) : EIO Error AccountBalanceIntervals := do
  if entries.isEmpty then throw (.invalidInput "AccountBalanceIntervals must be nonempty")
  unless (entries.map fun entry => entry.account.toBytes).Nodup do
    throw (.invalidInput "Duplicate AccountBalanceIntervals identity")
  let children := entries.map fun entry => Internal.Component.node 0 0 entry.account.toBytes
    entry.interval.toCbor "" []
  let bytes ← (Internal.componentEncode 56 (.node 0 0 ByteArray.empty ByteArray.empty "" children))
    |>.adapt (.native "AccountBalanceIntervals.ofList")
  ofCbor bytes

/-- Exact imported or native constructed map bytes. -/
def toCbor (value : AccountBalanceIntervals) : ByteArray := value.cbor

/-- Every accepted getter snapshot has unique identities. -/
theorem identities_unique (value : AccountBalanceIntervals) :
    (value.entries.map fun entry => entry.account.toBytes).Nodup := value.unique

end AccountBalanceIntervals

/-- Nonempty native map with unique identities and retained imported bytes. -/
structure RequiredGuards where
  private mk ::
  /-- Entries in native map order. -/
  entries : List RequiredGuard
  /-- No duplicated native identity. -/
  unique : (entries.map fun entry => entry.credential).Nodup
  private cbor : ByteArray

namespace RequiredGuards

/-- Parse one native map and validate every copied identity. -/
def ofCbor (bytes : ByteArray) : EIO Error RequiredGuards := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 57 bytes).adapt (.native "RequiredGuards.ofCbor")
  let entries ← children.mapM fun | .node _ _ key value _ children => do
    let _ := key
    let credential ← match children with
      | [node] => EIO.ofExcept (Credential.ofNative node)
      | _ => throw (.invalidInput "Invalid native guard snapshot")
    let datum ← if value.isEmpty then pure none else some <$> EncodedPlutusData.ofCbor value
    pure (RequiredGuard.mk credential datum)
  if entries.isEmpty then throw (.invalidInput "RequiredGuards must be nonempty")
  if unique : (entries.map fun entry => entry.credential).Nodup then
    return ⟨entries, unique, bytes⟩
  else throw (.invalidInput "Duplicate RequiredGuards identity")

/-- Construct a nonempty native map; duplicate identities are rejected before insertion. -/
def ofList (entries : List RequiredGuard) : EIO Error RequiredGuards := do
  if entries.isEmpty then throw (.invalidInput "RequiredGuards must be nonempty")
  unless (entries.map fun entry => entry.credential).Nodup do
    throw (.invalidInput "Duplicate RequiredGuards identity")
  let children := entries.map fun entry => Internal.Component.node 0 0 ByteArray.empty
    (entry.datum.map EncodedPlutusData.toCbor |>.getD ByteArray.empty) "" [entry.credential.toNative]
  let bytes ← (Internal.componentEncode 57 (.node 0 0 ByteArray.empty ByteArray.empty "" children))
    |>.adapt (.native "RequiredGuards.ofList")
  ofCbor bytes

/-- Exact imported or native constructed map bytes. -/
def toCbor (value : RequiredGuards) : ByteArray := value.cbor

/-- Every accepted getter snapshot has unique identities. -/
theorem identities_unique (value : RequiredGuards) :
    (value.entries.map fun entry => entry.credential).Nodup := value.unique

end RequiredGuards

end Cometa
