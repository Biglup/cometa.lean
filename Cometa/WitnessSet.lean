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

import Cometa.VKeyWitnessSet
import Cometa.BootstrapWitnessSet
import Cometa.DatumSet
import Cometa.Redeemers
import Cometa.ScriptWitnesses
import Cometa.CostModels

/-! Complete typed witness sets and native script-data commitments. All nine
native witness fields are supported. Construction performs representation and
uniqueness checks; signature verification and ledger authorization are separate.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

namespace WitnessSet

/-- Fields for native witness-set construction. Empty collections are omitted by
the native writer. Imported empty/absent distinctions remain in exact `toCbor`.
-/
structure Config where
  /-- External verification-key witnesses. -/
  keys : Option VKeyWitnessSet := none
  /-- External Byron bootstrap witnesses. -/
  bootstrap : Option BootstrapWitnessSet := none
  /-- Native and Plutus V1–V4 script envelopes, unique by script hash. -/
  scripts : List Script := []
  /-- Tag newly constructed script collections with CBOR tag 258. -/
  scriptsTagged : Bool := true
  /-- Datum witnesses; inline output datums are separate. -/
  datums : Option DatumSet := none
  /-- Redeemers with declared budgets and unique purpose/index pointers. -/
  redeemers : Option Redeemers := none

end WitnessSet

/-- Validated complete native witness set with immutable typed observations. -/
structure WitnessSet where
  private mk ::
  /-- Optional key-witness field. -/
  keys : Option VKeyWitnessSet
  /-- Optional bootstrap-witness field. -/
  bootstrap : Option BootstrapWitnessSet
  /-- All native and Plutus script fields, including presence and tagging. -/
  scripts : ScriptWitnesses
  /-- Optional datum-witness field. -/
  datums : Option DatumSet
  /-- Optional redeemer field, preserving native cached encoding. -/
  redeemers : Option Redeemers
  private cbor : ByteArray

/-- Encoding-independent identities for signatures/redeemers, exact datum bytes,
and native script hashes. These describe observed contents, not ledger validity.
-/
inductive WitnessIdentity where
  /-- Key/signature pair. -/
  | key (verificationKey signature : ByteArray)
  /-- Byron address material and signature. -/
  | bootstrap (verificationKey signature chainCode attributes : ByteArray)
  /-- Native script hash, which includes the language discriminator. -/
  | script (hash : ByteArray)
  /-- Exact datum encoding used for the datum's identity. -/
  | datum (bytes : ByteArray)
  /-- Purpose/index, exact data encoding and declared budget. -/
  | redeemer (tag index : UInt64) (data : ByteArray) (budget : ExUnits)
  deriving DecidableEq

namespace WitnessSet
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse exactly one native witness map. Check uniqueness in all typed fields;
retain original bytes. Imported redeemer lists and nonminimal datum bytes are
preserved; observation does not recompute a transaction commitment.
-/
def ofCbor (bytes : ByteArray) : EIO Error WitnessSet := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 25 bytes).adapt (.native "WitnessSet.ofCbor")
  let mut keys := none
  let mut bootstrap := none
  let mut datums := none
  let mut redeemers := none
  let mut scripts ← ScriptWitnesses.ofNative (.node 0 0 ByteArray.empty ByteArray.empty "" [])
  for field in children do
    let .node kind _ encoded _ _ _ := field
    match kind with
    | 0 => keys := some (← VKeyWitnessSet.ofCbor encoded)
    | 2 => bootstrap := some (← BootstrapWitnessSet.ofCbor encoded)
    | 4 => datums := some (← DatumSet.ofCbor encoded)
    | 5 => redeemers := some (← Redeemers.ofCbor encoded)
    | 9 => scripts ← ScriptWitnesses.ofNative field
    | _ => throw (.invalidInput "Unknown native witness snapshot field")
  return ⟨keys, bootstrap, scripts, datums, redeemers, bytes⟩

/-- Construct all supported witness families through native sets and codecs.
Scripts must have unique hashes. Encoding may normalize collection framing and
omit empty fields; calculate commitments from the returned witness set.
-/
def create (config : Config) : EIO Error WitnessSet := do
  unless (config.scripts.map (fun script => script.hash.bytes)).Nodup do
    throw (.invalidInput "Duplicate requested script witness hash")
  let mut fields := []
  for (kind, bytes) in [(0, config.keys.map VKeyWitnessSet.toCbor),
      (2, config.bootstrap.map BootstrapWitnessSet.toCbor),
      (4, config.datums.map DatumSet.toCbor), (5, config.redeemers.map Redeemers.toCbor)] do
    if let some bytes := bytes then
      fields := fields ++ [Internal.Component.node kind 0 bytes ByteArray.empty "" []]
  let scripts := config.scripts.map fun script => Internal.Component.node 0 0 script.toCbor ByteArray.empty "" []
  fields := fields ++ [.node 9 (if config.scriptsTagged then 1 else 0) ByteArray.empty ByteArray.empty "" scripts]
  let bytes ← (Internal.componentEncode 25 (.node 0 0 ByteArray.empty ByteArray.empty "" fields))
    |>.adapt (.native "WitnessSet.create")
  let result ← ofCbor bytes
  let expectedKeys := (config.keys.map VKeyWitnessSet.identities).getD []
  let actualKeys := (result.keys.map VKeyWitnessSet.identities).getD []
  let expectedBootstrap := (config.bootstrap.map fun set => set.witnesses.map fun witness =>
    (witness.addressIdentity, witness.keyWitness.signature)).getD []
  let actualBootstrap := (result.bootstrap.map fun set => set.witnesses.map fun witness =>
    (witness.addressIdentity, witness.keyWitness.signature)).getD []
  let expectedData := (config.datums.map fun set => set.datums.map EncodedPlutusData.toCbor).getD []
  let actualData := (result.datums.map fun set => set.datums.map EncodedPlutusData.toCbor).getD []
  let expectedRedeemers := (config.redeemers.map fun set => set.redeemers.map fun value =>
    (value.pointer, value.data.toCbor, value.exUnits)).getD []
  let actualRedeemers := (result.redeemers.map fun set => set.redeemers.map fun value =>
    (value.pointer, value.data.toCbor, value.exUnits)).getD []
  unless expectedKeys == actualKeys && expectedBootstrap == actualBootstrap && expectedData == actualData &&
      expectedRedeemers == actualRedeemers do
    throw (.invalidInput "Native witness construction changed requested payloads")
  unless result.scripts.hashes.length == config.scripts.length &&
      config.scripts.all (fun script => result.scripts.hashes.contains script.hash.bytes) do
    throw (.invalidInput "Native witness construction changed requested scripts")
  return result

/-- Complete copied witness identities, independent of set framing and order. -/
def identities (witnesses : WitnessSet) : List WitnessIdentity :=
  ((witnesses.keys.map (·.witnesses)).getD []).map (fun value => .key value.verificationKey value.signature) ++
  ((witnesses.bootstrap.map (·.witnesses)).getD []).map (fun value =>
    .bootstrap value.keyWitness.verificationKey value.keyWitness.signature value.chainCode value.attributes) ++
  witnesses.scripts.hashes.map WitnessIdentity.script ++
  ((witnesses.datums.map (·.datums)).getD []).map (fun value => .datum value.toCbor) ++
  ((witnesses.redeemers.map (·.redeemers)).getD []).map (fun value =>
    .redeemer value.tag.toUInt64 value.index value.data.toCbor value.exUnits)

/-- Replace only redeemers through native field codecs, retaining other witness
payload identities. Collection framing may normalize; recompute the script-data
commitment before assembling a transaction with the returned witness set. -/
def withRedeemers (witnesses : WitnessSet) (redeemers : Redeemers) : EIO Error WitnessSet := do
  let .node _ _ _ _ _ fields ←
    (Internal.componentDecode 25 witnesses.cbor).adapt (.native "WitnessSet.withRedeemers")
  let fields := fields.flatMap fun field => match field with
    | .node 5 _ _ _ _ _ => []
    | .node 9 _ _ _ _ groups => groups.map fun
      | .node _ tagged _ _ _ scripts => .node 9 tagged ByteArray.empty ByteArray.empty "" scripts
    | _ => [field]
  let fields := fields ++ [.node 5 0 redeemers.toCbor ByteArray.empty "" []]
  let bytes ← (Internal.componentEncode 25 (.node 0 0 ByteArray.empty ByteArray.empty "" fields))
    |>.adapt (.native "WitnessSet.withRedeemers")
  let result ← ofCbor bytes
  let nonRedeemers := fun (values : List WitnessIdentity) => values.filter fun
    | WitnessIdentity.redeemer .. => false
    | _ => true
  unless (nonRedeemers witnesses.identities).Perm (nonRedeemers result.identities) &&
      (result.redeemers.map fun values => values.redeemers.map fun r =>
        (r.pointer, r.data.toCbor, r.exUnits)).getD [] ==
        (redeemers.redeemers.map fun r => (r.pointer, r.data.toCbor, r.exUnits)) do
    throw (.invalidInput "Native redeemer replacement changed witness payloads")
  return result

/-- The result contains exactly the union of every observed witness family. -/
def MergeResult (before additions result : WitnessSet) : Prop :=
  (∀ value ∈ before.identities, value ∈ result.identities) ∧
  (∀ value ∈ additions.identities, value ∈ result.identities) ∧
  (∀ value ∈ result.identities, value ∈ before.identities ∨ value ∈ additions.identities)

instance (before additions result : WitnessSet) : Decidable (MergeResult before additions result) :=
  inferInstanceAs (Decidable (
    (∀ value ∈ before.identities, value ∈ result.identities) ∧
    (∀ value ∈ additions.identities, value ∈ result.identities) ∧
    (∀ value ∈ result.identities, value ∈ before.identities ∨ value ∈ additions.identities)))

/-- Check the actual constructed result and return evidence of complete membership. -/
def checkMerge (before additions result : WitnessSet) : Except Error (PLift (MergeResult before additions result)) :=
  if preserved : MergeResult before additions result then .ok ⟨preserved⟩
  else .error (.invalidInput "Native witness merge changed requested contents")

/-- Merge all typed witness families, rejecting conflicting signatures or redeemers.
Rebuild native collections: redeemers use map encoding and script sets use the
requested tagging. Datum/redeemer container caches can change, so recompute the
script-data hash and body before signing. This is not an in-place signed update.
-/
def merge (before additions : WitnessSet) (scriptsTagged : Bool := true) : EIO Error WitnessSet := do
  let mut keys := (before.keys.map (·.witnesses)).getD []
  for incoming in (additions.keys.map (·.witnesses)).getD [] do
    match keys.find? (fun value => value.verificationKey == incoming.verificationKey) with
    | some existing =>
      unless existing.signature == incoming.signature do throw (.invalidInput "Conflicting key signatures")
    | none => keys := keys ++ [incoming]
  let mut bootstraps := (before.bootstrap.map (·.witnesses)).getD []
  for incoming in (additions.bootstrap.map (·.witnesses)).getD [] do
    match bootstraps.find? (fun value => value.addressIdentity == incoming.addressIdentity) with
    | some existing =>
      unless existing.keyWitness.signature == incoming.keyWitness.signature do
        throw (.invalidInput "Conflicting bootstrap signatures")
    | none => bootstraps := bootstraps ++ [incoming]
  let mut datums := (before.datums.map (·.datums)).getD []
  for incoming in (additions.datums.map (·.datums)).getD [] do
    match datums.find? (fun value => value.hash == incoming.hash) with
    | some existing =>
      unless existing.toCbor == incoming.toCbor do throw (.invalidInput "Conflicting datum encodings for one hash")
    | none => datums := datums ++ [incoming]
  let mut redeemers := (before.redeemers.map (·.redeemers)).getD []
  for incoming in (additions.redeemers.map (·.redeemers)).getD [] do
    match redeemers.find? (fun value => value.pointer == incoming.pointer) with
    | some existing =>
      unless existing.data == incoming.data && existing.exUnits == incoming.exUnits do
        throw (.invalidInput "Conflicting redeemers for one purpose/index")
    | none => redeemers := redeemers ++ [incoming]
  let scripts := before.scripts.scripts ++ additions.scripts.scripts.filter
    (fun script => !before.scripts.hashes.contains script.hash.bytes)
  let keySet ← VKeyWitnessSet.ofList keys ((before.keys.or additions.keys).map (·.tagged) |>.getD true)
  let bootstrap ← BootstrapWitnessSet.ofList bootstraps
    ((before.bootstrap.or additions.bootstrap).map (·.tagged) |>.getD true)
  let datumSet ← DatumSet.ofList datums ((before.datums.or additions.datums).map (·.tagged) |>.getD true)
  let redeemerSet ← Redeemers.ofList redeemers
  let result ← create {
    keys := some keySet
    bootstrap := some bootstrap
    scripts := scripts
    scriptsTagged := scriptsTagged
    datums := some datumSet
    redeemers := some redeemerSet }
  let _ ← EIO.ofExcept (checkMerge before additions result)
  return result

/-- Exact original or constructed complete witness map bytes. -/
def toCbor (witnesses : WitnessSet) : ByteArray := witnesses.cbor

/-- Native script-data hash, or none when no datums or redeemers need a commitment.
Supply exactly the executed languages' cost models, including reference scripts.
The native datum-only case ignores language views. This does not evaluate programs
or prove that the supplied model selection matches the transaction's scripts.
-/
def scriptDataHash (witnesses : WitnessSet) (models : CostModels) : EIO Error (Option (Hash 32)) := do
  if models.models.any (fun entry => entry.1 > 3) then
    throw (.invalidInput "Unknown cost-model language cannot contribute a supported language view")
  let bytes ← (Internal.scriptDataHash witnesses.toCbor models.toCbor).adapt (.native "WitnessSet.scriptDataHash")
  if bytes.isEmpty then return none
  return some (← EIO.ofExcept (Hash.ofBytes bytes))

/-- Verify all supplied key and bootstrap signatures against one body ID.
An empty set succeeds vacuously; address association and completeness are not checked.
-/
def verifySignatures (witnesses : WitnessSet) (identifier : TransactionId) : EIO Error Bool := do
  if let some keys := witnesses.keys then
    unless ← keys.verifyTransaction identifier do return false
  if let some bootstrap := witnesses.bootstrap then
    for witness in bootstrap.witnesses do
      unless ← witness.verifyTransaction identifier do return false
  return true

/-- Validate an observed native commitment against the body's declaration. -/
def checkCommitment (observed expected : Option (Hash 32)) : Except Error (PLift (observed = expected)) :=
  if equal : observed = expected then .ok ⟨equal⟩
  else .error (.invalidInput "Script-data hash does not match the transaction body")

-- THEOREMS -------------------------------------------------------------------

/-- A successful validator proves equality of observed and declared commitments. -/
theorem checkCommitment_sound (observed expected : Option (Hash 32))
    (success : (checkCommitment observed expected).isOk = true) : observed = expected := by
  unfold checkCommitment at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Successful complete-merge validation proves preservation and no extra members.
This theorem makes no claims about native codecs, cryptography or script execution.
-/
theorem checkMerge_sound (before additions result : WitnessSet)
    (success : (checkMerge before additions result).isOk = true) : MergeResult before additions result := by
  unfold checkMerge at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

end WitnessSet
end Cometa
