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

/-! Offline native input selection and unsigned payment construction. Protocol
price/size, seed and fee are explicit caller inputs; no provider or wallet is used. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def unsigned (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def assemble (paymentText changeText amountText feeText priceText sizeText seedText : String)
    (sources : List String) : EIO Error (Transaction × Nat × Nat) := do
  let recipient ← Address.ofString paymentText
  let changeAddress ← Address.ofString changeText
  let amount ← EIO.ofExcept (unsigned amountText)
  let fee ← EIO.ofExcept (Lovelace.ofNat (← EIO.ofExcept (unsigned feeText)).toNat)
  let price ← EIO.ofExcept (unsigned priceText)
  let size ← EIO.ofExcept (unsigned sizeText)
  let seed ← EIO.ofExcept (unsigned seedText)
  let available ← sources.mapM fun source => do UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes source))
  let defaults ← ProtocolParameters.nativeDefaults
  let parameters ← ProtocolParameters.create { defaults with adaPerUtxoByte := price, maxValueSize := size }
  let payment ← Output.create recipient (Value.lovelace amount.toNat)
  let minimum ← Fee.minimumAda payment price
  if amount.toNat < minimum.value then throw (.invalidInput "Payment is below its native minimum ADA")

  let request : CoinSelection.Request := {
    available, target := payment.value.val + Value.lovelace fee.value,
    changeAddress, parameters, outputsToCover := some [payment] }
  let selector := CoinSelector.randomImproveWithOptions seed .minimal
  let checked ← selector.select request
  let inputs ← InputSet.ofList (checked.result.selected.map UTxO.reference)
  let body ← TransactionBody.create {
    inputs, outputs := #[payment] ++ checked.result.change.toArray, fee }
  return (← Transaction.ofBody body, checked.result.selected.length, checked.result.change.length)

-- ENTRY POINT ----------------------------------------------------------------

/-- Select inputs with a reproducible native seed and print an unsigned payment. -/
def main (args : List String) : IO UInt32 := do
  let payment :: change :: amount :: fee :: price :: size :: seed :: files := args
    | IO.eprintln "Usage: selectTransactionInputs PAYMENT_ADDRESS CHANGE_ADDRESS PAYMENT FEE COINS_PER_BYTE MAX_VALUE_SIZE SEED UTXO..."; return 1
  if files.isEmpty then
    IO.eprintln "At least one input UTxO file is required"
    return 1
  try
    let sources ← files.mapM fun file => return (← IO.FS.readFile (System.FilePath.mk file)).trimAscii.toString
    let (transaction, selected, changeCount) ← (assemble payment change amount fee price size seed sources)
      |>.toIO (IO.userError ∘ toString)
    IO.println s!"Selected inputs: {selected}; change outputs: {changeCount}"
    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Unsigned transaction CBOR: {transaction.toHex}"
    IO.println "Offline selection only; fee sufficiency, input availability, authorization and ledger acceptance remain unchecked."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
