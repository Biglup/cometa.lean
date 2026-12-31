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
import Cometa.AddressConstruction

/-! Scoped BIP39 recovery and wallet-derived addresses. Mnemonic text and generated
entropy stay in native storage; explicit exports persist plaintext files. Storage
and BIP39 derivation passwords are separate. No chain query is performed. -/
namespace Cometa

-- ENTROPY CHOICES ------------------------------------------------------------
/-- Supported English BIP39 entropy sizes. -/
inductive EntropySize where
  /-- 128 bits, represented by twelve words. -/
  | bits128
  /-- 160 bits, represented by fifteen words. -/
  | bits160
  /-- 192 bits, represented by eighteen words. -/
  | bits192
  /-- 224 bits, represented by twenty-one words. -/
  | bits224
  /-- 256 bits, represented by twenty-four words. -/
  | bits256
  deriving BEq, DecidableEq

/-- Number of random bytes requested from the operating system. -/
def EntropySize.byteLength : EntropySize → Nat
  | .bits128 => 16 | .bits160 => 20 | .bits192 => 24 | .bits224 => 28 | .bits256 => 32

/-- Number of words produced by native BIP39 conversion. -/
def EntropySize.wordCount (size : EntropySize) : Nat := size.byteLength * 3 / 4

/-- Every exposed size fits the native entropy buffer and BIP39 size increment. -/
theorem EntropySize.valid (size : EntropySize) :
    16 ≤ size.byteLength ∧ size.byteLength ≤ 32 ∧ size.byteLength % 4 = 0 := by
  cases size <;> decide

namespace Secret
-- SCOPED RECOVERY ------------------------------------------------------------
/-- Acquire operating-system random entropy in native storage, then always wipe
and revoke the handle when the callback exits. Linux uses getrandom with no fallback;
macOS uses arc4random_buf. Generation is not a backup: explicitly export within the
scope if recovery is needed. A 256-bit value can also seed a normal Ed25519 wallet. -/
def withGenerated (size : EntropySize) (action : Secret → EIO Error α) : EIO Error α := do
  let secret ← (Internal.secretGenerate size.byteLength.toUInt8).adapt (.native "Secret.withGenerated")
  try action secret
  finally Internal.secretClose secret

/-- Read an English BIP39 phrase from a regular file of at most 256 bytes directly
in native code. Accept lowercase words separated by ASCII space/tab/CR/LF; validate
word count, vocabulary and checksum through cardano-c. The file is not removed.
Only decoded entropy enters the scoped handle; it is revoked on every exit. -/
def withMnemonicFile (path : System.FilePath) (action : Secret → EIO Error α) : EIO Error α := do
  let secret ← (Internal.secretMnemonic path.toString).adapt (.native "Secret.withMnemonicFile")
  try action secret
  finally Internal.secretClose secret

/-- Persist raw plaintext directly from a live native handle. Exclusively create a
new regular file with mode 0600 (or stricter under the caller's umask), refusing any
existing path, including symlinks. Flush the file before closing. On write/flush
failure a partial file can remain; no directory durability or secure deletion is
promised. The caller owns the path, parent-directory protection and file lifecycle. -/
def writeFile (secret : Secret) (path : System.FilePath) : EIO Error Unit :=
  (Internal.secretExport secret path.toString false).adapt (.native "Secret.writeFile")

/-- Export valid 16/20/24/28/32-byte entropy as lowercase English BIP39 words,
separated by single spaces with a final newline. Uses the same exclusive 0600
creation and failure semantics as `writeFile`; mnemonic text never enters Lean.
Explicitly persists recovery material. -/
def writeMnemonicFile (secret : Secret) (path : System.FilePath) : EIO Error Unit :=
  (Internal.secretExport secret path.toString true).adapt (.native "Secret.writeMnemonicFile")
end Secret

namespace Wallet
/-- Import a mnemonic file into an encrypted BIP32 wallet without exposing the
phrase or entropy to Lean. The password protects storage; root derivation uses the
native handler's empty BIP39 password. Input-file lifecycle remains caller-owned. -/
def fromMnemonicFile (path : System.FilePath) (password : Secret) : EIO Error Wallet :=
  Secret.withMnemonicFile path fun entropy => fromEntropy entropy password

/-- Import an English mnemonic file with a separate scoped BIP39 derivation
passphrase. The storage password encrypts the resulting version-2 wallet.
The derivation passphrase is supplied as a live native secret handle. -/
def fromMnemonicFileWithPassphrase (path : System.FilePath) (derivation password : Secret) :
    EIO Error Wallet :=
  Secret.withMnemonicFile path fun entropy => fromEntropyWithPassphrase entropy derivation password
end Wallet

namespace ExtendedPublicKey
-- PUBLIC ADDRESS DERIVATION --------------------------------------------------
private def paymentKey (account : ExtendedPublicKey) (internal : Bool) (index : UInt32) : EIO Error PublicKey := do
  return (← account.derive (if internal then 1 else 0) index).2

/-- Derive an external (role 0) or internal (role 1) enterprise address from a
caller-supplied account-level extended public key. No stake credential is attached.
Index must be below 2^31. No ownership or chain availability is established. -/
def enterpriseAddress (account : ExtendedPublicKey) (network : Network)
    (index : UInt32 := 0) (internal : Bool := false) : EIO Error Address := do
  Address.create (.enterprise network (.key (← paymentKey account internal index).keyHash))

/-- Derive a base address using role 0/1 payment and role 2 stake keys from a
caller-supplied account-level key. Both indices must be below 2^31. The network is
explicit; these nonhardened public derivations need no wallet password. -/
def baseAddress (account : ExtendedPublicKey) (network : Network)
    (index : UInt32 := 0) (stakeIndex : UInt32 := 0) (internal : Bool := false) : EIO Error Address := do
  let payment ← paymentKey account internal index
  let stake := (← account.derive 2 stakeIndex).2
  Address.create (.base network (.key payment.keyHash) (.key stake.keyHash))

/-- Derive a role-2 reward address from a caller-supplied account-level key.
The stake index must be below 2^31; registration and rewards are not queried. -/
def rewardAddress (account : ExtendedPublicKey) (network : Network)
    (stakeIndex : UInt32 := 0) : EIO Error Address := do
  Address.create (.reward network (.key (← account.derive 2 stakeIndex).2.keyHash))
end ExtendedPublicKey
end Cometa
