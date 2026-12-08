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
import Tests.TransactionFixtures

/-! Offline provider-interface, native callback and result-validation conformance.
Every submission/confirmation callback here is a local test double; no network
request, wallet operation or real transaction submission is performed. -/
namespace Tests.Provider
open Cometa

-- FIXTURES -------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def bytes (text : String) : EIO Error ByteArray := EIO.ofExcept (Hex.toBytes text)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid provider result accepted: " ++ label))
private def unsupported (action : EIO Error α) : IO Unit := do
  match ← action.toIO' with
  | .error (.unsupported _) => pure ()
  | _ => throw (IO.userError "Unsupported capability lost")
private def sentinel (action : EIO Error α) : IO Unit := do
  match ← action.toIO' with
  | .error (.native operation code) => check (operation == "provider sentinel" && code == 9) "error payload changed"
  | _ => throw (IO.userError "Callback error converted to absence or lost")
private def fail : EIO Error α := throw (.native "provider sentinel" 9)
private def request : IO Evaluation.Request := do
  let transaction ← native (Transaction.ofHex (← IO.FS.readFile "Examples/evaluation-transaction.cbor.hex").trimAscii.toString)
  let inputText := (← IO.FS.readFile "Examples/evaluation-utxo.cbor.hex").trimAscii.toString
  let modelText := (← IO.FS.readFile "Examples/evaluation-cost-models.cbor.hex").trimAscii.toString
  let input ← native (do UTxO.ofCbor (← bytes inputText))
  let models ← native (do CostModels.ofCbor (← bytes modelText))
  return {
    transaction, resolvedInputs := [input], costModels := models,
    protocolMajor := 12, slots := ⟨0, 0, 1000⟩, maximumExUnits := ⟨1000000, 1000000000⟩ }

private def fixtures : EIO Error (Address × RewardAccount × AssetId × UTxO × UTxO × EncodedPlutusData × ProtocolParameters) := do
  let address ← Address.ofBytes (← bytes TransactionFixtures.addressHex)
  let reward ← RewardAccount.ofBytes (← bytes ("e0" ++ String.ofList (List.replicate 56 '1')))
  let policy ← EIO.ofExcept (PolicyId.ofBytes ⟨Array.replicate 28 0xff⟩)
  let name ← EIO.ofExcept (AssetName.ofBytes ⟨#[0, 0xff, 0x80]⟩)
  let asset := AssetId.native policy name
  let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  let first ← UTxO.create ⟨id, 0⟩ (← Output.create address (Value.lovelace 5000000 + Value.singleton asset 1))
  let second ← UTxO.create ⟨id, 1⟩ (← Output.create address (Value.lovelace 7000000))
  let datum ← EncodedPlutusData.ofCbor (← bytes "1801")
  let defaults ← ProtocolParameters.nativeDefaults
  let parameters ← ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381,
    adaPerUtxoByte := 4310, maxTxSize := 16384, perasBootstrapRound := some 123,
    costModels := ← CostModels.ofList [(.v4, List.replicate 251 200)] }
  return (address, reward, asset, first, second, datum, parameters)

-- POSITIVE OPERATIONS AND ABSENCE --------------------------------------------

private def operations : IO Unit := do
  let (address, reward, asset, first, second, datum, parameters) ← native fixtures
  let evaluation ← request
  let calls ← IO.mkRef ([] : List String)
  let backend : Cometa.Provider := {
    name := "offline 測試", networkMagic := 4294967295,
    getParametersRaw := some fun _ => do calls.modify (· ++ ["parameters"]); pure parameters
    getUnspentOutputsRaw := some fun destination => do
      unless destination.toBytes == address.toBytes do throw (.invalidInput "address changed")
      calls.modify (· ++ ["utxos"]); pure [second, first]
    getRewardsRaw := some fun account => do
      unless account.toBytes == reward.toBytes do throw (.invalidInput "reward changed")
      calls.modify (· ++ ["rewards"]); EIO.ofExcept (Lovelace.ofNat 18446744073709551615)
    getUnspentOutputsWithAssetRaw := some fun destination selected => do
      unless destination.toBytes == address.toBytes && selected == asset do throw (.invalidInput "asset request changed")
      calls.modify (· ++ ["asset"]); pure [first]
    getUnspentOutputByNftRaw := some fun selected => do
      unless selected == asset do throw (.invalidInput "NFT request changed")
      calls.modify (· ++ ["nft"]); pure (some first)
    resolveUnspentOutputsRaw := some fun inputs => do
      calls.modify (· ++ ["resolve"])
      pure ([second, first].filter fun item => inputs.references.contains item.reference)
    resolveDatumRaw := some fun hash => do
      unless hash == datum.hash do throw (.invalidInput "datum hash changed")
      calls.modify (· ++ ["datum"]); pure (some datum)
    confirmTransactionRaw := some fun id timeout => do
      unless id == evaluation.transaction.id do throw (.invalidInput "confirmation ID changed")
      calls.modify (· ++ ["confirm"]); pure (timeout == 18446744073709551615)
    submitTransactionRaw := some fun transaction => do
      unless transaction.id == evaluation.transaction.id && transaction.toCbor == evaluation.transaction.toCbor do
        throw (.invalidInput "submission payload changed")
      calls.modify (· ++ ["submit"]); pure transaction.id
    evaluateRaw := some fun value => do
      unless value.target == evaluation.target && value.protocolMajor == 12 &&
          value.costModels.toCbor == evaluation.costModels.toCbor &&
          value.maximumExUnits == evaluation.maximumExUnits && value.slots.slotLength == 1000 do
        throw (.invalidInput "evaluation context changed")
      calls.modify (· ++ ["evaluate"]); TxEvaluator.native.evaluateRaw value }
  let adapted ← native backend.throughNative
  check ((← calls.get).isEmpty) "construction must not invoke effect callbacks"
  for provider in [backend, adapted] do
    check (provider.name == backend.name && provider.networkMagic == backend.networkMagic) "native metadata"
    let observed ← native provider.getParameters
    check (observed.view.minFeeA == 44 && observed.view.minFeeB == 155381 &&
      observed.view.adaPerUtxoByte == 4310 && observed.view.perasBootstrapRound == some 123 &&
      observed.view.costModels.toCbor == parameters.view.costModels.toCbor) "protocol snapshot copied"
    let outputs ← native (provider.getUnspentOutputs address)
    check (outputs.items.map UTxO.toCbor == [second.toCbor, first.toCbor]) "UTxO order/content copied"
    check ((← native (provider.getRewards reward)).value == 18446744073709551615) "reward UInt64 maximum"
    check ((← native (provider.getUnspentOutputsWithAsset address asset)).items.length == 1) "asset query"
    check (((← native (provider.getUnspentOutputByNft asset)).map UTxO.toCbor) == some first.toCbor) "NFT query"
    let inputs ← native (InputSet.ofList [first.reference, second.reference])
    let resolved ← native (provider.resolveAll inputs)
    check (resolved.missing.isEmpty && resolved.items.length == 2) "complete resolution"
    check (((← native (provider.resolveDatum datum.hash)).map EncodedPlutusData.toCbor) == some datum.toCbor) "exact nonminimal datum"
    check (!(← native (provider.confirmTransaction evaluation.transaction.id 0))) "unconfirmed is successful false"
    check (← native (provider.confirmTransaction evaluation.transaction.id 18446744073709551615)) "timeout maximum forwarded"
    check ((← native (provider.submitTransaction evaluation.transaction)) == evaluation.transaction.id) "explicit submission ID"
    let budgets ← native (provider.asEvaluator.evaluate evaluation)
    check (Evaluation.totals budgets.redeemers == (1000, 1000)) "provider evaluation callback executes native evaluator"
  check (((← calls.get).filter (· == "submit")).length == 2) "submit count"
  let empty : Cometa.Provider := { backend with
    getUnspentOutputsRaw := some fun _ => pure [],
    getRewardsRaw := some fun _ => EIO.ofExcept (Lovelace.ofNat 0),
    getUnspentOutputByNftRaw := some fun _ => pure none,
    resolveUnspentOutputsRaw := some fun _ => pure [],
    resolveDatumRaw := some fun _ => pure none }
  let empty ← native empty.throughNative
  check ((← native (empty.getUnspentOutputs address)).items.isEmpty) "empty address query"
  check ((← native (empty.getRewards reward)).value == 0) "zero rewards"
  check ((← native (empty.getUnspentOutputByNft asset)).isNone) "NFT absence"
  check ((← native (empty.resolveDatum datum.hash)).isNone) "datum absence"
  let AssetId.native policy _ := asset | throw (IO.userError "test asset")
  for nameBytes in [ByteArray.empty, ⟨Array.replicate 32 0xff⟩] do
    let name ← native (EIO.ofExcept (AssetName.ofBytes nameBytes))
    let selected := AssetId.native policy name
    let output ← native (UTxO.create first.reference (← native (Output.create address
      (Value.lovelace 5000000 + Value.singleton selected 1))))
    let lookup : Cometa.Provider := { backend with getUnspentOutputsWithAssetRaw := some fun destination observed => do
      unless destination.toBytes == address.toBytes && observed == selected do throw (.invalidInput "asset boundary changed")
      pure [output] }
    let lookup ← native lookup.throughNative
    check ((← native (lookup.getUnspentOutputsWithAsset address selected)).items.length == 1) "empty/max asset name"
  let adaLookup : Cometa.Provider := { backend with getUnspentOutputsWithAssetRaw := some fun _ observed => do
    unless observed == .ada do throw (.invalidInput "ADA asset changed")
    pure [second] }
  let adaLookup ← native adaLookup.throughNative
  check ((← native (adaLookup.getUnspentOutputsWithAsset address .ada)).items.length == 1) "native ADA asset identifier"
  let inputs ← native (InputSet.ofList [first.reference, second.reference])
  let missing ← native (empty.resolveUnspentOutputs inputs)
  check (missing.missing == inputs.references) "partial absence reported in request order"
  reject (empty.resolveAll inputs) "incomplete resolution"
  let noneRequested ← native (InputSet.ofList [])
  check ((← native (empty.resolveAll noneRequested)).items.isEmpty) "empty resolution"
  let subset : Cometa.Provider := { empty with resolveUnspentOutputsRaw := some fun _ => pure [second] }
  let subset ← native subset.throughNative
  check ((← native (subset.resolveUnspentOutputs inputs)).missing == [first.reference]) "partial native resolution"

-- ERRORS, VALIDATORS AND LIFETIME --------------------------------------------

private def failures : IO Unit := do
  let (address, reward, asset, first, second, datum, _) ← native fixtures
  let evaluation ← request
  let inputs ← native (InputSet.ofList [first.reference])
  let absent : Cometa.Provider := { networkMagic := 2 }
  let absent ← native absent.throughNative
  unsupported absent.getParameters
  unsupported (absent.getUnspentOutputs address)
  unsupported (absent.getRewards reward)
  unsupported (absent.getUnspentOutputsWithAsset address asset)
  unsupported (absent.getUnspentOutputByNft asset)
  unsupported (absent.resolveUnspentOutputs inputs)
  unsupported (absent.resolveDatum datum.hash)
  unsupported (absent.confirmTransaction evaluation.transaction.id 0)
  unsupported (absent.submitTransaction evaluation.transaction)
  unsupported (absent.asEvaluator.evaluate evaluation)
  let failed : Cometa.Provider := { absent with
    getParametersRaw := some fun _ => fail, getUnspentOutputsRaw := some fun _ => fail,
    getRewardsRaw := some fun _ => fail, getUnspentOutputsWithAssetRaw := some fun _ _ => fail,
    getUnspentOutputByNftRaw := some fun _ => fail, resolveUnspentOutputsRaw := some fun _ => fail,
    resolveDatumRaw := some fun _ => fail, confirmTransactionRaw := some fun _ _ => fail,
    submitTransactionRaw := some fun _ => fail, evaluateRaw := some fun _ => fail }
  for provider in [failed, ← native failed.throughNative] do
    sentinel provider.getParameters
    sentinel (provider.getUnspentOutputs address)
    sentinel (provider.getRewards reward)
    sentinel (provider.getUnspentOutputsWithAsset address asset)
    sentinel (provider.getUnspentOutputByNft asset)
    sentinel (provider.resolveUnspentOutputs inputs)
    sentinel (provider.resolveDatum datum.hash)
    sentinel (provider.confirmTransaction evaluation.transaction.id 0)
    sentinel (provider.submitTransaction evaluation.transaction)
    sentinel (provider.asEvaluator.evaluate evaluation)
  for outputs in [[first, first], [second]] do
    let bad : Cometa.Provider := { absent with resolveUnspentOutputsRaw := some fun _ => pure outputs }
    let bad ← native bad.throughNative
    reject (bad.resolveUnspentOutputs inputs) "duplicate/extraneous references"
  let bad : Cometa.Provider := { absent with
    getUnspentOutputsRaw := some fun _ => pure [first, first],
    getUnspentOutputsWithAssetRaw := some fun _ _ => pure [second],
    getUnspentOutputByNftRaw := some fun _ => pure (some second),
    resolveDatumRaw := some fun _ => do some <$> EncodedPlutusData.ofCbor (← bytes "01"),
    submitTransactionRaw := some fun _ => pure first.reference.transactionId,
    evaluateRaw := some fun _ => Redeemers.ofList [] }
  let bad ← native bad.throughNative
  reject (bad.getUnspentOutputs address) "duplicate address results"
  reject (bad.getUnspentOutputsWithAsset address asset) "asset absent"
  reject (bad.getUnspentOutputByNft asset) "NFT quantity"
  reject (bad.getUnspentOutputByNft .ada) "ADA is not NFT"
  reject (bad.resolveDatum datum.hash) "different encoding hash"
  reject (bad.submitTransaction evaluation.transaction) "wrong submitted ID"
  reject (bad.asEvaluator.evaluate evaluation) "missing redeemers"
  reject (bad.getUnspentOutputs reward.toAddress) "reward account query"
  let foreignAddress ← native (Address.ofBytes (← native (bytes ("60" ++ String.ofList (List.replicate 56 '2')))))
  let wrongAddress : Cometa.Provider := { absent with getUnspentOutputsRaw := some fun _ => pure [first] }
  reject (wrongAddress.getUnspentOutputs foreignAddress) "wrong destination"
  reject (Cometa.Provider.throughNative { absent with name := "bad" ++ String.singleton (Char.ofNat 0) }) "NUL name"
  reject (Cometa.Provider.throughNative { absent with name := String.ofList (List.replicate 256 'x') }) "long name"
  let _ ← native (Cometa.Provider.throughNative { absent with name := String.ofList (List.replicate 255 'x') })
  let inner : Cometa.Provider := { absent with getRewardsRaw := some fun _ => EIO.ofExcept (Lovelace.ofNat 42) }
  let inner ← native inner.throughNative
  let outer : Cometa.Provider := { absent with getRewardsRaw := some fun account => inner.getRewards account }
  let outer ← native outer.throughNative
  for _ in [:30] do
    check ((← native (outer.getRewards reward)).value == 42) "reentrant provider callback"
    sentinel ((← native failed.throughNative).resolveDatum datum.hash)

/-- Run all provider operations without contacting a network. -/
def run : IO Unit := do
  operations
  failures
  IO.println "Provider native callbacks and checked observations passed"

end Tests.Provider
