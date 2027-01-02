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

import Cometa.Internal.Component

/-! Internal scoped-secret and encrypted software key-handler boundaries.
All arguments are borrowed; only encrypted/public snapshots leave native calls. -/
namespace Cometa.Internal

-- TYPES ----------------------------------------------------------------------

/-- Native handle representation, opaque to Lean reduction. -/
opaque SecretType : NonemptyType := ⟨Unit, ⟨()⟩⟩
/-- Revocable native secret buffer. -/
def SecretHandle : Type := SecretType.type

-- FOREIGN IMPORTS ------------------------------------------------------------

/-- Read 1–128 raw bytes directly into a native buffer. -/
@[extern "cometa_lean_secret_open"]
opaque secretOpen (path : @& String) : EIO UInt32 SecretHandle
/-- Wipe and revoke a handle, including all aliases. Idempotent. -/
@[extern "cometa_lean_secret_close"]
opaque secretClose (secret : @& SecretHandle) : BaseIO Unit
/-- Generate a supported entropy length directly in a revocable native buffer. -/
@[extern "cometa_lean_secret_generate"]
opaque secretGenerate (size : UInt8) : EIO UInt32 SecretHandle
/-- Decode a bounded mnemonic file to a revocable native entropy buffer. -/
@[extern "cometa_lean_secret_mnemonic"]
opaque secretMnemonic (path : @& String) : EIO UInt32 SecretHandle
/-- Exclusively create a raw or mnemonic plaintext file from a borrowed handle. -/
@[extern "cometa_lean_secret_export"]
opaque secretExport (secret : @& SecretHandle) (path : @& String) (mnemonic : Bool) : EIO UInt32 Unit
/-- Encrypt entropy (kind 0), normal key (1), or extended key (2). -/
@[extern "cometa_lean_wallet_create"]
opaque walletCreate (kind : UInt8) (material password : @& SecretHandle) : EIO UInt32 ByteArray
/-- Encrypt a BIP39-derived root using separate borrowed derivation and storage secrets. -/
@[extern "cometa_lean_wallet_create_with_derivation"]
opaque walletCreateWithDerivation (entropy derivation password : @& SecretHandle) : EIO UInt32 ByteArray
/-- Deserialize and reserialize exactly one native encrypted handler. -/
@[extern "cometa_lean_wallet_import"]
opaque walletImport (bytes : @& ByteArray) : EIO UInt32 ByteArray
/-- Native Ed25519 public key (empty path), or extended account key (three indices). -/
@[extern "cometa_lean_wallet_public"]
opaque walletPublic (bytes : @& ByteArray) (password : @& SecretHandle)
    (path : @& Array UInt32) : EIO UInt32 ByteArray
/-- Native public derivation; return extended and ordinary public bytes. -/
@[extern "cometa_lean_wallet_derive"]
opaque walletDerive (bytes : @& ByteArray) (path : @& Array UInt32) : EIO UInt32 (ByteArray × ByteArray)
/-- Native handler signing. Paths are flattened groups of five indices. -/
@[extern "cometa_lean_wallet_sign"]
opaque walletSign (bytes : @& ByteArray) (password : @& SecretHandle)
    (target : @& ByteArray) (sub : Bool) (paths : @& Array UInt32) : EIO UInt32 ByteArray
/-- Sign exact message bytes through an encrypted handler, copying only public outputs. -/
@[extern "cometa_lean_wallet_sign_message"]
opaque walletSignMessage (bytes : @& ByteArray) (password : @& SecretHandle)
    (message : @& ByteArray) (path : @& Array UInt32) : EIO UInt32 (ByteArray × ByteArray)
/-- Native public key hashing. -/
@[extern "cometa_lean_wallet_key_hash"]
opaque walletKeyHash (bytes : @& ByteArray) : EIO UInt32 ByteArray
/-- Native subtransaction merge with preserved non-key fields. -/
@[extern "cometa_lean_sub_apply_vkeys"]
opaque subApplyVkeys (bytes additions : @& ByteArray) : EIO UInt32 ByteArray
end Cometa.Internal
