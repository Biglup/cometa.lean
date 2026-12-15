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

/-! Offline spending-script payment with native balancing, evaluation and collateral.
The protocol-12 prices/caps below are explicit synthetic demonstration inputs, not
current network parameters. Use a fresh full snapshot in a real application. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def load (path : String) : IO String := do
  return (← IO.FS.readFile path).trimAscii.toString

private def assemble (txText modelsText inputText collateralText changeText amountText : String) :
    EIO Error (Transaction × Nat × Nat × Nat) := do
  let tx ← Transaction.ofHex txText
  let models ← CostModels.ofCbor (← EIO.ofExcept (Hex.toBytes modelsText))
  let input ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes inputText))
  let collateral ← UTxO.ofCbor (← EIO.ofExcept (Hex.toBytes collateralText))
  let change ← Address.ofString changeText
  let some amount := amountText.toNat? | throw (.invalidInput "Expected a lovelace amount")
  let config ← EIO.ofExcept (← tx.body).toConfig
  let witnesses ← tx.witnesses
  let recipes ← ((witnesses.redeemers.map Redeemers.redeemers).getD []).mapM fun redeemer => do
    unless redeemer.tag == .spend do throw (.invalidInput "This example accepts spending redeemers only")
    let some reference := config.inputs.references[redeemer.index.toNat]?
      | throw (.invalidInput "Original redeemer input index is absent")
    return Building.Recipe.mk (.spend reference) (fun _ => pure redeemer.data)
  let body ← TransactionBody.create { config with
    outputs := #[← Output.create change (Value.lovelace amount)],
    scriptDataHash := ← witnesses.scriptDataHash models }
  let defaults ← ProtocolParameters.nativeDefaults
  let price ← EIO.ofExcept (NonnegativeRational.ofFraction 1 1000)
  let parameters ← ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381, adaPerUtxoByte := 4310, maxTxSize := 16384,
    maxValueSize := 5000, maxCollateralInputs := 3, collateralPercentage := 150,
    protocolVersion := ⟨12, 0⟩, costModels := models, executionCosts := ⟨price, price⟩,
    maxTxExUnits := ⟨100000000, 100000000000⟩ }
  let request : Building.Request := {
    balancing := {
      transaction := ← Transaction.withWitnesses body witnesses models,
      available := [input], changeAddress := change, parameters },
    collateral := [collateral], topLevel := ⟨models, recipes, []⟩, slots := ⟨0, 0, 1000⟩ }
  let result ← Building.build request
  return (result.transaction, result.rounds, result.after.fee, result.collateral.total)

-- ENTRY POINT ----------------------------------------------------------------

/-- Build an unsigned script payment using explicit synthetic protocol context. -/
def main (args : List String) : IO UInt32 := do
  let [tx, models, input, collateral, change, amount] := args
    | IO.eprintln "Usage: buildScriptPayment TX_FILE MODELS_FILE INPUT_FILE COLLATERAL_FILE CHANGE_ADDRESS AMOUNT"; return 1
  try
    let (transaction, rounds, fee, collateralAmount) ←
      (assemble (← load tx) (← load models) (← load input) (← load collateral) change amount)
        |>.toIO (IO.userError ∘ toString)
    IO.println s!"Stable build after {rounds} rounds; fee {fee}; collateral {collateralAmount} lovelace"
    IO.println s!"Unsigned transaction ID: {transaction.id}"
    IO.println transaction.toHex
    IO.println "Synthetic offline context. Review inputs, witness estimates and network parameters before signing; nothing was submitted."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
