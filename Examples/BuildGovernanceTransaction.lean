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

/-! Offline registration/delegation and voting with explicit deposit and fee.
The supplied UTxO and governance identities are caller assertions. No balancing,
authority, governance-state, signing or submission check is implied. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def decimal (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected an unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def assemble (utxoHex credentialHex actionHex indexText depositText feeText : String) :
    EIO Error (Transaction × UInt64 × UInt64) := do
  let utxo ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes utxoHex))
  let credential := Credential.key (← EIO.ofExcept (Hash.ofHex credentialHex))
  let action : GovernanceActionId := ⟨← EIO.ofExcept (Hash.ofHex actionHex),
    ← EIO.ofExcept (decimal indexText)⟩
  let deposit ← EIO.ofExcept (decimal depositText)
  let fee ← EIO.ofExcept (Lovelace.ofNat (← EIO.ofExcept (decimal feeText)).toNat)
  let certificate ← Certificate.create (.voteRegistrationDelegation credential deposit (.credential credential))
  let certificates ← Certificates.ofList [certificate]
  let voter := Voter.drep credential
  let votes ← VotingProcedures.ofList [{ voter, action, vote := .yes }]

  let remaining := utxo.output.value.val.difference (Value.lovelace (fee.value + deposit.toNat))
  let _ ← EIO.ofExcept remaining.checkOutput
  let output ← Output.create utxo.output.address remaining
  let inputs ← InputSet.ofList [utxo.reference]
  let body ← TransactionBody.create {
    inputs, outputs := #[output], fee := fee,
    certificates := some certificates, votingProcedures := some votes }
  let transaction ← Transaction.ofBody body
  return (transaction, ← transaction.certificateIndex certificate, ← transaction.voteIndex voter)

-- ENTRY POINT ----------------------------------------------------------------

/-- Read a public UTxO file and assemble the complete unsigned governance transaction. -/
def main (args : List String) : IO UInt32 := do
  let [utxo, credential, action, index, deposit, fee] := args
    | IO.eprintln "Usage: buildGovernanceTransaction UTXO CREDENTIAL_HASH ACTION_TX_HASH ACTION_INDEX DEPOSIT FEE"; return 1
  try
    let source := (← IO.FS.readFile utxo).trimAscii.toString
    let (transaction, certificateIndex, voterIndex) ←
      (assemble source credential action index deposit fee).toIO (IO.userError ∘ toString)
    IO.println s!"Certificate purpose index: {certificateIndex}; voter purpose index: {voterIndex}"
    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Unsigned transaction CBOR: {transaction.toHex}"
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
