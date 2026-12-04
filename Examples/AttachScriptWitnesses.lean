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

/-! Attach native/Plutus script envelopes from files to an existing transaction.
The binding checks body/payload preservation and the observed script-hash union.
This program does not evaluate scripts, compute script-data commitments, obtain
signatures, balance or submit the transaction.
-/

open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def attach (transactionHex : String) (scriptSources : List String) : EIO Error Transaction := do
  let transaction ← Transaction.ofHex transactionHex
  let scripts ← scriptSources.mapM fun source => do
    let bytes ← EIO.ofExcept (Hex.toBytes source)
    Script.ofCbor bytes
  transaction.addScriptWitnesses scripts

-- ENTRY POINT ----------------------------------------------------------------

/-- Read transaction and script-envelope files, with one file/domain error boundary. -/
def main (args : List String) : IO UInt32 := do
  let transactionFile :: scriptFiles := args
    | IO.eprintln "Usage: attachScriptWitnesses TRANSACTION_HEX_FILE SCRIPT_HEX_FILE..."; return 1
  if scriptFiles.isEmpty then
    IO.eprintln "Supply at least one script-envelope file"
    return 1

  try
    let transactionSource ← IO.FS.readFile transactionFile
    let scriptSources ← scriptFiles.mapM fun (file : String) => do
      return (← IO.FS.readFile file).trimAscii.toString
    let transaction ← (attach transactionSource.trimAscii.toString scriptSources).toIO (IO.userError ∘ toString)
    let witnesses ← transaction.scriptWitnesses.toIO (IO.userError ∘ toString)

    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Script witnesses: {witnesses.scripts.length}"
    for script in witnesses.scripts do
      IO.println s!"Script hash: {script.hash}"
    IO.println s!"Transaction CBOR: {transaction.toHex}"
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
