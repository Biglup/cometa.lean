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

import Cometa.VKeyWitness

/-! Public bootstrap witnesses for Byron address roots. Attributes are opaque
serialized address-attribute bytes; construction does not validate a Byron address.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Copied bootstrap witness with checked key, signature and chain-code lengths. -/
structure BootstrapWitness where
  private mk ::
  /-- Public key and signature, with native Ed25519 verification available. -/
  keyWitness : VKeyWitness
  /-- Public 32-byte derivation chain code; this is not a private key. -/
  chainCode : ByteArray
  /-- Address attributes as opaque encoded bytes. -/
  attributes : ByteArray
  /-- Checked public chain-code length. -/
  chainCodeSize : chainCode.size = 32
  private cbor : ByteArray

namespace BootstrapWitness
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse one native witness, preserving its input bytes and checking lengths. -/
def ofCbor (bytes : ByteArray) : EIO Error BootstrapWitness := do
  let .node _ _ key signature _ children ←
    (Internal.componentDecode 19 bytes).adapt (.native "BootstrapWitness.ofCbor")
  let [.node _ _ chain attributes _ _] := children
    | throw (.invalidInput "Invalid bootstrap witness snapshot")
  let keyWitness ← VKeyWitness.create key signature
  if size : chain.size = 32 then return ⟨keyWitness, chain, attributes, size, bytes⟩
  else throw (.invalidInput "Expected a 32-byte bootstrap chain code")

/-- Construct natively from public key/signature and Byron address material. -/
def create (verificationKey signature chainCode attributes : ByteArray) : EIO Error BootstrapWitness := do
  let buffers := Internal.Component.node 0 0 chainCode attributes "" []
  let fields := Internal.Component.node 0 0 verificationKey signature "" [buffers]
  let bytes ← (Internal.componentEncode 19 fields).adapt (.native "BootstrapWitness.create")
  ofCbor bytes

/-- Exact imported or constructed witness encoding. -/
def toCbor (witness : BootstrapWitness) : ByteArray := witness.cbor

/-- Native set identity: public key, chain code and attributes, excluding signature. -/
def addressIdentity (witness : BootstrapWitness) : ByteArray × ByteArray × ByteArray :=
  (witness.keyWitness.verificationKey, witness.chainCode, witness.attributes)

/-- Verify the external signature over the transaction ID. This does not prove
that the witness matches any spent Byron address or covers every required signer.
-/
def verifyTransaction (witness : BootstrapWitness) (identifier : TransactionId) : EIO Error Bool :=
  witness.keyWitness.verifyTransaction identifier

end BootstrapWitness
end Cometa
