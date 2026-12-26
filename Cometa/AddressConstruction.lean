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

import Cometa.Address
import Cometa.Credential
import Cometa.Network
import Cometa.Internal.Primitives

/-! Native address construction and semantic inspection, including public Byron
attributes. These APIs do not derive Byron roots or establish spending authority.
Pointer and Byron acceptance does not imply validity in a particular ledger era. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------
/-- A staking-certificate location. The pinned native codec restricts construction
to UInt32 coordinates despite exposing UInt64 fields in its public struct. -/
structure StakePointer where
  /-- Absolute slot number. -/
  slot : UInt64
  /-- Transaction index within the slot. -/
  transaction : UInt64
  /-- Certificate index within that transaction. -/
  certificate : UInt64
  deriving BEq, DecidableEq

namespace StakePointer
/-- Copied coordinate bounds required by the pinned native UInt32 codec. -/
def FitsNative (pointer : StakePointer) : Prop :=
  pointer.slot ≤ 4294967295 ∧ pointer.transaction ≤ 4294967295 ∧ pointer.certificate ≤ 4294967295

instance (pointer : StakePointer) : Decidable (FitsNative pointer) :=
  inferInstanceAs (Decidable (_ ∧ _ ∧ _))

/-- Validate the native width restriction without claiming codec correctness. -/
def checkNative (pointer : StakePointer) : Except Error (PLift pointer.FitsNative) :=
  if h : pointer.FitsNative then .ok ⟨h⟩
  else .error (.unsupported "Pinned native pointer-address codec supports only UInt32 coordinates")

/-- Accepted coordinates satisfy the copied native-width bounds. -/
theorem checkNative_sound (pointer : StakePointer)
    (accepted : pointer.checkNative.isOk = true) : pointer.FitsNative := by
  unfold checkNative at accepted
  split at accepted <;> simp_all [Except.isOk, Except.toBool]
end StakePointer

/-- Byron spending-data alternative. This is not a Shelley credential. -/
inductive ByronKind where
  /-- Public-key spending data. -/
  | publicKey
  /-- Script spending data. -/
  | script
  /-- Redeem-key spending data. -/
  | redeem
  deriving BEq, DecidableEq

/-- Public opaque attributes copied by the native Byron codec. -/
structure ByronAttributes where
  /-- Already-encrypted derivation path, at most 64 bytes; empty means absent. -/
  encryptedPath : ByteArray := ByteArray.empty
  /-- Optional network magic. Absence is the native -1 sentinel. -/
  networkMagic : Option UInt32 := none
  deriving BEq

/-- Complete supported address observations. Shelley network IDs are restricted
here to mainnet/testnet; other parsed discriminators are rejected by inspection. -/
inductive AddressView where
  /-- Base payment and staking credentials. -/
  | base (network : Network) (payment stake : Credential)
  /-- Enterprise payment credential. -/
  | enterprise (network : Network) (payment : Credential)
  /-- Payment credential and staking pointer. -/
  | pointer (network : Network) (payment : Credential) (stake : StakePointer)
  /-- Staking reward credential. -/
  | reward (network : Network) (stake : Credential)
  /-- Byron root and opaque attributes; no root derivation is implied. -/
  | byron (kind : ByronKind) (root : Hash 28) (attributes : ByronAttributes)

namespace Address
-- NATIVE OBSERVATIONS ---------------------------------------------------------
private def networkNumber (network : Network) : UInt64 := if network == .mainnet then 1 else 0
private def readNetwork (number : UInt64) : Except Error Network :=
  match number with | 0 => .ok .testnet | 1 => .ok .mainnet | _ => .error (.invalidInput "Unsupported address network discriminator")
private def fields : AddressView → Internal.Component
  | .base network payment stake => .node 0 (networkNumber network) ByteArray.empty ByteArray.empty "" [payment.toNative, stake.toNative]
  | .enterprise network payment => .node 1 (networkNumber network) ByteArray.empty ByteArray.empty "" [payment.toNative]
  | .pointer network payment stake => .node 2 (networkNumber network) ByteArray.empty ByteArray.empty ""
      [payment.toNative, .node stake.slot stake.transaction ByteArray.empty ByteArray.empty ""
        [.node 0 stake.certificate ByteArray.empty ByteArray.empty "" []]]
  | .reward network stake => .node 3 (networkNumber network) ByteArray.empty ByteArray.empty "" [stake.toNative]
  | .byron kind root attributes => .node 4 (match kind with | .publicKey => 0 | .script => 1 | .redeem => 2)
      root.bytes attributes.encryptedPath "" [.node (if attributes.networkMagic.isSome then 1 else 0)
        (attributes.networkMagic.map UInt32.toUInt64 |>.getD 0) ByteArray.empty ByteArray.empty "" []]
private def fromFields : Internal.Component → Except Error AddressView
  | .node kind number bytes extra _ children => do
    match kind, children with
    | 0, [payment, stake] => return .base (← readNetwork number) (← Credential.ofNative payment) (← Credential.ofNative stake)
    | 1, [payment] => return .enterprise (← readNetwork number) (← Credential.ofNative payment)
    | 2, [payment, .node slot transaction _ _ _ [.node _ certificate _ _ _ _]] =>
      return .pointer (← readNetwork number) (← Credential.ofNative payment) ⟨slot, transaction, certificate⟩
    | 3, [stake] => return .reward (← readNetwork number) (← Credential.ofNative stake)
    | 4, [.node present magic _ _ _ _] =>
      unless present ≤ 1 && magic ≤ 4294967295 && extra.size ≤ 64 do throw (.invalidInput "Invalid native Byron attributes")
      let kind ← match number with
        | 0 => pure ByronKind.publicKey | 1 => pure .script | 2 => pure .redeem
        | _ => throw (.invalidInput "Unknown Byron address kind")
      return .byron kind (← Hash.ofBytes bytes) ⟨extra, if present == 0 then none else some magic.toUInt32⟩
    | _, _ => throw (.invalidInput "Invalid native address observation")

/-- Inspect credentials, pointer coordinates or Byron root/attributes using native
getters and require an exact native constructor roundtrip. Noncanonical or
unsupported attributes/coordinates fail instead of exposing truncated fields. -/
def inspect (address : Address) : EIO Error AddressView := do
  let result ← (Internal.primitiveCall 1 (.node 0 0 address.toBytes ByteArray.empty "" []))
    |>.adapt (.native "Address.inspect")
  let view ← EIO.ofExcept (fromFields result)
  let .node _ _ roundtrip _ _ _ ← (Internal.primitiveCall 0 (fields view)).adapt (.native "Address.inspect.roundtrip")
  unless roundtrip == address.toBytes do
    throw (.unsupported "Address fields cannot be represented exactly by the pinned native codec")
  return view

/-- Construct with native address factories and check every requested field against
native getters. Encrypted Byron paths are limited to 64 bytes; roots must already
be supplied. No key derivation, signing or network query occurs. -/
def create (view : AddressView) : EIO Error Address := do
  if let .byron _ _ attributes := view then
    unless attributes.encryptedPath.size ≤ 64 do throw (.invalidInput "Byron encrypted path exceeds 64 bytes")
  if let .pointer _ _ pointer := view then
    let _ ← EIO.ofExcept pointer.checkNative
  let requested := fields view
  let .node _ _ bytes _ _ _ ← (Internal.primitiveCall 0 requested).adapt (.native "Address.create")
  let address ← ofBytes bytes
  unless fields (← inspect address) == requested do throw (.invalidInput "Native address construction changed requested fields")
  return address
end Address
end Cometa
