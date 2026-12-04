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

/-! Offline Plutus witness assembly from supplied UTxO, script, datum, redeemer
and cost-model files. Uses explicit fee and budgets, computes the native commitment
before constructing the body, then assembles through the checked complete API.
It does not evaluate scripts, select collateral, check input authority, balance
minimum fees, sign or submit. Fixtures are synthetic serialization examples.
-/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def decimal (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected an unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  pure value.toUInt64

private def assemble (sources : List String) (recipientText feeText memoryText stepsText : String) :
    EIO Error Transaction := do
  let [utxoHex, scriptHex, datumHex, redeemerHex, modelsHex] := sources
    | throw (.invalidInput "Expected five source files")
  let utxo ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes utxoHex))
  let script ← Script.ofCbor (← EIO.ofExcept (Hex.toBytes scriptHex))
  let .plutus version _ := script.view | throw (.invalidInput "Expected a Plutus script envelope")
  let datum ← EncodedPlutusData.ofCbor (← EIO.ofExcept (Hex.toBytes datumHex))
  let data ← EncodedPlutusData.ofCbor (← EIO.ofExcept (Hex.toBytes redeemerHex))
  let protocolModels ← CostModels.ofCbor (← EIO.ofExcept (Hex.toBytes modelsHex))
  let models ← protocolModels.select [version]
  let budget := ExUnits.mk (← EIO.ofExcept (decimal memoryText)) (← EIO.ofExcept (decimal stepsText))
  -- One spending input has purpose index zero. Additional inputs require native
  -- canonical ordering and contextual index selection before constructing pointers.
  let redeemer ← Redeemer.create .spend 0 data budget
  let datums ← DatumSet.ofList [datum]
  let redeemers ← Redeemers.ofList [redeemer]
  let witnesses ← WitnessSet.create {
    scripts := [script], datums := some datums, redeemers := some redeemers }
  let commitment ← witnesses.scriptDataHash models

  let recipient ← Address.ofString recipientText
  let fee ← EIO.ofExcept (Lovelace.ofNat (← EIO.ofExcept (decimal feeText)).toNat)
  let remaining := utxo.output.value.val.difference (Value.lovelace fee.value)
  let _ ← EIO.ofExcept remaining.checkOutput
  let output ← Output.create recipient remaining
  let inputs ← InputSet.ofList [utxo.reference]
  let body ← TransactionBody.create {
    inputs, outputs := #[output], fee, scriptDataHash := commitment }
  Transaction.withWitnesses body witnesses models

-- ENTRY POINT ----------------------------------------------------------------

/-- Read all public input files and report file/domain/native failures once. -/
def main (args : List String) : IO UInt32 := do
  let [utxo, script, datum, redeemer, models, recipient, fee, memory, steps] := args
    | IO.eprintln "Usage: buildPlutusTransaction UTXO SCRIPT DATUM REDEEMER COST_MODELS RECIPIENT FEE MEMORY STEPS"; return 1
  try
    let sources ← [utxo, script, datum, redeemer, models].mapM fun (file : String) => do
      return (← IO.FS.readFile file).trimAscii.toString
    let transaction ← (assemble sources recipient fee memory steps).toIO (IO.userError ∘ toString)
    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Unsigned transaction CBOR: {transaction.toHex}"
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
