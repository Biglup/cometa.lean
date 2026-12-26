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

/-! Compile-time checks that ordinary construction cannot bypass validation. -/

open Cometa

-- CONSTRUCTION BOUNDARIES -----------------------------------------------------

/-- error: Unknown constant `Cometa.Address.mk` -/
#guard_msgs in
#check Address.mk

/-- error: invalid {...} notation, constructor for `Payment` is marked as private -/
#guard_msgs in
example (payment : Payment) (recipient : Address) : Payment :=
  { payment with recipient := recipient }

/-- error: Unknown constant `Cometa.Payment.mk` -/
#guard_msgs in
#check Payment.mk

/-- error: Unknown constant `Cometa.Transaction.mk` -/
#guard_msgs in
#check Transaction.mk

/-- error: Unknown constant `Cometa.Transaction.OutputSummary.mk` -/
#guard_msgs in
#check Transaction.OutputSummary.mk

/-- error: invalid {...} notation, constructor for `Transaction.OutputSummary` is marked as private -/
#guard_msgs in
example (output : Transaction.OutputSummary) (address : Address) : Transaction.OutputSummary :=
  { output with address := address }

/-- error: Unknown constant `Cometa.Output.mk` -/
#guard_msgs in
#check Output.mk

/-- error: Unknown constant `Cometa.Script.mk` -/
#guard_msgs in
#check Script.mk

/-- error: Unknown constant `Cometa.EncodedPlutusData.mk` -/
#guard_msgs in
#check EncodedPlutusData.mk

/-- error: invalid {...} notation, constructor for `Output` is marked as private -/
#guard_msgs in
example (output : Output) (address : Address) : Output := { output with address := address }

/-- error: Unknown constant `Cometa.EncodedOutput.mk` -/
#guard_msgs in
#check EncodedOutput.mk

/-- error: Unknown constant `Cometa.InputSet.mk` -/
#guard_msgs in
#check InputSet.mk

/-- error: Unknown constant `Cometa.TransactionBody.mk` -/
#guard_msgs in
#check TransactionBody.mk

/-- error: Unknown constant `Cometa.UTxO.mk` -/
#guard_msgs in
#check UTxO.mk

/-- error: Unknown constant `Cometa.RewardAccount.mk` -/
#guard_msgs in
#check RewardAccount.mk

/-- error: Unknown constant `Cometa.Withdrawals.mk` -/
#guard_msgs in
#check Withdrawals.mk

/-- error: invalid {...} notation, constructor for `RewardAccount` is marked as private -/
#guard_msgs in
example (account : RewardAccount) : RewardAccount := { account with network := .mainnet }

/-- error: invalid {...} notation, constructor for `Withdrawals` is marked as private -/
#guard_msgs in
example (withdrawals : Withdrawals) : Withdrawals := { withdrawals with entries := [] }

/-- error: Unknown constant `Cometa.Metadata.mk` -/
#guard_msgs in
#check Metadata.mk

/-- error: Unknown constant `Cometa.AuxiliaryData.mk` -/
#guard_msgs in
#check AuxiliaryData.mk

/-- error: invalid {...} notation, constructor for `Metadata` is marked as private -/
#guard_msgs in
example (metadata : Metadata) : Metadata := { metadata with entries := [] }

/-- error: invalid {...} notation, constructor for `AuxiliaryData` is marked as private -/
#guard_msgs in
example (data : AuxiliaryData) : AuxiliaryData := { data with view := {} }

/-- error: Unknown constant `Cometa.VKeyWitness.mk` -/
#guard_msgs in
#check VKeyWitness.mk

/-- error: Unknown constant `Cometa.VKeyWitnessSet.mk` -/
#guard_msgs in
#check VKeyWitnessSet.mk

/-- error: invalid {...} notation, constructor for `VKeyWitness` is marked as private -/
#guard_msgs in
example (witness : VKeyWitness) : VKeyWitness := { witness with signature := ByteArray.empty }

/-- error: invalid {...} notation, constructor for `VKeyWitnessSet` is marked as private -/
#guard_msgs in
example (witnesses : VKeyWitnessSet) : VKeyWitnessSet := { witnesses with witnesses := [] }

-- MODEL LAWS -----------------------------------------------------------------

example (left right : Plan) :
    (left ++ right).totalLovelace = left.totalLovelace + right.totalLovelace :=
  Plan.totalLovelace_append left right

example (identifier : TransactionId) : identifier.toBytes.size = 32 :=
  TransactionId.toBytes_size identifier

example (left right : Value) (asset : AssetId) :
    (left + right).quantity asset = left.quantity asset + right.quantity asset :=
  Value.quantity_add left right asset

example (value : Value) (checked : Value.CheckedOutput)
    (success : value.checkOutput = .ok checked) : value.ValidOutput :=
  Value.checkOutput_sound value checked success

example (output : Output) : output.value.val.ValidOutput := Output.value_valid output

example (output : Output) : output.address.isPayment = true := Output.address_isPayment output

example (output : Output) (checked : {bytes : ByteArray // bytes = output.toCbor}) :
    checked.val = output.toCbor := checked.property

example (inputs : InputSet) : inputs.references.Nodup := InputSet.references_unique inputs

example (left right : InputSet)
    (success : (left.checkDisjoint right).isOk = true) : InputSet.Disjoint left right :=
  InputSet.checkDisjoint_sound left right success

-- INTERPRETER ---------------------------------------------------------------

/-- info: "2.0.0-rc.7" -/
#guard_msgs in
#eval nativeVersion

/-- info: "36fdff68dfe3660f1ceea60f018a0fd7a83da13def229108794c397a879b0436" -/
#guard_msgs in
#eval (do
  let transaction ← Transaction.ofHex "84a3008001800200a0f5f6"
  return transaction.id.toHex : EIO Error String).toIO (IO.userError ∘ toString)

/-- info: true -/
#guard_msgs in
#eval (do
  let datum ← EncodedPlutusData.ofData (.integer 42)
  return datum.hash.bytes.size == 32 : EIO Error Bool).toIO (IO.userError ∘ toString)

/-- info: true -/
#guard_msgs in
#eval (do
  let inputs ← InputSet.ofList []
  let fee ← EIO.ofExcept (Lovelace.ofNat 0)
  let body ← TransactionBody.create { inputs, outputs := #[], fee }
  let transaction ← Transaction.ofBody body
  return transaction.id == body.id : EIO Error Bool).toIO (IO.userError ∘ toString)

example (withdrawals : Withdrawals) :
    (withdrawals.entries.map fun entry => entry.account.toBytes).Nodup :=
  Withdrawals.accounts_unique withdrawals

/-- info: true -/
#guard_msgs in
#eval (do
  let hash ← EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 28 0⟩)
  let account ← RewardAccount.create .testnet (.script hash)
  let zero ← EIO.ofExcept (Lovelace.ofNat 0)
  let withdrawals ← Withdrawals.ofList [⟨account, zero⟩]
  return withdrawals.entries.length == 1 : EIO Error Bool).toIO (IO.userError ∘ toString)

example (metadata : Metadata) : (metadata.entries.map Prod.fst).Nodup :=
  Metadata.labels_unique metadata

example (data : AuxiliaryData) (expected : Option (Hash 32))
    (success : (data.checkCommitment expected).isOk = true) : expected = some data.hash :=
  AuxiliaryData.checkCommitment_sound data expected success

/-- info: true -/
#guard_msgs in
#eval (do
  let metadata ← Metadata.ofList [(674, .text "hello")]
  let auxiliary ← AuxiliaryData.create { metadata := some metadata }
  let inputs ← InputSet.ofList []
  let fee ← EIO.ofExcept (Lovelace.ofNat 0)
  let body ← TransactionBody.create {
    inputs, outputs := #[], fee, auxiliaryDataHash := some auxiliary.hash }
  let transaction ← Transaction.withAuxiliaryData body auxiliary
  return (← transaction.auxiliaryData).any (fun payload => payload.toCbor == auxiliary.toCbor)
    : EIO Error Bool).toIO (IO.userError ∘ toString)

example (witness : VKeyWitness) : witness.verificationKey.size = 32 :=
  VKeyWitness.verificationKey_size witness

example (witness : VKeyWitness) : witness.signature.size = 64 := VKeyWitness.signature_size witness

example (witnesses : VKeyWitnessSet) : (witnesses.witnesses.map VKeyWitness.verificationKey).Nodup :=
  VKeyWitnessSet.keys_unique witnesses

example (before additions result : VKeyWitnessSet)
    (success : (VKeyWitnessSet.checkMerge before additions result).isOk = true) :
    VKeyWitnessSet.MergeResult before additions result :=
  VKeyWitnessSet.checkMerge_sound before additions result success

/-- info: true -/
#guard_msgs in
#eval (do
  let bytes ← EIO.ofExcept (Hex.toBytes Tests.WitnessFixtures.emptyMessageWitness)
  let witness ← VKeyWitness.ofCbor bytes
  witness.verify ByteArray.empty : EIO Error Bool).toIO (IO.userError ∘ toString)

example (witnesses : ScriptWitnesses) : witnesses.hashes.Nodup := witnesses.hashes_unique

example (before : ScriptWitnesses) (additions : List Script) (result : ScriptWitnesses)
    (success : (ScriptWitnesses.checkMerge before additions result).isOk = true) :
    ScriptWitnesses.MergeResult before additions result :=
  ScriptWitnesses.checkMerge_sound before additions result success

/-- error: Unknown constant `Cometa.ScriptWitnesses.mk` -/
#guard_msgs in
#check ScriptWitnesses.mk

example (set : BootstrapWitnessSet) : set.identities.Nodup := set.identities_unique
example (set : DatumSet) : set.identities.Nodup := set.identities_unique
example (set : Redeemers) : set.identities.Nodup := set.identities_unique
example (observed expected : Option (Hash 32))
    (success : (WitnessSet.checkCommitment observed expected).isOk = true) : observed = expected :=
  WitnessSet.checkCommitment_sound observed expected success
example (before additions result : WitnessSet)
    (success : (WitnessSet.checkMerge before additions result).isOk = true) :
    WitnessSet.MergeResult before additions result := WitnessSet.checkMerge_sound before additions result success

/-- error: Unknown constant `Cometa.BootstrapWitness.mk` -/
#guard_msgs in
#check BootstrapWitness.mk

/-- error: Unknown constant `Cometa.BootstrapWitnessSet.mk` -/
#guard_msgs in
#check BootstrapWitnessSet.mk

/-- error: Unknown constant `Cometa.DatumSet.mk` -/
#guard_msgs in
#check DatumSet.mk

/-- error: Unknown constant `Cometa.Redeemer.mk` -/
#guard_msgs in
#check Redeemer.mk

/-- error: Unknown constant `Cometa.Redeemers.mk` -/
#guard_msgs in
#check Redeemers.mk

/-- error: Unknown constant `Cometa.CostModels.mk` -/
#guard_msgs in
#check CostModels.mk

/-- error: Unknown constant `Cometa.WitnessSet.mk` -/
#guard_msgs in
#check WitnessSet.mk

/-- info: true -/
#guard_msgs in
#eval (do
  let datum ← EncodedPlutusData.ofData (.integer 1)
  let datums ← DatumSet.ofList [datum]
  let witnesses ← WitnessSet.create { datums := some datums }
  let models ← CostModels.ofList []
  return (← witnesses.scriptDataHash models).isSome : EIO Error Bool).toIO (IO.userError ∘ toString)

/-- error: invalid {...} notation, constructor for `BootstrapWitness` is marked as private -/
#guard_msgs in
example (value : BootstrapWitness) : BootstrapWitness := { value with attributes := ByteArray.empty }

/-- error: invalid {...} notation, constructor for `BootstrapWitnessSet` is marked as private -/
#guard_msgs in
example (value : BootstrapWitnessSet) : BootstrapWitnessSet := { value with witnesses := [] }

/-- error: invalid {...} notation, constructor for `DatumSet` is marked as private -/
#guard_msgs in
example (value : DatumSet) : DatumSet := { value with datums := [] }

/-- error: invalid {...} notation, constructor for `Redeemer` is marked as private -/
#guard_msgs in
example (value : Redeemer) : Redeemer := { value with index := 0 }

/-- error: invalid {...} notation, constructor for `Redeemers` is marked as private -/
#guard_msgs in
example (value : Redeemers) : Redeemers := { value with redeemers := [] }

/-- error: invalid {...} notation, constructor for `CostModels` is marked as private -/
#guard_msgs in
example (value : CostModels) : CostModels := { value with models := [] }

/-- error: invalid {...} notation, constructor for `WitnessSet` is marked as private -/
#guard_msgs in
example (value : WitnessSet) : WitnessSet := { value with keys := none }

/-- error: invalid {...} notation, constructor for `ScriptWitnesses` is marked as private -/
#guard_msgs in
example (value : ScriptWitnesses) : ScriptWitnesses := { value with scripts := [] }

/-- error: Unknown constant `Cometa.Anchor.mk` -/
#guard_msgs in
#check Anchor.mk

/-- error: invalid {...} notation, constructor for `Anchor` is marked as private -/
#guard_msgs in
example (value : Anchor) : Anchor := { value with url := "" }

/-- error: Unknown constant `Cometa.Certificate.mk` -/
#guard_msgs in
#check Certificate.mk

/-- error: invalid {...} notation, constructor for `Certificate` is marked as private -/
#guard_msgs in
example (value : Certificate) : Certificate := { value with view := none }

/-- error: Unknown constant `Cometa.Certificates.mk` -/
#guard_msgs in
#check Certificates.mk

/-- error: invalid {...} notation, constructor for `Certificates` is marked as private -/
#guard_msgs in
example (value : Certificates) : Certificates := { value with values := [] }

/-- error: Unknown constant `Cometa.VotingProcedures.mk` -/
#guard_msgs in
#check VotingProcedures.mk

/-- error: invalid {...} notation, constructor for `VotingProcedures` is marked as private -/
#guard_msgs in
example (value : VotingProcedures) : VotingProcedures := { value with entries := [] }

/-- error: Unknown constant `Cometa.UnitInterval.mk` -/
#guard_msgs in
#check UnitInterval.mk

/-- error: invalid {...} notation, constructor for `UnitInterval` is marked as private -/
#guard_msgs in
example (value : UnitInterval) : UnitInterval := { value with numerator := 0 }

/-- error: Unknown constant `Cometa.IPv4.mk` -/
#guard_msgs in
#check IPv4.mk

/-- error: invalid {...} notation, constructor for `IPv4` is marked as private -/
#guard_msgs in
example (value : IPv4) : IPv4 := { value with bytes := ByteArray.empty }

/-- error: Unknown constant `Cometa.IPv6.mk` -/
#guard_msgs in
#check IPv6.mk

/-- error: invalid {...} notation, constructor for `IPv6` is marked as private -/
#guard_msgs in
example (value : IPv6) : IPv6 := { value with bytes := ByteArray.empty }

/-- error: Unknown constant `Cometa.Relay.mk` -/
#guard_msgs in
#check Relay.mk

/-- error: invalid {...} notation, constructor for `Relay` is marked as private -/
#guard_msgs in
example (value : Relay) : Relay := { value with view := .multiHostName "" }

/-- error: Unknown constant `Cometa.Relays.mk` -/
#guard_msgs in
#check Relays.mk

/-- error: invalid {...} notation, constructor for `Relays` is marked as private -/
#guard_msgs in
example (value : Relays) : Relays := { value with values := [] }

/-- error: Unknown constant `Cometa.BlsKey.mk` -/
#guard_msgs in
#check BlsKey.mk

/-- error: invalid {...} notation, constructor for `BlsKey` is marked as private -/
#guard_msgs in
example (value : BlsKey) : BlsKey := { value with publicKey := ByteArray.empty }

/-- error: Unknown constant `Cometa.PoolMetadata.mk` -/
#guard_msgs in
#check PoolMetadata.mk

/-- error: invalid {...} notation, constructor for `PoolMetadata` is marked as private -/
#guard_msgs in
example (value : PoolMetadata) : PoolMetadata := { value with url := "" }

/-- error: Unknown constant `Cometa.PoolOwners.mk` -/
#guard_msgs in
#check PoolOwners.mk

/-- error: invalid {...} notation, constructor for `PoolOwners` is marked as private -/
#guard_msgs in
example (value : PoolOwners) : PoolOwners := { value with hashes := [] }

/-- error: Unknown constant `Cometa.PoolParameters.mk` -/
#guard_msgs in
#check PoolParameters.mk

/-- error: invalid {...} notation, constructor for `PoolParameters` is marked as private -/
#guard_msgs in
example (value : PoolParameters) : PoolParameters := { value with view := value.view }

/-- error: Unknown constant `Cometa.MirRewards.mk` -/
#guard_msgs in
#check MirRewards.mk

/-- error: invalid {...} notation, constructor for `MirRewards` is marked as private -/
#guard_msgs in
example (value : MirRewards) : MirRewards := { value with entries := [] }

/-- error: Unknown constant `Cometa.Mir.mk` -/
#guard_msgs in
#check Mir.mk

/-- error: invalid {...} notation, constructor for `Mir` is marked as private -/
#guard_msgs in
example (value : Mir) : Mir := { value with view := .toOtherPot .reserves 0 }

/-- error: Unknown constant `Cometa.NonnegativeRational.mk` -/
#guard_msgs in
#check NonnegativeRational.mk

/-- error: invalid {...} notation, constructor for `NonnegativeRational` is marked as private -/
#guard_msgs in
example (value : NonnegativeRational) (replacement : UInt64) : NonnegativeRational := { value with denominator := replacement }

/-- error: Unknown constant `Cometa.ProtocolUpdate.mk` -/
#guard_msgs in
#check ProtocolUpdate.mk

/-- error: invalid {...} notation, constructor for `ProtocolUpdate` is marked as private -/
#guard_msgs in
example (value : ProtocolUpdate) (replacement : ProtocolUpdate.Config) : ProtocolUpdate := { value with view := replacement }

/-- error: Unknown constant `Cometa.Constitution.mk` -/
#guard_msgs in
#check Constitution.mk

/-- error: invalid {...} notation, constructor for `Constitution` is marked as private -/
#guard_msgs in
example (value : Constitution) (replacement : Anchor) : Constitution := { value with anchor := replacement }

/-- error: Unknown constant `Cometa.ProposedUpdates.mk` -/
#guard_msgs in
#check ProposedUpdates.mk

/-- error: invalid {...} notation, constructor for `ProposedUpdates` is marked as private -/
#guard_msgs in
example (value : ProposedUpdates) (replacement : List (Hash 28 × ProtocolUpdate)) : ProposedUpdates := { value with entries := replacement }

/-- error: Unknown constant `Cometa.CommitteeCredentials.mk` -/
#guard_msgs in
#check CommitteeCredentials.mk

/-- error: invalid {...} notation, constructor for `CommitteeCredentials` is marked as private -/
#guard_msgs in
example (value : CommitteeCredentials) (replacement : List Credential) : CommitteeCredentials := { value with entries := replacement }

/-- error: Unknown constant `Cometa.CommitteeMembers.mk` -/
#guard_msgs in
#check CommitteeMembers.mk

/-- error: invalid {...} notation, constructor for `CommitteeMembers` is marked as private -/
#guard_msgs in
example (value : CommitteeMembers) (replacement : List (Credential × UInt64)) : CommitteeMembers := { value with entries := replacement }

/-- error: Unknown constant `Cometa.LegacyUpdate.mk` -/
#guard_msgs in
#check LegacyUpdate.mk

/-- error: invalid {...} notation, constructor for `LegacyUpdate` is marked as private -/
#guard_msgs in
example (value : LegacyUpdate) (replacement : UInt64) : LegacyUpdate := { value with epoch := replacement }

/-- error: Unknown constant `Cometa.Proposal.mk` -/
#guard_msgs in
#check Proposal.mk

/-- error: invalid {...} notation, constructor for `Proposal` is marked as private -/
#guard_msgs in
example (value : Proposal) (replacement : UInt64) : Proposal := { value with deposit := replacement }

/-- error: Unknown constant `Cometa.Proposals.mk` -/
#guard_msgs in
#check Proposals.mk

/-- error: invalid {...} notation, constructor for `Proposals` is marked as private -/
#guard_msgs in
example (value : Proposals) (replacement : List Proposal) : Proposals := { value with entries := replacement }

/-- error: Unknown constant `Cometa.ProtocolParameters.mk` -/
#guard_msgs in
#check ProtocolParameters.mk

/-- error: invalid {...} notation, constructor for `ProtocolParameters` is marked as private -/
#guard_msgs in
example (parameters : ProtocolParameters) (view : ProtocolParameters.Config) : ProtocolParameters :=
  { parameters with view := view }

/-- error: Unknown constant `Cometa.DirectDeposits.mk` -/
#guard_msgs in
#check DirectDeposits.mk

/-- error: invalid {...} notation, constructor for `DirectDeposits` is marked as private -/
#guard_msgs in
example (value : DirectDeposits) (replacement : List DirectDeposit) : DirectDeposits :=
  { value with entries := replacement }

/-- error: Unknown constant `Cometa.AccountBalanceInterval.mk` -/
#guard_msgs in
#check AccountBalanceInterval.mk

/-- error: invalid {...} notation, constructor for `AccountBalanceInterval` is marked as private -/
#guard_msgs in
example (value : AccountBalanceInterval) (replacement : BalanceConstraint) : AccountBalanceInterval :=
  { value with view := replacement }

/-- error: Unknown constant `Cometa.AccountBalanceIntervals.mk` -/
#guard_msgs in
#check AccountBalanceIntervals.mk

/-- error: invalid {...} notation, constructor for `AccountBalanceIntervals` is marked as private -/
#guard_msgs in
example (value : AccountBalanceIntervals) (replacement : List AccountBalanceEntry) : AccountBalanceIntervals :=
  { value with entries := replacement }

/-- error: Unknown constant `Cometa.RequiredGuards.mk` -/
#guard_msgs in
#check RequiredGuards.mk

/-- error: invalid {...} notation, constructor for `RequiredGuards` is marked as private -/
#guard_msgs in
example (value : RequiredGuards) (replacement : List RequiredGuard) : RequiredGuards :=
  { value with entries := replacement }

/-- error: Unknown constant `Cometa.SubTransactionBody.mk` -/
#guard_msgs in
#check SubTransactionBody.mk

/-- error: invalid {...} notation, constructor for `SubTransactionBody` is marked as private -/
#guard_msgs in
example (value : SubTransactionBody) (replacement : SubTransactionBody.Config) : SubTransactionBody :=
  { value with view := replacement }

/-- error: Unknown constant `Cometa.SubTransaction.mk` -/
#guard_msgs in
#check SubTransaction.mk

/-- error: invalid {...} notation, constructor for `SubTransaction` is marked as private -/
#guard_msgs in
example (value : SubTransaction) (replacement : SubTransactionBody) : SubTransaction :=
  { value with body := replacement }

/-- error: Unknown constant `Cometa.SubTransactions.mk` -/
#guard_msgs in
#check SubTransactions.mk

/-- error: invalid {...} notation, constructor for `SubTransactions` is marked as private -/
#guard_msgs in
example (value : SubTransactions) (replacement : List SubTransaction) : SubTransactions :=
  { value with transactions := replacement }

/-- error: Unknown constant `Cometa.CoinSelection.Checked.mk` -/
#guard_msgs in
#check CoinSelection.Checked.mk

/-- error: invalid {...} notation, constructor for `CoinSelection.Checked` is marked as private -/
#guard_msgs in
example (request : CoinSelection.Request) (value : CoinSelection.Checked request)
    (result : CoinSelection.Result) : CoinSelection.Checked request :=
  { value with result := result }

/-- error: Unknown constant `Cometa.Evaluation.Result.mk` -/
#guard_msgs in
#check Evaluation.Result.mk

/-- error: invalid {...} notation, constructor for `Evaluation.Result` is marked as private -/
#guard_msgs in
example (request : Evaluation.Request) (value : Evaluation.Result request)
    (replacement : Redeemers) : Evaluation.Result request :=
  { value with redeemers := replacement }

/-- error: Unknown constant `Cometa.Provider.UTxOResult.mk` -/
#guard_msgs in
#check Provider.UTxOResult.mk

/-- error: invalid {...} notation, constructor for `Provider.UTxOResult` is marked as private -/
#guard_msgs in
example (query : Provider.UTxOQuery) (value : Provider.UTxOResult query)
    (replacement : List UTxO) : Provider.UTxOResult query :=
  { value with items := replacement }

/-- error: Unknown constant `Cometa.Accounting.LevelResult.mk` -/
#guard_msgs in
#check Accounting.LevelResult.mk

/-- error: invalid {...} notation, constructor for `Accounting.LevelResult` is marked as private -/
#guard_msgs in
example (value : Accounting.LevelResult) (replacement : Value) : Accounting.LevelResult :=
  { value with imbalance := replacement }

/-- error: Unknown constant `Cometa.Accounting.BatchResult.mk` -/
#guard_msgs in
#check Accounting.BatchResult.mk

/-- error: invalid {...} notation, constructor for `Accounting.BatchResult` is marked as private -/
#guard_msgs in
example (value : Accounting.BatchResult) (replacement : Value) : Accounting.BatchResult :=
  { value with imbalance := replacement }

/-- error: Unknown constant `Cometa.Signers.KeyHashes.mk` -/
#guard_msgs in
#check Signers.KeyHashes.mk

/-- error: invalid {...} notation, constructor for `Signers.KeyHashes` is marked as private -/
#guard_msgs in
example (value : Signers.KeyHashes) (replacement : List (Hash 28)) : Signers.KeyHashes :=
  { value with hashes := replacement }

/-- error: Unknown constant `Cometa.RedeemerPreparation.Indexed.mk` -/
#guard_msgs in
#check RedeemerPreparation.Indexed.mk

/-- error: invalid {...} notation, constructor for `RedeemerPreparation.Indexed` is marked as private -/
#guard_msgs in
example (expected : List (UInt64 × Redeemer)) (value : RedeemerPreparation.Indexed expected)
    (replacement : Redeemers) : RedeemerPreparation.Indexed expected :=
  { value with redeemers := replacement }

/-- error: Unknown constant `Cometa.RedeemerPreparation.Resolved.mk` -/
#guard_msgs in
#check RedeemerPreparation.Resolved.mk

/-- error: invalid {...} notation, constructor for `RedeemerPreparation.Resolved` is marked as private -/
#guard_msgs in
example (expected : List Redeemer) (value : RedeemerPreparation.Resolved expected)
    (replacement : Redeemers) : RedeemerPreparation.Resolved expected :=
  { value with redeemers := replacement }

/-- error: Unknown constant `Cometa.Balancing.Result.mk` -/
#guard_msgs in
#check Balancing.Result.mk

/-- error: invalid {...} notation, constructor for `Balancing.Result` is marked as private -/
#guard_msgs in
example (request : Balancing.Request) (value : Balancing.Result request)
    (replacement : Transaction) : Balancing.Result request :=
  { value with transaction := replacement }

/-- error: Unknown constant `Cometa.Fee.BatchQuote.mk` -/
#guard_msgs in
#check Fee.BatchQuote.mk

/-- error: invalid {...} notation, constructor for `Fee.BatchQuote` is marked as private -/
#guard_msgs in
example (value : Fee.BatchQuote) (replacement : List UTxO) : Fee.BatchQuote :=
  { value with priced := replacement }

/-- error: Unknown constant `Cometa.Building.Result.mk` -/
#guard_msgs in
#check Building.Result.mk

/-- error: invalid {...} notation, constructor for `Building.Result` is marked as private -/
#guard_msgs in
example (request : Building.Request) (value : Building.Result request) (replacement : Transaction) : Building.Result request :=
  { value with transaction := replacement }

-- WALLET AND SIGNER BOUNDARIES ------------------------------------------------

/-- error: Unknown constant `Cometa.Wallet.mk` -/
#guard_msgs in
#check Wallet.mk

/-- error: Unknown constant `Cometa.PublicKey.mk` -/
#guard_msgs in
#check PublicKey.mk

/-- error: Unknown constant `Cometa.ExtendedPublicKey.mk` -/
#guard_msgs in
#check ExtendedPublicKey.mk

/-- error: Unknown constant `Cometa.Signing.Checked.mk` -/
#guard_msgs in
#check Signing.Checked.mk

example (request : Signing.Request) (result : Signing.Checked request) :
    Signing.Matches (request.credentials.map Signing.Credential.keyHash)
      (result.witnesses.witnesses.map VKeyWitness.keyHash) := result.association

example (expected observed : List (Hash 28))
    (accepted : (Signing.checkMatches expected observed).isOk = true) :
    Signing.Matches expected observed := Signing.checkMatches_sound expected observed accepted

-- CONNECTED WORKFLOW BOUNDARIES ----------------------------------------------

/-- error: Unknown constant `Cometa.Workflow.Prepared.mk` -/
#guard_msgs in
#check Workflow.Prepared.mk

/-- error: Unknown constant `Cometa.Workflow.Ready.mk` -/
#guard_msgs in
#check Workflow.Ready.mk

/-- error: invalid {...} notation, constructor for `Workflow.Ready` is marked as private -/
#guard_msgs in
example (value : Workflow.Ready) (replacement : Transaction) : Workflow.Ready :=
  { value with transaction := replacement }

example (declared observed : Redeemers)
    (accepted : (Workflow.checkDeclared declared observed).isOk = true) :
    Workflow.WithinDeclared declared observed := Workflow.checkDeclared_sound declared observed accepted

-- NATIVE POINTER BOUNDS -------------------------------------------------------

example (pointer : StakePointer) (accepted : pointer.checkNative.isOk = true) :
    pointer.FitsNative := StakePointer.checkNative_sound pointer accepted

-- RECOVERY SIZE BOUNDS -------------------------------------------------------
example (size : EntropySize) :
    16 ≤ size.byteLength ∧ size.byteLength ≤ 32 ∧ size.byteLength % 4 = 0 := size.valid
