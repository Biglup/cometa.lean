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

/-! Offline cost inspection of supplied transaction bytes. Every fee price is a
caller input. Uses native default reference-script tiers (25,600 bytes, 6/5).
Unused full-context fields retain constructor placeholders. This program does
not estimate missing witnesses, evaluate scripts, balance, sign or submit. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def decimal (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def rational (text : String) : Except Error NonnegativeRational := do
  let [numerator, denominator] := text.splitOn "/"
    | throw (.invalidInput "Expected a price as numerator/denominator")
  NonnegativeRational.ofFraction (← decimal numerator) (← decimal denominator)

private def feeContext (a b perByte memory steps reference : String) : EIO Error ProtocolParameters := do
  let defaults ← ProtocolParameters.nativeDefaults
  ProtocolParameters.create { defaults with
    minFeeA := ← EIO.ofExcept (decimal a)
    minFeeB := ← EIO.ofExcept (decimal b)
    adaPerUtxoByte := ← EIO.ofExcept (decimal perByte)
    executionCosts := ⟨← EIO.ofExcept (rational memory), ← EIO.ofExcept (rational steps)⟩
    refScriptCostPerByte := ← EIO.ofExcept (rational reference) }

private def loadTransaction (path : String) : IO Transaction := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  (Transaction.ofHex source).toIO (IO.userError ∘ toString)

private def loadReference (path : String) : IO UTxO := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  let bytes ← IO.ofExcept ((Hex.toBytes source).mapError toString)
  (UTxO.ofCbor bytes).toIO (IO.userError ∘ toString)

private def inspect (transaction : Transaction) (references : List UTxO)
    (parameters : ProtocolParameters) : EIO Error (UInt64 × Lovelace × Lovelace × List (Nat × Nat)) := do
  let body ← transaction.body
  let minimum ← Fee.minimum transaction references parameters
  let outputs ← body.view.outputs.toList.mapM fun output => do
    let minimum ← Fee.minimumAda output parameters.view.adaPerUtxoByte
    return ((output.value.val.quantity .ada).toNat, minimum.value)
  return (← Fee.transactionSize transaction, body.view.fee, minimum, outputs)

-- ENTRY POINT ----------------------------------------------------------------

/-- Inspect native minimum costs for actual transaction bytes and exact reference resolution. -/
def main (args : List String) : IO UInt32 := do
  let transactionFile :: a :: b :: perByte :: memory :: steps :: reference :: referenceFiles := args
    | IO.eprintln "Usage: inspectTransactionCosts TX MIN_FEE_A MIN_FEE_B ADA_PER_BYTE MEMORY_N/D STEPS_N/D REF_N/D [REFERENCE_UTXO ...]"; return 1
  try
    let transaction ← loadTransaction transactionFile
    let resolved ← referenceFiles.mapM loadReference
    let parameters ← (feeContext a b perByte memory steps reference).toIO (IO.userError ∘ toString)
    let (size, paid, minimum, outputs) ← (inspect transaction resolved parameters).toIO (IO.userError ∘ toString)
    IO.println s!"Serialized bytes: {size}; declared fee: {paid.value}; native minimum: {minimum.value} lovelace"
    IO.println s!"Declared fee covers current bytes and budgets: {decide (paid.value ≥ minimum.value)}"
    for ((amount, required), index) in outputs.zipIdx do
      IO.println s!"Output {index}: {amount} lovelace; native minimum {required}; sufficient: {decide (amount ≥ required)}"
    IO.println "Offline cost inspection only; missing witnesses and ledger validity are not checked."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
