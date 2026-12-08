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

/-! Native factory, model validator and Lean/C callback conformance. -/
namespace Tests.CoinSelection
open Cometa
open Cometa.CoinSelection

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def require (action : Except Error α) : IO α := IO.ofExcept (action.mapError toString)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid selection accepted: " ++ label))
private def utxo (address : Address) (index : Nat) (value : Value) : EIO Error UTxO := do
  let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  UTxO.create ⟨id, index.toUInt64⟩ (← Output.create address value)
private def allInputs : CoinSelector := ⟨fun request => do
  let excess := (totalInputs request.available).difference request.target
  let change ← if excess.isZero then pure [] else do
    pure [← Output.create request.changeAddress excess]
  return ⟨request.available, [], change⟩⟩
private def resultIdentity (result : Result) : List (OutputReference × ByteArray) × List (OutputReference × ByteArray) × List ByteArray :=
  (result.selected.map identity, result.remaining.map identity, result.change.map Output.toCbor)

private def factories (request : Request) : IO Unit := do
  let selectors := [CoinSelector.largestFirst, CoinSelector.randomImprove,
    CoinSelector.randomImproveWithSeed 42,
    CoinSelector.randomImproveWithOptions 42 .minimal,
    CoinSelector.randomImproveWithOptions 42 .optimal]
  for selector in selectors do
    let result ← native (selector.select request)
    check (decide (ModelValid request result.result)) "native model relation"
    check (decide (CostsValid request result.result result.costs)) "native change costs"
    let result ← native (selector.select { request with preselected := request.available.take 1 })
    check (result.result.selected.any fun item => item.reference == (request.available.head?.map UTxO.reference).getD item.reference) "preselection retained"
  for seed in [0, 1, 42, 18446744073709551615] do
    for strategy in [CoinSelector.Strategy.minimal, .optimal] do
      let selector := CoinSelector.randomImproveWithOptions seed strategy
      let first ← native (selector.select request)
      let second ← native (selector.select request)
      check (resultIdentity first.result == resultIdentity second.result) "seed restart determinism"

private def callbacks (request : Request) : IO Unit := do
  let calls ← IO.mkRef 0
  let custom : CoinSelector := ⟨fun observed => do
    calls.modify (· + 1)
    unless observed.available.map identity == request.available.map identity &&
      observed.preselected.map identity == request.preselected.map identity &&
      observed.target.toList == request.target.toList &&
      observed.changeAddress.toBytes == request.changeAddress.toBytes &&
      observed.outputsToCover.map (List.map Output.toCbor) == request.outputsToCover.map (List.map Output.toCbor) &&
      observed.parameters.view.adaPerUtxoByte == request.parameters.view.adaPerUtxoByte &&
      observed.parameters.view.maxValueSize == request.parameters.view.maxValueSize &&
      observed.maxInputs == request.maxInputs && observed.maxChangeOutputs == request.maxChangeOutputs do
      throw (.invalidInput "Native callback changed request")
    allInputs.selectRaw observed⟩
  let direct ← native (custom.select request)
  let adapted ← native (custom.throughNative.select request)
  check (resultIdentity direct.result == resultIdentity adapted.result) "Lean/C/Lean result round trip"
  check ((← calls.get) == 2) "one callback per native call"
  let nested ← native (custom.throughNative.throughNative.select request)
  check (resultIdentity direct.result == resultIdentity nested.result && (← calls.get) == 3) "nested callback reentrancy"
  let domain := Error.invalidInput "custom selector failure"
  let failing : CoinSelector := ⟨fun _ => throw domain⟩
  match ← (failing.throughNative.select request).toIO' with
  | .error error => check (error == domain) "structured callback error survives"
  | .ok _ => throw (IO.userError "Callback error swallowed")
  let domain := Error.native "custom backend" 123
  let failing : CoinSelector := ⟨fun _ => throw domain⟩
  match ← (failing.throughNative.select request).toIO' with
  | .error error => check (error == domain) "native callback error survives"
  | .ok _ => throw (IO.userError "Callback native error swallowed")
  for _ in [:20] do
    let _ ← native (custom.throughNative.select request)
    reject (failing.throughNative.select request) "callback error teardown"

private def invalidResults (request : Request) : IO Unit := do
  let valid ← native (allInputs.selectRaw request)
  let first ← match request.available with
    | value :: _ => pure value
    | [] => throw (IO.userError "fixture missing input")
  let variants : List Result := [
    { valid with selected := [] },
    { valid with selected := first :: valid.selected },
    { valid with remaining := [first] },
    { valid with selected := valid.selected.drop 1 },
    { valid with change := [] }]
  for result in variants do
    check (!(checkModel request result).isOk) "reject invalid pure observation"
    let selector : CoinSelector := ⟨fun _ => pure result⟩
    reject (selector.select request) "custom model violation"
    reject (selector.throughNative.select request) "adapted model violation"
  let changed ← native (UTxO.create first.reference (← native (Output.create request.changeAddress (Value.lovelace 9999999))))
  let result := { valid with selected := changed :: valid.selected.drop 1 }
  check (!(checkModel request result).isOk) "same reference altered output"
  let result := { valid with selected := valid.selected.drop 1, remaining := [first] }
  check (!(checkModel { request with preselected := [first] } result).isOk) "dropped preselection"
  let costs := valid.change.map fun _ => ChangeCost.mk 18446744073709551615 0
  check (!(checkObservations request valid costs).isOk) "minimum ADA cost rejection"
  check (!(checkObservations request valid []).isOk) "cost length rejection"
  let costs := valid.change.map fun _ => ChangeCost.mk 0 999999
  check (!(checkObservations request valid costs).isOk) "value size cost rejection"
  reject (allInputs.select { request with maxInputs := some 1 }) "input count limit"
  reject (allInputs.select { request with maxChangeOutputs := some 0 }) "change count limit"
  let small ← native (Output.create request.changeAddress (Value.lovelace 1))
  let exactTarget := (totalInputs request.available).difference small.value.val
  let undersized : CoinSelector := ⟨fun _ => pure ⟨request.available, [], [small]⟩⟩
  reject (undersized.select { request with target := exactTarget }) "actual native minimum ADA"

/-- Run direct native factories, deterministic vectors and scoped custom callbacks. -/
def run : IO Unit := do
  let address ← native (Address.ofString "addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz")
  let defaults ← native ProtocolParameters.nativeDefaults
  let parameters ← native (ProtocolParameters.create { defaults with adaPerUtxoByte := 4310, maxValueSize := 5000 })
  let available ← native ([2000000, 3000000, 7000000].zipIdx.mapM fun (amount, index) => utxo address index (Value.lovelace amount))
  let request : Request := { available, target := Value.lovelace 4000000, changeAddress := address, parameters }
  factories request
  callbacks request
  callbacks { request with outputsToCover := some [] }
  invalidResults request
  let largest ← native (CoinSelector.largestFirst.select request)
  check (largest.result.selected.map (·.reference.index) == [2]) "literal largest-first choice"
  check ((largest.result.change.map fun output => output.value.val.quantity .ada) == [3000000]) "literal largest-first change"
  for selector in [CoinSelector.largestFirst, CoinSelector.randomImproveWithSeed 7] do
    reject (selector.select { request with target := Value.lovelace 999999999 }) "insufficient funds"
    reject (selector.select { request with available := [] }) "empty pool"
  reject (CoinSelector.largestFirst.select { request with available := available ++ available }) "duplicate pool"
  reject (CoinSelector.largestFirst.select { request with preselected := available ++ available }) "duplicate preselection"
  let absent ← native (utxo address 99 (Value.lovelace 2000000))
  reject (CoinSelector.largestFirst.select { request with preselected := [absent] }) "missing preselection"
  reject (CoinSelector.largestFirst.select { request with target := Value.lovelace (-1) }) "negative target"
  let maximum ← native (utxo address 100 (Value.lovelace 9223372036854775807))
  reject (CoinSelector.largestFirst.select { request with available := maximum :: available }) "aggregate overflow"
  let extreme ← native (ProtocolParameters.create { parameters.view with adaPerUtxoByte := 18446744073709551615 })
  reject (CoinSelector.largestFirst.select { request with parameters := extreme }) "minimum ADA multiplication overflow"

  for selector in [CoinSelector.largestFirst, CoinSelector.randomImproveWithSeed 7] do
    let result ← native (selector.select { request with preselected := available, target := totalInputs available })
    check (result.result.change.isEmpty && result.result.remaining.isEmpty) "all preselected exact coverage"
  let other ← native (Address.ofBytes (← require (Hex.toBytes ("60" ++ String.ofList (List.replicate 56 'f')))))
  let wrongChange ← native (Output.create other (Value.lovelace 8000000))
  let wrong : CoinSelector := ⟨fun _ => pure ⟨available, [], [wrongChange]⟩⟩
  reject (wrong.select request) "wrong change address"
  let policy ← require (PolicyId.ofBytes ⟨Array.replicate 28 1⟩)
  let name ← require (AssetName.ofBytes ⟨#[0, 255]⟩)
  let token := AssetId.native policy name
  let tokenInput ← native (utxo address 10 (Value.lovelace 2000000 + Value.singleton token 10))
  let adaInput ← native (utxo address 11 (Value.lovelace 3000000))
  let target := Value.lovelace 2000000 + Value.singleton token 5
  let hint ← native (Output.create address target)
  let multi : Request := { request with available := [tokenInput, adaInput], target, outputsToCover := some [hint] }
  factories multi
  callbacks { multi with preselected := [tokenInput], maxInputs := some 2, maxChangeOutputs := some 4 }
  for selector in [CoinSelector.largestFirst, CoinSelector.randomImproveWithOptions 42 .minimal] do
    let result ← native (selector.select multi)
    check (result.result.selected.length == 2) "additional ADA funds token change"
    check ((totalOutputs result.result.change).quantity token == 5) "token conservation"
  let tiny ← native (ProtocolParameters.create { parameters.view with maxValueSize := 1 })
  reject (CoinSelector.largestFirst.select { multi with parameters := tiny }) "unsplittable value limit"
  let splitParams ← native (ProtocolParameters.create { parameters.view with maxValueSize := 80 })
  let mut many := Value.lovelace 30000000
  for index in [:16] do
    let assetName ← require (AssetName.ofBytes ⟨#[index.toUInt8]⟩)
    many := many + Value.singleton (.native policy assetName) 100
  let large ← native (utxo address 20 many)
  let splitRequest := { request with available := [large], parameters := splitParams, target := Value.lovelace 5000000 }
  for selector in [CoinSelector.largestFirst, CoinSelector.randomImproveWithOptions 42 .minimal] do
    let result ← native (selector.select splitRequest)
    check (result.result.change.length > 1 && result.costs.all (fun cost => cost.valueBytes ≤ 80)) "native multi-asset change splitting"
  for amount in [1000000, 2000000, 3000000, 4000000, 5000000] do
    for seed in [0, 1, 2] do
      let _ ← native ((CoinSelector.randomImproveWithSeed seed).select { request with target := Value.lovelace amount })
  IO.println "Coin selection native factories and callback validation passed"

end Tests.CoinSelection
