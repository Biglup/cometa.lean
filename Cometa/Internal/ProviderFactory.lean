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

/-! Owned native providers loaded through the documented plugin ABI. -/
namespace Cometa.Internal
-- TYPES ----------------------------------------------------------------------
/-- Opaque external owner with explicit revocation. -/
opaque ProviderOwnerType : NonemptyType := ⟨Unit, ⟨()⟩⟩
/-- Revocable native provider ownership. -/
def ProviderOwner : Type := ProviderOwnerType.type
-- FOREIGN IMPORTS ------------------------------------------------------------
/-- Load trusted plugin and adopt one native provider. Inputs are borrowed. -/
@[extern "cometa_lean_provider_open"]
opaque providerOpen (path : @& String) (magic : UInt32) (config : @& ByteArray)
    (credential : @& SecretHandle) : EIO UInt32 ProviderOwner
/-- Revoke aliases; defer final destruction until an active operation completes. -/
@[extern "cometa_lean_provider_close"]
opaque providerClose (owner : @& ProviderOwner) : BaseIO Unit
/-- Synchronous call, copying all outputs. Concurrent/reentrant calls fail. -/
@[extern "cometa_lean_provider_owned_call"]
opaque providerOwnedCall (owner : @& ProviderOwner) (request : @& Component) : EIO UInt32 Component
end Cometa.Internal
