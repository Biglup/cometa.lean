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

/-! Offline batch construction with a deposit subtransaction and separate fee
input. Amounts and starting balance are caller assertions. The unsigned result
requires contextual-era validation, fee calculation, and authorization. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def coin (text : String) : Except Error Lovelace := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned lovelace amount")
  Lovelace.ofNat value

private def change (utxo : UTxO) (amount : Lovelace) : EIO Error Output := do
  let remaining := utxo.output.value.val.difference (Value.lovelace amount.value)
  let _ ← EIO.ofExcept remaining.checkOutput
  Output.create utxo.output.address remaining

private def assemble (feeSource depositSource rewardText depositText feeText balanceText : String) :
    EIO Error (Transaction × TransactionId) := do
  let feeUtxo ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes feeSource))
  let depositUtxo ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes depositSource))
  let account ← RewardAccount.ofString rewardText
  let deposit ← EIO.ofExcept (coin depositText)
  let fee ← EIO.ofExcept (coin feeText)
  let starting ← EIO.ofExcept (coin balanceText)
  let feeInputs ← InputSet.ofList [feeUtxo.reference]
  let depositInputs ← InputSet.ofList [depositUtxo.reference]
  let _ ← EIO.ofExcept (feeInputs.checkDisjoint depositInputs)

  let requirements ← RequiredGuards.ofList [⟨account.credential, none⟩]
  let deposits ← DirectDeposits.ofList [⟨account, deposit⟩]
  let interval ← AccountBalanceInterval.create (.exact starting.value.toUInt64)
  let startingBalances ← AccountBalanceIntervals.ofList [⟨account, interval⟩]
  let subBody ← SubTransactionBody.create {
    inputs := depositInputs, outputs := #[← change depositUtxo deposit],
    requiredTopLevelGuards := some requirements, directDeposits := some deposits }
  let witnesses ← WitnessSet.create {}
  let models ← CostModels.ofList []
  let subtransaction ← SubTransaction.create subBody witnesses models
  let subtransactions ← SubTransactions.ofList [subtransaction]
  let body ← TransactionBody.create {
    inputs := feeInputs, outputs := #[← change feeUtxo fee], fee,
    guards := some [account.credential], subTransactions := some subtransactions,
    startingAccountBalanceIntervals := some startingBalances }
  return (← Transaction.ofBody body, subtransaction.id)

-- ENTRY POINT ----------------------------------------------------------------

/-- Construct an unsigned contextual batch from two distinct public input UTxOs. -/
def main (args : List String) : IO UInt32 := do
  let [feeInput, depositInput, reward, deposit, fee, balance] := args
    | IO.eprintln "Usage: buildContextualTransaction FEE_UTXO DEPOSIT_UTXO REWARD_ACCOUNT DEPOSIT FEE STARTING_BALANCE"; return 1
  try
    let feeSource := (← IO.FS.readFile feeInput).trimAscii.toString
    let depositSource := (← IO.FS.readFile depositInput).trimAscii.toString
    let (transaction, subId) ← (assemble feeSource depositSource reward deposit fee balance)
      |>.toIO (IO.userError ∘ toString)
    IO.println s!"Subtransaction ID: {subId}"
    IO.println s!"Batch ID: {transaction.id}"
    IO.println s!"Unsigned transaction CBOR: {transaction.toHex}"
    IO.println "Offline construction only; balances, fees, authorization and era acceptance remain unchecked."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
