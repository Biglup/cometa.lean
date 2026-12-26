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

/-! Complete offline connected workflow with a simulated provider. The generated
key and input are public synthetic fixtures, never suitable for real funds.
The explicit delivery step contacts only the local provider callback below. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------
private def preparePayment (secret : Secret) : EIO Error (Provider × Workflow.Ready) := do
  let wallet ← Wallet.fromEd25519 secret secret
  let key ← wallet.publicKey secret
  let address ← Address.ofBytes (⟨#[0x60]⟩ ++ key.keyHash.bytes)
  let input ← UTxO.create ⟨← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩), 0⟩
    (← Output.create address (Value.lovelace 10000000))
  let defaults ← ProtocolParameters.nativeDefaults
  let parameters ← ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381, adaPerUtxoByte := 4310, maxTxSize := 16384, maxValueSize := 5000 }
  let provider : Provider := {
    name := "Offline simulated chain", networkMagic := 1,
    getParametersRaw := some fun _ => pure parameters,
    getUnspentOutputsRaw := some fun _ => pure [input],
    resolveUnspentOutputsRaw := some fun refs => pure (if refs.references.contains input.reference then [input] else []),
    submitTransactionRaw := some fun transaction => pure transaction.id,
    confirmTransactionRaw := some fun _ _ => pure false }
  let intent ← Transaction.ofBody (← TransactionBody.create {
    inputs := ← InputSet.ofList [], outputs := #[← Output.create address (Value.lovelace 2000000)],
    fee := ← EIO.ofExcept (Lovelace.ofNat 0) })
  let build : Building.Request := {
    balancing := { transaction := intent, available := [], changeAddress := address, parameters },
    topLevel := ⟨← CostModels.ofList [], [], [key.keyHash]⟩, slots := ⟨0, 0, 1000⟩ }
  let prepared ← Workflow.prepare provider { networkMagic := 1, network := .testnet, build, funding := [address] }
  let ready ← Workflow.sign prepared ⟨[⟨key.keyHash, none⟩], []⟩ (Signing.software wallet secret)
  return (provider, ready)

private def simulateDelivery (provider : Provider) (ready : Workflow.Ready) : EIO Error String := do
  match ← Workflow.submitAndConfirm provider ready 0 with
  | .confirmed id => return s!"Simulated confirmation: {id}"
  | .pending id => return s!"Simulated submission, still pending: {id}"
  | .submissionUnknown id _ => return s!"Simulated submission outcome unknown: {id}"
  | .confirmationUnknown id _ => return s!"Simulated confirmation outcome unknown: {id}"

-- ENTRY POINT ----------------------------------------------------------------
/-- Prepare, sign, review and explicitly simulate delivery with one error boundary. -/
def main : IO UInt32 := do
  try
    IO.FS.withTempFile fun handle path => do
      handle.write ⟨(Array.range 32).map Nat.toUInt8⟩
      handle.flush
      let (provider, ready) ← (Secret.withFile path preparePayment).toIO (IO.userError ∘ toString)
      IO.println s!"Signed review ID: {ready.transaction.id}; minimum fee: {ready.fee.total.value} lovelace"
      IO.println (← (simulateDelivery provider ready).toIO (IO.userError ∘ toString))
      IO.println "All provider effects were simulated locally. Nothing was submitted to a network."
      return 0
  catch error => IO.eprintln s!"{error}"; return 1
