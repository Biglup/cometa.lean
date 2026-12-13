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

/-! Offline conformance for per-body reference charges and aggregate budgets. -/
namespace Tests.BatchFee
open Cometa

-- FIXTURES -------------------------------------------------------------------

private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def reject (action : EIO Error α) (message : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError message)
private def ratio (n d : UInt64) : EIO Error NonnegativeRational := EIO.ofExcept (NonnegativeRational.ofFraction n d)
private def witnesses (units : ExUnits) : EIO Error WitnessSet := do
  let data ← EncodedPlutusData.ofData (.integer 0)
  let redeemer ← Redeemer.create .spend 0 data units
  WitnessSet.create { redeemers := some (← Redeemers.ofList [redeemer]) }
private def batch (input : UTxO) (topUnits subUnits : ExUnits) : EIO Error Transaction := do
  let inputs ← InputSet.ofList [input.reference]
  let models ← CostModels.ofList []
  let subWitness ← witnesses subUnits
  let subBody ← SubTransactionBody.create {
    inputs, outputs := #[], referenceInputs := some inputs,
    scriptDataHash := ← subWitness.scriptDataHash models }
  let child ← SubTransaction.create subBody subWitness models
  let topWitness ← witnesses topUnits
  let body ← TransactionBody.create {
    inputs, outputs := #[], fee := ← EIO.ofExcept (Lovelace.ofNat 0), referenceInputs := some inputs,
    scriptDataHash := ← topWitness.scriptDataHash models, subTransactions := some (← SubTransactions.ofList [child]) }
  Transaction.withWitnesses body topWitness models

-- CONFORMANCE AND VALIDATOR REJECTION ---------------------------------------

/-- Exercise native charging multiplicity, all-level overflow and pure validators. -/
def run : IO Unit := do
  let h ← native (EIO.ofExcept (Hash.ofBytes (size := 28) ⟨Array.replicate 28 1⟩))
  let address ← native (Address.ofBytes (⟨#[0x60]⟩ ++ h.bytes))
  let script ← native (Script.ofNative (.signature h))
  let output ← native (Output.create address (Value.lovelace 5000000) .none (some script))
  let id ← native (EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩))
  let input ← native (UTxO.create ⟨id, 0⟩ output)
  let extra ← native (UTxO.create ⟨id, 1⟩ output)
  let defaults ← native ProtocolParameters.nativeDefaults
  let one ← native (ratio 1 1)
  let two ← native (ratio 2 1)
  let params ← native (ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381, refScriptCostPerByte := two,
    executionCosts := ⟨one, two⟩, refScriptCostMultiplier := some one })
  let tx ← native (batch input ⟨3, 5⟩ ⟨7, 11⟩)
  let quote ← native (Fee.batchQuote tx [input, extra] params)
  let size := (← native (Fee.scriptSize script)).toNat
  check (quote.priced.length == 2 && quote.referenceBytes == 2 * size) "deduplicate within body, retain across bodies"
  check (quote.reference.value == 4 * size) "shared reference charged per body"
  check (quote.exUnits == ⟨10, 16⟩ && quote.execution.value == 42) "aggregate budget price"
  check (quote.linear.value == (← native (Fee.linear tx 155381 44)).value) "independent linear observation"
  reject (Fee.batchQuote tx [] params) "missing resolution accepted"
  reject (Fee.batchQuote tx [input, input] params) "duplicate resolution accepted"
  reject (EIO.ofExcept (Fee.checkResolution quote.levels quote.supplied [input])) "lost per-body multiplicity accepted"
  reject (EIO.ofExcept (Fee.checkComponents 1 2 3 7)) "wrong component sum accepted"
  for units in [ExUnits.mk 18446744073709551615 0, ExUnits.mk 0 18446744073709551615] do
    let overflow ← native (batch input units ⟨1, 1⟩)
    for _ in List.range 8 do
      reject (Fee.batchQuote overflow [input] params) "across-batch overflow accepted"
  let inputs ← native (InputSet.ofList [input.reference, extra.reference])
  let body ← native (TransactionBody.create { inputs, outputs := #[], fee := ← native (EIO.ofExcept (Lovelace.ofNat 0)) })
  let plain ← native (Transaction.ofBody body)
  let quote ← native (Fee.batchQuote plain [input, extra] params)
  check (quote.reference.value == 4 * size) "identical scripts on distinct spent UTxOs charged separately"
  let tiered ← native (ProtocolParameters.create { params.view with
    refScriptCostStride := size.toUInt64, refScriptCostMultiplier := some two })
  check ((← native (Fee.batchQuote plain [input, extra] tiered)).reference.value == 6 * size) "exact tier boundary"
  let bound ← native (Fee.balancingReferenceBound plain [input, extra] tiered)
  check (bound ≥ (← native (Fee.batchQuote plain [input, extra] tiered)).reference.value) "conservative reference envelope"
  let growth ← native (ratio 6 5)
  let fallback ← native (ProtocolParameters.create { params.view with
    refScriptCostStride := 1, refScriptCostMultiplier := some growth })
  let fallbackQuote ← native (Fee.batchQuote plain [input, extra] fallback)
  check (fallbackQuote.reference.value > 4 * size &&
    fallbackQuote.reference.value ≤ (← native (Fee.balancingReferenceBound plain [input, extra] fallback)))
    "native rational-overflow fallback remains within envelope"
  let huge ← native (ratio 18446744073709551615 1)
  let excessive ← native (ProtocolParameters.create { tiered.view with refScriptCostPerByte := huge })
  reject (Fee.balancingReferenceBound plain [input, extra] excessive) "unsafe reference envelope accepted"
  let tiny ← native (ratio 18446744073709551614 18446744073709551615)
  let excessive ← native (ProtocolParameters.create { tiered.view with refScriptCostMultiplier := some tiny })
  reject (Fee.balancingReferenceBound plain [input, extra] excessive) "fallback intermediate overflow accepted"
  let zero ← native (ratio 0 1)
  let free ← native (ProtocolParameters.create { tiered.view with refScriptCostPerByte := zero })
  check ((← native (Fee.balancingReferenceBound plain [input, extra] free)) == 0) "zero reference price"
  let largeScript ← native (Script.ofPlutus .v3 ⟨Array.replicate 65537 0⟩)
  let largeOutput ← native (Output.create address (Value.lovelace 5000000) .none (some largeScript))
  let large ← native (UTxO.create input.reference largeOutput)
  let smallStride ← native (ProtocolParameters.create { params.view with refScriptCostStride := 1 })
  reject (Fee.batchQuote tx [large] smallStride) "tier loop resource bound accepted"
  reject (Fee.balancingReferenceBound tx [large] smallStride) "balancing tier loop resource bound accepted"
  let half ← native (ratio 1 2)
  let decreasing ← native (ProtocolParameters.create { tiered.view with refScriptCostMultiplier := some half })
  check ((← native (Fee.batchQuote plain [input, extra] decreasing)).reference.value == 3 * size) "decreasing tier price"
  check ((← native (Fee.balancingReferenceBound plain [input, extra] decreasing)) ≥ 3 * size) "decreasing price envelope"
  IO.println "Whole-batch native fee resolution, tiers and overflow checks passed"

end Tests.BatchFee
