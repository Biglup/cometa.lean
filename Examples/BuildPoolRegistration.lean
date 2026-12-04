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

/-! Offline pool registration from explicit fields and optional public BLS material.
The deposit and fee are supplied, not estimated. No protocol-state, ownership,
BLS possession, DNS reachability, balancing, signing or submission check is implied. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def decimal (text : String) : Except Error UInt64 := do
  let some value := text.toNat? | throw (.invalidInput "Expected an unsigned decimal integer")
  if value > 18446744073709551615 then throw (.invalidInput "Integer exceeds UInt64")
  return value.toUInt64

private def assemble (utxoHex : String) (args : List String) (blsBytes : Option ByteArray) :
    EIO Error Transaction := do
  let [operator, vrf, reward, owner, dns, pledge, cost, numerator, denominator, deposit, fee] := args
    | throw (.invalidInput "Expected eleven pool and accounting fields")
  let utxo ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes utxoHex))
  let margin ← EIO.ofExcept (UnitInterval.ofFraction
    (← EIO.ofExcept (decimal numerator)) (← EIO.ofExcept (decimal denominator)))
  let owners ← PoolOwners.ofList [← EIO.ofExcept (Hash.ofHex owner)]
  let relays ← Relays.ofList [← Relay.create (.singleHostName none dns)]
  let bls ← match blsBytes with
    | none => pure none
    | some bytes => pure (some (← BlsKey.ofCbor bytes))
  let parameters ← PoolParameters.create {
    operatorKeyHash := ← EIO.ofExcept (Hash.ofHex operator)
    vrfKeyHash := ← EIO.ofExcept (Hash.ofHex vrf)
    pledge := ← EIO.ofExcept (decimal pledge)
    cost := ← EIO.ofExcept (decimal cost)
    margin := margin
    rewardAccount := ← RewardAccount.ofString reward
    owners := owners, relays := relays, blsKey := bls }
  let certificate ← Certificate.create (.poolRegistration parameters)
  let certificates ← Certificates.ofList [certificate]

  let fee ← EIO.ofExcept (Lovelace.ofNat (← EIO.ofExcept (decimal fee)).toNat)
  let deposit ← EIO.ofExcept (decimal deposit)
  let remaining := utxo.output.value.val.difference (Value.lovelace (fee.value + deposit.toNat))
  let _ ← EIO.ofExcept remaining.checkOutput
  let output ← Output.create utxo.output.address remaining
  let inputs ← InputSet.ofList [utxo.reference]
  let body ← TransactionBody.create {
    inputs, outputs := #[output], fee := fee, certificates := some certificates }
  Transaction.ofBody body

-- ENTRY POINT ----------------------------------------------------------------

/-- Construct a complete unsigned pool-registration transaction with one error boundary. -/
def main (args : List String) : IO UInt32 := do
  let utxo :: fields := args
    | IO.eprintln "Expected a UTxO file and pool fields"; return 1
  unless fields.length == 11 || fields.length == 12 do
    IO.eprintln "Usage: buildPoolRegistration UTXO OPERATOR_HASH VRF_HASH REWARD_ACCOUNT OWNER_HASH DNS PLEDGE COST MARGIN_NUM MARGIN_DEN DEPOSIT FEE [BLS_FILE]"
    return 1
  try
    let source := (← IO.FS.readFile utxo).trimAscii.toString
    let bls ← match fields.drop 11 with
      | [] => pure none
      | [file] => do
        let text := (← IO.FS.readFile file).trimAscii.toString
        pure (some (← IO.ofExcept ((Hex.toBytes text).mapError toString)))
      | _ => throw (IO.userError "Expected at most one BLS file")
    let transaction ← (assemble source (fields.take 11) bls).toIO (IO.userError ∘ toString)
    IO.println s!"Transaction ID: {transaction.id}"
    IO.println s!"Unsigned pool registration CBOR: {transaction.toHex}"
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
