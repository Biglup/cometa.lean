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

import Cometa.Credential

/-! Native move-instantaneous-reward certificates. The pinned C API uses UInt64
amounts and cannot represent signed reward-map adjustments; negative imports fail.
Construction does not establish era activation, genesis authority or pot balances. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Source accounting pot for a MIR certificate. -/
inductive MirPot where
  /-- Monetary reserves. -/
  | reserves
  /-- Treasury. -/
  | treasury
  deriving DecidableEq

/-- Unique credential/amount pairs for a native MIR reward allocation. -/
structure MirRewards where
  private mk ::
  /-- Allocations in observation order, in lovelace. -/
  entries : List (Credential × UInt64)
  /-- Each credential occurs at most once. -/
  unique : (entries.map Prod.fst).Nodup

namespace MirRewards
-- DEFINITIONS ----------------------------------------------------------------

/-- Validate credential uniqueness without changing order or amounts. -/
def ofList (entries : List (Credential × UInt64)) : Except Error MirRewards :=
  if unique : (entries.map Prod.fst).Nodup then .ok ⟨entries, unique⟩
  else .error (.invalidInput "Duplicate MIR reward credential")

/-- Total requested amount in unbounded lovelace arithmetic. -/
def total (rewards : MirRewards) : Nat := (rewards.entries.map fun entry => entry.2.toNat).sum

-- THEOREMS -------------------------------------------------------------------

/-- Every accepted reward map has unique observed credential keys. -/
theorem credentials_unique (rewards : MirRewards) :
    (rewards.entries.map Prod.fst).Nodup := rewards.unique
end MirRewards

-- TYPES ----------------------------------------------------------------------

/-- Both native MIR alternatives. The source pot determines the other destination. -/
inductive MirView where
  /-- Move an unsigned lovelace amount from the source to the other pot. -/
  | toOtherPot (source : MirPot) (amount : UInt64)
  /-- Allocate unsigned lovelace amounts to unique key/script credentials. -/
  | toStakeCredentials (source : MirPot) (rewards : MirRewards)

/-- Native MIR certificate, including its outer certificate discriminator 6. -/
structure Mir where
  private mk ::
  /-- Fields copied from native variant getters. -/
  view : MirView
  private cbor : ByteArray

namespace Mir
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse both native MIR variants and reject repeated reward-map keys. -/
def ofCbor (bytes : ByteArray) : EIO Error Mir := do
  let .node kind source _ _ _ children ← (Internal.componentDecode 38 bytes).adapt (.native "Mir.ofCbor")
  let source ← match source with
    | 0 => pure MirPot.reserves
    | 1 => pure MirPot.treasury
    | _ => throw (.invalidInput "Unknown MIR source pot")
  let view ← match kind, children with
    | 0, [.node _ amount _ _ _ _] => pure (MirView.toOtherPot source amount)
    | 1, entries => do
      let entries ← entries.mapM fun | .node _ amount bytes _ _ _ => do
        return (← Credential.ofCbor bytes, amount)
      pure (.toStakeCredentials source (← EIO.ofExcept (MirRewards.ofList entries)))
    | _, _ => throw (.invalidInput "Invalid native MIR snapshot")
  return ⟨view, bytes⟩

/-- Construct native MIR certificates; amounts are limited to unsigned UInt64. -/
def create (view : MirView) : EIO Error Mir := do
  let (kind, source, children) ← match view with
    | .toOtherPot source amount =>
      pure (0, source, [Internal.Component.node 0 amount ByteArray.empty ByteArray.empty "" []])
    | .toStakeCredentials source rewards => do
      let children ← rewards.entries.mapM fun (credential, amount) => do
        return Internal.Component.node 0 amount (← credential.toCbor) ByteArray.empty "" []
      pure (1, source, children)
  let pot := match source with | .reserves => 0 | .treasury => 1
  let fields := Internal.Component.node kind pot ByteArray.empty ByteArray.empty "" children
  ofCbor (← (Internal.componentEncode 38 fields).adapt (.native "Mir.create"))

/-- Exact original or native-produced certificate bytes. -/
def toCbor (certificate : Mir) : ByteArray := certificate.cbor
end Mir
end Cometa
