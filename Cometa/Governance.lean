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

import Cometa.Credential

/-! Native governance anchors and all four delegation targets. No network fetch
or metadata-hash verification is performed by anchor construction. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Metadata URL and a checked 32-byte content commitment. -/
structure Anchor where
  private mk ::
  /-- Copied native URL, interpreted as UTF-8. -/
  url : String
  /-- Content commitment, not verified against a download. -/
  hash : Hash 32
  private cbor : ByteArray

namespace Anchor
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse a native anchor and copy its URL and content hash. -/
def ofCbor (bytes : ByteArray) : EIO Error Anchor := do
  let .node _ _ hash url _ _ ←
    (Internal.componentDecode 26 bytes).adapt (.native "Anchor.ofCbor")
  let some text := String.fromUTF8? url | throw (.invalidInput "Anchor URL is not UTF-8")
  return ⟨text, ← EIO.ofExcept (Hash.ofBytes hash), bytes⟩

/-- Construct a native anchor; URLs require 1–128 UTF-8 bytes and no NULs.
The URL is metadata only and is not fetched or restricted to a transport scheme.
-/
def create (url : String) (hash : Hash 32) : EIO Error Anchor := do
  if url.toUTF8.isEmpty || url.toUTF8.size > 128 || url.toUTF8.data.contains 0 then
    throw (.invalidInput "Anchor URL requires 1–128 non-NUL UTF-8 bytes")
  let fields := Internal.Component.node 0 0 hash.bytes url.toUTF8 "" []
  ofCbor (← (Internal.componentEncode 26 fields).adapt (.native "Anchor.create"))

/-- Exact imported or native-produced encoding. -/
def toCbor (anchor : Anchor) : ByteArray := anchor.cbor
end Anchor

-- TYPES ----------------------------------------------------------------------

/-- Vote delegation target, including the two built-in governance choices. -/
inductive DRep where
  /-- Delegate to a key or script credential. -/
  | credential (value : Credential)
  /-- Always abstain. -/
  | alwaysAbstain
  /-- Always express no confidence. -/
  | alwaysNoConfidence
  deriving DecidableEq

namespace DRep
-- DEFINITIONS ----------------------------------------------------------------

/-- Construct and serialize through the native DRep implementation. -/
def toCbor (value : DRep) : EIO Error ByteArray := do
  let fields := match value with
    | .credential value => value.toNative
    | .alwaysAbstain => .node 2 0 ByteArray.empty ByteArray.empty "" []
    | .alwaysNoConfidence => .node 3 0 ByteArray.empty ByteArray.empty "" []
  (Internal.componentEncode 27 fields).adapt (.native "DRep.toCbor")

/-- Parse all four native delegation alternatives and check credential lengths. -/
def ofCbor (bytes : ByteArray) : EIO Error DRep := do
  let fields ← (Internal.componentDecode 27 bytes).adapt (.native "DRep.ofCbor")
  let .node kind _ _ _ _ _ := fields
  match kind with
  | 0 | 1 => return .credential (← EIO.ofExcept (Credential.ofNative fields))
  | 2 => return .alwaysAbstain
  | 3 => return .alwaysNoConfidence
  | _ => throw (.invalidInput "Unknown DRep type")
end DRep
end Cometa
