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

/-! Offline native accounting, signed overflow guards, batch pool charging and
pool-state-aware signer inspection. All amounts/keys/state are synthetic. -/
namespace Tests.Accounting
open Cometa

-- HELPERS --------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid accounting accepted: " ++ label))
private def hash (value : UInt8) : EIO Error (Hash 28) := EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 28 value⟩)
private def coin (value : Nat) : EIO Error Lovelace := EIO.ofExcept (Lovelace.ofNat value)
private def address (key : UInt8 := 1) : EIO Error Address := do Address.ofBytes (⟨#[0x60]⟩ ++ (← hash key).bytes)
private def utxo (index : UInt64) (amount : Int) (key : UInt8 := 1) (assets : Value := Value.zero) : EIO Error UTxO := do
  let id ← EIO.ofExcept (TransactionId.ofBytes ⟨Array.replicate 32 0⟩)
  UTxO.create ⟨id, index⟩ (← Output.create (← address key) (Value.lovelace amount + assets))
private def parameters : EIO Error ProtocolParameters := do
  let defaults ← ProtocolParameters.nativeDefaults
  ProtocolParameters.create { defaults with keyDeposit := 10, poolDeposit := 100 }
private def transaction (inputs : List UTxO) (output : Int) (fee : Nat := 0) : EIO Error Transaction := do
  let body ← TransactionBody.create {
    inputs := ← InputSet.ofList (inputs.map UTxO.reference),
    outputs := #[← Output.create (← address) (Value.lovelace output)], fee := ← coin fee }
  Transaction.ofBody body
private def withConfig (tx : Transaction) (change : TransactionBody.Config → TransactionBody.Config) : EIO Error Transaction := do
  let config ← EIO.ofExcept (← tx.body).toConfig
  Transaction.ofBody (← TransactionBody.create (change config))
private def sub (inputs : List UTxO) (output : Int) (certificates : Option Certificates := none) : EIO Error SubTransaction := do
  let body ← SubTransactionBody.create {
    inputs := ← InputSet.ofList (inputs.map UTxO.reference),
    outputs := #[← Output.create (← address) (Value.lovelace output)], certificates }
  SubTransaction.create body (← WitnessSet.create {}) (← CostModels.ofList [])
private def attach (tx : Transaction) (subs : List SubTransaction) : EIO Error Transaction := do
  let set ← SubTransactions.ofList subs
  withConfig tx fun config => { config with subTransactions := some set }
private def pool (operator : UInt8 := 7) : EIO Error PoolParameters := do
  let operatorKeyHash ← hash operator
  PoolParameters.create {
    operatorKeyHash, vrfKeyHash := ← EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 32 0⟩),
    pledge := 100, cost := 10, margin := ← EIO.ofExcept (UnitInterval.ofFraction 1 2),
    rewardAccount := ← RewardAccount.create .testnet (.key operatorKeyHash),
    owners := ← PoolOwners.ofList [← hash 8, ← hash 9], relays := ← Relays.ofList [] }

-- SIGNED CONSERVATION --------------------------------------------------------

private def values : IO Unit := do
  let params ← native parameters
  let input ← native (utxo 0 1000)
  for (output, expected) in [(800, 100), (900, 0), (1000, -100)] do
    let tx ← native (transaction [input] output 100)
    let level ← native (Cometa.Accounting.topLevel tx [input] params)
    check (level.imbalance.quantity .ada == expected) "signed ada imbalance"
    let batch ← native (Cometa.Accounting.batch tx [input] params)
    check (batch.imbalance.quantity .ada == expected && batch.balanced == (expected == 0)) "native batch predicate"
    check (batch.subTransactions.isEmpty && batch.repeatedPoolDepositCredit == 0) "empty batch subs"
    reject (EIO.ofExcept (Cometa.Accounting.checkLevel level.breakdown (Value.lovelace (expected + 1)))) "bad level observation"
    reject (EIO.ofExcept (Cometa.Accounting.checkBatch level [] 0 level.imbalance (!(expected == 0)))) "bad balance predicate"
  let asset := AssetId.native (← native (hash 2)) (← native (EIO.ofExcept (AssetName.ofBytes ByteArray.empty)))
  let input ← native (utxo 0 1000 1 (Value.singleton asset 3))
  let output ← native (Output.create (← native address) (Value.lovelace 900 + Value.singleton asset 6))
  let tx ← native (transaction [input] 900 100)
  let tx ← native (withConfig tx fun config => { config with outputs := #[output], mint := some (Value.singleton asset 2) })
  let result ← native (Cometa.Accounting.topLevel tx [input] params)
  check (result.imbalance.quantity .ada == 0 && result.imbalance.quantity asset == -1) "signed token deficit"
  let tx ← native (withConfig tx fun config => { config with mint := some (Value.singleton asset (-2)) })
  check ((← native (Cometa.Accounting.batch tx [input] params)).imbalance.quantity asset == -5) "burn accounting"
  let first ← native (utxo 0 1000)
  let second ← native (utxo 1 200)
  let top ← native (transaction [first] 800 100)
  let child ← native (sub [second] 300)
  let tx ← native (attach top [child])
  let result ← native (Cometa.Accounting.batch tx [first, second] params)
  check (result.topLevel.imbalance.quantity .ada == 100 &&
    (result.subTransactions.map fun r => r.imbalance.quantity .ada) == [-100] && result.balanced) "cross-level funding"
  check ((← native (Cometa.Accounting.subTransaction child [second] params)).imbalance.quantity .ada == -100) "standalone sub"
  reject (Cometa.Accounting.batch tx [first] params) "missing sub input"
  reject (Cometa.Accounting.topLevel top [first, first] params) "duplicate resolution"
  -- Collateral/reference inputs do not enter ordinary conservation or resolution.
  let unused ← native (utxo 3 18446744073709551615)
  let refs ← native (InputSet.ofList [unused.reference])
  let collateralReturn ← native (Output.create (← native address) (Value.lovelace 200))
  let totalCollateral ← native (coin 10)
  let top ← native (withConfig top fun config => { config with
    collateral := some refs, referenceInputs := some refs,
    collateralReturn := some collateralReturn, totalCollateral := some totalCollateral })
  check ((← native (Cometa.Accounting.topLevel top [first] params)).imbalance.quantity .ada == 100) "collateral excluded"
  check ((← native (Cometa.Accounting.topLevel top [unused, first] params)).imbalance.quantity .ada == 100) "unused resolution ignored"

private def implicitCases : IO Unit := do
  let params ← native parameters
  let input ← native (utxo 0 1000)
  let key ← native (hash 1)
  let reward ← native (RewardAccount.create .testnet (.key key))
  let certificates ← native (do Certificates.ofList (← [
    CertificateView.stakeRegistration (.key key), .stakeDeregistration (.key key),
    .registration (.key key) 7, .unregistration (.key key) 5,
    .registerDrep (.key key) 13 none, .unregisterDrep (.key key) 11,
    .poolRetirement key 1].mapM Certificate.create))
  let anchor ← native (Anchor.create "https://example.com/proposal" (← native (EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 32 0⟩))))
  let proposals ← native (Proposals.ofList [← native (Proposal.create 17 reward .info anchor)])
  let withdrawals ← native (Withdrawals.ofList [⟨reward, ← native (coin 100)⟩])
  let deposits ← native (DirectDeposits.ofList [⟨reward, ← native (coin 4)⟩])
  let donation ← native (coin 3)
  let tx ← native (transaction [input] 1000 2)
  let tx ← native (withConfig tx fun config => { config with
    certificates := some certificates,
    withdrawals := some withdrawals, proposals := some proposals, directDeposits := some deposits, donation := some donation })
  let implicit ← native (Cometa.Accounting.implicitCoin tx params)
  check (implicit == ⟨100, 47, 26⟩) "withdrawals, mixed deposits, refunds and no retirement refund"
  check ((← native (Cometa.Accounting.topLevel tx [input] params)).imbalance.quantity .ada == 70) "complete explicit/implicit equation"
  let child ← native (sub [input] 1000 (some certificates))
  let config ← native (EIO.ofExcept child.body.toConfig)
  let body ← native (SubTransactionBody.create { config with
    withdrawals := some withdrawals,
    proposals := some proposals, directDeposits := some deposits, donation := some donation })
  let child ← native (SubTransaction.create body child.witnesses params.view.costModels)
  check ((← native (Cometa.Accounting.subTransactionImplicitCoin child params)) == implicit) "same sub implicit rules"
  check ((← native (Cometa.Accounting.subTransaction child [input] params)).imbalance.quantity .ada == 72) "sub has no fee"

private def poolAccounting : IO Unit := do
  let params ← native parameters
  let original ← native pool
  let changed ← native (PoolParameters.create { original.view with pledge := 200 })
  let other ← native (pool 6)
  let certificates ← native (do Certificates.ofList (← [original, changed].mapM fun value => Certificate.create (.poolRegistration value)))
  let tx ← native (transaction [] 0)
  let tx ← native (withConfig tx fun config => { config with certificates := some certificates })
  check ((← native (Cometa.Accounting.implicitCoin tx params)).deposits == 100) "one deposit per pool within body"
  let child ← native (sub [] 1 (some certificates))
  let batched ← native (attach tx [child])
  let result ← native (Cometa.Accounting.batch batched [] params)
  check (result.repeatedPoolDepositCredit == 100 && result.imbalance.quantity .ada == -101) "once per pool across batch"
  let extra ← native (do Certificates.ofList [← Certificate.create (.poolRegistration other)])
  let child2 ← native (sub [] 2 (some extra))
  let result ← native (Cometa.Accounting.batch (← native (attach tx [child, child2])) [] params)
  check (result.repeatedPoolDepositCredit == 100 && result.imbalance.quantity .ada == -203) "distinct pool charged separately"

private def overflow : IO Unit := do
  let params ← native parameters
  let input ← native (utxo 0 9223372036854775807)
  let tx ← native (transaction [input] 0)
  check ((← native (Cometa.Accounting.topLevel tx [input] params)).imbalance.quantity .ada == 9223372036854775807) "safe signed maximum"
  let txFee ← native (transaction [input] 0 1)
  reject (Cometa.Accounting.topLevel txFee [input] params) "conservative cancelling magnitude"
  let huge ← native (utxo 0 18446744073709551615)
  reject (Cometa.Accounting.topLevel (← native (transaction [huge] 0)) [huge] params) "unsigned coin must not become negative"
  let asset := AssetId.native (← native (hash 2)) (← native (EIO.ofExcept (AssetName.ofBytes ByteArray.empty)))
  let empty ← native (transaction [] 0)
  let mint ← native (withConfig empty fun config => { config with mint := some (Value.singleton asset (-9223372036854775808)) })
  reject (Cometa.Accounting.topLevel mint [] params) "INT64 minimum token magnitude"
  let key ← native (hash 1)
  let certificate ← native (Certificate.create (.registration (.key key) 18446744073709551615))
  let set ← native (Certificates.ofList [certificate])
  let hugeDeposit ← native (withConfig empty fun config => { config with certificates := some set })
  check ((← native (Cometa.Accounting.implicitCoin hugeDeposit params)).deposits == 18446744073709551615) "implicit unsigned maximum"
  reject (Cometa.Accounting.topLevel hugeDeposit [] params) "implicit magnitude"
  let set ← native (Certificates.ofList [certificate, ← native (Certificate.create (.registration (.key key) 1))])
  let overflowed ← native (withConfig empty fun config => { config with certificates := some set })
  reject (Cometa.Accounting.implicitCoin overflowed params) "native implicit overflow"
  let half ← native (utxo 0 4611686018427387904)
  let another ← native (utxo 1 4611686018427387904)
  let batch ← native (do attach (← transaction [half] 0) [← sub [another] 0])
  reject (Cometa.Accounting.batch batch [half, another] params) "whole-batch magnitude before signed summation"

-- SIGNER OBSERVATIONS --------------------------------------------------------

private def signers : IO Unit := do
  let input ← native (utxo 0 1000 1)
  let collateral ← native (utxo 1 200 2)
  let reward ← native (RewardAccount.create .testnet (.key (← native (hash 3))))
  let withdrawals ← native (Withdrawals.ofList [⟨reward, ← native (coin 1)⟩])
  let certificates ← native (Certificates.ofList [← native (Certificate.create (.stakeDelegation (.key (← native (hash 4))) (← native (hash 5))))])
  let action : GovernanceActionId := ⟨← native (EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 32 0⟩)), 0⟩
  let votes ← native (VotingProcedures.ofList [⟨.drep (.key (← native (hash 6))), action, .yes, none⟩])
  let collateralSet ← native (InputSet.ofList [collateral.reference])
  let guard ← native (hash 7)
  let tx ← native (transaction [input] 900 100)
  let tx ← native (withConfig tx fun config => { config with
    collateral := some collateralSet,
    withdrawals := some withdrawals, certificates := some certificates, votingProcedures := some votes, guards := some [.key guard] })
  let required ← native (Signers.topLevel tx [input, collateral])
  let expected ← native ([1, 2, 3, 4, 6, 7].mapM hash)
  check (required.hashes.Perm expected) "native payment/collateral/withdrawal/certificate/vote/guard keys"
  reject (Signers.topLevel tx [input]) "missing collateral resolution"
  reject (Signers.topLevel tx [input, collateral, input]) "duplicate signer input"
  let childInput ← native (utxo 2 100 9)
  let batched ← native (attach tx [← native (sub [childInput] 100)])
  check ((← native (Signers.topLevel batched [input, collateral, childInput])).hashes.Perm expected) "collector explicitly top-level only"
  let proposed ← native pool
  check (!(← native (Signers.poolRequiresOwnerWitnesses proposed (some proposed) 12))) "unchanged pool exemption"
  check (← native (Signers.poolRequiresOwnerWitnesses proposed (some proposed) 11)) "pre-Dijkstra owners"
  check (← native (Signers.poolRequiresOwnerWitnesses proposed none 12)) "unknown pool owners"
  let bls ← native (BlsKey.create ⟨Array.replicate 96 1⟩ ⟨Array.replicate 48 2⟩)
  let reordered ← native (PoolOwners.ofList proposed.view.owners.hashes.reverse)
  let equivalent ← native (PoolParameters.create { proposed.view with
    blsKey := some bls, owners := reordered,
    margin := ← native (EIO.ofExcept (UnitInterval.ofFraction 2 4)) })
  check (!(← native (Signers.poolRequiresOwnerWitnesses equivalent (some proposed) 12))) "BLS/order/equivalent margin exemption"
  let changed ← native (PoolParameters.create { proposed.view with pledge := 101 })
  check (← native (Signers.poolRequiresOwnerWitnesses changed (some proposed) 12)) "changed pool requires owners"
  let different ← native (pool 6)
  check (← native (Signers.poolRequiresOwnerWitnesses proposed (some different) 12)) "different pool requires owners"
  let certs ← native (Certificates.ofList [← native (Certificate.create (.poolRegistration proposed))])
  let poolTx ← native (withConfig (← native (transaction [] 0)) fun config => { config with certificates := some certs })
  let defaultSet ← native (Signers.topLevel poolTx [])
  check (defaultSet.hashes.length == 3) "operator and two owners without pool state"
  let exempt ← native (Signers.topLevelWithPoolState poolTx [] 12 [equivalent])
  check (exempt.hashes == [proposed.view.operatorKeyHash]) "state-aware exemption keeps operator"
  check ((← native (Signers.topLevelWithPoolState poolTx [] 11 [equivalent])).hashes.Perm defaultSet.hashes) "old protocol ignores exemption"
  reject (Signers.topLevelWithPoolState poolTx [] 12 [proposed, equivalent]) "duplicate latest pool state"
  let ownerReward ← native (RewardAccount.create .testnet (.key (← native (hash 8))))
  let ownerWithdrawal ← native (Withdrawals.ofList [⟨ownerReward, ← native (coin 1)⟩])
  let ownerTx ← native (withConfig poolTx fun config => { config with withdrawals := some ownerWithdrawal })
  let retained ← native (Signers.topLevelWithPoolState ownerTx [] 12 [proposed])
  check (retained.hashes.contains (← native (hash 8)) && retained.hashes.length == 2) "owner required by another purpose retained"
  let params ← native parameters
  check ((← native (Cometa.Accounting.implicitCoin poolTx params)).deposits == 100) "witness state does not waive deposit"
  for _ in [:25] do
    let _ ← native (Signers.topLevelWithPoolState poolTx [] 12 [proposed])
    let _ ← native (Cometa.Accounting.batch poolTx [] params)

/-- Run signed/batch accounting and native signer conformance. -/
def run : IO Unit := do
  values
  implicitCases
  poolAccounting
  overflow
  signers
  IO.println "Native accounting and pool-state signer checks passed"

end Tests.Accounting
