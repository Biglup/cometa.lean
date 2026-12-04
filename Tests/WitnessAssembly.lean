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

/-! Complete native witness construction and commitment conformance. Hash fixtures
are independent BLAKE2b-256 computations over explicitly recorded native-format
preimages. All keys/signatures are public fixtures; no network is contacted.
-/
namespace Tests.WitnessAssembly
open Cometa

-- HELPERS AND INDEPENDENT VECTORS ---------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def hex (text : String) : IO ByteArray := IO.ofExcept ((Hex.toBytes text).mapError toString)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid witness assembly accepted: " ++ label))

private def bootstrapHex : String :=
  "84" ++ (WitnessFixtures.first.drop 2).toString ++ "5820" ++ String.ofList (List.replicate 64 '0') ++ "41a0"

private def datumOnlyHash : String := "687ea68a60bf54ab5b5c72eca4b918c71bef079dedec3773019323f56aa7473a"
private def emptyViewsHash : String := "eea2ba17e3e913f70459a1ac70957b9891ea9314d7361496ba0e016ab6b6a2cf"
private def v1ViewsHash : String := "25bcf1934541f50e501c6e2e33b15fb77e9bcbee9b2ac3f3a15117113e90dc42"
private def v4ViewsHash : String := "03f5925398879e22c68d448599d55c43aac8504c5d38b9c7b1bf5117ddac481c"
private def legacyHash : String := "1104ab4d9e46dfe97ec060f3ba5206d870db75b79ddb27bc180bbe6bd5c36eb6"

-- BOOTSTRAP WITNESSES --------------------------------------------------------

private def testBootstrap : IO Unit := do
  let witness ← native (BootstrapWitness.ofCbor (← hex bootstrapHex))
  let body ← native (TransactionBody.ofCbor (← hex TransactionFixtures.body))
  check (← native (witness.verifyTransaction body.id)) "bootstrap external signature"
  let recreated ← native (BootstrapWitness.create witness.keyWitness.verificationKey witness.keyWitness.signature
    witness.chainCode witness.attributes)
  check (recreated.toCbor == witness.toCbor) "bootstrap native constructor vector"
  let set ← native (BootstrapWitnessSet.ofList [witness])
  check (Hex.ofBytes set.toCbor == "d9010281" ++ bootstrapHex) "bootstrap set vector"
  let untagged ← native (BootstrapWitnessSet.ofList [witness] false)
  check (!untagged.tagged && Hex.ofBytes untagged.toCbor == "81" ++ bootstrapHex) "untagged bootstrap set"
  reject (BootstrapWitnessSet.ofList [witness, witness]) "duplicate bootstrap address identity"
  reject (BootstrapWitnessSet.ofCbor (← hex ("82" ++ bootstrapHex ++ bootstrapHex))) "duplicate imported bootstrap"
  let different ← native (BootstrapWitness.create witness.keyWitness.verificationKey witness.keyWitness.signature
    ⟨Array.replicate 32 1⟩ witness.attributes)
  check ((← native (BootstrapWitnessSet.ofList [witness, different])).witnesses.length == 2)
    "same public key with different chain code is a distinct Byron identity"
  reject (BootstrapWitness.create witness.keyWitness.verificationKey witness.keyWitness.signature
    ⟨Array.replicate 31 0⟩ witness.attributes) "short chain code"
  reject (BootstrapWitness.create ⟨#[0]⟩ witness.keyWitness.signature witness.chainCode witness.attributes) "short bootstrap key"
  reject (BootstrapWitness.create witness.keyWitness.verificationKey ⟨#[0]⟩ witness.chainCode witness.attributes) "short bootstrap signature"
  let raw := "9f" ++ (bootstrapHex.drop 2).toString ++ "00ff"
  reject (BootstrapWitness.ofCbor (← hex raw)) "malformed bootstrap child ending"
  reject (BootstrapWitnessSet.ofCbor (← hex ("81" ++ raw))) "malformed nested bootstrap ending"
  reject (WitnessSet.ofCbor (← hex ("a10281" ++ raw))) "malformed bootstrap in witness map"
  reject (Transaction.ofHex ("84" ++ TransactionFixtures.body ++ "a10281" ++ raw ++ "f5f6"))
    "malformed bootstrap in full transaction"

-- DATA, REDEEMERS AND COST MODELS --------------------------------------------

private def testDataAndRedeemers : IO Unit := do
  let datum ← native (EncodedPlutusData.ofCbor (← hex "1801"))
  let data ← native (DatumSet.ofList [datum])
  check (Hex.ofBytes data.toCbor == "d90102811801") "nonminimal datum cache retained"
  reject (DatumSet.ofList [datum, datum]) "duplicate requested datum"
  reject (DatumSet.ofCbor (← hex "8218011801")) "duplicate imported datum"
  let canonical ← native (EncodedPlutusData.ofData (.integer 1))
  check ((← native (DatumSet.ofList [datum, canonical])).datums.length == 2)
    "semantic equality does not collapse different datum hashes"
  let mut redeemers := []
  for tag in [RedeemerTag.spend, .mint, .certifying, .reward, .voting, .proposing, .guarding] do
    let redeemer ← native (Redeemer.create tag 0 datum ⟨10, 20⟩)
    check (Hex.ofBytes redeemer.toCbor == "840" ++ toString tag.toUInt64 ++ "001801820a14") "purpose codec vector"
    redeemers := redeemers ++ [redeemer]
  let set ← native (Redeemers.ofList redeemers.reverse)
  check (set.identities == redeemers.map Redeemer.pointer) "native canonical redeemer order"
  reject (Redeemers.ofList (redeemers ++ redeemers)) "duplicate redeemer pointers"
  reject (Redeemers.ofCbor (← hex "a282000082018200008200008202820000")) "duplicate map pointers"
  let legacy ← native (Redeemers.ofCbor (← hex "818400001801820a14"))
  check (Hex.ofBytes legacy.toCbor == "818400001801820a14") "legacy list bytes retained"
  let some first := legacy.redeemers.head? | throw (IO.userError "missing redeemer")
  let updated ← native (first.withExUnits ⟨18446744073709551615, 18446744073709551615⟩)
  check (updated.exUnits.memory == 18446744073709551615) "full UInt64 execution budget"
  reject (Redeemer.ofCbor (← hex "84070001820000")) "unknown redeemer purpose"

  let models ← native (CostModels.ofList [(.v1, [-1, 2]), (.v2, [1]), (.v3, []), (.v4, [3])])
  check (Hex.ofBytes models.toCbor == "a4008220020181010280038103") "all native cost-model languages"
  let selected ← native (models.select [.v4, .v1])
  check (Hex.ofBytes selected.toCbor == "a200822002038103") "native sorted selected models"
  reject ((← native (CostModels.ofList [])).select [.v1]) "missing selected language"
  reject (CostModels.ofList [(.v1, []), (.v1, [])]) "duplicate requested language"
  reject (CostModels.ofCbor (← hex "a2008101008102")) "duplicate imported language"
  reject (CostModels.ofList [(.v1, [9223372036854775808])]) "overflow signed cost"
  reject (CostModels.ofList [(.v1, [-9223372036854775809])]) "underflow signed cost"
  reject (CostModels.ofList [(.v4, List.replicate 2049 0)]) "oversized model"
  let bounds ← native (CostModels.ofList [(.v4, [-9223372036854775808, 9223372036854775807])])
  check (bounds.models == [(3, [-9223372036854775808, 9223372036854775807])]) "signed cost bounds copied"

-- COMMITMENTS AND FULL ASSEMBLY ----------------------------------------------

private def testAssembly : IO Unit := do
  let datum ← native (EncodedPlutusData.ofCbor (← hex "1801"))
  let datums ← native (DatumSet.ofList [datum])
  let redeemer ← native (Redeemer.create .spend 0 datum ⟨10, 20⟩)
  let redeemers ← native (Redeemers.ofList [redeemer])
  let emptyModels ← native (CostModels.ofList [])
  let empty ← native (WitnessSet.create {})
  check ((← native (empty.scriptDataHash emptyModels)) == none) "no script-data commitment"
  let datumOnly ← native (WitnessSet.create { datums := some datums })
  check ((← native (datumOnly.scriptDataHash emptyModels)).map Hash.toHex == some datumOnlyHash)
    "independent datum-only preimage a0 d90102811801 a0"
  let witnessSet ← native (WitnessSet.create { datums := some datums, redeemers := some redeemers })
  check (Hex.ofBytes witnessSet.toCbor == "a204d9010281180105a1820000821801820a14") "full data/redeemer native map"
  check ((← native (witnessSet.scriptDataHash emptyModels)).map Hash.toHex == some emptyViewsHash)
    "independent map+datums+empty-views hash"
  let v1 ← native (CostModels.ofList [(.v1, [-1, 2])])
  let v4 ← native (CostModels.ofList [(.v4, [-1, 2])])
  let hash ← native (witnessSet.scriptDataHash v1)
  check (hash.map Hash.toHex == some v1ViewsHash) "independent V1 language view a14100449f2002ff"
  check ((← native (witnessSet.scriptDataHash v4)).map Hash.toHex == some v4ViewsHash)
    "independent V4 language view a103822002"
  check ((← native (datumOnly.scriptDataHash v1)).map Hash.toHex == some datumOnlyHash)
    "datum-only native branch ignores language views"
  let legacy ← native (WitnessSet.ofCbor (← hex "a105818400001801820a14"))
  check ((← native (legacy.scriptDataHash emptyModels)).map Hash.toHex == some legacyHash)
    "independent cached legacy-list preimage"
  let unknown ← native (CostModels.ofCbor (← hex "a1048101"))
  check (unknown.models == [(4, [1])]) "future model retained for inspection"
  reject (witnessSet.scriptDataHash unknown) "future language silently ignored"

  let inputs ← native (InputSet.ofList [])
  let fee ← IO.ofExcept ((Lovelace.ofNat 0).mapError toString)
  let auxiliary ← native (AuxiliaryData.create { metadata := some (← native (Metadata.ofList [(1, .integer 2)])) })
  let body ← native (TransactionBody.create {
    inputs, outputs := #[], fee,
    scriptDataHash := hash, auxiliaryDataHash := some auxiliary.hash })
  let transaction ← native (Transaction.withWitnesses body witnessSet v1 (some auxiliary) false)
  check (transaction.id == body.id && !transaction.scriptValidity) "assembly ID and validity"
  check ((← native transaction.body).toCbor == body.toCbor) "complete body getter"
  check ((← native transaction.witnesses).toCbor == witnessSet.toCbor) "complete witness getter"
  check ((← native (transaction.redeemerIndex .spend 0)) == 0) "native redeemer index"
  reject (transaction.redeemerIndex .mint 0) "absent redeemer index"
  check ((← native (transaction.replaceWitnesses witnessSet v1)).toCbor == transaction.toCbor)
    "checked witness replacement preserves payloads"
  reject (Transaction.withWitnesses body witnessSet v4 (some auxiliary)) "mismatched language view commitment"
  reject (Transaction.withWitnesses body witnessSet v1) "missing auxiliary payload"
  reject (transaction.replaceWitnesses empty emptyModels) "missing script-data payload"
  let noCommitment ← native (TransactionBody.create { inputs, outputs := #[], fee })
  reject (Transaction.withWitnesses noCommitment witnessSet v1) "missing body script-data commitment"
  reject (Transaction.withWitnesses noCommitment empty emptyModels (some auxiliary)) "uncommitted auxiliary payload"

  let bootstrap ← native (BootstrapWitness.ofCbor (← hex bootstrapHex))
  let keys ← native (VKeyWitnessSet.ofList [bootstrap.keyWitness])
  let boots ← native (BootstrapWitnessSet.ofList [bootstrap])
  let scripts ← [PlutusVersion.v1, .v2, .v3, .v4].mapM fun version => native (Script.ofPlutus version ⟨#[1, 2]⟩)
  let nativeScript ← native (Script.ofNative (.invalidBefore 0))
  let all ← native (WitnessSet.create {
    keys := some keys, bootstrap := some boots,
    scripts := nativeScript :: scripts, datums := some datums, redeemers := some redeemers })
  let complete ← native (Transaction.withWitnesses body all v1 (some auxiliary))
  let snapshot ← native complete.witnesses
  check (snapshot.scripts.scripts.length == 5 && snapshot.bootstrap.isSome && snapshot.keys.isSome &&
    snapshot.datums.isSome && snapshot.redeemers.isSome) "all nine witness fields assembled"
  check (!(← native (snapshot.verifySignatures body.id))) "signatures for wrong body fail"
  let originalBody ← native (TransactionBody.ofCbor (← hex TransactionFixtures.body))
  let signedSet ← native (WitnessSet.create { keys := some keys, bootstrap := some boots })
  let signed ← native (Transaction.withWitnesses originalBody signedSet emptyModels)
  check (← native ((← native signed.witnesses).verifySignatures signed.id)) "key and bootstrap native verification"

  let legacyBody ← native (TransactionBody.create {
    inputs, outputs := #[], fee, scriptDataHash := (← native (legacy.scriptDataHash emptyModels)) })
  let legacyTransaction ← native (Transaction.withWitnesses legacyBody legacy emptyModels)
  let rebuilt ← native (legacy.merge empty)
  check ((← native (rebuilt.scriptDataHash emptyModels)) != (← native (legacy.scriptDataHash emptyModels)))
    "rebuilding cached legacy redeemers changes commitment"
  reject (legacyTransaction.replaceWitnesses rebuilt emptyModels) "rebuild cannot silently change a signed commitment"
  let changedBootstrap ← native (BootstrapWitness.create bootstrap.keyWitness.verificationKey
    ⟨Array.replicate 64 0⟩ bootstrap.chainCode bootstrap.attributes)
  let conflictingBootstraps ← native (WitnessSet.create {
    bootstrap := some (← native (BootstrapWitnessSet.ofList [changedBootstrap])) })
  reject (signedSet.merge conflictingBootstraps) "conflicting bootstrap signature"

  let merged ← native (signedSet.merge witnessSet)
  check (merged.keys.isSome && merged.bootstrap.isSome && merged.datums.isSome && merged.redeemers.isSome)
    "merge all non-script families"
  let both ← native (merged.merge all)
  check (both.scripts.scripts.length == 5 && (both.redeemers.map (·.redeemers.length)) == some 1)
    "idempotent identities during complete merge"
  let changed ← native (redeemer.withExUnits ⟨11, 20⟩)
  let conflicting ← native (WitnessSet.create { redeemers := some (← native (Redeemers.ofList [changed])) })
  reject (witnessSet.merge conflicting) "conflicting purpose/index budget"
  let invalidKey ← native (VKeyWitness.create bootstrap.keyWitness.verificationKey ⟨Array.replicate 64 0⟩)
  let invalidKeys ← native (WitnessSet.create { keys := some (← native (VKeyWitnessSet.ofList [invalidKey])) })
  reject (signedSet.merge invalidKeys) "conflicting key signatures in merge"
  reject (EIO.ofExcept (WitnessSet.checkMerge signedSet witnessSet empty)) "complete validator loses inputs"
  reject (EIO.ofExcept (WitnessSet.checkMerge signedSet witnessSet all)) "complete validator adds unrequested scripts"
  let parsers : List (ByteArray × (ByteArray → EIO Error Unit)) := [
    (bootstrap.toCbor, fun bytes => (BootstrapWitness.ofCbor bytes).map (fun _ => ())),
    (boots.toCbor, fun bytes => (BootstrapWitnessSet.ofCbor bytes).map (fun _ => ())),
    (datums.toCbor, fun bytes => (DatumSet.ofCbor bytes).map (fun _ => ())),
    (redeemer.toCbor, fun bytes => (Redeemer.ofCbor bytes).map (fun _ => ())),
    (redeemers.toCbor, fun bytes => (Redeemers.ofCbor bytes).map (fun _ => ())),
    (v1.toCbor, fun bytes => (CostModels.ofCbor bytes).map (fun _ => ()))]
  for (bytes, parse) in parsers do
    for size in [:bytes.size] do
      reject (parse (bytes.extract 0 size)) "truncated standalone component"
    reject (parse (bytes ++ ⟨#[0]⟩)) "trailing standalone component"
  for _ in [:100] do
    let result ← native (Transaction.withWitnesses body all v1 (some auxiliary))
    check (result.toCbor == complete.toCbor) "repeated assembly ownership"
  for size in [:all.toCbor.size] do
    reject (WitnessSet.ofCbor (all.toCbor.extract 0 size)) "truncated complete witness map"
  reject (WitnessSet.ofCbor (all.toCbor ++ ⟨#[0]⟩)) "trailing witness map"
  reject (WitnessSet.ofCbor (← hex "a200800080")) "repeated witness field"
  reject (WitnessSet.ofCbor (← hex "a10980")) "unknown witness field"

/-- Run complete witness and script-data-commitment conformance. -/
def run : IO Unit := do
  testBootstrap
  testDataAndRedeemers
  testAssembly

end Tests.WitnessAssembly
