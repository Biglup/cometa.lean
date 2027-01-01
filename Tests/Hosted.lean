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

/-! Optional native Blockfrost conformance against a loopback-only HTTP fixture.
No real project credential, public service or funded wallet is used. -/
open Cometa

-- CHECKED OPERATIONS ---------------------------------------------------------
private def check (value : Bool) (message : String) : EIO Error Unit :=
  unless value do throw (.invalidInput message)
private def reject (action : EIO Error α) (message : String) : EIO Error Unit := do
  match ← action.toBaseIO with
  | .error _ => pure ()
  | .ok _ => throw (.invalidInput message)

private def evaluationRequest (mode : String) : EIO Error Evaluation.Request := do
  let program ← EIO.ofExcept (Hex.toBytes "450100002499")
  let script ← Script.ofPlutus .v3 program
  let address ← Address.ofBytes (⟨#[0x70]⟩ ++ script.hash.bytes)
  let datum ← EncodedPlutusData.ofCbor (← EIO.ofExcept (Hex.toBytes "182a"))
  let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  let reference : OutputReference := ⟨id, 0⟩
  let asset : AssetId := .native (← EIO.ofExcept (PolicyId.ofBytes ⟨Array.replicate 28 1⟩))
    (← EIO.ofExcept (AssetName.ofBytes ⟨#[0x41]⟩))
  let value := Value.lovelace 5000000 +
    if mode == "evalasset" then Value.singleton asset 2 else Value.zero
  let referenceScript ← if mode == "evalnative" then
    some <$> Script.ofNative (.invalidBefore 0)
  else
    pure (if mode == "evalref" then some script else none)
  let resolved ← UTxO.create reference (← Output.create address value
    (if mode == "evalhash" then .hash datum.hash else .inline datum) referenceScript)
  let redeemer ← Redeemer.create .spend 0 datum ⟨0, 0⟩
  let models ← CostModels.ofList []
  let witnesses ← WitnessSet.create {
    scripts := [script], redeemers := some (← Redeemers.ofList [redeemer]) }
  let body ← TransactionBody.create {
    inputs := ← InputSet.ofList [reference], outputs := #[← Output.create address (Value.lovelace 1000000)],
    fee := ← EIO.ofExcept (Lovelace.ofNat 200000), scriptDataHash := ← witnesses.scriptDataHash models }
  return {
    transaction := ← Transaction.withWitnesses body witnesses models,
    resolvedInputs := [resolved], slots := ⟨0, 0, 1000⟩, costModels := models,
    protocolMajor := 10, maximumExUnits := ⟨1000, 1000⟩ }

private def exercise (library : System.FilePath) (endpoint mode : String) (secret : Secret) : EIO Error Unit := do
  let address ← Address.ofString "addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz"
  let config : Blockfrost.Config := {
    library, networkMagic := 1, endpoint := some endpoint,
    maximumRequests := if mode == "budget" then 1 else 256,
    maximumResponseBytes := if mode == "size" then 20 else 8388608,
    requestTimeoutMs := if mode == "timeout" then 30 else 10000 }
  let retained ← IO.mkRef (none : Option Provider)
  let action := Blockfrost.withProvider config secret fun provider => do
    retained.set (some provider)
    check provider.evaluateRaw.isSome "remote evaluator not advertised"
    if mode.startsWith "eval" then
      let request ← evaluationRequest mode
      if ["evalmissing", "evalextra", "evalpointer", "evalnegative", "evalfailure", "evalover", "evalbadjson", "evalhttp", "evalnative"].contains mode then
        reject (provider.asEvaluator.evaluate request) "invalid evaluation accepted"
      else
        let result ← provider.asEvaluator.evaluate request
        check (Evaluation.totals result.redeemers == (17, 23)) "remote execution budget"
    else if mode == "params" || mode == "badparams" || mode == "badmodels" then
      let parameters ← provider.getParameters
      check (parameters.view.adaPerUtxoByte == 4310 && parameters.view.minFeeA == 44) "parameter parsing"
    else if mode == "datum" || mode == "baddatum" || mode == "absentdatum" then
      let data ← EncodedPlutusData.ofData (.integer 42)
      let found ← provider.resolveDatum data.hash
      check (found.isSome == (mode != "absentdatum")) "optional datum absence"
    else if mode == "rewards" then
      let account ← RewardAccount.ofString "stake_test1uqehkck0lajq8gr28t9uxnuvgcqrc6070x3k9r8048z8y5gssrtvn"
      check ((← provider.getRewards account).value == 1234) "reward parsing"
    else if mode == "resolve" || mode == "spent" then
      let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
      let found ← provider.resolveUnspentOutputs (← InputSet.ofList [⟨id, 0⟩])
      check (found.items.length == if mode == "spent" then 0 else 1) "current unspent resolution"
    else if mode == "confirm" || mode == "pending" then
      let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
      check (!(← provider.confirmTransaction id 0)) "zero confirmation timeout"
      check ((← provider.confirmTransaction id (if mode == "confirm" then 10000 else 50)) == (mode == "confirm")) "bounded confirmation"
    else if mode == "submit" || mode == "wrongid" then
      let tx ← Transaction.ofBody (← TransactionBody.create {
        inputs := ← InputSet.ofList [], outputs := #[], fee := ← EIO.ofExcept (Lovelace.ofNat 0) })
      let _ ← provider.submitTransaction tx
    else if mode == "nft" || mode == "absentnft" || mode == "asset" then
      let asset : AssetId := .native (← EIO.ofExcept (PolicyId.ofBytes ⟨Array.replicate 28 1⟩))
        (← EIO.ofExcept (AssetName.ofBytes ⟨#[0x41]⟩))
      if mode == "asset" then
        check ((← provider.getUnspentOutputsWithAsset address asset).items.length == 1) "asset query"
      else
        check ((← provider.getUnspentOutputByNft asset).isSome == (mode == "nft")) "optional NFT location"
    else
      let found ← provider.getUnspentOutputs address
      check (found.items.length == if mode == "pagination" then 100 else 1) "address query"
      if mode == "exception" then throw (.invalidInput "intentional scope exception")
  if ["badjson", "missing", "badparams", "badmodels", "baddatum", "wrongid", "badscript", "budget", "size", "timeout", "http", "exception", "pageerror"].contains mode then
    reject action ("invalid hosted response accepted: " ++ mode)
  else action
  let some escaped ← retained.get | throw (.invalidInput "missing escaped provider")
  reject (escaped.getUnspentOutputs address) "scope failed to revoke escaped provider"
  reject (NativeProvider.withFactory "relative.so" 1 ByteArray.empty secret fun _ => pure ()) "relative plugin path accepted"
  reject (NativeProvider.withFactory "/missing-provider.so" 1 ByteArray.empty secret fun _ => pure ()) "missing plugin accepted"

-- ENTRY POINT ----------------------------------------------------------------
/-- Run one HTTP fixture mode. Python supplies only a generated loopback endpoint. -/
def main (args : List String) : IO UInt32 := do
  let [library, endpoint, mode, credential] := args
    | IO.eprintln "Usage: hostedTests PLUGIN LOOPBACK_ENDPOINT MODE SYNTHETIC_TOKEN_FILE"; return 1
  try
    (Secret.withFile credential (exercise library endpoint mode)).toIO (IO.userError ∘ toString)
    IO.println s!"Hosted fixture passed: {mode}"
    return 0
  catch error => IO.eprintln s!"{error}"; return 1
