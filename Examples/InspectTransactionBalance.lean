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

/-! Offline batch accounting with explicit deposit prices and resolved spending
inputs. Other protocol defaults are unused placeholders. This does not balance,
sign or submit a transaction, or establish ledger acceptance. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def decimal (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def parameters (key pool : String) : EIO Error ProtocolParameters := do
  let defaults ← ProtocolParameters.nativeDefaults
  ProtocolParameters.create { defaults with
    keyDeposit := ← EIO.ofExcept (decimal key)
    poolDeposit := ← EIO.ofExcept (decimal pool) }

private def loadTransaction (path : String) : IO Transaction := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  (Transaction.ofHex source).toIO (IO.userError ∘ toString)

private def loadInput (path : String) : IO UTxO := do
  let source := (← IO.FS.readFile path).trimAscii.toString
  let bytes ← IO.ofExcept ((Hex.toBytes source).mapError toString)
  (UTxO.ofCbor bytes).toIO (IO.userError ∘ toString)

-- ENTRY POINT ----------------------------------------------------------------

/-- Inspect whole-batch conservation using caller-supplied inputs and deposit prices. -/
def main (args : List String) : IO UInt32 := do
  let transactionFile :: key :: pool :: inputFiles := args
    | IO.eprintln "Usage: inspectTransactionBalance TX KEY_DEPOSIT POOL_DEPOSIT [SPENDING_UTXO ...]"; return 1
  try
    let transaction ← loadTransaction transactionFile
    let resolved ← inputFiles.mapM loadInput
    let context ← (parameters key pool).toIO (IO.userError ∘ toString)
    let result ← (Accounting.batch transaction resolved context).toIO (IO.userError ∘ toString)
    IO.println s!"Whole-batch lovelace surplus/deficit: {result.imbalance.quantity .ada}"
    IO.println s!"Nonzero asset quantities (including ada): {result.imbalance.toList.length}"
    IO.println s!"Subtransactions: {result.subTransactions.length}; repeated pool deposit credit: {result.repeatedPoolDepositCredit}"
    IO.println s!"Native whole-batch conservation: {result.balanced}"
    IO.println "Pool registrations assume unknown/new pools. Conservation does not establish ledger validity."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
