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

import Cometa.Wallet
import Cometa.Address
import Cometa.VKeyWitness
import Cometa.Internal.MessageSigning

/-! Scoped native message signing. Raw keys stay in revocable `Secret` handles;
encrypted wallets decrypt only inside the native handler. Only public results
appear in Lean byte arrays. -/
namespace Cometa.MessageSigning

-- TYPES ----------------------------------------------------------------------

/-- Copied public key and signature over the exact message bytes. -/
structure Signature where
  private mk ::
  /-- Native Ed25519 verification key. -/
  publicKey : PublicKey
  /-- Exactly 64 signature bytes. -/
  bytes : Hash 64

/-- Native CIP-8/COSE output. The two CBOR structures are copied as bytes. -/
structure CoseSignature where
  private mk ::
  /-- CBOR COSE_Sign1 with the message and binding. -/
  sign1 : ByteArray
  /-- CBOR COSE_Key with the verification key. -/
  key : ByteArray

-- DEFINITIONS ----------------------------------------------------------------

/-- Sign up to 1 MiB of exact message bytes, including the empty message.
The scoped key must contain 32 normal or 64 extended Ed25519 bytes. -/
def sign (key : Secret) (message : ByteArray) (extended : Bool := false) :
    EIO Error Signature := do
  if message.size > 1048576 then
    throw (.invalidInput "Message exceeds 1 MiB")

  let (verificationKey, signature) ← (Internal.messageSign key extended message)
    |>.adapt (.native "MessageSigning.sign")
  return ⟨← PublicKey.ofBytes verificationKey, ← EIO.ofExcept (Hash.ofBytes signature)⟩

/-- Sign up to 1 MiB of exact message bytes through an encrypted software wallet.
Use a five-level path for BIP32 wallets and `none` for raw Ed25519 wallets. The
storage password remains scoped; only the public key and signature are copied. -/
def signWithWallet (wallet : Wallet) (password : Secret) (message : ByteArray)
    (path : Option DerivationPath := none) : EIO Error Signature := do
  if message.size > 1048576 then
    throw (.invalidInput "Message exceeds 1 MiB")

  let indices ← match path with
    | none => pure #[]
    | some value => EIO.ofExcept value.indices
  let (verificationKey, signature) ←
    (Internal.walletSignMessage wallet.toEncrypted password message indices)
      |>.adapt (.native "MessageSigning.signWithWallet")
  return ⟨← PublicKey.ofBytes verificationKey, ← EIO.ofExcept (Hash.ofBytes signature)⟩

/-- Verify the exact message through the pinned native Ed25519 implementation.
A false result means the signature failed; malformed native values return errors. -/
def Signature.verify (signature : Signature) (message : ByteArray) : EIO Error Bool := do
  let witness ← VKeyWitness.create signature.publicKey.bytes.bytes signature.bytes.bytes
  witness.verify message

/-- CIP-8 sign a nonempty message of at most 1 MiB, binding the COSE header to
the supplied address. Address association and spending authority are caller policy.
The native operation does not offer a COSE verifier. -/
def signForAddress (key : Secret) (message : ByteArray) (address : Address)
    (extended : Bool := false) : EIO Error CoseSignature := do
  if message.isEmpty || message.size > 1048576 then
    throw (.invalidInput "CIP-8 message must contain 1 to 1048576 bytes")

  let (sign1, coseKey) ← (Internal.cip8Sign key extended message false address.toBytes)
    |>.adapt (.native "MessageSigning.signForAddress")
  return ⟨sign1, coseKey⟩

/-- CIP-8 sign a nonempty message against the signing key's own 28-byte native
hash. A mismatched supplied hash is rejected before signing. -/
def signForKeyHash (key : Secret) (message : ByteArray) (hash : Hash 28)
    (extended : Bool := false) : EIO Error CoseSignature := do
  if message.isEmpty || message.size > 1048576 then
    throw (.invalidInput "CIP-8 message must contain 1 to 1048576 bytes")

  let (sign1, coseKey) ← (Internal.cip8Sign key extended message true hash.bytes)
    |>.adapt (.native "MessageSigning.signForKeyHash")
  return ⟨sign1, coseKey⟩

end Cometa.MessageSigning
