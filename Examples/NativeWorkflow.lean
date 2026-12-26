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

/-! Offline native primitive workflow: parameterize a script, construct its address
and reference output, commit historical auxiliary data and choose a block envelope.
The synthetic transaction is unsigned and unfunded; it is never submitted. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------
private def parameterizedScript : EIO Error Script := do
  let script ← Script.ofPlutus .v3 (← EIO.ofExcept (Hex.toBytes "450100002499"))
  script.applyParameters [← EncodedPlutusData.ofData (.integer 0)]

private def assemble (script : Script) : EIO Error (Address × Transaction) := do
  let destination ← Address.create (.enterprise .testnet (.script script.hash))
  let output ← Output.create destination (Value.lovelace 2000000) .none (some script)
  let metadata ← Metadata.ofList [⟨674,.text "Offline native workflow"⟩]
  let auxiliary ← (← AuxiliaryData.create { metadata := some metadata, nativeScripts := some [] }).withEncoding .shelleyMA
  let body ← TransactionBody.create {
    inputs := ← InputSet.ofList [], outputs := #[output], fee := ← EIO.ofExcept (Lovelace.ofNat 0),
    auxiliaryDataHash := some auxiliary.hash }
  let transaction ← Transaction.withAuxiliaryData body auxiliary
  return (destination, ← transaction.withFrame .block)

-- ENTRY POINT ----------------------------------------------------------------
/-- Build one complete native-codec demonstration with one application error boundary. -/
def main : IO UInt32 := do
  try
    let script ← parameterizedScript.toIO (IO.userError ∘ toString)
    let (address, transaction) ← (assemble script).toIO (IO.userError ∘ toString)
    IO.println s!"Parameterized script hash: {script.hash}"
    IO.println s!"Script destination: {address}"
    IO.println s!"Block-frame transaction ID: {transaction.id}"
    IO.println transaction.toHex
    IO.println "Synthetic unsigned, unfunded transaction. No script execution or submission occurred."
    return 0
  catch error => IO.eprintln s!"{error}"; return 1
