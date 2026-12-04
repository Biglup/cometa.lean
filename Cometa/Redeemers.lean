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

import Cometa.Redeemer

/-! Native Redeemers codecs and checked member uniqueness. Imported bytes are retained;
reconstruction uses the native writer and may normalize framing.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native collection with unique checked member identities. -/
structure Redeemers where
  private mk ::
  /-- Copied members in native observation order. -/
  redeemers : List Redeemer
  /-- Checked uniqueness of member identities. -/
  unique : (redeemers.map Redeemer.pointer).Nodup
  private cbor : ByteArray

namespace Redeemers
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse one native collection, rejecting duplicate identities. -/
def ofCbor (bytes : ByteArray) : EIO Error Redeemers := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 23 bytes).adapt (.native "Redeemers.ofCbor")
  let members ← children.mapM fun | .node _ _ encoded _ _ _ => Redeemer.ofCbor encoded
  if unique : (members.map Redeemer.pointer).Nodup then
    return ⟨members, unique, bytes⟩
  else throw (.invalidInput "Duplicate Redeemers identity")

/-- Construct a checked native collection. Reject duplicates before native insertion.
New redeemer collections use native map encoding; imported legacy lists retain their bytes.
-/
def ofList (members : List Redeemer) : EIO Error Redeemers := do
  unless (members.map Redeemer.pointer).Nodup do
    throw (.invalidInput "Duplicate Redeemers identity")
  let children := members.map fun member => Internal.Component.node 0 0 member.toCbor ByteArray.empty "" []
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty "" children
  let bytes ← (Internal.componentEncode 23 fields).adapt (.native "Redeemers.ofList")
  let result ← ofCbor bytes
  unless (members.map Redeemer.pointer).all (fun key => (result.redeemers.map Redeemer.pointer).contains key) &&
      result.redeemers.length == members.length do
    throw (.invalidInput "Native Redeemers construction changed requested identities")
  return result

/-- Exact original or native-produced collection bytes. -/
def toCbor (collection : Redeemers) : ByteArray := collection.cbor

/-- Member identities in native observation order. -/
def identities (collection : Redeemers) : List (UInt64 × UInt64) := collection.redeemers.map Redeemer.pointer

-- THEOREMS -------------------------------------------------------------------

/-- Every accepted collection has unique observed identities. -/
theorem identities_unique (collection : Redeemers) : collection.identities.Nodup := collection.unique

end Redeemers
end Cometa
