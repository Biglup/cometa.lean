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

/-! Offline connected lifecycle regression tests. All provider observations and
secret material are synthetic. Native building, signing and evaluation execute. -/
namespace Tests.Workflow
open Cometa

-- FIXTURES -------------------------------------------------------------------
private def check (condition : Bool) (message : String) : EIO Error Unit :=
  unless condition do throw (.invalidInput message)
private def reject (action : EIO Error α) (message : String) : EIO Error Unit := do
  match ← action.toBaseIO with
  | .error _ => pure ()
  | .ok _ => throw (.invalidInput message)

private def fixture (key : Hash 28) : EIO Error (Workflow.Request × UTxO) := do
  let address ← Address.ofBytes (⟨#[0x60]⟩ ++ key.bytes)
  let input ← UTxO.create ⟨← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩), 0⟩
    (← Output.create address (Value.lovelace 10000000))
  let models ← CostModels.ofList []
  let child ← SubTransaction.create (← SubTransactionBody.create {
    inputs := ← InputSet.ofList [], outputs := #[] }) (← WitnessSet.create {}) models
  let tx ← Transaction.ofBody (← TransactionBody.create {
    inputs := ← InputSet.ofList [input.reference],
    outputs := #[← Output.create address (Value.lovelace 2000000)],
    subTransactions := some (← SubTransactions.ofList [child]),
    fee := ← EIO.ofExcept (Lovelace.ofNat 0) })
  let defaults ← ProtocolParameters.nativeDefaults
  let parameters ← ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381, adaPerUtxoByte := 4310, maxTxSize := 16384,
    maxValueSize := 5000, protocolVersion := ⟨12, 0⟩,
    maxTxExUnits := ⟨100000000, 100000000000⟩ }
  let build : Building.Request := {
    balancing := { transaction := tx, available := [input], changeAddress := address, parameters },
    topLevel := ⟨models, [], [key]⟩, subTransactions := [⟨models, [], [key]⟩],
    slots := ⟨0, 0, 1000⟩, allowNativeDefaults := true }
  return ({ networkMagic := 1, network := .testnet, build }, input)

-- CONNECTED WORKFLOW ---------------------------------------------------------
private def exercise (secret : Secret) : EIO Error Unit := do
  let wallet ← Wallet.fromEd25519 secret secret
  let key ← wallet.publicKey secret
  let (request, input) ← fixture key.keyHash
  let parameters ← IO.mkRef request.build.balancing.parameters
  let outputs ← IO.mkRef [input]
  let submissions ← IO.mkRef 0
  let confirmations ← IO.mkRef 0
  let signs ← IO.mkRef 0
  let provider : Provider := {
    networkMagic := 1,
    getParametersRaw := some fun _ => parameters.get,
    getUnspentOutputsRaw := some fun _ => outputs.get,
    resolveUnspentOutputsRaw := some fun refs => return (← outputs.get).filter (fun u => refs.references.contains u.reference),
    submitTransactionRaw := some fun tx => do submissions.modify (· + 1); return tx.id,
    confirmTransactionRaw := some fun _ _ => do confirmations.modify (· + 1); return true }
  let signer : Signing.Signer := ⟨fun req => do
    signs.modify (· + 1)
    (Signing.software wallet secret).sign req⟩
  let prepared ← Workflow.prepare provider request
  check ((← submissions.get) == 0 && (← signs.get) == 0) "preparation performed delivery/signing"
  reject (Workflow.prepare { provider with networkMagic := 2 } request) "wrong provider network accepted"
  reject (Workflow.prepare provider { request with network := .mainnet }) "wrong address network accepted"
  reject (Workflow.prepare provider { request with funding := [input.output.address, input.output.address] }) "duplicate funding accepted"
  let conflicting ← UTxO.create input.reference (← Output.create input.output.address (Value.lovelace 11000000))
  reject (Workflow.prepare { provider with getUnspentOutputsRaw := some fun _ => pure [conflicting] }
    { request with funding := [input.output.address] }) "conflicting observations accepted"
  outputs.set []
  reject (Workflow.prepare provider request) "missing required input accepted"
  outputs.set [input]
  let plan : Workflow.SigningPlan := ⟨[⟨key.keyHash, none⟩], [[⟨key.keyHash, none⟩]]⟩
  reject (Workflow.sign prepared { plan with subTransactions := [] } signer) "incomplete signing plan accepted"
  let evaluations ← IO.mkRef 0
  let finalEvaluator : TxEvaluator := ⟨fun evaluation => do
    evaluations.modify (· + 1)
    check ((← evaluation.transaction.keyWitnesses).map (·.witnesses.length) == some 1) "final evaluation missed parent signature"
    let children := ((← evaluation.transaction.body).view.subTransactions.map SubTransactions.transactions).getD []
    check (children.all (fun child => child.witnesses.keys.map (·.witnesses.length) == some 1)) "final evaluation missed child signature"
    TxEvaluator.native.evaluateRaw evaluation⟩
  let ready ← Workflow.sign prepared plan signer finalEvaluator
  check ((← evaluations.get) == 2 && (← signs.get) == 2 && (← submissions.get) == 0) "sign/evaluation count"
  check (ready.transaction.id != prepared.built.transaction.id) "parent identity did not commit signed child"
  check (← (← ready.transaction.keyWitnesses).getD (← VKeyWitnessSet.ofList []) |>.verifyTransaction ready.transaction.id)
    "parent signature invalid after child installation"
  match ← Workflow.submitAndConfirm provider ready 100 with
  | .confirmed id => check (id == ready.transaction.id) "confirmed wrong ID"
  | _ => throw (.invalidInput "expected confirmed outcome")
  check ((← submissions.get) == 1 && (← confirmations.get) == 1) "delivery repeated callbacks"
  match ← Workflow.submitAndConfirm { provider with confirmTransactionRaw := some fun _ _ => pure false } ready 0 with
  | .pending _ => pure ()
  | _ => throw (.invalidInput "expected pending outcome")
  let failing := { provider with submitTransactionRaw := some fun _ => do
    submissions.modify (· + 1); throw (.invalidInput "unknown acceptance") }
  let before ← submissions.get
  match ← Workflow.submitAndConfirm failing ready 100 with
  | .submissionUnknown id _ => check (id == ready.transaction.id) "unknown submission lost expected ID"
  | _ => throw (.invalidInput "submission error lost")
  check ((← submissions.get) == before + 1 && (← confirmations.get) == 1) "submission was retried or confirmed after failure"
  match ← Workflow.submitAndConfirm { provider with submitTransactionRaw := some fun _ => pure input.reference.transactionId } ready 0 with
  | .submissionUnknown _ _ => pure ()
  | _ => throw (.invalidInput "wrong submitted ID accepted")
  match ← Workflow.submitAndConfirm { provider with confirmTransactionRaw := some fun _ _ => throw (.invalidInput "confirmation unavailable") } ready 0 with
  | .confirmationUnknown _ _ => pure ()
  | _ => throw (.invalidInput "confirmation error lost")
  let before ← submissions.get
  outputs.set []
  reject (Workflow.submitAndConfirm provider ready 0) "spent input submitted"
  outputs.set [conflicting]
  reject (Workflow.submitAndConfirm provider ready 0) "changed input submitted"
  outputs.set [input]
  parameters.set (← ProtocolParameters.create { request.build.balancing.parameters.view with minFeeA := 45 })
  reject (Workflow.submitAndConfirm provider ready 0) "changed parameters submitted"
  check ((← submissions.get) == before) "preflight failure reached submission"
  let refreshed ← Workflow.prepare provider request
  check (refreshed.request.balancing.parameters.view.minFeeA == 45) "preparation retained stale protocol parameters"
  for network in [Network.testnet, .mainnet] do
    let account ← RewardAccount.create network (.key key.keyHash)
    let withdrawals ← Withdrawals.ofList [⟨account, ← EIO.ofExcept (Lovelace.ofNat 10)⟩]
    let models ← CostModels.ofList []
    let child ← SubTransaction.create (← SubTransactionBody.create {
      inputs := ← InputSet.ofList [], outputs := #[], withdrawals := some withdrawals })
      (← WitnessSet.create {}) models
    let original ← EIO.ofExcept (← request.build.balancing.transaction.body).toConfig
    let tx ← Transaction.ofBody (← TransactionBody.create { original with
      withdrawals := some withdrawals, subTransactions := some (← SubTransactions.ofList [child]) })
    let spending := { request with build := { request.build with balancing := { request.build.balancing with transaction := tx } } }
    let rewards := { provider with getRewardsRaw := some fun _ => EIO.ofExcept (Lovelace.ofNat 15) }
    reject (Workflow.prepare rewards spending) "aggregate reward excess or reward network mismatch accepted"
  let datum ← EncodedPlutusData.ofData (.integer 0)
  let declared ← Redeemers.ofList [← Redeemer.create .spend 0 datum ⟨10, 20⟩]
  let equal ← Redeemers.ofList [← Redeemer.create .spend 0 datum ⟨10, 20⟩]
  let larger ← Redeemers.ofList [← Redeemer.create .spend 0 datum ⟨11, 20⟩]
  let _ ← EIO.ofExcept (Workflow.checkDeclared declared equal)
  reject (EIO.ofExcept (Workflow.checkDeclared declared larger)) "signed budget increase accepted"

/-- Run scoped native signing and connected provider lifecycle regressions. -/
def run : IO Unit := IO.FS.withTempFile fun handle path => do
  handle.write ⟨(Array.range 32).map Nat.toUInt8⟩
  handle.flush
  (Secret.withFile path exercise).toIO (IO.userError ∘ toString)
  IO.println "Connected preparation, signed-batch evaluation and explicit delivery passed"
end Tests.Workflow
