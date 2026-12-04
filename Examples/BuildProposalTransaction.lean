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

/-! Offline protocol-parameter proposal with explicit deposit and fee. All
protocol values and the input UTxO are caller assertions. The result is unsigned;
this example does not check era activation, governance state or ledger balance. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def decimal (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def assemble (source rewardText url hashText maxSizeText depositText feeText : String) :
    EIO Error (Transaction × UInt64) := do
  let utxo ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes source))
  let reward ← RewardAccount.ofString rewardText
  let anchor ← Anchor.create url (← EIO.ofExcept (Hash.ofHex hashText))
  let maxSize ← EIO.ofExcept (decimal maxSizeText)
  let deposit ← EIO.ofExcept (decimal depositText)
  let fee ← EIO.ofExcept (Lovelace.ofNat (← EIO.ofExcept (decimal feeText)).toNat)

  let update ← ProtocolUpdate.create { maxTxSize := some maxSize }
  let proposal ← Proposal.create deposit reward (.parameterChange update none none) anchor
  let proposals ← Proposals.ofList [proposal]
  let remaining := utxo.output.value.val.difference (Value.lovelace (fee.value + deposit.toNat))
  let _ ← EIO.ofExcept remaining.checkOutput
  let output ← Output.create utxo.output.address remaining
  let inputs ← InputSet.ofList [utxo.reference]
  let body ← TransactionBody.create { inputs, outputs := #[output], fee, proposals := some proposals }
  let transaction ← Transaction.ofBody body
  return (transaction, ← transaction.proposalIndex proposal)

-- ENTRY POINT ----------------------------------------------------------------

/-- Assemble a parameter-change proposal from public inputs and print unsigned CBOR. -/
def main (args : List String) : IO UInt32 := do
  let [utxo, reward, url, hash, maxSize, deposit, fee] := args
    | IO.eprintln "Usage: buildProposalTransaction UTXO REWARD_ACCOUNT ANCHOR_URL ANCHOR_HASH MAX_TX_SIZE DEPOSIT FEE"; return 1
  try
    let source := (← IO.FS.readFile utxo).trimAscii.toString
    let (transaction, index) ← (assemble source reward url hash maxSize deposit fee).toIO (IO.userError ∘ toString)
    IO.println s!"Proposal purpose index: {index}"
    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Unsigned transaction CBOR: {transaction.toHex}"
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
