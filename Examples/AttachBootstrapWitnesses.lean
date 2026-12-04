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

/-! Verify and attach external bootstrap witnesses to an existing transaction.
The complete merge rejects conflicts; replacement checks the existing script-data
commitment using supplied selected cost models. A changed commitment fails rather
than rewriting a signed body. Address association and completeness remain external.
-/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def attach (transactionHex bootstrapHex modelsHex : String) : EIO Error Transaction := do
  let transaction ← Transaction.ofHex transactionHex
  let bootstrap ← BootstrapWitnessSet.ofCbor (← EIO.ofExcept (Hex.toBytes bootstrapHex))
  let models ← CostModels.ofCbor (← EIO.ofExcept (Hex.toBytes modelsHex))
  let additions ← WitnessSet.create { bootstrap := some bootstrap }
  let current ← transaction.witnesses
  let merged ← current.merge additions
  unless ← merged.verifySignatures transaction.id do
    throw (.invalidInput "A supplied signature does not verify against this body")
  transaction.replaceWitnesses merged models

-- ENTRY POINT ----------------------------------------------------------------

/-- Read public transaction/bootstrap/model files and handle errors once. -/
def main (args : List String) : IO UInt32 := do
  let [transactionFile, bootstrapFile, modelsFile] := args
    | IO.eprintln "Usage: attachBootstrapWitnesses TRANSACTION BOOTSTRAP_SET SELECTED_COST_MODELS"; return 1
  try
    let transactionSource ← IO.FS.readFile transactionFile
    let bootstrapSource ← IO.FS.readFile bootstrapFile
    let modelsSource ← IO.FS.readFile modelsFile
    let transaction ← (attach transactionSource.trimAscii.toString bootstrapSource.trimAscii.toString
      modelsSource.trimAscii.toString).toIO (IO.userError ∘ toString)
    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Transaction CBOR: {transaction.toHex}"
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
