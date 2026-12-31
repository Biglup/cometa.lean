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

import Cometa.Internal.Wallet

/-! Native Ed25519 and CIP-8 signing with a borrowed scoped private-key handle. -/
namespace Cometa.Internal

-- FOREIGN IMPORTS ------------------------------------------------------------

/-- Copy only a public key and signature from exact-message signing. -/
@[extern "cometa_lean_message_sign"]
opaque messageSign (key : @& SecretHandle) (extended : Bool) (message : @& ByteArray) :
    EIO UInt32 (ByteArray × ByteArray)

/-- Copy COSE_Sign1 and COSE_Key for an address or key-hash binding. -/
@[extern "cometa_lean_cip8_sign"]
opaque cip8Sign (key : @& SecretHandle) (extended : Bool) (message : @& ByteArray)
    (byHash : Bool) (binding : @& ByteArray) : EIO UInt32 (ByteArray × ByteArray)

end Cometa.Internal
