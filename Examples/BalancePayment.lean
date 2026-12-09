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

/-! Offline native fee/change balancing of an unsigned payment. Every relevant
fee/size price is explicit; unused protocol defaults are placeholders. Supplied
UTxOs are caller assertions. No wallet, provider, signing or submission is used. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def unsigned (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def assemble (recipient change amount a b perByte maxValue maxTx foreign : String)
    (sources : List String) : EIO Error (Transaction × Nat × UInt64 × Nat) := do
  let recipient ← Address.ofString recipient
  let changeAddress ← Address.ofString change
  let amount ← EIO.ofExcept (unsigned amount)
  let available ← sources.mapM fun source => do UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes source))
  let defaults ← ProtocolParameters.nativeDefaults
  let parameters ← ProtocolParameters.create { defaults with
    minFeeA := ← EIO.ofExcept (unsigned a), minFeeB := ← EIO.ofExcept (unsigned b),
    adaPerUtxoByte := ← EIO.ofExcept (unsigned perByte), maxValueSize := ← EIO.ofExcept (unsigned maxValue),
    maxTxSize := ← EIO.ofExcept (unsigned maxTx) }
  let body ← TransactionBody.create {
    inputs := ← InputSet.ofList [], outputs := #[← Output.create recipient (Value.lovelace amount.toNat)],
    fee := ← EIO.ofExcept (Lovelace.ofNat 0) }
  let request : Balancing.Request := {
    transaction := ← Transaction.ofBody body, available, changeAddress, parameters,
    foreignSignatures := ← EIO.ofExcept (unsigned foreign) }
  let result ← Balancing.balance request
  return (result.transaction, result.after.fee, result.iterations, result.after.inputs.length)

-- ENTRY POINT ----------------------------------------------------------------

/-- Balance a payment with the actual native fee loop and print checked unsigned bytes. -/
def main (args : List String) : IO UInt32 := do
  let recipient :: change :: amount :: a :: b :: perByte :: maxValue :: maxTx :: foreign :: files := args
    | IO.eprintln "Usage: balancePayment RECIPIENT CHANGE AMOUNT MIN_FEE_A MIN_FEE_B ADA_PER_BYTE MAX_VALUE_SIZE MAX_TX_SIZE EXTRA_SIGNATURES UTXO..."; return 1
  try
    let sources ← files.mapM fun file => return (← IO.FS.readFile (System.FilePath.mk file)).trimAscii.toString
    let (tx, fee, iterations, inputs) ← (assemble recipient change amount a b perByte maxValue maxTx foreign sources)
      |>.toIO (IO.userError ∘ toString)
    IO.println s!"Native iterations: {iterations}; selected inputs: {inputs}; fee: {fee} lovelace"
    IO.println s!"Unsigned transaction ID: {tx.id}"
    IO.println tx.toHex
    IO.println "Conservation and requested outputs checked. Review witness estimates and input freshness before signing; nothing was submitted."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
