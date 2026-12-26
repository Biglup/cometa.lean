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

import Cometa.Provider
import Cometa.Secret
import Cometa.Internal.ProviderFactory

/-! Explicit native provider lifecycle through trusted local plugins. No integer
pointer casts or implicit services are exposed. The plugin ABI is compiled against
the exact pinned cardano-c revision; loading a plugin executes trusted native code. -/
namespace Cometa.NativeProvider

-- SCOPED FACTORIES -----------------------------------------------------------

/-- Load an absolute local plugin path, call its ABI-1 factory, and always close
its native provider/library when `action` returns or throws. Public configuration
is at most 64 KiB; credentials are copied from a live native secret handle. Plugins
must wipe retained credentials in their context destructor. Network magic must
match the factory's actual instance. Advertised capabilities become optional
provider callbacks; use the checked `Provider` operations for result validation.

An escaped provider rejects later calls. Concurrent/reentrant operations on one
instance fail immediately; a call already active at closure may finish, retaining
the library until its native objects are destroyed. No asynchronous cancellation
is implied. Use independent scopes for parallel service requests. -/
def withFactory (library : System.FilePath) (networkMagic : UInt32) (config : ByteArray)
    (credential : Secret) (action : Provider → EIO Error α) : EIO Error α := do
  let owner ← (Internal.providerOpen library.toString networkMagic config credential)
    |>.adapt (.native "NativeProvider.withFactory")
  try
    let .node capabilities magic _ _ name _ ←
      (Internal.providerOwnedCall owner (.node 0 0 ByteArray.empty ByteArray.empty "" []))
        |>.adapt (.native "NativeProvider.metadata")
    unless magic == networkMagic.toUInt64 do
      throw (.invalidInput "Native provider network mismatch")
    action (Provider.ofNativeTransport networkMagic name capabilities fun request =>
      (Internal.providerOwnedCall owner request).adapt (.native "NativeProvider.call"))
  finally Internal.providerClose owner
end Cometa.NativeProvider
