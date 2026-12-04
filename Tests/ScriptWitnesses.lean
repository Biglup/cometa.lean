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

import Cometa
import Tests.TransactionFixtures
import Tests.WitnessFixtures

/-! Offline conformance tests for typed native/Plutus witness attachment. Fixed
CBOR vectors distinguish witness fields from reference and auxiliary scripts.
-/

namespace Tests.ScriptWitnesses

open Cometa

-- HELPERS --------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)

private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)

private def hex (text : String) : IO ByteArray := IO.ofExcept ((Hex.toBytes text).mapError toString)

private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid script witness accepted: " ++ label))

private def baseTransaction : IO Transaction :=
  native (Transaction.ofHex ("84" ++ TransactionFixtures.body ++ "a0f5f6"))

private def scripts : IO (List Script) := do
  let nativeScript ← native (Script.ofNative (.invalidBefore 0))
  let plutus ← [PlutusVersion.v1, .v2, .v3, .v4].mapM fun version =>
    native (Script.ofPlutus version ⟨#[1, 2]⟩)
  return nativeScript :: plutus

-- ATTACHMENT AND INSPECTION ---------------------------------------------------

private def testAttachment : IO Unit := do
  let transaction ← baseTransaction
  let scripts ← scripts
  let absent ← native transaction.scriptWitnesses
  check (absent.scripts.isEmpty && absent.tagged none == none) "absent script collections"
  let merged ← native (transaction.addScriptWitnesses scripts)
  let expected := "a5" ++ "01d9010281820400" ++ "03d9010281420102" ++
    "06d9010281420102" ++ "07d9010281420102" ++ "08d9010281420102"
  check (merged.toHex == "84" ++ TransactionFixtures.body ++ expected ++ "f5f6")
    "independent native and Plutus V1-V4 witness encoding"
  let observed ← native merged.scriptWitnesses
  check (observed.hashes == scripts.map (fun script => script.hash.bytes)) "all five native hash identities"
  check (observed.scripts.map Script.toCbor == scripts.map Script.toCbor) "all script payloads retained"
  check (observed.hashes.length == 5) "language discriminator separates identical Plutus programs"
  for language in [none, some .v1, some .v2, some .v3, some .v4] do
    check (observed.tagged language == some true) "new collections tagged by default"
  check ((← native (merged.addScriptWitnesses scripts)).toCbor == merged.toCbor) "idempotent attachment"
  check ((← native (transaction.addScriptWitnesses [])).toCbor == transaction.toCbor) "empty request exact no-op"
  reject (transaction.addScriptWitnesses (scripts ++ scripts)) "duplicate request"

  let untagged ← native (transaction.addScriptWitnesses scripts false)
  let another ← native (Script.ofNative (.invalidAfter 100))
  let extraPlutus ← [PlutusVersion.v1, .v2, .v3, .v4].mapM fun version =>
    native (Script.ofPlutus version ⟨#[3, 4]⟩)
  let extra := another :: extraPlutus
  let extended ← native (untagged.addScriptWitnesses extra)
  let extendedView ← native extended.scriptWitnesses
  for language in [none, some .v1, some .v2, some .v3, some .v4] do
    check (extendedView.tagged language == some false) "existing untagged style retained"
  check (extendedView.hashes.length == 10) "append all five families"
  let _ ← native (EIO.ofExcept (Cometa.ScriptWitnesses.checkMerge observed extra extendedView))
  reject (EIO.ofExcept (Cometa.ScriptWitnesses.checkMerge observed extra observed)) "missing addition validator"
  reject (EIO.ofExcept (Cometa.ScriptWitnesses.checkMerge absent scripts extendedView)) "extra hash validator"
  reject (EIO.ofExcept (Cometa.ScriptWitnesses.checkMerge observed [] absent)) "lost original validator"

  let duplicates ← native (Transaction.ofHex ("84" ++ TransactionFixtures.body ++ "a10182820400820400f5f6"))
  reject duplicates.scriptWitnesses "duplicate imported native script"
  reject (duplicates.addScriptWitnesses []) "duplicate imported collection on no-op"
  for key in ["03", "06", "07", "08"] do
    let duplicate ← native (Transaction.ofHex ("84" ++ TransactionFixtures.body ++ "a1" ++ key ++ "82420102420102f5f6"))
    reject duplicate.scriptWitnesses "duplicate imported Plutus script"

  let presentEmpty ← native (Transaction.ofHex ("84" ++ TransactionFixtures.body ++ "a2018003d9010280f5f6"))
  let emptyView ← native presentEmpty.scriptWitnesses
  check (emptyView.tagged none == some false && emptyView.tagged (some .v1) == some true)
    "present empty differs from absent"
  let filled ← native (presentEmpty.addScriptWitnesses scripts)
  let filledView ← native filled.scriptWitnesses
  check (filledView.tagged none == some false && filledView.tagged (some .v1) == some true)
    "empty imported collection tagging retained when filled"
  let onlyNative ← native (presentEmpty.addScriptWitnesses [another])
  check ((← native onlyNative.scriptWitnesses).tagged (some .v1) == none) "native writer omits empty sets"

-- IDENTITY AND OTHER PAYLOADS -------------------------------------------------

private def testPreservation : IO Unit := do
  let additions ← scripts
  let nonminimal ← native (Transaction.ofHex ("84" ++ TransactionFixtures.nonminimalBody ++ "a1018182041800f5f6"))
  let another ← native (Script.ofNative (.invalidAfter 100))
  let exact ← native (nonminimal.addScriptWitnesses [another])
  check (exact.toHex == "84" ++ TransactionFixtures.nonminimalBody ++ "a101828204180082051864f5f6")
    "nonminimal body and native script payload preserved"
  check (exact.id == nonminimal.id) "nonminimal body identity"

  for (frame, ending) in [("83", "f6"), ("84", "f6f4")] do
    let framed ← native (Transaction.ofHex (frame ++ TransactionFixtures.body ++ "a0" ++ ending))
    let merged ← native (framed.addScriptWitnesses additions)
    check (merged.id == framed.id && merged.scriptValidity == framed.scriptValidity)
      "historical/block body ID and declared validity"

  let bootstrap := "845820" ++ WitnessFixtures.firstKey ++ "5840" ++ String.ofList (List.replicate 128 '0') ++
    "5820" ++ String.ofList (List.replicate 64 '0') ++ "41a0"
  let fields := "00d9010281" ++ WitnessFixtures.committedWitness ++ "02d9010281" ++ bootstrap ++
    "04d90102811801" ++ "05a18200008201820000"
  let transaction ← native (Transaction.ofHex ("84" ++ WitnessFixtures.committedBody ++ "a4" ++ fields ++
    "f4" ++ WitnessFixtures.auxiliary))
  let merged ← native (transaction.addScriptWitnesses additions)
  let scriptFields := "01d9010281820400" ++ "03d9010281420102" ++ "06d9010281420102" ++
    "07d9010281420102" ++ "08d9010281420102"
  check (merged.toHex == "84" ++ WitnessFixtures.committedBody ++ "a9" ++ fields ++ scriptFields ++
    "f4" ++ WitnessFixtures.auxiliary) "all non-script fields and auxiliary bytes preserved"
  let some keys ← native merged.keyWitnesses | throw (IO.userError "lost keys")
  check (← native (keys.verifyTransaction merged.id)) "existing signatures remain valid"
  let keyOnly ← native (VKeyWitnessSet.ofList [← native (VKeyWitness.ofCbor (← hex WitnessFixtures.first))])
  let base ← baseTransaction
  let withScripts ← native (base.addScriptWitnesses additions)
  let signed ← native (withScripts.addKeyWitnesses keyOnly)
  check ((← native signed.scriptWitnesses).hashes == (← native withScripts.scriptWitnesses).hashes)
    "key attachment after script attachment"
  for _ in [:100] do
    let repeated ← native (transaction.addScriptWitnesses additions)
    check (repeated.toCbor == merged.toCbor) "repeated attachment ownership"

-- MALFORMED INPUT ------------------------------------------------------------

private def testMalformed : IO Unit := do
  let transaction ← baseTransaction
  let all ← scripts
  let merged ← native (transaction.addScriptWitnesses all)
  for size in [:merged.toCbor.size] do
    reject (Transaction.ofCbor (merged.toCbor.extract 0 size)) "truncated scripts transaction"
  reject (Transaction.ofCbor (merged.toCbor ++ ⟨#[0]⟩)) "trailing bytes"
  for field in ["01818204182000", "01d9010381820400", "038100", "068100", "078100", "088100"] do
    reject (Transaction.ofHex ("84" ++ TransactionFixtures.body ++ "a1" ++ field ++ "f5f6")) "malformed script collection"

/-- Run native construction, inspection, preservation and malformed-input checks. -/
def run : IO Unit := do
  testAttachment
  testPreservation
  testMalformed

end Tests.ScriptWitnesses
