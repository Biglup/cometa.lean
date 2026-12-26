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

import Cometa.Error
import Cometa.Internal.Wallet

/-! Explicitly scoped native plaintext. No operation exposes plaintext to Lean.
The caller controls source files, their permissions, persistence, and removal.
`Cometa.Recovery` additionally provides scoped generation and explicit native file
export; no plaintext accessor returns a Lean string or byte array.
Wiping is best effort against process memory retention; it is not protection from
swap, core dumps, hostile processes, or copies in the operating system. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Revocable native storage for 1–128 raw secret bytes. An escaped handle is
inert after its scope exits. No public constructor or plaintext accessor exists. -/
def Secret : Type := Internal.SecretHandle

namespace Secret
-- DEFINITIONS ----------------------------------------------------------------

/-- Read a raw binary secret file directly in native code and always wipe/revoke
its buffer when `action` returns or throws. The file is not removed. Files must
contain 1–128 bytes; no text decoding or newline trimming occurs. Operations that
already copied a secret concurrently may finish; new reads after closure fail.
A native finalizer is only a fallback for abnormal control flow. -/
def withFile (path : System.FilePath) (action : Secret → EIO Error α) : EIO Error α := do
  let secret ← (Internal.secretOpen path.toString).adapt (.native "Secret.withFile")
  try action secret
  finally Internal.secretClose secret
end Secret
end Cometa
