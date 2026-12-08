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

/-! Resolve a transaction's whole-batch spending/reference context through a
replaceable native-adapted provider backed by explicitly supplied local snapshots.
No service is queried, transaction submitted or chain availability asserted. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def requiredInputs (transaction : Transaction) : EIO Error InputSet := do
  let body ← transaction.body
  let subs := (body.view.subTransactions.map SubTransactions.transactions).getD []
  let references := body.view.inputs.references ++
    (body.view.referenceInputs.map InputSet.references).getD [] ++
    subs.flatMap (fun sub => sub.body.view.inputs.references ++
      (sub.body.view.referenceInputs.map InputSet.references).getD [])
  InputSet.ofList references.eraseDups

private def resolve (magicText transactionText : String) (sources : List String) :
    EIO Error (TransactionId × Nat × Nat) := do
  let some magic := magicText.toNat? | throw (.invalidInput "Expected unsigned network magic")
  if magic > 4294967295 then throw (.invalidInput "Network magic exceeds UInt32")
  let transaction ← Transaction.ofHex transactionText
  let available ← sources.mapM fun source => do UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes source))
  unless (available.map UTxO.reference).Nodup do throw (.invalidInput "Duplicate snapshot input reference")
  let backend : Provider := {
    name := "Local UTxO snapshots", networkMagic := magic.toUInt32,
    resolveUnspentOutputsRaw := some fun inputs => pure (available.filter fun item =>
      inputs.references.contains item.reference) }
  let provider ← backend.throughNative
  let required ← requiredInputs transaction
  let resolved ← provider.resolveAll required
  let lovelace := (resolved.items.map fun item => (item.output.value.val.quantity .ada).toNat).sum
  return (transaction.id, resolved.items.length, lovelace)

-- ENTRY POINT ----------------------------------------------------------------

/-- Print complete local input resolution through the actual native provider interface. -/
def main (args : List String) : IO UInt32 := do
  let magic :: transactionFile :: files := args
    | IO.eprintln "Usage: resolveTransactionContext NETWORK_MAGIC TX_FILE UTXO_FILES..."; return 1
  try
    let transaction := (← IO.FS.readFile transactionFile).trimAscii.toString
    let sources ← files.mapM fun file => return (← IO.FS.readFile (System.FilePath.mk file)).trimAscii.toString
    let (id, count, lovelace) ← (resolve magic transaction sources).toIO (IO.userError ∘ toString)
    IO.println s!"Transaction ID: {id}"
    IO.println s!"Resolved spending/reference inputs: {count}; observed lovelace: {lovelace}"
    IO.println "Local snapshots only. Chain availability, freshness, batch accounting and ledger acceptance remain unchecked; nothing was submitted."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
