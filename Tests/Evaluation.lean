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
import Tests.WitnessFixtures

/-! Offline evaluator conformance. Program literals were produced with the pinned
cardano-c UPLC AST constructors (lambda(s) returning unit, or lambda returning
error), following Biglup Labs' Apache-2.0 native_tx_evaluator.cpp at revision
a6f659d780f17b60ebafa170af919cca8173df09. The V4 64100/500 default and 1000/1000
uniform-cost expectations are independent upstream test vectors. -/
namespace Tests.Evaluation
open Cometa
open Cometa.Evaluation

-- FIXTURES -------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def bytes (text : String) : EIO Error ByteArray := EIO.ofExcept (Hex.toBytes text)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid evaluation accepted: " ++ label))

private def fixture (version : PlutusVersion := .v4) (fails : Bool := false) (index : UInt64 := 0) : EIO Error Request := do
  let program := if fails then "450100002601" else
    if version == .v1 || version == .v2 then "46010000222499" else "450100002499"
  let script ← Script.ofPlutus version (← bytes program)
  let address ← Address.ofBytes (⟨#[0x70]⟩ ++ script.hash.bytes)
  let data ← EncodedPlutusData.ofCbor (← bytes "182a")
  let input ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  let reference : OutputReference := ⟨input, index⟩
  let resolved ← UTxO.create reference (← Output.create address (Value.lovelace 5000000)
    (if version == .v1 then .hash data.hash else .inline data))
  let redeemer ← Redeemer.create .spend 0 data ⟨0, 0⟩
  let datums ← if version == .v1 then some <$> DatumSet.ofList [data] else pure none
  let witnesses ← WitnessSet.create {
    scripts := [script], datums := datums,
    redeemers := some (← Redeemers.ofList [redeemer]) }
  let models ← CostModels.ofList []
  let body ← TransactionBody.create {
    inputs := ← InputSet.ofList [reference],
    outputs := #[← Output.create address (Value.lovelace 1000000)], fee := ← EIO.ofExcept (Lovelace.ofNat 200000),
    scriptDataHash := ← witnesses.scriptDataHash models }
  return {
    transaction := ← Transaction.withWitnesses body witnesses models,
    resolvedInputs := [resolved], slots := ⟨0, 0, 1000⟩, costModels := models,
    protocolMajor := if version == .v4 then 12 else 10,
    maximumExUnits := ⟨100000000, 100000000000⟩, allowNativeDefaults := true }

private def selected (request : Request) : EIO Error Redeemers := do
  let witnesses ← match request.target with
    | .topLevel => request.transaction.witnesses
    | .subTransaction index => do
      let body ← request.transaction.body
      let some sub := ((body.view.subTransactions.map SubTransactions.transactions).getD [])[index.toNat]?
        | throw (.invalidInput "test target")
      pure sub.witnesses
  match witnesses.redeemers with
  | some values => pure values
  | none => Redeemers.ofList []

private def batch (top sub : Request) : EIO Error Request := do
  let subBody ← sub.transaction.body
  let subConfig : SubTransactionBody.Config := {
    inputs := subBody.view.inputs,
    outputs := subBody.view.outputs, scriptDataHash := subBody.view.scriptDataHash }
  let subTx ← SubTransaction.create (← SubTransactionBody.create subConfig)
    (← sub.transaction.witnesses) sub.costModels
  let body ← top.transaction.body
  let config ← EIO.ofExcept body.toConfig
  let body ← TransactionBody.create { config with subTransactions := some (← SubTransactions.ofList [subTx]) }
  return { top with
    resolvedInputs := top.resolvedInputs ++ sub.resolvedInputs.filter (fun item =>
      !(top.resolvedInputs.map UTxO.reference).contains item.reference),
    transaction := ← Transaction.withWitnesses body (← top.transaction.witnesses) top.costModels }

-- NATIVE EXECUTION AND POSTCONDITIONS ----------------------------------------

private def nativeCases : IO Unit := do
  for version in [PlutusVersion.v1, .v2, .v3, .v4] do
    let request ← native (fixture version)
    let result ← native (TxEvaluator.native.evaluate request)
    check ((totals result.redeemers).1 > 0 && (totals result.redeemers).2 > 0) "all Plutus versions execute"
    let updated ← native (result.applyBudgets request.costModels)
    let _ ← native (TxEvaluator.native.evaluate { request with transaction := updated })
    reject (TxEvaluator.native.evaluate { request with allowNativeDefaults := false }) "implicit cost fallback"
    reject (TxEvaluator.native.evaluate { request with maximumExUnits := ⟨0, 0⟩ }) "budget cap"
  let request ← native fixture
  let result ← native (TxEvaluator.native.evaluate request)
  check (totals result.redeemers == (500, 64100)) "upstream default V4 costs"
  let models ← native (CostModels.ofList [(.v4, List.replicate 251 200)])
  let custom ← native (TxEvaluator.native.evaluate { request with costModels := models, allowNativeDefaults := false })
  check (totals custom.redeemers == (1000, 1000)) "explicit native cost model used"
  let malformed ← native (CostModels.ofList [(.v4, [1])])
  reject (TxEvaluator.native.evaluate { request with costModels := malformed }) "short supplied model"
  reject (TxEvaluator.native.evaluate (← native (fixture .v4 true))) "failing program"
  reject (TxEvaluator.native.evaluate { request with protocolMajor := 10 }) "V4 before Dijkstra"
  reject (TxEvaluator.native.evaluate { request with resolvedInputs := [] }) "unresolved input"
  reject (TxEvaluator.native.evaluate { request with resolvedInputs := request.resolvedInputs ++ request.resolvedInputs }) "duplicate resolution"
  reject (TxEvaluator.native.evaluate { request with target := .subTransaction 0 }) "missing target"
  reject (TxEvaluator.native.evaluate { request with slots := ⟨0, 0, 0⟩ }) "zero slot length"
  let body ← native request.transaction.body
  let config ← IO.ofExcept (body.toConfig.mapError toString)
  let timedBody ← native (TransactionBody.create { config with invalidAfter := some 2 })
  let timed ← native (Transaction.withWitnesses timedBody (← native request.transaction.witnesses) request.costModels)
  reject (TxEvaluator.native.evaluate { request with transaction := timed, slots := ⟨18446744073709551615, 0, 1000⟩ }) "time overflow"
  reject (TxEvaluator.native.evaluate { request with transaction := timed, slots := ⟨0, 3, 1000⟩ }) "slot before origin"
  let result ← native (TxEvaluator.native.evaluate { request with transaction := timed })
  check ((totals result.redeemers).1 > 0) "valid time mapping"

private def callbacks : IO Unit := do
  let request ← native fixture
  let calls ← IO.mkRef 0
  let observed : TxEvaluator := ⟨fun value => do
    calls.modify (· + 1)
    unless value.transaction.id == request.transaction.id && value.target == request.target &&
        value.protocolMajor == request.protocolMajor &&
        value.costModels.toCbor == request.costModels.toCbor &&
        value.resolvedInputs.map UTxO.toCbor == request.resolvedInputs.map UTxO.toCbor do
      throw (.invalidInput "Callback request changed")
    let values ← selected value
    Redeemers.ofList (← values.redeemers.mapM fun r => r.withExUnits ⟨17, 23⟩)⟩
  for adapter in [TxEvaluator.throughNative, TxEvaluator.throughProvider] do
    let value ← native ((adapter observed).evaluate request)
    check (totals value.redeemers == (17, 23)) "callback result copied"
    let failure : TxEvaluator := ⟨fun _ => throw (.invalidInput "callback sentinel")⟩
    match ← ((adapter failure).evaluate request).toIO' with
    | .error (.invalidInput message) => check (message == "callback sentinel") "callback error preserved"
    | _ => throw (IO.userError "Callback error lost")
    let nested : TxEvaluator := ⟨fun value => (TxEvaluator.throughNative observed).evaluateRaw value⟩
    let nestedResult ← native ((adapter nested).evaluate request)
    check (totals nestedResult.redeemers == (17, 23)) "reentrant callback"
    let empty : TxEvaluator := ⟨fun _ => Redeemers.ofList []⟩
    reject ((adapter empty).evaluate request) "missing redeemer"
    for change in [0, 1, 2] do
      let changed : TxEvaluator := ⟨fun value => do
        let values ← selected value
        Redeemers.ofList (← values.redeemers.mapM fun r => do
          let data ← if change == 2 then EncodedPlutusData.ofCbor (← bytes "00") else pure r.data
          Redeemer.create (if change == 0 then .mint else r.tag)
            (if change == 1 then 1 else r.index)
            data r.exUnits)⟩
      reject ((adapter changed).evaluate request) "changed pointer/data"
    let excess : TxEvaluator := ⟨fun value => do
      let values ← selected value
      let some first := values.redeemers.head? | throw (.invalidInput "test missing redeemer")
      Redeemers.ofList (values.redeemers ++ [← Redeemer.create .mint 9 first.data ⟨0, 0⟩])⟩
    reject ((adapter excess).evaluate request) "extra redeemer"
  check ((← calls.get) == 4) "callback invocation count"
  for _ in [:30] do
    let _ ← native ((TxEvaluator.throughProvider observed).evaluate request)
    let _ ← native ((TxEvaluator.throughNative observed).evaluate request)
  let values ← native (selected request)
  let huge ← native (do Redeemers.ofList (← values.redeemers.mapM fun r => r.withExUnits ⟨18446744073709551615, 0⟩))
  check (!(checkBudgets values huge ⟨1, 1⟩).isOk) "unbounded sum cap check"
  let data ← native (EncodedPlutusData.ofCbor (← native (bytes "00")))
  let pair ← native (do Redeemers.ofList [← Redeemer.create .spend 0 data ⟨18446744073709551615, 0⟩,
    ← Redeemer.create .mint 0 data ⟨1, 0⟩])
  check ((totals pair).1 == 18446744073709551616 &&
    !(checkBudgets pair pair ⟨18446744073709551615, 0⟩).isOk) "aggregate cannot wrap UInt64"

private def updatesAndBatch : IO Unit := do
  let request ← native fixture
  let result ← native (TxEvaluator.native.evaluate request)
  let updated ← native (result.applyBudgets request.costModels)
  check (updated.id != request.transaction.id) "budget update recomputes body ID"
  check (totals (← native (selected { request with transaction := updated })) == (500, 64100)) "applied budgets"
  let _ ← native (TxEvaluator.native.evaluate { request with transaction := updated })
  let key ← native (VKeyWitness.ofCbor (← native (bytes WitnessFixtures.first)))
  let original ← native request.transaction.witnesses
  let signedWitnesses ← native (WitnessSet.create {
    keys := some (← native (VKeyWitnessSet.ofList [key])), scripts := original.scripts.scripts,
    datums := original.datums, redeemers := original.redeemers })
  let signed ← native (Transaction.withWitnesses (← native request.transaction.body) signedWitnesses request.costModels)
  let signedResult ← native (TxEvaluator.native.evaluate { request with transaction := signed })
  reject (signedResult.applyBudgets request.costModels) "signed update"
  let batchRequest ← native (batch request request)
  let top ← native (TxEvaluator.native.evaluate batchRequest)
  check (totals top.redeemers == (500, 64100)) "batch returns top only"
  let subRequest := { batchRequest with target := .subTransaction 0 }
  let sub ← native (TxEvaluator.native.evaluate subRequest)
  check (totals sub.redeemers == (500, 64100)) "batch returns selected sub only"
  for adapter in [TxEvaluator.throughNative, TxEvaluator.throughProvider] do
    let echo : TxEvaluator := ⟨fun value => do
      unless value.target == .subTransaction 0 do throw (.invalidInput "Subtarget lost")
      selected value⟩
    let result ← native ((adapter echo).evaluate subRequest)
    check (totals result.redeemers == (0, 0)) "callback subtarget retained"
  reject (sub.applyBudgets request.costModels) "explicit parent models required"
  let updatedBatch ← native (sub.applyBudgets request.costModels (some request.costModels))
  check (updatedBatch.id != batchRequest.transaction.id) "sub update changes parent ID"
  check (totals (← native (selected { subRequest with transaction := updatedBatch })) == (500, 64100)) "sub budgets applied"
  check (totals (← native (selected { batchRequest with transaction := updatedBatch })) == (0, 0)) "top budgets unchanged"
  let _ ← native (TxEvaluator.native.evaluate { subRequest with transaction := updatedBatch })
  reject (TxEvaluator.native.evaluate { batchRequest with target := .subTransaction 1 }) "sub index boundary"
  let failing ← native (fixture .v4 true 1)
  let failingTop ← native (batch failing request)
  reject (TxEvaluator.native.evaluate { failingTop with target := .subTransaction 0 }) "unselected top fails"
  let failingSub ← native (batch request failing)
  reject (TxEvaluator.native.evaluate failingSub) "unselected sub fails"
  let v3 ← native (fixture .v3)
  let invalidSub ← native (batch v3 v3)
  reject (TxEvaluator.native.evaluate { invalidSub with protocolMajor := 12, target := .subTransaction 0 }) "V3 subcontext forbidden"

/-- Run native execution, scoped adapters, rejection and explicit update tests. -/
def run : IO Unit := do
  nativeCases
  callbacks
  updatesAndBatch

end Tests.Evaluation
