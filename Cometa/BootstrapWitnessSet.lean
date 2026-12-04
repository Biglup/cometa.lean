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

import Cometa.BootstrapWitness

/-! Native BootstrapWitnessSet codecs and checked member uniqueness. Imported bytes are retained;
reconstruction uses the native writer and may normalize framing.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native collection with unique checked member identities. -/
structure BootstrapWitnessSet where
  private mk ::
  /-- Copied members in native observation order. -/
  witnesses : List BootstrapWitness
  /-- Checked uniqueness of member identities. -/
  unique : (witnesses.map BootstrapWitness.addressIdentity).Nodup
  /-- Whether the collection uses CBOR set tag 258. -/
  tagged : Bool
  private cbor : ByteArray

namespace BootstrapWitnessSet
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse one native collection, rejecting duplicate identities. -/
def ofCbor (bytes : ByteArray) : EIO Error BootstrapWitnessSet := do
  let .node tagged _ _ _ _ children ←
    (Internal.componentDecode 20 bytes).adapt (.native "BootstrapWitnessSet.ofCbor")
  let members ← children.mapM fun | .node _ _ encoded _ _ _ => BootstrapWitness.ofCbor encoded
  if unique : (members.map BootstrapWitness.addressIdentity).Nodup then
    return ⟨members, unique, tagged != 0, bytes⟩
  else throw (.invalidInput "Duplicate BootstrapWitnessSet identity")

/-- Construct a checked native collection. Reject duplicates before native insertion.
New sets are tagged by default; request false for an untagged collection.
-/
def ofList (members : List BootstrapWitness) (tagged : Bool := true) : EIO Error BootstrapWitnessSet := do
  unless (members.map BootstrapWitness.addressIdentity).Nodup do
    throw (.invalidInput "Duplicate BootstrapWitnessSet identity")
  let children := members.map fun member => Internal.Component.node 0 0 member.toCbor ByteArray.empty "" []
  let fields := Internal.Component.node (if tagged then 1 else 0) 0 ByteArray.empty ByteArray.empty "" children
  let bytes ← (Internal.componentEncode 20 fields).adapt (.native "BootstrapWitnessSet.ofList")
  let result ← ofCbor bytes
  unless (members.map BootstrapWitness.addressIdentity).all (fun key => (result.witnesses.map BootstrapWitness.addressIdentity).contains key) &&
      result.witnesses.length == members.length do
    throw (.invalidInput "Native BootstrapWitnessSet construction changed requested identities")
  return result

/-- Exact original or native-produced collection bytes. -/
def toCbor (collection : BootstrapWitnessSet) : ByteArray := collection.cbor

/-- Member identities in native observation order. -/
def identities (collection : BootstrapWitnessSet) : List (ByteArray × ByteArray × ByteArray) := collection.witnesses.map BootstrapWitness.addressIdentity

-- THEOREMS -------------------------------------------------------------------

/-- Every accepted collection has unique observed identities. -/
theorem identities_unique (collection : BootstrapWitnessSet) : collection.identities.Nodup := collection.unique

end BootstrapWitnessSet
end Cometa
