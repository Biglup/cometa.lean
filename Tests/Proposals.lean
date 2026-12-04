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

/-! Independent literal governance/protocol vectors and offline native integration. -/
namespace Tests.Proposals
open Cometa

-- HELPERS --------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def pureValue (action : Except Error α) : IO α := IO.ofExcept (action.mapError toString)
private def hex (text : String) : IO ByteArray := pureValue (Hex.toBytes text)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid proposal/protocol accepted: " ++ label))
private def prefixes (bytes : ByteArray) (parse : ByteArray → EIO Error α) : IO Unit := do
  for n in [:bytes.size] do reject (parse (bytes.extract 0 n)) "truncated input"
  reject (parse (bytes.push 0)) "trailing input"

-- CONFORMANCE ----------------------------------------------------------------

/-- Exercise every sparse field, action variant, transaction integration and malformed prefix. -/
def run : IO Unit := do
  let h ← pureValue (Hash.ofBytes (size := 28) ⟨Array.replicate 28 17⟩)
  let h32 ← pureValue (Hash.ofBytes (size := 32) ⟨Array.replicate 32 34⟩)
  let ratio ← pureValue (NonnegativeRational.ofFraction 3 2)
  let half ← pureValue (UnitInterval.ofFraction 1 2)
  let version : ProtocolVersion := ⟨10, 0⟩
  let units : ExUnits := ⟨3, 4⟩
  let prices : ExUnitPrices := ⟨ratio, ratio⟩
  let poolThresholds : PoolVotingThresholds := ⟨half, half, half, half, half⟩
  let drepThresholds : DRepVotingThresholds := ⟨half, half, half, half, half, half, half, half, half, half⟩
  let models ← native (CostModels.ofList [(.v1, [0])])
  check (Hex.ofBytes (← native ratio.toCbor) == "d81e820302") "rational greater than one"
  reject (EIO.ofExcept (NonnegativeRational.ofFraction 1 0)) "zero rational denominator"
  reject (NonnegativeRational.ofCbor (← hex "d81e820100")) "imported zero denominator"
  prefixes (← native ratio.toCbor) NonnegativeRational.ofCbor
  check (Hex.ofBytes (← native version.toCbor) == "820a00") "version vector"
  prefixes (← native version.toCbor) ProtocolVersion.ofCbor
  check (Hex.ofBytes (← native units.toCbor) == "820304") "units vector"
  prefixes (← native units.toCbor) ExUnits.ofCbor
  check (Hex.ofBytes (← native prices.toCbor) == "82d81e820302d81e820302") "prices vector"
  prefixes (← native prices.toCbor) ExUnitPrices.ofCbor
  check (Hex.ofBytes (← native poolThresholds.toCbor) == "85d81e820102d81e820102d81e820102d81e820102d81e820102") "poolThresholds vector"
  prefixes (← native poolThresholds.toCbor) PoolVotingThresholds.ofCbor
  check (Hex.ofBytes (← native drepThresholds.toCbor) == "8ad81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102") "drepThresholds vector"
  prefixes (← native drepThresholds.toCbor) DRepVotingThresholds.ofCbor
  reject (ExUnitPrices.ofCbor (← hex "9fd81e820102d81e82010200ff")) "extra rational array field"
  reject (PoolVotingThresholds.ofCbor (← hex "9fd81e820102d81e820102d81e820102d81e820102d81e82010200ff")) "extra rational array field"
  reject (DRepVotingThresholds.ofCbor (← hex "9fd81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e82010200ff")) "extra rational array field"
  reject (ProtocolUpdate.ofCbor (← hex "a1139fd81e820102d81e82010200ff")) "nested execution price ending"
  let fieldCases : List (ProtocolUpdate.Config × String) := [
    ({ minFeeA := some (17) }, "a10011"),
    ({ minFeeB := some (17) }, "a10111"),
    ({ maxBlockBodySize := some (17) }, "a10211"),
    ({ maxTxSize := some (17) }, "a10311"),
    ({ maxBlockHeaderSize := some (17) }, "a10411"),
    ({ keyDeposit := some (17) }, "a10511"),
    ({ poolDeposit := some (17) }, "a10611"),
    ({ maxEpoch := some (17) }, "a10711"),
    ({ nOpt := some (17) }, "a10811"),
    ({ poolPledgeInfluence := some (ratio) }, "a109d81e820302"),
    ({ expansionRate := some (ratio) }, "a10ad81e820302"),
    ({ treasuryGrowthRate := some (ratio) }, "a10bd81e820302"),
    ({ d := some (ratio) }, "a10cd81e820302"),
    ({ extraEntropy := some (some h32) }, "a10d820158202222222222222222222222222222222222222222222222222222222222222222"),
    ({ protocolVersion := some (version) }, "a10e820a00"),
    ({ minPoolCost := some (17) }, "a11011"),
    ({ adaPerUtxoByte := some (17) }, "a11111"),
    ({ costModels := some (models) }, "a112a1008100"),
    ({ executionCosts := some (prices) }, "a11382d81e820302d81e820302"),
    ({ maxTxExUnits := some (units) }, "a114820304"),
    ({ maxBlockExUnits := some (units) }, "a115820304"),
    ({ maxValueSize := some (17) }, "a11611"),
    ({ collateralPercentage := some (17) }, "a11711"),
    ({ maxCollateralInputs := some (17) }, "a1181811"),
    ({ poolVotingThresholds := some (poolThresholds) }, "a1181985d81e820102d81e820102d81e820102d81e820102d81e820102"),
    ({ drepVotingThresholds := some (drepThresholds) }, "a1181a8ad81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102d81e820102"),
    ({ minCommitteeSize := some (17) }, "a1181b11"),
    ({ committeeTermLimit := some (17) }, "a1181c11"),
    ({ governanceActionValidityPeriod := some (17) }, "a1181d11"),
    ({ governanceActionDeposit := some (17) }, "a1181e11"),
    ({ drepDeposit := some (17) }, "a1181f11"),
    ({ drepInactivityPeriod := some (17) }, "a1182011"),
    ({ refScriptCostPerByte := some (ratio) }, "a11821d81e820302"),
    ({ maxRefScriptSizePerBlock := some (17) }, "a1182211"),
    ({ maxRefScriptSizePerTx := some (17) }, "a1182311"),
    ({ refScriptCostStride := some (17) }, "a1182411"),
    ({ refScriptCostMultiplier := some (ratio) }, "a11825d81e820302"),
    ({ maxPledgeLeverage := some (some ratio) }, "a11826d81e820302"),
    ({ minPoolMargin := some (ratio) }, "a11827d81e820302"),
    ({ leiosAnnouncementPeriodLength := some (17) }, "a1182811"),
    ({ leiosVotePeriodLength := some (17) }, "a1182911"),
    ({ leiosDiffusionPeriodLength := some (17) }, "a1182a11"),
    ({ leiosCommitteeSize := some (17) }, "a1182b11"),
    ({ leiosQuorumStakeThreshold := some (ratio) }, "a1182cd81e820302"),
    ({ maxEndorserBlockReferencesSize := some (17) }, "a1182d11"),
    ({ maxEndorserBlockTxsSize := some (17) }, "a1182e11"),
    ({ maxEndorserBlockExecutionUnits := some (units) }, "a1182f820304"),
    ({ maxRefScriptSizePerEndorserBlock := some (17) }, "a1183011"),
    ({ perasMinCandidateBlockAge := some (17) }, "a1183111"),
    ({ perasHealingFactor := some (ratio) }, "a11832d81e820302"),
    ({ perasCertBoost := some (17) }, "a1183311"),
    ({ perasTargetCommitteeSize := some (17) }, "a1183411"),
    ({ perasBootstrapRound := some (some 17) }, "a1183511"),
    ({ perasQuorumThresholdSafetyMargin := some (ratio) }, "a11836d81e820302"),
    ({ refInputsCostPerMultiAssetByte := some (17) }, "a1183711"),
    ({ refInputsCostPerDatumByte := some (17) }, "a1183811")]
  for (config, expected) in fieldCases do
    let update ← native (ProtocolUpdate.create config)
    check (Hex.ofBytes update.toCbor == expected) ("protocol field vector " ++ expected)
    check ((← native (ProtocolUpdate.create update.view)).toCbor == update.toCbor) "protocol getter reconstruction"
    prefixes update.toCbor ProtocolUpdate.ofCbor
  let fullConfig : ProtocolUpdate.Config := {
    minFeeA := some (17)
    minFeeB := some (17)
    maxBlockBodySize := some (17)
    maxTxSize := some (17)
    maxBlockHeaderSize := some (17)
    keyDeposit := some (17)
    poolDeposit := some (17)
    maxEpoch := some (17)
    nOpt := some (17)
    poolPledgeInfluence := some (ratio)
    expansionRate := some (ratio)
    treasuryGrowthRate := some (ratio)
    d := some (ratio)
    extraEntropy := some (some h32)
    protocolVersion := some (version)
    minPoolCost := some (17)
    adaPerUtxoByte := some (17)
    costModels := some (models)
    executionCosts := some (prices)
    maxTxExUnits := some (units)
    maxBlockExUnits := some (units)
    maxValueSize := some (17)
    collateralPercentage := some (17)
    maxCollateralInputs := some (17)
    poolVotingThresholds := some (poolThresholds)
    drepVotingThresholds := some (drepThresholds)
    minCommitteeSize := some (17)
    committeeTermLimit := some (17)
    governanceActionValidityPeriod := some (17)
    governanceActionDeposit := some (17)
    drepDeposit := some (17)
    drepInactivityPeriod := some (17)
    refScriptCostPerByte := some (ratio)
    maxRefScriptSizePerBlock := some (17)
    maxRefScriptSizePerTx := some (17)
    refScriptCostStride := some (17)
    refScriptCostMultiplier := some (ratio)
    maxPledgeLeverage := some (some ratio)
    minPoolMargin := some (ratio)
    leiosAnnouncementPeriodLength := some (17)
    leiosVotePeriodLength := some (17)
    leiosDiffusionPeriodLength := some (17)
    leiosCommitteeSize := some (17)
    leiosQuorumStakeThreshold := some (ratio)
    maxEndorserBlockReferencesSize := some (17)
    maxEndorserBlockTxsSize := some (17)
    maxEndorserBlockExecutionUnits := some (units)
    maxRefScriptSizePerEndorserBlock := some (17)
    perasMinCandidateBlockAge := some (17)
    perasHealingFactor := some (ratio)
    perasCertBoost := some (17)
    perasTargetCommitteeSize := some (17)
    perasBootstrapRound := some (some 17)
    perasQuorumThresholdSafetyMargin := some (ratio)
    refInputsCostPerMultiAssetByte := some (17)
    refInputsCostPerDatumByte := some (17)
  }
  let full ← native (ProtocolUpdate.create fullConfig)
  check ((← native (ProtocolUpdate.create full.view)).toCbor == full.toCbor) "all 56 fields together"
  prefixes full.toCbor ProtocolUpdate.ofCbor
  let nulls ← native (ProtocolUpdate.create {
    maxPledgeLeverage := some none,
    perasBootstrapRound := some none, extraEntropy := some none })
  check (Hex.ofBytes nulls.toCbor == "a30d81001826f61835f6") "explicit null and neutral nonce"
  check (nulls.view.maxPledgeLeverage.isSome && nulls.view.perasBootstrapRound == some none &&
    nulls.view.extraEntropy == some none) "null differs from absence"
  check ((← native (ProtocolUpdate.create nulls.view)).toCbor == nulls.toCbor) "null reconstruction"
  let empty ← native (ProtocolUpdate.create {})
  check (Hex.ofBytes empty.toCbor == "a0" && empty.view.maxPledgeLeverage.isNone &&
    empty.view.perasBootstrapRound.isNone && empty.view.extraEntropy.isNone) "empty sparse update"
  let unusual ← native (ProtocolUpdate.ofCbor (← hex "a118001801"))
  check (Hex.ofBytes unusual.toCbor == "a118001801" && unusual.view.minFeeA == some 1) "exact noncanonical import"
  for invalid in ["a200010002", "a10f00", "a1183900", "bf0001ff", "a10d8101",
      "a10d82004100", "a10d82014100", "a109d81e820100", "a11812a2008100008101"] do
    reject (ProtocolUpdate.ofCbor (← hex invalid)) "malformed sparse update"
  let previous : GovernanceActionId := ⟨h32, 2⟩
  let previousHex := "825820" ++ h32.toHex ++ "02"
  check (Hex.ofBytes (← native previous.toCbor) == previousHex) "action ID vector"
  check (decide ((← native (GovernanceActionId.ofCbor (← native previous.toCbor))) = previous)) "action ID fields"
  prefixes (← native previous.toCbor) GovernanceActionId.ofCbor
  let anchor ← native (Anchor.create "u" h32)
  let constitution ← native (Constitution.create anchor (some h))
  let hashHex := "581c" ++ h.toHex
  let constitutionHex := "82" ++ Hex.ofBytes anchor.toCbor ++ hashHex
  check (Hex.ofBytes constitution.toCbor == constitutionHex) "constitution vector"
  prefixes constitution.toCbor Constitution.ofCbor
  let removed ← native (CommitteeCredentials.ofList [.key h])
  let added ← native (CommitteeMembers.ofList [(.script h, 17)])
  let removedHex := "d90102818200" ++ hashHex
  let addedHex := "a18201" ++ hashHex ++ "11"
  check (Hex.ofBytes removed.toCbor == removedHex && Hex.ofBytes added.toCbor == addedHex) "committee containers"
  prefixes removed.toCbor CommitteeCredentials.ofCbor
  prefixes added.toCbor CommitteeMembers.ofCbor
  reject (CommitteeCredentials.ofList [.key h, .key h]) "duplicate removed credential"
  reject (CommitteeMembers.ofList [(.key h, 1), (.key h, 2)]) "duplicate added credential"
  reject (CommitteeCredentials.ofCbor (← hex ("828200" ++ hashHex ++ "8200" ++ hashHex))) "imported removed duplicates"
  reject (CommitteeMembers.ofCbor (← hex ("a28200" ++ hashHex ++ "018200" ++ hashHex ++ "02"))) "imported committee duplicates"
  let reward ← native (RewardAccount.create .testnet (.key h))
  let amount ← pureValue (Lovelace.ofNat 17)
  let withdrawals ← native (Withdrawals.ofList [⟨reward, amount⟩])
  let actionCases : List (ProposalAction × String) := [
    (.parameterChange empty (some previous) (some h), "8400" ++ previousHex ++ "a0" ++ hashHex),
    (.hardFork version (some previous), "8301" ++ previousHex ++ "820a00"),
    (.treasuryWithdrawals withdrawals (some h), "8302" ++ Hex.ofBytes withdrawals.toCbor ++ hashHex),
    (.noConfidence (some previous), "8203" ++ previousHex),
    (.updateCommittee removed added half (some previous), "8504" ++ previousHex ++ removedHex ++ addedHex ++ "d81e820102"),
    (.newConstitution constitution (some previous), "8305" ++ previousHex ++ constitutionHex),
    (.info, "8106"),
    (.parameterChange empty none none, "8400f6a0f6"),
    (.hardFork version none, "8301f6820a00"),
    (.treasuryWithdrawals withdrawals none, "8302" ++ Hex.ofBytes withdrawals.toCbor ++ "f6"),
    (.noConfidence none, "8203f6"),
    (.updateCommittee removed added half none, "8504f6" ++ removedHex ++ addedHex ++ "d81e820102"),
    (.newConstitution (← native (Constitution.create anchor)) none, "8305f682" ++ Hex.ofBytes anchor.toCbor ++ "f6")]
  let mut entries : List Proposal := []
  for (action, expected) in actionCases do
    let bytes ← native action.toCbor
    check (Hex.ofBytes bytes == expected) ("action vector " ++ expected)
    check ((← native (← native (ProposalAction.ofCbor bytes)).toCbor) == bytes) "action getter reconstruction"
    prefixes bytes ProposalAction.ofCbor
    let proposal ← native (Proposal.create 17 reward action anchor)
    check (Hex.ofBytes proposal.toCbor == "8411581d" ++ Hex.ofBytes reward.toBytes ++ expected ++ Hex.ofBytes anchor.toCbor) "proposal envelope vector"
    check ((← native (Proposal.create proposal.deposit proposal.returnAccount proposal.action proposal.anchor)).toCbor == proposal.toCbor) "proposal getter reconstruction"
    prefixes proposal.toCbor Proposal.ofCbor
    entries := entries ++ [proposal]
  let proposals ← native (Proposals.ofList entries)
  prefixes proposals.toCbor Proposals.ofCbor
  let proposed ← native (ProposedUpdates.ofList [(h, full)])
  let legacy ← native (LegacyUpdate.create 17 proposed)
  check (legacy.epoch == 17 && legacy.proposals.entries.length == 1) "legacy update getters"
  prefixes proposed.toCbor ProposedUpdates.ofCbor
  prefixes legacy.toCbor LegacyUpdate.ofCbor
  reject (ProposedUpdates.ofList [(h, empty), (h, full)]) "duplicate legacy keys"
  reject (ProposedUpdates.ofCbor (← hex ("a2" ++ hashHex ++ "a0" ++ hashHex ++ "a0"))) "imported legacy duplicates"
  let inputs ← native (InputSet.ofList [])
  let fee ← pureValue (Lovelace.ofNat 0)
  let body ← native (TransactionBody.create {
    inputs, outputs := #[], fee,
    proposals := some proposals, legacyUpdate := some legacy })
  check (!body.hasAdditionalFields) "all governance body fields modeled"
  let config ← pureValue body.toConfig
  check ((← native (TransactionBody.create config)).toCbor == body.toCbor) "body configuration reconstruction"
  let transaction ← native (Transaction.ofBody body)
  for (proposal, index) in entries.zipIdx do
    check ((← native (transaction.proposalIndex proposal)) == index.toUInt64) "native proposal index"
  let missing ← native (Proposal.create 18 reward .info anchor)
  reject (transaction.proposalIndex missing) "missing proposal lookup"
  let info ← native (Proposal.create 17 reward .info anchor)
  let duplicates ← native (Proposals.ofList [info, info])
  check (duplicates.entries.length == 2) "native proposal list retains duplicates"
  let duplicateBody ← native (TransactionBody.create { inputs, outputs := #[], fee, proposals := some duplicates })
  check ((← native ((← native (Transaction.ofBody duplicateBody)).proposalIndex info)) == 0) "first duplicate lookup"
  let emptyProposals ← native (Proposals.ofList [])
  let emptyBody ← native (TransactionBody.create { inputs, outputs := #[], fee, proposals := some emptyProposals })
  check (emptyBody.view.proposals.isSome) "present empty proposal set"
  check ((← native transaction.body).toCbor == body.toCbor) "transaction retains proposal body"
  let broken := "9f06ffff"
  reject (ProposalAction.ofCbor (← hex broken)) "extra action item"
  let badProposal := "8411581d" ++ Hex.ofBytes reward.toBytes ++ broken ++ Hex.ofBytes anchor.toCbor
  reject (Proposal.ofCbor (← hex badProposal)) "nested malformed action"
  reject (Proposals.ofCbor (← hex ("81" ++ badProposal))) "malformed action in collection"
  let badBody := "a40080018002001481" ++ badProposal
  reject (TransactionBody.ofCbor (← hex badBody)) "malformed action in body"
  reject (Transaction.ofCbor (← hex ("84" ++ badBody ++ "a0f5f6"))) "malformed action in transaction"
  IO.println "Proposal/protocol native conformance passed"
end Tests.Proposals
