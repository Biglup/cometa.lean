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

import Cometa.Script
import Cometa.Internal.Witness

/-! Checked snapshots of native and Plutus script witnesses. Script hashes identify
members; the language discriminator is part of the native hash. Inspection and
attachment do not evaluate scripts or establish ledger acceptance.
-/

namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native script-witness snapshot with unique observed script hashes. -/
structure ScriptWitnesses where
  private mk ::
  /-- Scripts grouped by language (native, then Plutus V1–V4), in native set order. -/
  scripts : List Script
  /-- Uniqueness checked after native parsing, which can retain duplicate members. -/
  unique : (scripts.map (fun script => script.hash.bytes)).Nodup
  private tags : List (UInt64 × Bool)

namespace ScriptWitnesses

-- DEFINITIONS ----------------------------------------------------------------

/-- Validate native collection snapshots. Empty present fields retain their tag
observation; an absent field has no entry. No serialization is performed in Lean.
-/
def ofNative (fields : Internal.Component) : EIO Error ScriptWitnesses := do
  let .node _ _ _ _ _ collections := fields
  let mut scripts := []
  let mut tags := []
  for .node language tagged _ _ _ children in collections do
    if language > 4 || tagged > 1 || tags.any (fun entry => entry.1 == language) then
      throw (.invalidInput "Invalid native script collection snapshot")
    tags := tags ++ [(language, tagged != 0)]
    for .node _ _ bytes _ _ _ in children do
      let script ← Script.ofCbor bytes
      let actual := match script.view with
        | .native _ => 0
        | .plutus version _ => version.tag
      unless actual == language do
        throw (.invalidInput "Script witness language disagrees with its collection")
      scripts := scripts ++ [script]
  if unique : (scripts.map (fun script => script.hash.bytes)).Nodup then
    return ⟨scripts, unique, tags⟩
  else throw (.invalidInput "Duplicate script witness hash")

/-- Observed tagging for a language: `none` selects native scripts and `some v`
selects a Plutus version. The result is absent when that collection is absent.
-/
def tagged (witnesses : ScriptWitnesses) (language : Option PlutusVersion) : Option Bool :=
  (witnesses.tags.find? (fun entry => entry.1 == (language.map PlutusVersion.tag).getD 0)).map Prod.snd

/-- Native script hashes in the snapshot's traversal order. -/
def hashes (witnesses : ScriptWitnesses) : List ByteArray :=
  witnesses.scripts.map (fun script => script.hash.bytes)

/-- The observed hashes are exactly the union of original and requested hashes.
This proposition does not assert collision resistance or native hashing correctness.
-/
def MergeResult (before : ScriptWitnesses) (additions : List Script) (result : ScriptWitnesses) : Prop :=
  (∀ hash ∈ before.hashes, hash ∈ result.hashes) ∧
  (∀ hash ∈ additions.map (fun script => script.hash.bytes), hash ∈ result.hashes) ∧
  (∀ hash ∈ result.hashes, hash ∈ before.hashes ∨ hash ∈ additions.map (fun script => script.hash.bytes))

instance (before : ScriptWitnesses) (additions : List Script) (result : ScriptWitnesses) :
    Decidable (MergeResult before additions result) :=
  inferInstanceAs (Decidable (
    (∀ hash ∈ before.hashes, hash ∈ result.hashes) ∧
    (∀ hash ∈ additions.map (fun script => script.hash.bytes), hash ∈ result.hashes) ∧
    (∀ hash ∈ result.hashes, hash ∈ before.hashes ∨ hash ∈ additions.map (fun script => script.hash.bytes))))

/-- Check hash membership of the actual native result, returning proved evidence. -/
def checkMerge (before : ScriptWitnesses) (additions : List Script) (result : ScriptWitnesses) :
    Except Error (PLift (MergeResult before additions result)) :=
  if preserved : MergeResult before additions result then .ok ⟨preserved⟩
  else .error (.invalidInput "Native script attachment changed the requested hashes")

-- THEOREMS -------------------------------------------------------------------

/-- Every checked snapshot has unique observed script hashes. -/
theorem hashes_unique (witnesses : ScriptWitnesses) : witnesses.hashes.Nodup := witnesses.unique

/-- Successful validation proves the hash-union relation for the observed result. -/
theorem checkMerge_sound (before : ScriptWitnesses) (additions : List Script) (result : ScriptWitnesses)
    (success : (checkMerge before additions result).isOk = true) : MergeResult before additions result := by
  unfold checkMerge at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

end ScriptWitnesses
end Cometa
