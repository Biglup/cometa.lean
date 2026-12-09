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

/-! Offline demonstration of spending associations, native draft lookups and
native deferred payload resolution. Uses a demonstration payload schema, not an
application's validator contract. Rebuilds an unsigned transaction commitment;
does not evaluate, balance, sign or submit. -/
open Cometa
open Cometa.RedeemerPreparation

-- APPLICATION STEPS ----------------------------------------------------------

private def loadBytes (path : String) : IO ByteArray := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  IO.ofExcept ((Hex.toBytes source).mapError toString)

private def prepare (tx : Transaction) (models : CostModels) (inputs : List UTxO) : EIO Error Transaction := do
  let body ← tx.body
  let witnesses ← tx.witnesses
  unless witnesses.keys.isNone && witnesses.bootstrap.isNone do
    throw (.invalidInput "Preparation example requires an unsigned transaction")
  for sub in (body.view.subTransactions.map SubTransactions.transactions).getD [] do
    unless sub.witnesses.keys.isNone && sub.witnesses.bootstrap.isNone do
      throw (.invalidInput "Preparation example requires unsigned subtransactions")
  let some original := witnesses.redeemers
    | throw (.invalidInput "Draft must already contain redeemer placeholders")
  let bindings ← (original.redeemers.filter fun r => r.tag == .spend).mapM fun r => do
    let some reference := body.view.inputs.references[r.index.toNat]?
      | throw (.invalidInput "Original spending pointer is outside the draft inputs")
    return SpendingBinding.mk reference r
  let indexed ← reindexSpending tx bindings
  let placeholders := indexed.2.redeemers.redeemers ++ original.redeemers.filter (fun r => r.tag != .spend)
  let entries : List Deferred := placeholders.map fun r => ⟨r, fun draft => do
    let some rank ← TransactionIndex.redeemer draft.transaction r.tag r.index
      | throw (.invalidInput "Placeholder missing from draft witness set")
    let fee := (← draft.transaction.body).view.fee.value
    EncodedPlutusData.ofData (.list [.integer fee, .integer rank.toNat, .integer draft.inputs.length])⟩
  let prepared ← resolve tx inputs entries
  let replacement ← witnesses.withRedeemers prepared.redeemers
  let config ← EIO.ofExcept body.toConfig
  let updated ← TransactionBody.create { config with scriptDataHash := ← replacement.scriptDataHash models }
  Transaction.withWitnesses updated replacement models (← tx.auxiliaryData) tx.scriptValidity

-- ENTRY POINT ----------------------------------------------------------------

/-- Run explicit native preparation and emit unsigned bytes with a fresh commitment. -/
def main (args : List String) : IO UInt32 := do
  let transactionFile :: modelsFile :: inputFiles := args
    | IO.eprintln "Usage: prepareRedeemers TX COST_MODELS [SPENDING_UTXO ...]"; return 1
  try
    let tx ← (Transaction.ofCbor (← loadBytes transactionFile)).toIO (IO.userError ∘ toString)
    let models ← (CostModels.ofCbor (← loadBytes modelsFile)).toIO (IO.userError ∘ toString)
    let inputs ← inputFiles.mapM fun file => do (UTxO.ofCbor (← loadBytes file)).toIO (IO.userError ∘ toString)
    let updated ← (prepare tx models inputs).toIO (IO.userError ∘ toString)
    IO.println s!"Original ID: {tx.id}; prepared ID: {updated.id}"
    IO.println (Hex.ofBytes updated.toCbor)
    IO.println "Demo payload is [fee, redeemer rank, spending-input count]. Re-evaluate and rebalance before signing."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
