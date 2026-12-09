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
import Cometa.Internal.RedeemerPreparation

/-! Native positions in one enclosing transaction draft. These are local positions,
not identities stable across edits, and do not recurse into subtransactions. -/
namespace Cometa.TransactionIndex

-- NATIVE LOOKUPS -------------------------------------------------------------

private def find (mode : UInt8) (tx : Transaction) (key : ByteArray := ByteArray.empty)
    (number : UInt64 := 0) (kind : UInt64 := 0) : EIO Error (Option UInt64) := do
  let fields := Internal.Component.node kind number tx.toCbor key "" []
  let .node found index _ _ _ _ ← (Internal.transactionIndex mode fields).adapt (.native "TransactionIndex.find")
  return if found == 0 then none else some index

/-- Native canonical spending-input position; `none` means absent. -/
def input (tx : Transaction) (reference : OutputReference) : EIO Error (Option UInt64) :=
  find 0 tx reference.transactionId.toBytes reference.index

/-- Native canonical reference-input position, independently of spending inputs. -/
def referenceInput (tx : Transaction) (reference : OutputReference) : EIO Error (Option UInt64) :=
  find 1 tx reference.transactionId.toBytes reference.index

/-- First ordinary output to the address with at least the given lovelace amount.
Assets, datums and reference scripts do not affect matching. Rejects minimum or
any output coin above INT64_MAX because rc.7 compares native signed coin. -/
def output (tx : Transaction) (address : Address) (minimum : UInt64 := 0) : EIO Error (Option UInt64) := do
  let body ← tx.body
  if minimum > 9223372036854775807 || body.view.outputs.any (fun value => value.value.val.quantity .ada > 9223372036854775807) then
    throw (.invalidInput "Native output lookup requires coin amounts within Int64")
  find 2 tx address.toBytes minimum

/-- Position of a policy in the native canonical mint map, not of an individual token. -/
def mintPolicy (tx : Transaction) (policy : Hash 28) : EIO Error (Option UInt64) :=
  find 3 tx policy.bytes

/-- Native ledger withdrawal order: network, script before key, credential hash. -/
def withdrawal (tx : Transaction) (account : RewardAccount) : EIO Error (Option UInt64) :=
  find 4 tx account.toBytes

/-- First certificate matching native serialized bytes, in body order. Native
encoding equality is used, not an asserted semantic certificate equivalence. -/
def certificate (tx : Transaction) (value : Certificate) : EIO Error (Option UInt64) :=
  find 5 tx value.toCbor

/-- First proposal matching native serialized bytes, in body order. -/
def proposal (tx : Transaction) (value : Proposal) : EIO Error (Option UInt64) :=
  find 6 tx value.toCbor

/-- Native ledger voter order: committee, DRep, pool; script before key within
credential roles, then credential hash. Multiple votes by one voter share an index. -/
def voter (tx : Transaction) (value : Voter) : EIO Error (Option UInt64) := do
  let (kind, hash) : UInt64 × Hash 28 := match value with
    | .committee (.key hash) => (0, hash)
    | .committee (.script hash) => (1, hash)
    | .drep (.key hash) => (2, hash)
    | .drep (.script hash) => (3, hash)
    | .stakePool hash => (4, hash)
  find 7 tx hash.bytes 0 kind

/-- Rank of a pointer among all redeemers in tag/index order. The result is not
itself the purpose index. `none` means the requested pointer is absent. -/
def redeemer (tx : Transaction) (tag : RedeemerTag) (purposeIndex : UInt64) : EIO Error (Option UInt64) :=
  find 8 tx ByteArray.empty purposeIndex tag.toUInt64

end Cometa.TransactionIndex
