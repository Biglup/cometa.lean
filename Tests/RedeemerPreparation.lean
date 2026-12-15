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

/-! Offline canonical-position, native association and deferred callback tests.
All inputs, governance objects and payloads are synthetic and unfunded. -/
namespace Tests.RedeemerPreparation
open Cometa
open Cometa.RedeemerPreparation

-- FIXTURES -------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid preparation accepted: " ++ label))
private def hash (value : UInt8) : EIO Error (Hash 28) := EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 28 value⟩)
private def coin (value : Nat) : EIO Error Lovelace := EIO.ofExcept (Lovelace.ofNat value)
private def address : EIO Error Address := do Address.ofBytes (⟨#[0x60]⟩ ++ (← hash 1).bytes)
private def utxo (index : UInt64) : EIO Error UTxO := do
  let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  UTxO.create ⟨id, index⟩ (← Output.create (← address) (Value.lovelace 1000))
private def payload (value : Int) : EIO Error EncodedPlutusData := EncodedPlutusData.ofData (.integer value)
private def redeemer (tag : RedeemerTag := .spend) (index : UInt64 := 99) : EIO Error Redeemer := do
  Redeemer.create tag index (← payload 42) ⟨10, 20⟩
private def transaction (inputs : List UTxO) : EIO Error Transaction := do
  Transaction.ofBody (← TransactionBody.create {
    inputs := ← InputSet.ofList (inputs.map UTxO.reference),
    outputs := #[← Output.create (← address) (Value.lovelace 5), ← Output.create (← address) (Value.lovelace 15)],
    fee := ← coin 3 })
private def configure (tx : Transaction) (change : TransactionBody.Config → TransactionBody.Config) : EIO Error Transaction := do
  let config ← EIO.ofExcept (← tx.body).toConfig
  Transaction.ofBody (← TransactionBody.create (change config))
private def install (tx : Transaction) (redeemers : Redeemers) : EIO Error Transaction := do
  let models ← CostModels.ofList []
  let witnesses ← (← tx.witnesses).withRedeemers redeemers
  let config ← EIO.ofExcept (← tx.body).toConfig
  let body ← TransactionBody.create { config with scriptDataHash := ← witnesses.scriptDataHash models }
  Transaction.withWitnesses body witnesses models

-- NATIVE LOOKUP SEMANTICS ----------------------------------------------------

private def positions : IO Unit := do
  let first ← native (utxo 0)
  let last ← native (utxo 18446744073709551615)
  let absent ← native (utxo 1)
  let tx ← native (transaction [last, first])
  check ((← native (TransactionIndex.input tx first.reference)) == some 0) "canonical spending order"
  check ((← native (TransactionIndex.input tx last.reference)) == some 1) "UInt64 output reference index"
  check ((← native (TransactionIndex.input tx absent.reference)).isNone) "absent spending input"
  check ((← native (TransactionIndex.referenceInput tx first.reference)).isNone) "absent reference field"
  let refs ← native (InputSet.ofList [last.reference, absent.reference])
  let tx ← native (configure tx fun c => { c with referenceInputs := some refs })
  check ((← native (TransactionIndex.referenceInput tx last.reference)) == some 1) "reference order"
  check ((← native (TransactionIndex.output tx (← native address) 6)) == some 1) "first qualifying output"
  check ((← native (TransactionIndex.output tx (← native address) 16)).isNone) "absent output amount"
  reject (TransactionIndex.output tx (← native address) 18446744073709551615) "signed minimum guard"
  let large ← native (Output.create (← native address) (Value.lovelace 18446744073709551615))
  let largeTx ← native (configure tx fun c => { c with outputs := #[large] })
  reject (TransactionIndex.output largeTx (← native address)) "signed output guard"
  let low ← native (hash 1)
  let high ← native (hash 2)
  let name ← native (EIO.ofExcept (AssetName.ofBytes ByteArray.empty))
  let mint := Value.ofList [(.native high name, -1), (.native low name, 2)]
  let tx ← native (configure tx fun c => { c with mint := some mint })
  check ((← native (TransactionIndex.mintPolicy tx high)) == some 1) "mint policy canonical order"
  check ((← native (TransactionIndex.mintPolicy tx (← native (hash 3)))).isNone) "absent policy"
  let key ← native (RewardAccount.create .testnet (.key low))
  let script ← native (RewardAccount.create .testnet (.script high))
  let main ← native (RewardAccount.create .mainnet (.script low))
  let withdrawals ← native (Withdrawals.ofList [⟨main, ← native (coin 1)⟩, ⟨key, ← native (coin 2)⟩, ⟨script, ← native (coin 3)⟩])
  let tx ← native (configure tx fun c => { c with withdrawals := some withdrawals })
  check ((← native (TransactionIndex.withdrawal tx script)) == some 0 &&
    (← native (TransactionIndex.withdrawal tx key)) == some 1 &&
    (← native (TransactionIndex.withdrawal tx main)) == some 2) "ledger withdrawal order"
  let a ← native (Certificate.create (.stakeRegistration (.key low)))
  let b ← native (Certificate.create (.stakeDeregistration (.key high)))
  let certificates ← native (Certificates.ofList [b, a])
  let anchor ← native (Anchor.create "https://example.com" (← native (EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 32 0⟩))))
  let p ← native (Proposal.create 10 key .info anchor)
  let q ← native (Proposal.create 11 key .info anchor)
  let proposals ← native (Proposals.ofList [q, p])
  let tx ← native (configure tx fun c => { c with certificates := some certificates, proposals := some proposals })
  check ((← native (TransactionIndex.certificate tx a)) == some 1) "certificate body order"
  check ((← native (TransactionIndex.proposal tx p)) == some 1) "proposal body order"
  let action : GovernanceActionId := ⟨← native (EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 32 0⟩)), 0⟩
  let voters : List Voter := [.stakePool low, .drep (.key low), .drep (.script high), .committee (.key low), .committee (.script high)]
  let votes ← native (VotingProcedures.ofList (voters.map fun voter => ⟨voter, action, .yes, none⟩))
  let tx ← native (configure tx fun c => { c with votingProcedures := some votes })
  for (voter, index) in voters.zip [4, 3, 2, 1, 0] do
    check ((← native (TransactionIndex.voter tx voter)) == some index) "ledger voter order"
  let tx ← native (configure tx fun c => { c with guards := some [.key low, .script high] })
  for (purpose, tag, index) in [
      (Building.Purpose.spend first.reference, RedeemerTag.spend, 0),
      (.mint high, .mint, 1), (.certificate a, .certifying, 1),
      (.withdrawal script, .reward, 0), (.voter (.drep (.script high)), .voting, 2),
      (.proposal p, .proposing, 1), (.guard (.script high), .guarding, 1)] do
    check ((← native (Building.pointer tx purpose)) == (tag, index)) "builder stable entity pointer"
  reject (Building.pointer tx (.guard (.key low))) "key guard redeemer"
  reject (Building.pointer tx (.spend absent.reference)) "absent builder entity"
  let spend ← native (redeemer .spend 10)
  let mint ← native (redeemer .mint 0)
  let guard ← native (redeemer .guarding 1)
  let tx ← native (install tx (← native (Redeemers.ofList [guard, mint, spend])))
  check ((← native (TransactionIndex.redeemer tx .mint 0)) == some 1) "redeemer rank distinct from purpose index"
  check ((← native (TransactionIndex.redeemer tx .spend 0)).isNone) "absent redeemer"

-- REINDEXING AND DEFERRED PAYLOADS --------------------------------------------

private def preparation : IO Unit := do
  let first ← native (utxo 0)
  let second ← native (utxo 2)
  let extra ← native (utxo 1)
  let tx ← native (transaction [second, first])
  let original ← native redeemer
  let oldBytes := original.toCbor
  let bindings : List SpendingBinding := [⟨second.reference, original⟩, ⟨first.reference, original⟩]
  let ⟨expected, result⟩ ← native (reindexSpending tx bindings)
  check ((result.redeemers.redeemers.map Redeemer.index).Perm [0, 1]) "native map reindex with shared old index"
  check (original.toCbor == oldBytes) "source redeemer untouched"
  reject (reindexSpending tx [⟨extra.reference, original⟩]) "absent binding"
  reject (reindexSpending tx [⟨first.reference, original⟩, ⟨first.reference, original⟩]) "duplicate binding"
  reject (reindexSpending tx [⟨first.reference, ← native (redeemer .mint)⟩]) "wrong binding purpose"
  reject (EIO.ofExcept (checkReindexed expected (← native (Redeemers.ofList [original])))) "wrong reindex observation"
  let empty ← native (reindexSpending tx [])
  check empty.2.redeemers.redeemers.isEmpty "empty association map"
  let changed ← native (transaction [second, extra, first])
  let result ← native (reindexSpending changed [⟨second.reference, original⟩])
  check (result.2.redeemers.identities == [(0, 2)]) "index shifts with inserted earlier input"
  let tags := [RedeemerTag.spend, .mint, .certifying, .reward, .voting, .proposing, .guarding]
  let members ← native (tags.mapM fun tag => redeemer tag 0)
  let draft ← native (install tx (← native (Redeemers.ofList members)))
  let draftBytes := draft.toCbor
  let entries : List Deferred := members.map fun member => ⟨member, fun context => do
    unless context.transaction.toCbor == draftBytes && context.inputs.map UTxO.reference == [first.reference, second.reference] do
      throw (.invalidInput "Callback draft or canonical resolution changed")
    let some index ← TransactionIndex.input context.transaction second.reference
      | throw (.invalidInput "Callback lookup missing input")
    let nested ← reindexSpending context.transaction [⟨second.reference, original⟩]
    unless nested.2.redeemers.identities == [(0, 1)] do throw (.invalidInput "Reentrant map mismatch")
    payload (index.toNat + member.tag.toUInt64.toNat)⟩
  let result ← native (resolve draft [second, extra, first] entries)
  for r in result.redeemers.redeemers do
    check (r.data.toCbor == (← native (payload (1 + r.tag.toUInt64.toNat))).toCbor) "callback payload per purpose"
    check (r.exUnits == ⟨10, 20⟩) "budget preserved"
  check (draft.toCbor == draftBytes) "caller draft unchanged"
  reject (resolve draft [first] entries) "missing resolution"
  reject (resolve draft [first, first, second] entries) "duplicate resolution"
  reject (resolve draft [first, second] [⟨original, fun _ => payload 1⟩, ⟨original, fun _ => payload 2⟩]) "duplicate pointer"
  let changedBudget ← native (original.withExUnits ⟨11, 20⟩)
  reject (EIO.ofExcept (checkPreserved [original] (← native (Redeemers.ofList [changedBudget])))) "changed budget observation"
  let failure : List Deferred := [⟨original, fun _ => payload 1⟩,
    ⟨← native (redeemer .mint 0), fun _ => throw (.unsupported "deferred sentinel")⟩]
  for _ in List.range 25 do
    match ← (resolve draft [first, second] failure).toIO' with
    | .error (.unsupported "deferred sentinel") => pure ()
    | _ => throw (IO.userError "Callback error not preserved")
    let _ ← native (resolve draft [first, second] entries)
  check (draft.toCbor == draftBytes) "failure discards partial native results"
  check (← native (resolve tx [first, second] [])).redeemers.redeemers.isEmpty "empty deferred list"

-- ENTRY POINT ----------------------------------------------------------------

/-- Exercise actual native lookup/map/list calls, validators and callback teardown. -/
def run : IO Unit := do
  positions
  preparation
  IO.println "Native draft indices, spending associations and deferred payload checks passed"

end Tests.RedeemerPreparation
