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

/-! Offline governance construction vectors and native ownership regressions.
Hashes and identities are synthetic; no keys, funds or network access are used. -/
namespace Tests.Governance
open Cometa

-- HELPERS --------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def hex (text : String) : IO ByteArray := IO.ofExcept ((Hex.toBytes text).mapError toString)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid governance value accepted: " ++ label))
private def prefixes (bytes : ByteArray) (parse : ByteArray → EIO Error α) : IO Unit := do
  for n in [:bytes.size] do reject (parse (bytes.extract 0 n)) "truncated value"
  reject (parse (bytes.push 0)) "trailing item"

-- CONFORMANCE ----------------------------------------------------------------

/-- Exercise every typed certificate, all delegation/voter kinds, body assembly,
native purpose ordering, import retention, duplicate checks and malformed inputs.
-/
def run : IO Unit := do
  let hash ← IO.ofExcept ((Hash.ofBytes (size := 28) ⟨Array.replicate 28 17⟩).mapError toString)
  let hash32 ← IO.ofExcept ((Hash.ofBytes (size := 32) ⟨Array.replicate 32 34⟩).mapError toString)
  let cred := Credential.key hash
  let target := DRep.credential (.script hash)
  let anchor ← native (Anchor.create "u" hash32)
  let h := "581c" ++ hash.toHex
  let h32 := "5820" ++ hash32.toHex
  let c := "8200" ++ h
  let d := "8201" ++ h
  let a := "826175" ++ h32
  check (Hex.ofBytes anchor.toCbor == a) "anchor vector"
  check ((← native (Anchor.ofCbor anchor.toCbor)).url == "u") "anchor observation"
  prefixes anchor.toCbor Anchor.ofCbor
  reject (Anchor.create "" hash32) "empty URL"
  reject (Anchor.create (String.ofList (List.replicate 129 'a')) hash32) "long URL"
  reject (Anchor.create (String.ofList ['a', Char.ofNat 0, 'b']) hash32) "embedded NUL"
  reject (Anchor.ofCbor (← hex ("8263610062" ++ h32))) "imported NUL"
  for (value, expected) in [(DRep.credential cred, "8200" ++ h), (target, d),
      (.alwaysAbstain, "8102"), (.alwaysNoConfidence, "8103")] do
    let bytes ← native value.toCbor
    check (Hex.ofBytes bytes == expected) "DRep vector"
    check (decide ((← native (DRep.ofCbor bytes)) = value)) "DRep getter"
    prefixes bytes DRep.ofCbor
  let cases : List (CertificateView × String) := [
    (.stakeRegistration cred, "8200" ++ c),
    (.stakeDeregistration cred, "8201" ++ c),
    (.stakeDelegation cred hash, "8302" ++ c ++ h),
    (.poolRetirement hash 1, "8304" ++ h ++ "01"),
    (.genesisKeyDelegation hash hash hash32, "8405" ++ h ++ h ++ h32),
    (.registration cred 2, "8307" ++ c ++ "02"),
    (.unregistration cred 2, "8308" ++ c ++ "02"),
    (.voteDelegation cred target, "8309" ++ c ++ d),
    (.stakeVoteDelegation cred hash target, "840a" ++ c ++ h ++ d),
    (.stakeRegistrationDelegation cred hash 2, "840b" ++ c ++ h ++ "02"),
    (.voteRegistrationDelegation cred 2 target, "840c" ++ c ++ d ++ "02"),
    (.stakeVoteRegistrationDelegation cred 2 target hash, "850d" ++ c ++ h ++ d ++ "02"),
    (.authCommitteeHot cred (.script hash), "830e" ++ c ++ "8201" ++ h),
    (.resignCommitteeCold cred (some anchor), "830f" ++ c ++ a),
    (.registerDrep cred 2 (some anchor), "8410" ++ c ++ "02" ++ a),
    (.unregisterDrep cred 2, "8311" ++ c ++ "02"),
    (.updateDrep cred none, "8312" ++ c ++ "f6")]
  let mut certs := []
  for (view, expected) in cases do
    let certificate ← native (Certificate.create view)
    check (Hex.ofBytes certificate.toCbor == expected) s!"certificate vector {certificate.kind}"
    let some observed := certificate.view | throw (IO.userError "missing typed certificate view")
    check ((← native (Certificate.create observed)).toCbor == certificate.toCbor) "certificate getters"
    prefixes certificate.toCbor Certificate.ofCbor
    certs := certs ++ [certificate]
  let certificates ← native (Certificates.ofList certs)
  check (certificates.values.length == 17) "complete certificate collection"
  prefixes certificates.toCbor Certificates.ofCbor
  let one ← native (Certificate.create (.registration cred 2))
  let singles ← native (Certificates.ofList [one])
  check (Hex.ofBytes singles.toCbor == "d90102818307" ++ c ++ "02") "native tagged certificate writer"
  let duplicate ← native (Certificates.ofList [one, one])
  check (duplicate.values.length == 2) "native certificate sequence retains duplicates"
  let malformed := "9f07" ++ c ++ "0200ff"
  reject (Certificate.ofCbor (← hex malformed)) "extra certificate element"
  reject (Certificates.ofCbor (← hex ("81" ++ malformed))) "nested extra certificate element"
  let mir ← native (Certificate.ofCbor (← hex "8206820001"))
  check (mir.kind == 6 && mir.view.isNone) "opaque MIR retained"
  let poolHex := "8a03" ++ h ++ h32 ++ "0000d81e820001581de0" ++ hash.toHex ++ "d901028080f6"
  let pool ← native (Certificate.ofCbor (← hex poolHex))
  check (pool.kind == 3 && pool.view.isNone && Hex.ofBytes pool.toCbor == poolHex) "opaque pool retained"
  let maximum ← native (Certificate.create (.registerDrep cred 18446744073709551615 none))
  check (Hex.ofBytes maximum.toCbor == "8410" ++ c ++ "1bfffffffffffffffff6") "UInt64 deposit maximum"
  let longAnchor ← native (Anchor.create (String.ofList (List.replicate 128 'a')) hash32)
  check (longAnchor.url.toUTF8.size == 128) "URL byte boundary"
  let nullAnchor ← native (Certificate.create (.resignCommitteeCold cred none))
  check (Hex.ofBytes nullAnchor.toCbor == "830f" ++ c ++ "f6") "absent anchor"
  reject (Certificate.ofCbor (← hex ("8309" ++ c ++ "9f02ffff"))) "malformed nested DRep"
  let action : GovernanceActionId := ⟨hash32, 0⟩
  let voters : List Voter := [.committee cred, .committee (.script hash), .drep cred,
    .drep (.script hash), .stakePool hash]
  let mut entries : List VotingEntry := []
  for voter in voters do
    entries := entries ++ [{ voter, action, vote := .yes, anchor := some anchor },
      { voter, action := ⟨hash32, 1⟩, vote := .abstain }]
  let votes ← native (VotingProcedures.ofList entries.reverse)
  check (votes.entries.length == 10) "all voter kinds and multiple actions"
  for entry in entries do
    let some actual := votes.entries.find? (fun other => decide (other.identity = entry.identity))
      | throw (IO.userError "missing native vote")
    check (decide (actual.vote = entry.vote) && actual.anchor.map Anchor.url == entry.anchor.map Anchor.url)
      "voting getter contents"
  let entry : VotingEntry := { voter := .drep cred, action, vote := .no }
  let single ← native (VotingProcedures.ofList [entry])
  let voterHex := "8202" ++ h
  let actionHex := "82" ++ h32 ++ "00"
  let voteHex := "8200f6"
  let votingHex := "a1" ++ voterHex ++ "a1" ++ actionHex ++ voteHex
  check (Hex.ofBytes single.toCbor == votingHex) "independent vote vector"
  prefixes votes.toCbor VotingProcedures.ofCbor
  reject (VotingProcedures.ofList [entry, entry]) "duplicate requested votes"
  reject (VotingProcedures.ofCbor (← hex ("a1" ++ voterHex ++ "a2" ++ actionHex ++ voteHex ++ actionHex ++ "8201f6")))
    "duplicate imported actions"
  reject (VotingProcedures.ofCbor (← hex ("a2" ++ voterHex ++ "a1" ++ actionHex ++ voteHex ++ voterHex ++ "a1" ++ actionHex ++ voteHex)))
    "duplicate imported voters/actions"
  reject (VotingProcedures.ofCbor (← hex ("a1" ++ voterHex ++ "a0"))) "empty per-voter map"
  let inputs ← native (InputSet.ofList [])
  let fee ← IO.ofExcept ((Lovelace.ofNat 0).mapError toString)
  let body ← native (TransactionBody.create {
    inputs, outputs := #[], fee := fee,
    certificates := some certificates, votingProcedures := some votes })
  check (!body.hasAdditionalFields) "fully modeled governance body"
  let config ← IO.ofExcept (body.toConfig.mapError toString)
  check ((← native (TransactionBody.create config)).toCbor == body.toCbor) "body view reconstructs"
  let transaction ← native (Transaction.ofBody body)
  for (cert, index) in certs.zipIdx do
    check ((← native (transaction.certificateIndex cert)) == index.toUInt64) "certificate purpose index"
  for (voter, index) in voters.zip [1, 0, 3, 2, 4] do
    check ((← native (transaction.voteIndex voter)) == index) "ledger voter purpose order differs from CBOR"
  let missing ← native (Certificate.create (.poolRetirement hash 2))
  reject (transaction.certificateIndex missing) "absent certificate"
  let emptyCertificates ← native (Certificates.ofList [])
  let emptyVotes ← native (VotingProcedures.ofList [])
  let emptyPresent ← native (TransactionBody.create {
    inputs, outputs := #[], fee := fee,
    certificates := some emptyCertificates, votingProcedures := some emptyVotes })
  check (emptyPresent.view.certificates.isSome && emptyPresent.view.votingProcedures.isSome)
    "present empty certificate and vote collections"
  let absent ← native (Transaction.ofBody (← native (TransactionBody.create { inputs, outputs := #[], fee := fee })))
  reject (absent.voteIndex (.drep cred)) "absent voter"
  prefixes body.toCbor TransactionBody.ofCbor
  let exact := "a50080018002180004818307" ++ c ++ "0213" ++ votingHex
  let imported ← native (TransactionBody.ofCbor (← hex exact))
  check (imported.id.toHex == "7759be69d78f938a8098369f45f0a72f0ebabc818695adcdbc70a031c2a20392")
    "independent governance body hash"
  let assembled ← native (Transaction.ofBody imported)
  check (Hex.ofBytes (← native assembled.body).toCbor == exact) "exact nonminimal governance body"
  reject (Transaction.ofHex ("84a40080018002000481" ++ malformed ++ "a0f5f6")) "malformed full transaction certificate"
  for _ in [:12] do
    let rebuilt ← native (TransactionBody.create config)
    let tx ← native (Transaction.ofBody rebuilt)
    let _ ← native tx.body
    let _ ← native (tx.voteIndex (.drep cred))
    pure ()
end Tests.Governance
