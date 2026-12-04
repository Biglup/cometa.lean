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

import Cometa.PlutusData

/-! Typed redeemer pointers and declared execution budgets. Purpose indices are
caller supplied and depend on the transaction's canonical ordering. These values
are not an evaluation result and do not establish ledger limits or authorization.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- All redeemer purposes in the pinned native baseline, including guarding. -/
inductive RedeemerTag where
  /-- Spending input. -/
  | spend
  /-- Minting policy. -/
  | mint
  /-- Certificate. -/
  | certifying
  /-- Reward withdrawal. -/
  | reward
  /-- Governance voter. -/
  | voting
  /-- Governance proposal. -/
  | proposing
  /-- Dijkstra script guard. -/
  | guarding
  deriving BEq, DecidableEq

/-- Unsigned declared memory units and CPU steps; no protocol maximum is assumed. -/
structure ExUnits where
  /-- Execution memory units. -/
  memory : UInt64
  /-- Execution CPU steps. -/
  steps : UInt64
  deriving BEq, DecidableEq

/-- A native redeemer with immutable decoded fields and exact input bytes. -/
structure Redeemer where
  private mk ::
  /-- Script purpose. -/
  tag : RedeemerTag
  /-- Index within the purpose's canonical transaction ordering. -/
  index : UInt64
  /-- Data retaining the native encoding identity. -/
  data : EncodedPlutusData
  /-- Declared budget, not measured consumption. -/
  exUnits : ExUnits
  private cbor : ByteArray

-- DEFINITIONS ----------------------------------------------------------------

/-- Native redeemer purpose discriminator, from zero through six. -/
def RedeemerTag.toUInt64 : RedeemerTag → UInt64
  | .spend => 0 | .mint => 1 | .certifying => 2 | .reward => 3
  | .voting => 4 | .proposing => 5 | .guarding => 6

/-- Reject purpose discriminators outside the pinned native baseline. -/
def RedeemerTag.ofUInt64 : UInt64 → Except Error RedeemerTag
  | 0 => .ok .spend | 1 => .ok .mint | 2 => .ok .certifying | 3 => .ok .reward
  | 4 => .ok .voting | 5 => .ok .proposing | 6 => .ok .guarding
  | _ => .error (.invalidInput "Unknown redeemer purpose")

namespace Redeemer

/-- Parse one native four-field redeemer, preserving its complete input bytes. -/
def ofCbor (bytes : ByteArray) : EIO Error Redeemer := do
  let .node tag index data _ _ children ←
    (Internal.componentDecode 22 bytes).adapt (.native "Redeemer.ofCbor")
  let [.node memory steps _ _ _ _] := children
    | throw (.invalidInput "Invalid native redeemer budget")
  return ⟨← EIO.ofExcept (RedeemerTag.ofUInt64 tag), index, ← EncodedPlutusData.ofCbor data,
    ⟨memory, steps⟩, bytes⟩

/-- Construct through native redeemer and execution-unit constructors. -/
def create (tag : RedeemerTag) (index : UInt64) (data : EncodedPlutusData)
    (exUnits : ExUnits) : EIO Error Redeemer := do
  let budget := Internal.Component.node exUnits.memory exUnits.steps ByteArray.empty ByteArray.empty "" []
  let fields := Internal.Component.node tag.toUInt64 index data.toCbor ByteArray.empty "" [budget]
  let bytes ← (Internal.componentEncode 22 fields).adapt (.native "Redeemer.create")
  ofCbor bytes

/-- Exact validated input or constructed bytes. -/
def toCbor (redeemer : Redeemer) : ByteArray := redeemer.cbor

/-- Purpose/index identity, independent of data, budget and framing. -/
def pointer (redeemer : Redeemer) : UInt64 × UInt64 := (redeemer.tag.toUInt64, redeemer.index)

/-- Rebuild a redeemer with a new declared budget using native constructors.
This assigns a fresh encoding; a transaction's script-data commitment must change.
-/
def withExUnits (redeemer : Redeemer) (units : ExUnits) : EIO Error Redeemer :=
  create redeemer.tag redeemer.index redeemer.data units

end Redeemer
end Cometa
