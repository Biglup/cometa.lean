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

/-! Offline contextual codec, assembly, identity and rejection vectors. -/
namespace Tests.Context
open Cometa

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def pureValue (action : Except Error α) : IO α := IO.ofExcept (action.mapError toString)
private def hex (text : String) : IO ByteArray := pureValue (Hex.toBytes text)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid contextual value accepted: " ++ label))
private def malformed (decode : ByteArray → EIO Error α) (bytes : ByteArray) : IO Unit := do
  for length in [:bytes.size] do
    reject (decode (bytes.extract 0 length)) s!"truncated prefix {length}"
  reject (decode (bytes ++ ⟨#[0]⟩)) "trailing byte"

private def intervals : IO Unit := do
  let vectors : List (BalanceConstraint × String) := [
    (.exact 0, "00"), (.exact 18446744073709551615, "1bffffffffffffffff"),
    (.range (some 0) none, "8200f6"), (.range none (some 10), "82f60a"),
    (.range (some 10) (some 20), "820a14"), (.range (some 20) (some 10), "82140a"),
    (.range (some 0) (some 0), "820000")]
  for (view, text) in vectors do
    let value ← native (AccountBalanceInterval.create view)
    check (Hex.ofBytes value.toCbor == text && value.view == view) "interval native vector"
    check ((← native (AccountBalanceInterval.ofCbor value.toCbor)).view == view) "interval import"
    malformed AccountBalanceInterval.ofCbor value.toCbor
  let range ← native (AccountBalanceInterval.create (.range (some 10) (some 20)))
  check (!range.accepts 9 && range.accepts 10 && range.accepts 19 && !range.accepts 20) "half-open interval"
  let exact ← native (AccountBalanceInterval.create (.exact 10))
  check (!exact.accepts 9 && exact.accepts 10 && !exact.accepts 11) "exact interval"
  reject (AccountBalanceInterval.create (.range none none)) "unbounded interval"
  for text in ["82f6f6", "20", "8100", "83000102", "f6", "8200f5"] do
    reject (AccountBalanceInterval.ofCbor (← hex text)) "invalid interval"
  let nonminimal ← hex "1817"
  check ((← native (AccountBalanceInterval.ofCbor nonminimal)).toCbor == nonminimal) "exact imported interval bytes"

private def workflow : IO Unit := do
  let key ← pureValue (Hash.ofBytes (size := 28) ⟨Array.replicate 28 0⟩)
  let script ← pureValue (Hash.ofBytes (size := 28) ⟨Array.replicate 28 1⟩)
  let reward ← native (RewardAccount.create .testnet (.key key))
  let reward2 ← native (RewardAccount.create .mainnet (.script script))
  let amount ← pureValue (Lovelace.ofNat 123)
  let deposits ← native (DirectDeposits.ofList [⟨reward, amount⟩])
  let accountHex := Hex.ofBytes reward.toBytes
  check (Hex.ofBytes deposits.toCbor == "a1581d" ++ accountHex ++ "187b") "direct deposit vector"
  check (deposits.totalLovelace == 123) "deposit total"
  malformed DirectDeposits.ofCbor deposits.toCbor
  reject (DirectDeposits.ofCbor (← hex "a0")) "imported empty deposits"
  reject (DirectDeposits.ofList []) "empty deposits"
  reject (DirectDeposits.ofList [⟨reward, amount⟩, ⟨reward, amount⟩]) "duplicate deposits"
  reject (DirectDeposits.ofCbor (← hex ("a2581d" ++ accountHex ++ "00581d" ++ accountHex ++ "01"))) "imported duplicate deposits"
  let lower ← native (AccountBalanceInterval.create (.range (some 100) none))
  let exact ← native (AccountBalanceInterval.create (.exact 200))
  let balances ← native (AccountBalanceIntervals.ofList [⟨reward, lower⟩, ⟨reward2, exact⟩])
  check (balances.entries.length == 2) "balance map entries"
  malformed AccountBalanceIntervals.ofCbor balances.toCbor
  reject (AccountBalanceIntervals.ofCbor (← hex "a0")) "imported empty balances"
  reject (AccountBalanceIntervals.ofList []) "empty balance map"
  reject (AccountBalanceIntervals.ofList [⟨reward, lower⟩, ⟨reward, exact⟩]) "duplicate balance account"
  let datum ← native (EncodedPlutusData.ofCbor (← hex "1817"))
  let guards ← native (RequiredGuards.ofList [⟨.key key, none⟩, ⟨.script script, some datum⟩])
  check (guards.entries.length == 2 && guards.entries.any (fun entry => entry.datum.isNone) &&
    guards.entries.any (fun entry => entry.datum.map EncodedPlutusData.toCbor == some datum.toCbor)) "optional guard datum"
  malformed RequiredGuards.ofCbor guards.toCbor
  reject (RequiredGuards.ofList []) "empty required guards"
  reject (RequiredGuards.ofList [⟨.key key, none⟩, ⟨.key key, some datum⟩]) "duplicate guard"
  let oneGuard ← native (RequiredGuards.ofList [⟨.key key, none⟩])
  check (Hex.ofBytes oneGuard.toCbor == "a18200581c" ++ Hex.ofBytes key.bytes ++ "f6") "guard null literal"
  for text in ["a0", "a18200581c" ++ Hex.ofBytes key.bytes ++ "f5"] do
    reject (RequiredGuards.ofCbor (← hex text)) "invalid guard map"
  let invalidReward := "a1581d60" ++ String.ofList (List.replicate 56 '0')
  reject (DirectDeposits.ofCbor (← hex (invalidReward ++ "01"))) "payment address deposit"
  reject (AccountBalanceIntervals.ofCbor (← hex (invalidReward ++ "01"))) "payment address balance"

  let inputs ← native (InputSet.ofList [])
  let zero ← pureValue (Lovelace.ofNat 0)
  let models ← native (CostModels.ofList [])
  let witnesses ← native (WitnessSet.create {})
  let emptyBody ← native (SubTransactionBody.create { inputs, outputs := #[] })
  check (Hex.ofBytes emptyBody.toCbor == "a200d90102800180") "minimal subtransaction body"
  check (emptyBody.id.toHex == "da4603f4488d798af667794ab542f130a4bd1c20c7ed950c4648aaa95d0be4f4") "independent sub-body hash"
  for bytes in ["a3008001800080", "a30080018004d9010280", "a30080018005a0", "a30080018009a0"] do
    reject (SubTransactionBody.ofCbor (← hex bytes)) "duplicate or empty sub-body field"
  reject (TransactionBody.ofCbor (← hex "a40080018002000201")) "duplicate top-level fee"
  let emptyTx ← native (SubTransaction.create emptyBody witnesses models)
  check (Hex.ofBytes emptyTx.toCbor == "83" ++ Hex.ofBytes emptyBody.toCbor ++ "a0f6") "three-element subtransaction frame"
  malformed SubTransaction.ofCbor emptyTx.toCbor
  let indefinite ← hex ("9f" ++ Hex.ofBytes emptyBody.toCbor ++ "a0f6ff")
  check ((← native (SubTransaction.ofCbor indefinite)).toCbor == indefinite) "indefinite native frame"
  for key in [2, 6, 13, 16, 17, 23, 27, 28] do
    -- Non-subtransaction fields must not disappear from a reconstruction view.
    let encodedKey := if key < 24 then Hex.ofBytes ⟨#[key.toUInt8]⟩ else "18" ++ Hex.ofBytes ⟨#[key.toUInt8]⟩
    reject (SubTransactionBody.ofCbor (← hex ("a300800180" ++ encodedKey ++ "00"))) "unsupported sub-body key"
  let certificate ← native (Certificate.create (.stakeRegistration (.key key)))
  let certificates ← native (Certificates.ofList [certificate])
  let policy ← pureValue (PolicyId.ofBytes key.bytes)
  let name ← pureValue (AssetName.ofBytes ByteArray.empty)
  let votes ← native (VotingProcedures.ofList [])
  let proposals ← native (Proposals.ofList [])
  let withdrawals ← native (Withdrawals.ofList [⟨reward, amount⟩])
  let body ← native (SubTransactionBody.create {
    inputs, outputs := #[], invalidBefore := some 10, invalidAfter := some 20,
    network := some .testnet, guards := some [.key key, .script script],
    certificates := some certificates, votingProcedures := some votes, proposals := some proposals,
    withdrawals := some withdrawals, mint := some (Value.ofList [(.native policy name, 1)]),
    referenceInputs := some inputs, treasuryValue := some zero, donation := some zero,
    requiredTopLevelGuards := some guards, directDeposits := some deposits,
    accountBalanceIntervals := some balances })
  malformed SubTransactionBody.ofCbor body.toCbor
  check (body.view.requiredTopLevelGuards.map RequiredGuards.toCbor == some guards.toCbor &&
    body.view.directDeposits.map DirectDeposits.toCbor == some deposits.toCbor &&
    body.view.accountBalanceIntervals.map AccountBalanceIntervals.toCbor == some balances.toCbor) "sub-body contextual snapshots"
  check ((← native (SubTransactionBody.create (← pureValue body.toConfig))).toCbor == body.toCbor) "complete sub-body reconstruction"
  let transaction ← native (SubTransaction.create body witnesses models)
  check ((← native (transaction.replaceWitnesses witnesses models)).toCbor == transaction.toCbor) "replacement identity"
  let collection ← native (SubTransactions.ofList [transaction, emptyTx])
  check (collection.transactions.map SubTransaction.id == [transaction.id, emptyTx.id]) "subtransaction application order"
  malformed SubTransactions.ofCbor collection.toCbor
  reject (SubTransactions.ofList []) "empty subtransactions"
  reject (SubTransactions.ofList [transaction, transaction]) "duplicate body IDs"
  reject (SubTransactions.ofCbor (← hex ("82" ++ Hex.ofBytes transaction.toCbor ++ Hex.ofBytes transaction.toCbor))) "duplicate imported body IDs"
  let top ← native (TransactionBody.create {
    inputs, outputs := #[], fee := zero,
    guards := some [.key key, .script script], subTransactions := some collection,
    requiredTopLevelGuards := some guards, directDeposits := some deposits,
    accountBalanceIntervals := some balances, startingAccountBalanceIntervals := some balances })
  check (!top.hasAdditionalFields && top.view.subTransactions.map (fun value => value.transactions.length) == some 2) "all top-level contextual fields modeled"
  check ((← native (TransactionBody.create (← pureValue top.toConfig))).toCbor == top.toCbor) "complete top-body reconstruction"
  malformed TransactionBody.ofCbor top.toCbor
  let batch ← native (Transaction.ofBody top)
  check ((← native batch.body).toCbor == top.toCbor) "batch body preserved"
  malformed Transaction.ofCbor batch.toCbor
  let placeholder ← native ProtocolParameters.nativeDefaults
  let params ← native (ProtocolParameters.create placeholder)
  reject (Fee.minimum batch [] params) "contextual fee quotation needs whole batch resolution"
  let badHash ← pureValue (Hash.ofBytes (size := 32) ⟨Array.replicate 32 0⟩)
  let committed ← native (SubTransactionBody.create { inputs, outputs := #[], auxiliaryDataHash := some badHash })
  reject (SubTransaction.create committed witnesses models) "missing auxiliary payload"
  let committed ← native (SubTransactionBody.create { inputs, outputs := #[], scriptDataHash := some badHash })
  reject (SubTransaction.create committed witnesses models) "wrong script commitment"
  let datumSet ← native (DatumSet.ofList [datum])
  let dataWitnesses ← native (WitnessSet.create { datums := some datumSet })
  let commitment ← native (dataWitnesses.scriptDataHash models)
  let dataBody ← native (SubTransactionBody.create { inputs, outputs := #[], scriptDataHash := commitment })
  let dataTx ← native (SubTransaction.create dataBody dataWitnesses models)
  malformed SubTransaction.ofCbor dataTx.toCbor
  check (dataTx.witnesses.toCbor == dataWitnesses.toCbor) "subtransaction datum commitment"
  reject (dataTx.replaceWitnesses witnesses models) "replacement commitment mismatch"
  let auxiliary ← native (AuxiliaryData.create {})
  let auxBody ← native (SubTransactionBody.create { inputs, outputs := #[], auxiliaryDataHash := some auxiliary.hash })
  let withAux ← native (SubTransaction.create auxBody witnesses models (some auxiliary))
  malformed SubTransaction.ofCbor withAux.toCbor
  check (withAux.auxiliaryData.map AuxiliaryData.toCbor == some auxiliary.toCbor) "auxiliary assembly"
  reject (SubTransaction.create emptyBody witnesses models (some auxiliary)) "missing auxiliary commitment"
  for _ in [:20] do
    let copied ← native (SubTransactions.ofCbor collection.toCbor)
    check (copied.transactions.length == 2) "repeated ownership"

/-- Run offline contextual native conformance. -/
def run : IO Unit := do
  intervals
  workflow

end Tests.Context
