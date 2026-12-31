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

import Cometa.Secret
import Cometa.Hash

/-! Encrypted native software wallets and public derivation. The wallet password
protects storage; root derivation can use a separate BIP39 passphrase.
Scoped mnemonic recovery, entropy generation and explicit file export are provided
by `Cometa.Recovery`; this module retains only encrypted/public observations. -/
namespace Cometa

-- PUBLIC KEYS AND PATHS ------------------------------------------------------

/-- Ordinary Ed25519 public key and native BLAKE2b-224 credential hash. -/
structure PublicKey where
  private mk ::
  /-- Public bytes, exactly 32 bytes. -/
  bytes : Hash 32
  /-- Native public key hash. -/
  keyHash : Hash 28

/-- Import a public key using native Ed25519 parsing and hashing. -/
def PublicKey.ofBytes (bytes : ByteArray) : EIO Error PublicKey := do
  let digest ← (Internal.walletKeyHash bytes).adapt (.native "PublicKey.ofBytes")
  return ⟨← EIO.ofExcept (Hash.ofBytes bytes), ← EIO.ofExcept (Hash.ofBytes digest)⟩

/-- Account path before hardening. Each index must be below 2³¹. Native code
hardens purpose, coin type and account; defaults use CIP-1852/Cardano. -/
structure AccountPath where
  /-- Unhardened purpose index, normally 1852 or 1854. -/
  purpose : UInt32 := 1852
  /-- Unhardened coin type, normally 1815. -/
  coinType : UInt32 := 1815
  /-- Unhardened account number. -/
  account : UInt32 := 0
  deriving DecidableEq

/-- Five-level derivation path. Role and index are nonhardened; all indices are
validated before native execution, preventing truncation or accidental hardening. -/
structure DerivationPath extends AccountPath where
  /-- CIP-1852 role (0 external, 1 internal, 2 staking, 3–5 governance). -/
  role : UInt32 := 0
  /-- Nonhardened address/key index. -/
  index : UInt32 := 0
  deriving DecidableEq

/-- Validate a path and copy its three indices for native account derivation. -/
def AccountPath.indices (path : AccountPath) : Except Error (Array UInt32) :=
  let values := #[path.purpose, path.coinType, path.account]
  if values.all (· < 2147483648) then .ok values
  else .error (.invalidInput "Account indices must be below 2^31 before native hardening")

/-- Validate and flatten the five indices, bounding roles to CIP-1852 roles 0–5. -/
def DerivationPath.indices (path : DerivationPath) : Except Error (Array UInt32) := do
  let account ← path.toAccountPath.indices
  if path.role > 5 || path.index ≥ 2147483648 then
    throw (.invalidInput "Expected role 0–5 and a nonhardened key index")
  return account ++ #[path.role, path.index]

/-- Public extended key: 32-byte Ed25519 key followed by its 32-byte chain code. -/
structure ExtendedPublicKey where
  private mk ::
  /-- Public serialization, including the chain code. -/
  bytes : Hash 64

/-- Import a public extended key; native derivation validates its representation. -/
def ExtendedPublicKey.ofBytes (bytes : ByteArray) : EIO Error ExtendedPublicKey := do
  let value ← EIO.ofExcept (Hash.ofBytes (size := 64) bytes)
  let _ ← (Internal.walletDerive bytes #[0, 0]).adapt (.native "ExtendedPublicKey.ofBytes")
  return ⟨value⟩

/-- Derive nonhardened role/index public keys from an account extended key.
Return both the child extended key and its ordinary verification key. -/
def ExtendedPublicKey.derive (key : ExtendedPublicKey) (role index : UInt32) :
    EIO Error (ExtendedPublicKey × PublicKey) := do
  let _ ← EIO.ofExcept (DerivationPath.indices { role, index })
  let (extended, ordinary) ← (Internal.walletDerive key.bytes.bytes #[role, index])
    |>.adapt (.native "ExtendedPublicKey.derive")
  return (⟨← EIO.ofExcept (Hash.ofBytes extended)⟩, ← PublicKey.ofBytes ordinary)

-- ENCRYPTED STORAGE ----------------------------------------------------------

/-- Copied encrypted native software-key-handler envelope. No decrypted material
is retained. Import checks framing/checksum, not password authentication. -/
structure Wallet where
  private mk ::
  private encrypted : ByteArray

namespace Wallet
/-- Import exactly one native encrypted envelope (at most 4096 bytes). Reject
malformed/truncated/trailing data via exact native deserialize/serialize checks.
Authentication happens when a public-key or signing operation supplies a password. -/
def ofEncrypted (bytes : ByteArray) : EIO Error Wallet := do
  return ⟨← (Internal.walletImport bytes).adapt (.native "Wallet.ofEncrypted")⟩

/-- Native encrypted serialization, suitable for application-managed persistence.
Password strength, file permissions, backup and deletion remain caller concerns. -/
def toEncrypted (wallet : Wallet) : ByteArray := wallet.encrypted

/-- Encrypt 16/20/24/28/32 bytes of BIP39 entropy with a 1–128-byte storage password.
The native factory supplies EMIP-3 salt/nonce randomness. Entropy and password are
borrowed from scoped native buffers; the caller owns their source files. -/
def fromEntropy (entropy password : Secret) : EIO Error Wallet := do
  return ⟨← (Internal.walletCreate 0 entropy password).adapt (.native "Wallet.fromEntropy")⟩

/-- Encrypt a BIP32 root derived from 16/20/24/28/32-byte BIP39 entropy and a
separate 1–128-byte derivation passphrase. All three inputs must be live scoped
secrets; their plaintext stays in native memory and is wiped after the call.
Derivation bytes are passed verbatim; the caller handles any normalization.
The version-2 envelope is readable by this native release, but not older readers.
Use `fromEntropy` for an empty derivation passphrase and a version-1 envelope. -/
def fromEntropyWithPassphrase (entropy derivation password : Secret) : EIO Error Wallet := do
  return ⟨← (Internal.walletCreateWithDerivation entropy derivation password)
    |>.adapt (.native "Wallet.fromEntropyWithPassphrase")⟩

/-- Encrypt a raw 32-byte normal or 64-byte extended Ed25519 private key.
Both key and password must be live scoped handles. -/
def fromEd25519 (key password : Secret) (extended : Bool := false) : EIO Error Wallet := do
  return ⟨← (Internal.walletCreate (if extended then 2 else 1) key password)
    |>.adapt (.native "Wallet.fromEd25519")⟩

/-- Decrypt briefly through the native Ed25519 handler and copy its public key.
Rejects BIP32 wallets, incorrect passwords, and closed secret handles. -/
def publicKey (wallet : Wallet) (password : Secret) : EIO Error PublicKey := do
  PublicKey.ofBytes (← (Internal.walletPublic wallet.encrypted password #[])
    |>.adapt (.native "Wallet.publicKey"))

/-- Native hardened account derivation for a BIP32 wallet, copying only public
bytes. Supply the storage password used at wallet creation. -/
def accountKey (wallet : Wallet) (password : Secret) (path : AccountPath := {}) :
    EIO Error ExtendedPublicKey := do
  let indices ← EIO.ofExcept path.indices
  let bytes ← (Internal.walletPublic wallet.encrypted password indices)
    |>.adapt (.native "Wallet.accountKey")
  return ⟨← EIO.ofExcept (Hash.ofBytes bytes)⟩
end Wallet
end Cometa
