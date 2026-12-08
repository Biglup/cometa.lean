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

/-! Offline top-level evaluation and explicit unsigned budget/commitment update.
All protocol/time/budget context is supplied by the caller. No provider is queried. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def unsigned (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def evaluate (transactionText modelsText protocol zeroTime zeroSlot slotLength maxMemory maxSteps : String)
    (inputs : List String) : EIO Error (Transaction × Nat × Nat) := do
  let transaction ← Transaction.ofHex transactionText
  let models ← CostModels.ofCbor (← EIO.ofExcept (Hex.toBytes modelsText))
  let resolvedInputs ← inputs.mapM fun text => do UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes text))
  let request : Evaluation.Request := {
    transaction, resolvedInputs, costModels := models,
    protocolMajor := ← EIO.ofExcept (unsigned protocol),
    slots := ⟨← EIO.ofExcept (unsigned zeroTime), ← EIO.ofExcept (unsigned zeroSlot),
      ← EIO.ofExcept (unsigned slotLength)⟩,
    maximumExUnits := ⟨← EIO.ofExcept (unsigned maxMemory), ← EIO.ofExcept (unsigned maxSteps)⟩ }
  let result ← TxEvaluator.native.evaluate request
  let updated ← result.applyBudgets models
  let total := Evaluation.totals result.redeemers
  return (updated, total.1, total.2)

-- ENTRY POINT ----------------------------------------------------------------

/-- Evaluate an unsigned transaction using explicit models and print updated CBOR. -/
def main (args : List String) : IO UInt32 := do
  let transaction :: models :: protocol :: zeroTime :: zeroSlot :: slotLength :: maxMemory :: maxSteps :: inputs := args
    | IO.eprintln "Usage: evaluateTransaction TX_FILE MODELS_FILE PROTOCOL_MAJOR ZERO_TIME_MS ZERO_SLOT SLOT_LENGTH_MS MAX_MEMORY MAX_STEPS UTXO_FILES..."; return 1
  try
    let transactionText := (← IO.FS.readFile transaction).trimAscii.toString
    let modelsText := (← IO.FS.readFile models).trimAscii.toString
    let inputTexts ← inputs.mapM fun file => return (← IO.FS.readFile (System.FilePath.mk file)).trimAscii.toString
    let (updated, memory, steps) ← (evaluate transactionText modelsText protocol zeroTime zeroSlot slotLength
      maxMemory maxSteps inputTexts).toIO (IO.userError ∘ toString)
    IO.println s!"Top-level execution memory: {memory}; CPU steps: {steps}"
    IO.println s!"Updated transaction ID: {updated.id}"
    IO.println s!"Unsigned transaction CBOR: {updated.toHex}"
    IO.println "Budgets and script-data hash updated. Recheck fees, balance and script outcomes before signing; nothing was submitted."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
