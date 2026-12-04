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

import Cometa.Relay
import Cometa.RewardAccount

/-! Pool registration dependencies and the native embedded pool-parameter group.
BLS material is public and length-checked only; no possession proof is verified.
Native parameter-group import preserves bytes, including an explicit null BLS slot;
reconstruction normalizes that slot to absence. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Public BLS key and possession-proof bytes with native length checks. -/
structure BlsKey where
  private mk ::
  /-- Public key (96 bytes). -/
  publicKey : ByteArray
  /-- Possession proof (48 bytes), not cryptographically verified here. -/
  possessionProof : ByteArray
  /-- Checked public-key width. -/
  keySize : publicKey.size = 96
  /-- Checked possession-proof width. -/
  proofSize : possessionProof.size = 48
  private cbor : ByteArray

namespace BlsKey
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse public BLS material; no curve/subgroup or possession check is inferred. -/
def ofCbor (bytes : ByteArray) : EIO Error BlsKey := do
  let .node _ _ key proof _ _ ← (Internal.componentDecode 34 bytes).adapt (.native "BlsKey.ofCbor")
  if keySize : key.size = 96 then
    if proofSize : proof.size = 48 then return ⟨key, proof, keySize, proofSize, bytes⟩
    else throw (.invalidInput "Expected 48 possession-proof bytes")
  else throw (.invalidInput "Expected 96 BLS public-key bytes")

/-- Construct from public key and proof buffers using the native constructor. -/
def create (publicKey possessionProof : ByteArray) : EIO Error BlsKey := do
  let fields := Internal.Component.node 0 0 publicKey possessionProof "" []
  ofCbor (← (Internal.componentEncode 34 fields).adapt (.native "BlsKey.create"))

/-- Exact original or constructed encoding. -/
def toCbor (key : BlsKey) : ByteArray := key.cbor
end BlsKey

-- TYPES ----------------------------------------------------------------------

/-- Pool metadata URL and content commitment; neither is fetched or verified. -/
structure PoolMetadata where
  private mk ::
  /-- URL containing 0–128 UTF-8 bytes without NUL. -/
  url : String
  /-- 32-byte content hash. -/
  hash : Hash 32
  private cbor : ByteArray

namespace PoolMetadata
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse native pool metadata and validate UTF-8 and hash width. -/
def ofCbor (bytes : ByteArray) : EIO Error PoolMetadata := do
  let .node _ _ hash url _ _ ← (Internal.componentDecode 33 bytes).adapt (.native "PoolMetadata.ofCbor")
  let some text := String.fromUTF8? url | throw (.invalidInput "Pool URL is not UTF-8")
  return ⟨text, ← EIO.ofExcept (Hash.ofBytes hash), bytes⟩

/-- Construct pool metadata. URLs have the native 128-byte limit and no embedded NUL. -/
def create (url : String) (hash : Hash 32) : EIO Error PoolMetadata := do
  if url.toUTF8.size > 128 || url.toUTF8.data.contains 0 then
    throw (.invalidInput "Pool URL requires 0–128 non-NUL UTF-8 bytes")
  let fields := Internal.Component.node 0 0 hash.bytes url.toUTF8 "" []
  ofCbor (← (Internal.componentEncode 33 fields).adapt (.native "PoolMetadata.create"))

/-- Exact original or native-produced bytes. -/
def toCbor (metadata : PoolMetadata) : ByteArray := metadata.cbor
end PoolMetadata

-- TYPES ----------------------------------------------------------------------

/-- Pool-owner key hashes with checked uniqueness. -/
structure PoolOwners where
  private mk ::
  /-- Native observation order. -/
  hashes : List (Hash 28)
  /-- No repeated owner hashes. -/
  unique : hashes.Nodup
  private cbor : ByteArray

namespace PoolOwners
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse a native owner set and reject repeated or incorrectly sized hashes. -/
def ofCbor (bytes : ByteArray) : EIO Error PoolOwners := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 35 bytes).adapt (.native "PoolOwners.ofCbor")
  let hashes ← EIO.ofExcept (children.mapM fun | .node _ _ bytes _ _ _ => Hash.ofBytes (size := 28) bytes)
  if unique : hashes.Nodup then return ⟨hashes, unique, bytes⟩
  else throw (.invalidInput "Duplicate pool owner")

/-- Construct a native tagged owner set, rejecting duplicates before insertion. -/
def ofList (hashes : List (Hash 28)) : EIO Error PoolOwners := do
  unless hashes.Nodup do throw (.invalidInput "Duplicate pool owner")
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    (hashes.map fun hash => .node 0 0 hash.bytes ByteArray.empty "" [])
  ofCbor (← (Internal.componentEncode 35 fields).adapt (.native "PoolOwners.ofList"))

/-- Exact original set bytes; native reconstruction normalizes tag framing. -/
def toCbor (owners : PoolOwners) : ByteArray := owners.cbor

-- THEOREMS -------------------------------------------------------------------

/-- Every accepted set has unique observed owners. -/
theorem hashes_unique (owners : PoolOwners) : owners.hashes.Nodup := owners.unique
end PoolOwners

namespace PoolParameters
-- TYPES ----------------------------------------------------------------------

/-- Pool registration fields. Pledge and cost are lovelace; no protocol minima,
owner authority, pool eligibility or BLS cryptography are checked here. -/
structure Config where
  /-- Pool operator verification-key hash. -/
  operatorKeyHash : Hash 28
  /-- VRF verification-key hash. -/
  vrfKeyHash : Hash 32
  /-- Declared pledge in lovelace. -/
  pledge : UInt64
  /-- Fixed pool cost in lovelace. -/
  cost : UInt64
  /-- Pool margin in [0,1]. -/
  margin : UnitInterval
  /-- Reward destination, including network. -/
  rewardAccount : RewardAccount
  /-- Checked unique owner-key hashes. -/
  owners : PoolOwners
  /-- Ordered relay endpoints. -/
  relays : Relays
  /-- Optional pool metadata. -/
  metadata : Option PoolMetadata := none
  /-- Optional public BLS material for the native extended encoding. -/
  blsKey : Option BlsKey := none
end PoolParameters

/-- Checked pool parameters with exact native embedded-group encoding. -/
structure PoolParameters where
  private mk ::
  /-- Typed fields copied from native getters. -/
  view : PoolParameters.Config
  private cbor : ByteArray

namespace PoolParameters
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse exactly the native embedded group (nine fields, or ten with BLS/null).
This is a CBOR sequence without an enclosing array, as used inside a pool certificate.
-/
def ofCborGroup (bytes : ByteArray) : EIO Error PoolParameters := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 37 bytes).adapt (.native "PoolParameters.ofCborGroup")
  let [.node _ _ operator _ _ _, .node _ _ vrf _ _ _, .node _ pledge _ _ _ _,
    .node _ cost _ _ _ _, .node _ _ margin _ _ _, .node _ _ reward _ _ _,
    .node _ _ owners _ _ _, .node _ _ relays _ _ _, .node _ _ metadata _ _ _,
    .node _ _ bls _ _ _] := children
    | throw (.invalidInput "Invalid native pool-parameter snapshot")
  let config : Config := {
    operatorKeyHash := ← EIO.ofExcept (Hash.ofBytes operator)
    vrfKeyHash := ← EIO.ofExcept (Hash.ofBytes vrf)
    pledge, cost, margin := ← UnitInterval.ofCbor margin
    rewardAccount := ← RewardAccount.ofBytes reward
    owners := ← PoolOwners.ofCbor owners
    relays := ← Relays.ofCbor relays
    metadata := ← if metadata.isEmpty then pure none else pure (some (← PoolMetadata.ofCbor metadata))
    blsKey := ← if bls.isEmpty then pure none else pure (some (← BlsKey.ofCbor bls)) }
  return ⟨config, bytes⟩

/-- Construct all fields through native pool constructors and the BLS setter. -/
def create (config : Config) : EIO Error PoolParameters := do
  let field (bytes : ByteArray := ByteArray.empty) (number : UInt64 := 0) : Internal.Component :=
    .node 0 number bytes ByteArray.empty "" []
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty "" [
    field config.operatorKeyHash.bytes, field config.vrfKeyHash.bytes,
    field ByteArray.empty config.pledge, field ByteArray.empty config.cost,
    field (← config.margin.toCbor), field config.rewardAccount.toBytes,
    field config.owners.toCbor, field config.relays.toCbor,
    field (config.metadata.map PoolMetadata.toCbor |>.getD ByteArray.empty),
    field (config.blsKey.map BlsKey.toCbor |>.getD ByteArray.empty)]
  ofCborGroup (← (Internal.componentEncode 37 fields).adapt (.native "PoolParameters.create"))

/-- Exact native embedded group; this is not an enclosing CBOR array. -/
def toCborGroup (parameters : PoolParameters) : ByteArray := parameters.cbor
end PoolParameters
end Cometa
