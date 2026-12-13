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

/-! Offline whole-batch cost inspection with complete spending/reference resolution.
Prices and tiers are explicit caller inputs; unused parameters are placeholders.
No evaluation, witness estimation, balancing, signing or submission occurs. -/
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

private def feeContext (a b stride multiplier memory steps reference : String) : EIO Error ProtocolParameters := do
  let defaults ← ProtocolParameters.nativeDefaults
  ProtocolParameters.create { defaults with
    minFeeA := ← EIO.ofExcept (decimal a)
    minFeeB := ← EIO.ofExcept (decimal b)
    refScriptCostStride := ← EIO.ofExcept (decimal stride)
    refScriptCostMultiplier := some (← EIO.ofExcept (rational multiplier))
    executionCosts := ⟨← EIO.ofExcept (rational memory), ← EIO.ofExcept (rational steps)⟩
    refScriptCostPerByte := ← EIO.ofExcept (rational reference) }

private def loadTransaction (path : String) : IO Transaction := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  (Transaction.ofHex source).toIO (IO.userError ∘ toString)

private def loadReference (path : String) : IO UTxO := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  let bytes ← IO.ofExcept ((Hex.toBytes source).mapError toString)
  (UTxO.ofCbor bytes).toIO (IO.userError ∘ toString)

-- ENTRY POINT ----------------------------------------------------------------

/-- Inspect native whole-batch fee components with complete input resolution. -/
def main (args : List String) : IO UInt32 := do
  let transactionFile :: a :: b :: stride :: multiplier :: memory :: steps :: reference :: referenceFiles := args
    | IO.eprintln "Usage: inspectBatchCosts TX MIN_FEE_A MIN_FEE_B STRIDE MULTIPLIER_N/D MEMORY_N/D STEPS_N/D REF_N/D [RESOLVED_UTXO ...]"; return 1
  try
    let transaction ← loadTransaction transactionFile
    let resolved ← referenceFiles.mapM loadReference
    let parameters ← (feeContext a b stride multiplier memory steps reference).toIO (IO.userError ∘ toString)
    let quote ← (Fee.batchQuote transaction resolved parameters).toIO (IO.userError ∘ toString)
    IO.println s!"Linear: {quote.linear.value}; execution: {quote.execution.value}; reference: {quote.reference.value}; total: {quote.total.value} lovelace"
    IO.println s!"Charged UTxO occurrences: {quote.priced.length}; script bytes: {quote.referenceBytes}"
    IO.println s!"Declared budget: memory {quote.exUnits.memory}, steps {quote.exUnits.steps}"
    IO.println "Offline cost inspection only; missing witnesses and ledger validity are not checked."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
