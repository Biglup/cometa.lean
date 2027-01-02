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

/-! Offline real-native balancing, checked selector injection and immutable intent
checks. Synthetic inputs, pool state and amounts; nothing is signed/submitted. -/
namespace Tests.Balancing
open Cometa

-- FIXTURES -------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid balancing accepted: " ++ label))
private def hash (value : UInt8) : EIO Error (Hash 28) := EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 28 value⟩)
private def coin (value : Nat) : EIO Error Lovelace := EIO.ofExcept (Lovelace.ofNat value)
private def address (key : UInt8 := 1) : EIO Error Address := do Address.ofBytes (⟨#[0x60]⟩ ++ (← hash key).bytes)
private def utxo (index : UInt64) (amount : Int := 5000000) (assets : Value := Value.zero) : EIO Error UTxO := do
  let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  UTxO.create ⟨id, index⟩ (← Output.create (← address) (Value.lovelace amount + assets))
private def parameters : EIO Error ProtocolParameters := do
  let defaults ← ProtocolParameters.nativeDefaults
  ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381,
    adaPerUtxoByte := 4310, maxTxSize := 16384, maxValueSize := 5000,
    keyDeposit := 2000000, poolDeposit := 1000, protocolVersion := ⟨12, 0⟩ }
private def transaction (inputs : List UTxO := []) (amount : Int := 2000000) (fee : Nat := 0) : EIO Error Transaction := do
  Transaction.ofBody (← TransactionBody.create {
    inputs := ← InputSet.ofList (inputs.map UTxO.reference),
    outputs := #[← Output.create (← address 2) (Value.lovelace amount)], fee := ← coin fee,
    invalidBefore := some 10, invalidAfter := some 1000, network := some .testnet })
private def configure (tx : Transaction) (change : TransactionBody.Config → TransactionBody.Config) : EIO Error Transaction := do
  let config ← EIO.ofExcept (← tx.body).toConfig
  Transaction.ofBody (← TransactionBody.create (change config))
private def request : EIO Error Balancing.Request := do
  return {
    transaction := ← transaction, available := [← utxo 0, ← utxo 1 3000000],
    changeAddress := ← address, parameters := ← parameters }

-- NATIVE LOOP AND VALIDATORS -------------------------------------------------

private def payments : IO Unit := do
  let request ← native request
  let original := request.transaction.toCbor
  for selector in [CoinSelector.largestFirst, CoinSelector.randomImproveWithOptions 42 .minimal,
      CoinSelector.randomImproveWithSeed 42, CoinSelector.randomImproveWithOptions 42 .optimal,
      CoinSelector.throughNative CoinSelector.largestFirst] do
    let result ← native (Balancing.balance request selector)
    check (result.accounting.balanced && result.after.fee > 155381 && result.iterations > 1) "native fee iteration"
    check (result.after.outputs.length > result.before.outputs.length) "appended change"
    check (result.before.intent == result.after.intent && request.transaction.toCbor == original) "intent and source unchanged"
    check (result.after.fee ≥ result.after.minimumFee) "covers native fee plus modeled witnesses"
    reject (EIO.ofExcept (Balancing.checkObservations request result.reserved result.before
      { result.after with balanced := false })) "unbalanced observation"
    reject (EIO.ofExcept (Balancing.checkObservations request result.reserved result.before
      { result.after with outputs := [] })) "requested outputs lost"
    reject (EIO.ofExcept (Balancing.checkObservations request result.reserved result.before
      { result.after with fee := 0 })) "insufficient fee observation"
    reject (EIO.ofExcept (Balancing.checkObservations request result.reserved result.before
      { result.after with inputs := [] })) "missing selection observation"
  let input ← native (utxo 0)
  let tx ← native (transaction [input] 2000000 500000)
  let result ← native (Balancing.balance { request with transaction := tx })
  check (result.after.inputs.contains input.reference && result.after.fee ≥ 500000) "mandatory preselection and fee floor"
  let padded ← native (Balancing.balance { request with foreignSignatures := 2 })
  let normal ← native (Balancing.balance request)
  check (padded.after.fee > normal.after.fee) "foreign witnesses priced"
  let custom : CoinSelector := ⟨fun selection => CoinSelector.largestFirst.selectRaw selection⟩
  check (← native (Balancing.balance request custom)).accounting.balanced "custom callback injection"
  let reentrant : CoinSelector := ⟨fun selection => do
    let nested ← Balancing.balance request
    unless nested.accounting.balanced do throw (.invalidInput "Reentrant balance failed")
    CoinSelector.largestFirst.selectRaw selection⟩
  check (← native (Balancing.balance request reentrant)).accounting.balanced "reentrant balancing callback"
  let bad : CoinSelector := ⟨fun _ => pure ⟨[], [], []⟩⟩
  reject (Balancing.balance request bad) "invalid custom selection"
  let failing : CoinSelector := ⟨fun _ => throw (.unsupported "selector sentinel")⟩
  for _ in List.range 15 do
    match ← (Balancing.balance request failing).toIO' with
    | .error (.unsupported "selector sentinel") => pure ()
    | _ => throw (IO.userError "Balancer lost selector error")
    let _ ← native (Balancing.balance request)
  reject (Balancing.balance { request with maximumIterations := 1 }) "iteration cap"
  check (request.transaction.toCbor == original) "failed iteration leaves source unchanged"

private def assetsAndBatch : IO Unit := do
  let request ← native request
  let asset := AssetId.native (← native (hash 3)) (← native (EIO.ofExcept (AssetName.ofBytes ByteArray.empty)))
  let input ← native (utxo 0 9000000 (Value.singleton asset 10))
  let output ← native (Output.create (← native (address 2)) (Value.lovelace 2000000 + Value.singleton asset 7))
  let tx ← native (configure request.transaction fun c => { c with outputs := #[output], mint := some (Value.singleton asset (-2)) })
  let result ← native (Balancing.balance { request with transaction := tx, available := [input] })
  check ((CoinSelection.totalOutputs (result.after.outputs.drop 1)).quantity asset == 1) "native multiasset change and burn"
  let minted ← native (configure request.transaction fun c => { c with outputs := #[output], mint := some (Value.singleton asset 7) })
  check (← native (Balancing.balance { request with transaction := minted })).accounting.balanced "mint covers requested tokens"
  let subInput ← native (utxo 2 2000000)
  let subBody ← native (SubTransactionBody.create {
    inputs := ← native (InputSet.ofList [subInput.reference]),
    outputs := #[← native (Output.create (← native (address 2)) (Value.lovelace 3000000))] })
  let models ← native (CostModels.ofList [])
  let sub ← native (SubTransaction.create subBody (← native (WitnessSet.create {})) models)
  let set ← native (SubTransactions.ofList [sub])
  let batch ← native (configure request.transaction fun c => { c with subTransactions := some set })
  let result ← native (Balancing.balance { request with transaction := batch, available := request.available ++ [subInput] })
  check (result.accounting.balanced && !result.after.inputs.contains subInput.reference) "batch deficit funded without reselecting sub input"
  check ((result.accounting.subTransactions.map fun level => level.imbalance.quantity .ada) == [-1000000]) "sub intent unchanged"
  let refs ← native (InputSet.ofList [subInput.reference])
  let referenceTx ← native (configure request.transaction fun c => { c with referenceInputs := some refs })
  let result ← native (Balancing.balance { request with transaction := referenceTx, available := request.available ++ [subInput] })
  check (!result.after.inputs.contains subInput.reference) "top reference reserved"
  let reward ← native (RewardAccount.create .testnet (.key (← native (hash 4))))
  let withdrawals ← native (Withdrawals.ofList [⟨reward, ← native (coin 1000000)⟩])
  let deposits ← native (DirectDeposits.ofList [⟨reward, ← native (coin 100000)⟩])
  let donation ← native (coin 50000)
  let tx ← native (configure request.transaction fun c => { c with
    withdrawals := some withdrawals, directDeposits := some deposits, donation := some donation })
  check (← native (Balancing.balance { request with transaction := tx })).accounting.balanced "withdrawal donation direct-deposit balancing"

private def poolState : IO Unit := do
  let request ← native request
  let operator ← native (hash 7)
  let pool ← native (PoolParameters.create {
    operatorKeyHash := operator, vrfKeyHash := ← native (EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 32 0⟩)),
    pledge := 100, cost := 10, margin := ← native (EIO.ofExcept (UnitInterval.ofFraction 1 2)),
    rewardAccount := ← native (RewardAccount.create .testnet (.key operator)),
    owners := ← native (PoolOwners.ofList [← native (hash 8), ← native (hash 9)]), relays := ← native (Relays.ofList []) })
  let certs ← native (Certificates.ofList [← native (Certificate.create (.poolRegistration pool))])
  let tx ← native (configure request.transaction fun c => { c with certificates := some certs })
  let unknown ← native (Balancing.balance { request with transaction := tx })
  let known ← native (Balancing.balance { request with transaction := tx, latestPools := [pool] })
  check (known.after.fee < unknown.after.fee) "pool owner exemption reduces estimated fee"
  check (known.accounting.topLevel.breakdown.implicitCoin.deposits == 1000) "pool state does not waive deposit"
  reject (Balancing.balance { request with transaction := tx, latestPools := [pool, pool] }) "duplicate pool state"
  let subInput ← native (utxo 3 2000000)
  let childBody ← native (SubTransactionBody.create {
    inputs := ← native (InputSet.ofList [subInput.reference]),
    outputs := #[← native (Output.create (← native (address 2)) (Value.lovelace 2000000))], certificates := some certs })
  let child ← native (SubTransaction.create childBody (← native (WitnessSet.create {})) (← native (CostModels.ofList [])))
  let children ← native (SubTransactions.ofList [child])
  let batch ← native (configure tx fun c => { c with subTransactions := some children })
  let result ← native (Balancing.balance { request with transaction := batch, available := request.available ++ [subInput] })
  check (result.accounting.balanced && result.accounting.repeatedPoolDepositCredit == 1000) "native repeated pool batch correction"

private def boundaries : IO Unit := do
  let request ← native request
  reject (Balancing.balance { request with available := [] }) "insufficient funds"
  reject (Balancing.balance { request with available := request.available ++ request.available }) "duplicate inputs"
  reject (Balancing.balance { request with maximumBytes := 1 }) "resource envelope"
  reject (Balancing.balance { request with maximumIterations := 0 }) "zero iteration limit"
  reject (Balancing.balance { request with foreignSignatures := 18446744073709551615 }) "witness multiplication bound"
  reject (Balancing.balance { request with available := [← native (utxo 0 18446744073709551615)] }) "aggregate bound"
  let defaults := request.parameters.view
  let huge ← native (ProtocolParameters.create { defaults with
    minFeeA := 18446744073709551615 })
  reject (Balancing.balance { request with parameters := huge }) "fee overflow guard"
  let paddedSize ← native (ProtocolParameters.create { defaults with maxTxSize := 300 })
  reject (Balancing.balance { request with parameters := paddedSize, foreignSignatures := 10 }) "estimated signed size"
  let tiny ← native (ProtocolParameters.create { defaults with maxTxSize := 1 })
  reject (Balancing.balance { request with parameters := tiny }) "final transaction size"
  let tx ← native (transaction [] 1)
  reject (Balancing.balance { request with transaction := tx }) "original output minimum ada"
  let script ← native (Script.ofNative (.signature (← native (hash 1))))
  let input ← native (utxo 0)
  let output ← native (Output.create input.output.address input.output.value.val .none (some script))
  let refInput ← native (UTxO.create input.reference output)
  let priced ← native (ProtocolParameters.create { request.parameters.view with
    refScriptCostPerByte := ← native (EIO.ofExcept (NonnegativeRational.ofFraction 15 1)) })
  let result ← native (Balancing.balance { request with available := [refInput], parameters := priced })
  let quote ← native (Fee.batchQuote result.transaction [refInput] priced)
  check (quote.reference.value > 0 && result.after.fee ≥ quote.total.value) "spent reference script priced"
  let config ← native (EIO.ofExcept (← native request.transaction.body).toConfig)
  let withScript ← native (Output.create output.address (Value.lovelace 2000000) .none (some script))
  let created ← native (Transaction.ofBody (← native (TransactionBody.create { config with outputs := #[withScript] })))
  let result ← native (Balancing.balance { request with transaction := created })
  check (result.after.outputs.head?.map Output.toCbor == some withScript.toCbor) "created reference script preserved"
  let shared ← native (UTxO.create ⟨input.reference.transactionId, 9⟩ output)
  let references ← native (InputSet.ofList [shared.reference])
  let subInput ← native (utxo 2 1000000)
  let subBody ← native (SubTransactionBody.create {
    inputs := ← native (InputSet.ofList [subInput.reference]), referenceInputs := some references,
    outputs := #[← native (Output.create output.address (Value.lovelace 2000000))] })
  let sub ← native (SubTransaction.create subBody (← native (WitnessSet.create {})) (← native (CostModels.ofList [])))
  let batch ← native (Transaction.ofBody (← native (TransactionBody.create { config with
    referenceInputs := some references, subTransactions := some (← native (SubTransactions.ofList [sub])) })))
  let pool := request.available ++ [shared, subInput]
  let result ← native (Balancing.balance { request with transaction := batch, available := pool, parameters := priced })
  let quote ← native (Fee.batchQuote result.transaction pool priced)
  check (quote.reference.value == 30 * (← native (Fee.scriptSize script)).toNat) "shared batch reference priced twice by balancer"
  check (!result.after.inputs.contains shared.reference && result.accounting.balanced) "priced reference reserved and batch conserved"
  let data ← native (EncodedPlutusData.ofData (.integer 0))
  let r ← native (Redeemer.create .spend 0 data ⟨0, 0⟩)
  let witnesses ← native (WitnessSet.create { redeemers := some (← native (Redeemers.ofList [r])) })
  let models ← native (CostModels.ofList [])
  let config ← native (EIO.ofExcept (← native request.transaction.body).toConfig)
  let body ← native (TransactionBody.create { config with scriptDataHash := ← native (witnesses.scriptDataHash models) })
  let tx ← native (Transaction.withWitnesses body witnesses models)
  reject (Balancing.balance { request with transaction := tx }) "Plutus integration explicit"

-- BYRON INPUTS ---------------------------------------------------------------

private def byronInputs : IO Unit := do
  let root ← native (hash 11)
  let owner ← native (Address.create (.byron .publicKey root { networkMagic := some 42 }))
  let original ← native (utxo 0)
  let input ← native (UTxO.create original.reference
    (← native (Output.create owner (Value.lovelace 5000000))))
  let request ← native request
  let tx ← native (transaction [input])
  let result ← native (Balancing.balance { request with transaction := tx, available := [input] })
  check (result.accounting.balanced && result.after.inputs == [input.reference]) "Byron input preserved"
  check (result.after.estimatedSignedBytes == result.after.bytes + 512) "one Byron root reserves one bootstrap"
  check (result.after.fee ≥ result.after.minimumFee) "Byron bootstrap fee covered"

  let witness ← native (BootstrapWitness.create (⟨Array.replicate 32 1⟩)
    (⟨Array.replicate 64 2⟩) (⟨Array.replicate 32 3⟩) ⟨#[0xa1, 0x02, 0x42, 0x18, 0x2a]⟩)
  let set ← native (BootstrapWitnessSet.ofList [witness])
  let witnesses ← native (WitnessSet.create { bootstrap := some set })
  let signed ← native (Transaction.withWitnesses (← native result.transaction.body)
    witnesses (← native (CostModels.ofList [])))
  let signedSize ← native (Fee.transactionSize signed)
  let signedFee ← native (Fee.batchQuote signed [input] request.parameters)
  check (signedSize.toNat ≤ result.after.estimatedSignedBytes) "actual bootstrap fits reserved size"
  check (signedFee.total.value ≤ result.after.fee) "actual bootstrap fee fits native balance"

  let second ← native (UTxO.create ⟨input.reference.transactionId, 1⟩ input.output)
  let shared ← native (transaction [input, second])
  let sharedResult ← native (Balancing.balance { request with
    transaction := shared, available := [input, second] })
  check (sharedResult.after.estimatedSignedBytes == sharedResult.after.bytes + 512)
    "shared Byron root reserves one bootstrap"

  let other ← native (Address.create (.byron .publicKey (← native (hash 12))
    { encryptedPath := ⟨#[1, 2, 3]⟩, networkMagic := some 42 }))
  let different ← native (UTxO.create second.reference
    (← native (Output.create other (Value.lovelace 5000000))))
  let distinct ← native (transaction [input, different])
  let distinctResult ← native (Balancing.balance { request with
    transaction := distinct, available := [input, different] })
  check (distinctResult.after.estimatedSignedBytes == distinctResult.after.bytes + 1024)
    "distinct Byron roots reserve two bootstraps"
  check (distinctResult.after.fee > sharedResult.after.fee) "distinct Byron roots increase fee"

  let conflicting ← native (Address.create (.byron .publicKey root {}))
  let conflictingInput ← native (UTxO.create second.reference
    (← native (Output.create conflicting (Value.lovelace 5000000))))
  reject (Balancing.checkRequest { request with available := [input, conflictingInput] })
    "one Byron root with conflicting attributes"

  let script ← native (Address.create (.byron .script root {}))
  let unsupported ← native (UTxO.create input.reference
    (← native (Output.create script (Value.lovelace 5000000))))
  reject (Balancing.checkRequest { request with available := [unsupported] }) "Byron script owner"

  let subBody ← native (SubTransactionBody.create {
    inputs := ← native (InputSet.ofList [input.reference]),
    outputs := #[← native (Output.create (← native (address 2)) (Value.lovelace 2000000))] })
  let sub ← native (SubTransaction.create subBody (← native (WitnessSet.create {}))
    (← native (CostModels.ofList [])))
  let set ← native (SubTransactions.ofList [sub])
  let batched ← native (configure request.transaction fun c => { c with subTransactions := some set })
  reject (Balancing.checkRequest { request with transaction := batched, available := [input] })
    "Byron subtransaction owner"

-- ENTRY POINT ----------------------------------------------------------------

/-- Execute real native fee/change iteration, shared selector checks and errors. -/
def run : IO Unit := do
  payments
  assetsAndBatch
  poolState
  boundaries
  byronInputs
  IO.println "Native bounded fee/change balancing and intent checks passed"

end Tests.Balancing
