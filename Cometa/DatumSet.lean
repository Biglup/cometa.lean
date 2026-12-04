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

import Cometa.PlutusData

/-! Native DatumSet codecs and checked member uniqueness. Imported bytes are retained;
reconstruction uses the native writer and may normalize framing.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native collection with unique checked member identities. -/
structure DatumSet where
  private mk ::
  /-- Copied members in native observation order. -/
  datums : List EncodedPlutusData
  /-- Checked uniqueness of member identities. -/
  unique : (datums.map (fun value => value.hash.bytes)).Nodup
  /-- Whether the collection uses CBOR set tag 258. -/
  tagged : Bool
  private cbor : ByteArray

namespace DatumSet
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse one native collection, rejecting duplicate identities. -/
def ofCbor (bytes : ByteArray) : EIO Error DatumSet := do
  let .node tagged _ _ _ _ children ←
    (Internal.componentDecode 21 bytes).adapt (.native "DatumSet.ofCbor")
  let members ← children.mapM fun | .node _ _ encoded _ _ _ => EncodedPlutusData.ofCbor encoded
  if unique : (members.map (fun value => value.hash.bytes)).Nodup then
    return ⟨members, unique, tagged != 0, bytes⟩
  else throw (.invalidInput "Duplicate DatumSet identity")

/-- Construct a checked native collection. Reject duplicates before native insertion.
New sets are tagged by default; request false for an untagged collection.
-/
def ofList (members : List EncodedPlutusData) (tagged : Bool := true) : EIO Error DatumSet := do
  unless (members.map (fun value => value.hash.bytes)).Nodup do
    throw (.invalidInput "Duplicate DatumSet identity")
  let children := members.map fun member => Internal.Component.node 0 0 member.toCbor ByteArray.empty "" []
  let fields := Internal.Component.node (if tagged then 1 else 0) 0 ByteArray.empty ByteArray.empty "" children
  let bytes ← (Internal.componentEncode 21 fields).adapt (.native "DatumSet.ofList")
  let result ← ofCbor bytes
  unless (members.map (fun value => value.hash.bytes)).all (fun key => (result.datums.map (fun value => value.hash.bytes)).contains key) &&
      result.datums.length == members.length do
    throw (.invalidInput "Native DatumSet construction changed requested identities")
  return result

/-- Exact original or native-produced collection bytes. -/
def toCbor (collection : DatumSet) : ByteArray := collection.cbor

/-- Member identities in native observation order. -/
def identities (collection : DatumSet) : List (ByteArray) := collection.datums.map (fun value => value.hash.bytes)

-- THEOREMS -------------------------------------------------------------------

/-- Every accepted collection has unique observed identities. -/
theorem identities_unique (collection : DatumSet) : collection.identities.Nodup := collection.unique

end DatumSet
end Cometa
