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

/-! Full protocol snapshot and native fee conformance using synthetic offline context. -/
namespace Tests.Fees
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
  | .ok _ => throw (IO.userError ("Invalid protocol/fee accepted: " ++ label))
private def assembled (body : TransactionBody) (redeemers : Redeemers) : IO Transaction := do
  let witnesses ← native (WitnessSet.create { redeemers := some redeemers })
  native (Transaction.ofHex ("84" ++ Hex.ofBytes body.toCbor ++ Hex.ofBytes witnesses.toCbor ++ "f5f6"))

-- FULL PROTOCOL PARAMETERS ---------------------------------------------------

private def testParameters : IO Unit := do
  let defaults ← native ProtocolParameters.nativeDefaults
  check (defaults.minFeeA == 0 && defaults.minFeeB == 0 && defaults.refScriptCostStride == 0) "native defaults are placeholders"
  check (defaults.refScriptCostMultiplier.isNone && defaults.maxPledgeLeverage.isNone &&
    defaults.perasHealingFactor.isNone && defaults.perasBootstrapRound.isNone && defaults.extraEntropy.isNone) "native nullable defaults"
  let ratio ← pureValue (NonnegativeRational.ofFraction 3 2)
  let half ← pureValue (UnitInterval.ofFraction 1 2)
  let h ← pureValue (Hash.ofBytes (size := 32) ⟨Array.replicate 32 7⟩)
  let models ← native (CostModels.ofList [(.v3, [1, -2, 3])])
  let prices : ExUnitPrices := ⟨ratio, ratio⟩
  let units : ExUnits := ⟨123, 456⟩
  let pool : PoolVotingThresholds := ⟨half, half, half, half, half⟩
  let drep : DRepVotingThresholds := ⟨half, half, half, half, half, half, half, half, half, half⟩
  let config : ProtocolParameters.Config := {
    minFeeA := 101
    minFeeB := 102
    maxBlockBodySize := 103
    maxTxSize := 104
    maxBlockHeaderSize := 105
    keyDeposit := 106
    poolDeposit := 107
    maxEpoch := 108
    nOpt := 109
    poolPledgeInfluence := ratio
    expansionRate := ratio
    treasuryGrowthRate := ratio
    d := ratio
    extraEntropy := some h
    protocolVersion := ⟨10, 2⟩
    minPoolCost := 117
    adaPerUtxoByte := 118
    costModels := models
    executionCosts := prices
    maxTxExUnits := units
    maxBlockExUnits := units
    maxValueSize := 123
    collateralPercentage := 124
    maxCollateralInputs := 125
    poolVotingThresholds := pool
    drepVotingThresholds := drep
    minCommitteeSize := 128
    committeeTermLimit := 129
    governanceActionValidityPeriod := 130
    governanceActionDeposit := 131
    drepDeposit := 132
    drepInactivityPeriod := 133
    refScriptCostPerByte := ratio
    maxRefScriptSizePerBlock := 135
    maxRefScriptSizePerTx := 136
    refScriptCostStride := 137
    refScriptCostMultiplier := some (ratio)
    maxPledgeLeverage := some (ratio)
    minPoolMargin := ratio
    leiosAnnouncementPeriodLength := 141
    leiosVotePeriodLength := 142
    leiosDiffusionPeriodLength := 143
    leiosCommitteeSize := 144
    leiosQuorumStakeThreshold := ratio
    maxEndorserBlockReferencesSize := 146
    maxEndorserBlockTxsSize := 147
    maxEndorserBlockExecutionUnits := units
    maxRefScriptSizePerEndorserBlock := 149
    perasMinCandidateBlockAge := 150
    perasHealingFactor := some (ratio)
    perasCertBoost := 152
    perasTargetCommitteeSize := 153
    perasBootstrapRound := some (154)
    perasQuorumThresholdSafetyMargin := ratio
    refInputsCostPerMultiAssetByte := 156
    refInputsCostPerDatumByte := 157
  }
  let params ← native (ProtocolParameters.create config)
  check (params.view.minFeeA == 101) "minFeeA native setter/getter"
  check (params.view.minFeeB == 102) "minFeeB native setter/getter"
  check (params.view.maxBlockBodySize == 103) "maxBlockBodySize native setter/getter"
  check (params.view.maxTxSize == 104) "maxTxSize native setter/getter"
  check (params.view.maxBlockHeaderSize == 105) "maxBlockHeaderSize native setter/getter"
  check (params.view.keyDeposit == 106) "keyDeposit native setter/getter"
  check (params.view.poolDeposit == 107) "poolDeposit native setter/getter"
  check (params.view.maxEpoch == 108) "maxEpoch native setter/getter"
  check (params.view.nOpt == 109) "nOpt native setter/getter"
  check (params.view.poolPledgeInfluence.numerator == 3 && params.view.poolPledgeInfluence.denominator == 2) "poolPledgeInfluence native setter/getter"
  check (params.view.expansionRate.numerator == 3 && params.view.expansionRate.denominator == 2) "expansionRate native setter/getter"
  check (params.view.treasuryGrowthRate.numerator == 3 && params.view.treasuryGrowthRate.denominator == 2) "treasuryGrowthRate native setter/getter"
  check (params.view.d.numerator == 3 && params.view.d.denominator == 2) "d native setter/getter"
  check (params.view.extraEntropy == some h) "extraEntropy native setter/getter"
  check (params.view.protocolVersion.major == 10 && params.view.protocolVersion.minor == 2) "protocolVersion native setter/getter"
  check (params.view.minPoolCost == 117) "minPoolCost native setter/getter"
  check (params.view.adaPerUtxoByte == 118) "adaPerUtxoByte native setter/getter"
  check (params.view.costModels.toCbor == models.toCbor) "costModels native setter/getter"
  check ((← native params.view.executionCosts.toCbor) == (← native prices.toCbor)) "executionCosts native setter/getter"
  check (params.view.maxTxExUnits == units) "maxTxExUnits native setter/getter"
  check (params.view.maxBlockExUnits == units) "maxBlockExUnits native setter/getter"
  check (params.view.maxValueSize == 123) "maxValueSize native setter/getter"
  check (params.view.collateralPercentage == 124) "collateralPercentage native setter/getter"
  check (params.view.maxCollateralInputs == 125) "maxCollateralInputs native setter/getter"
  check ((← native params.view.poolVotingThresholds.toCbor) == (← native pool.toCbor)) "poolVotingThresholds native setter/getter"
  check ((← native params.view.drepVotingThresholds.toCbor) == (← native drep.toCbor)) "drepVotingThresholds native setter/getter"
  check (params.view.minCommitteeSize == 128) "minCommitteeSize native setter/getter"
  check (params.view.committeeTermLimit == 129) "committeeTermLimit native setter/getter"
  check (params.view.governanceActionValidityPeriod == 130) "governanceActionValidityPeriod native setter/getter"
  check (params.view.governanceActionDeposit == 131) "governanceActionDeposit native setter/getter"
  check (params.view.drepDeposit == 132) "drepDeposit native setter/getter"
  check (params.view.drepInactivityPeriod == 133) "drepInactivityPeriod native setter/getter"
  check (params.view.refScriptCostPerByte.numerator == 3 && params.view.refScriptCostPerByte.denominator == 2) "refScriptCostPerByte native setter/getter"
  check (params.view.maxRefScriptSizePerBlock == 135) "maxRefScriptSizePerBlock native setter/getter"
  check (params.view.maxRefScriptSizePerTx == 136) "maxRefScriptSizePerTx native setter/getter"
  check (params.view.refScriptCostStride == 137) "refScriptCostStride native setter/getter"
  check (params.view.refScriptCostMultiplier.map NonnegativeRational.numerator == some 3 && params.view.refScriptCostMultiplier.map NonnegativeRational.denominator == some 2) "refScriptCostMultiplier native setter/getter"
  check (params.view.maxPledgeLeverage.map NonnegativeRational.numerator == some 3 && params.view.maxPledgeLeverage.map NonnegativeRational.denominator == some 2) "maxPledgeLeverage native setter/getter"
  check (params.view.minPoolMargin.numerator == 3 && params.view.minPoolMargin.denominator == 2) "minPoolMargin native setter/getter"
  check (params.view.leiosAnnouncementPeriodLength == 141) "leiosAnnouncementPeriodLength native setter/getter"
  check (params.view.leiosVotePeriodLength == 142) "leiosVotePeriodLength native setter/getter"
  check (params.view.leiosDiffusionPeriodLength == 143) "leiosDiffusionPeriodLength native setter/getter"
  check (params.view.leiosCommitteeSize == 144) "leiosCommitteeSize native setter/getter"
  check (params.view.leiosQuorumStakeThreshold.numerator == 3 && params.view.leiosQuorumStakeThreshold.denominator == 2) "leiosQuorumStakeThreshold native setter/getter"
  check (params.view.maxEndorserBlockReferencesSize == 146) "maxEndorserBlockReferencesSize native setter/getter"
  check (params.view.maxEndorserBlockTxsSize == 147) "maxEndorserBlockTxsSize native setter/getter"
  check (params.view.maxEndorserBlockExecutionUnits == units) "maxEndorserBlockExecutionUnits native setter/getter"
  check (params.view.maxRefScriptSizePerEndorserBlock == 149) "maxRefScriptSizePerEndorserBlock native setter/getter"
  check (params.view.perasMinCandidateBlockAge == 150) "perasMinCandidateBlockAge native setter/getter"
  check (params.view.perasHealingFactor.map NonnegativeRational.numerator == some 3 && params.view.perasHealingFactor.map NonnegativeRational.denominator == some 2) "perasHealingFactor native setter/getter"
  check (params.view.perasCertBoost == 152) "perasCertBoost native setter/getter"
  check (params.view.perasTargetCommitteeSize == 153) "perasTargetCommitteeSize native setter/getter"
  check (params.view.perasBootstrapRound == some 154) "perasBootstrapRound native setter/getter"
  check (params.view.perasQuorumThresholdSafetyMargin.numerator == 3 && params.view.perasQuorumThresholdSafetyMargin.denominator == 2) "perasQuorumThresholdSafetyMargin native setter/getter"
  check (params.view.refInputsCostPerMultiAssetByte == 156) "refInputsCostPerMultiAssetByte native setter/getter"
  check (params.view.refInputsCostPerDatumByte == 157) "refInputsCostPerDatumByte native setter/getter"
  let boundary ← native (ProtocolParameters.create { config with leiosCommitteeSize := 65535 })
  check (boundary.view.leiosCommitteeSize == 65535) "leiosCommitteeSize native maximum"
  reject (ProtocolParameters.create { config with leiosCommitteeSize := 65536 }) "leiosCommitteeSize native overflow"
  let boundary ← native (ProtocolParameters.create { config with perasCertBoost := 65535 })
  check (boundary.view.perasCertBoost == 65535) "perasCertBoost native maximum"
  reject (ProtocolParameters.create { config with perasCertBoost := 65536 }) "perasCertBoost native overflow"
  let boundary ← native (ProtocolParameters.create { config with perasTargetCommitteeSize := 65535 })
  check (boundary.view.perasTargetCommitteeSize == 65535) "perasTargetCommitteeSize native maximum"
  reject (ProtocolParameters.create { config with perasTargetCommitteeSize := 65536 }) "perasTargetCommitteeSize native overflow"
  let boundary ← native (ProtocolParameters.create { config with maxRefScriptSizePerBlock := 4294967295 })
  check (boundary.view.maxRefScriptSizePerBlock == 4294967295) "maxRefScriptSizePerBlock native maximum"
  reject (ProtocolParameters.create { config with maxRefScriptSizePerBlock := 4294967296 }) "maxRefScriptSizePerBlock native overflow"
  let boundary ← native (ProtocolParameters.create { config with maxRefScriptSizePerTx := 4294967295 })
  check (boundary.view.maxRefScriptSizePerTx == 4294967295) "maxRefScriptSizePerTx native maximum"
  reject (ProtocolParameters.create { config with maxRefScriptSizePerTx := 4294967296 }) "maxRefScriptSizePerTx native overflow"
  let boundary ← native (ProtocolParameters.create { config with refScriptCostStride := 4294967295 })
  check (boundary.view.refScriptCostStride == 4294967295) "refScriptCostStride native maximum"
  reject (ProtocolParameters.create { config with refScriptCostStride := 4294967296 }) "refScriptCostStride native overflow"
  let boundary ← native (ProtocolParameters.create { config with leiosAnnouncementPeriodLength := 4294967295 })
  check (boundary.view.leiosAnnouncementPeriodLength == 4294967295) "leiosAnnouncementPeriodLength native maximum"
  reject (ProtocolParameters.create { config with leiosAnnouncementPeriodLength := 4294967296 }) "leiosAnnouncementPeriodLength native overflow"
  let boundary ← native (ProtocolParameters.create { config with leiosVotePeriodLength := 4294967295 })
  check (boundary.view.leiosVotePeriodLength == 4294967295) "leiosVotePeriodLength native maximum"
  reject (ProtocolParameters.create { config with leiosVotePeriodLength := 4294967296 }) "leiosVotePeriodLength native overflow"
  let boundary ← native (ProtocolParameters.create { config with leiosDiffusionPeriodLength := 4294967295 })
  check (boundary.view.leiosDiffusionPeriodLength == 4294967295) "leiosDiffusionPeriodLength native maximum"
  reject (ProtocolParameters.create { config with leiosDiffusionPeriodLength := 4294967296 }) "leiosDiffusionPeriodLength native overflow"
  let boundary ← native (ProtocolParameters.create { config with maxEndorserBlockReferencesSize := 4294967295 })
  check (boundary.view.maxEndorserBlockReferencesSize == 4294967295) "maxEndorserBlockReferencesSize native maximum"
  reject (ProtocolParameters.create { config with maxEndorserBlockReferencesSize := 4294967296 }) "maxEndorserBlockReferencesSize native overflow"
  let boundary ← native (ProtocolParameters.create { config with maxEndorserBlockTxsSize := 4294967295 })
  check (boundary.view.maxEndorserBlockTxsSize == 4294967295) "maxEndorserBlockTxsSize native maximum"
  reject (ProtocolParameters.create { config with maxEndorserBlockTxsSize := 4294967296 }) "maxEndorserBlockTxsSize native overflow"
  let boundary ← native (ProtocolParameters.create { config with maxRefScriptSizePerEndorserBlock := 4294967295 })
  check (boundary.view.maxRefScriptSizePerEndorserBlock == 4294967295) "maxRefScriptSizePerEndorserBlock native maximum"
  reject (ProtocolParameters.create { config with maxRefScriptSizePerEndorserBlock := 4294967296 }) "maxRefScriptSizePerEndorserBlock native overflow"
  let boundary ← native (ProtocolParameters.create { config with perasMinCandidateBlockAge := 4294967295 })
  check (boundary.view.perasMinCandidateBlockAge == 4294967295) "perasMinCandidateBlockAge native maximum"
  reject (ProtocolParameters.create { config with perasMinCandidateBlockAge := 4294967296 }) "perasMinCandidateBlockAge native overflow"
  let boundary ← native (ProtocolParameters.create { config with perasBootstrapRound := some 4294967295 })
  check (boundary.view.perasBootstrapRound == some 4294967295) "perasBootstrapRound native maximum"
  reject (ProtocolParameters.create { config with perasBootstrapRound := some 4294967296 }) "perasBootstrapRound native overflow"
  let maximum ← native (ProtocolParameters.create { config with maxValueSize := 9223372036854775807 })
  check (maximum.view.maxValueSize == 9223372036854775807) "signed maximum boundary"
  reject (ProtocolParameters.create { config with maxValueSize := 9223372036854775808 }) "signed setter overflow"
  let noChanges ← native (ProtocolUpdate.create {})
  let preserved ← native (params.applyUpdate noChanges)
  check (preserved.view.minFeeA == 101 && preserved.view.refScriptCostMultiplier.isSome &&
    preserved.view.extraEntropy == some h) "absent update preserves snapshot"
  let changes ← native (ProtocolUpdate.create {
    minFeeA := some 42, maxPledgeLeverage := some none,
    perasBootstrapRound := some none, extraEntropy := some none })
  let changed ← native (params.applyUpdate changes)
  check (changed.view.minFeeA == 42 && changed.view.minFeeB == 102 && changed.view.extraEntropy.isNone &&
    changed.view.maxPledgeLeverage.isNone && changed.view.perasBootstrapRound.isNone) "sparse application and null"
  let tooLarge ← native (ProtocolUpdate.create { maxValueSize := some 18446744073709551615 })
  reject (params.applyUpdate tooLarge) "unsigned update exceeds full snapshot setter"
  for _ in [:20] do
    let copied ← native (ProtocolParameters.create changed.view)
    check (copied.view.maxValueSize == 123) "repeated snapshot ownership"

-- NATIVE FEE AND SIZE VECTORS -------------------------------------------------

private def testFees : IO Unit := do
  let defaults ← native ProtocolParameters.nativeDefaults
  let zero ← pureValue (NonnegativeRational.ofFraction 0 1)
  let one ← pureValue (NonnegativeRational.ofFraction 1 1)
  let third ← pureValue (NonnegativeRational.ofFraction 1 3)
  let multiplier ← pureValue (NonnegativeRational.ofFraction 3 2)
  let params ← native (ProtocolParameters.create { defaults with
    minFeeA := 44, minFeeB := 155381, adaPerUtxoByte := 4310,
    executionCosts := ⟨third, third⟩, refScriptCostPerByte := one })
  let address ← native (Address.ofString "addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz")
  let output ← native (Output.create address (Value.lovelace 2000000))
  for (amount, expected) in [(0, 1), (23, 1), (24, 2), (255, 2), (256, 3),
      (65535, 3), (65536, 5), (4294967295, 5), (4294967296, 9), (18446744073709551615, 9)] do
    check ((← native (Fee.coinSize (← pureValue (Lovelace.ofNat amount)))) == expected) "CBOR coin size boundary"
  check ((← native (Fee.outputSize output)) == 39) "enterprise output is 39 bytes"
  check ((← native (Fee.minimumAda output 4310)).value == 857690) "minimum ada literal vector"
  check ((← native (Fee.minimumAda output 0)).value == 0) "zero per-byte price"
  let largeCoin ← native (Output.create address (Value.lovelace 18446744073709551615))
  check ((← native (Fee.minimumAda largeCoin 4310)).value == 857690) "minimum ada shrinks serialized coin width"
  let smallCoin ← native (Output.create address (Value.lovelace 0))
  check ((← native (Fee.minimumAda smallCoin 4310)).value == 857690) "minimum ada grows serialized coin width"
  reject (Fee.minimumAda output 18446744073709551615) "minimum ada multiplication overflow"
  let hash ← pureValue (Hash.ofBytes (size := 28) ⟨Array.replicate 28 1⟩)
  let nativeScript ← native (Script.ofNative (.signature hash))
  check ((← native (Fee.scriptSize nativeScript)) == 32) "native payload size excludes language wrapper"
  for language in [PlutusVersion.v1, .v2, .v3, .v4] do
    let script ← native (Script.ofPlutus language ⟨Array.replicate 5 1⟩)
    check ((← native (Fee.scriptSize script)) == 5) "raw Plutus script length"
  let script ← native (Script.ofPlutus .v3 ⟨Array.replicate 5 1⟩)
  let refOutput ← native (Output.create address (Value.lovelace 2000000) .none (some script))
  let id ← pureValue (TransactionId.ofBytes ⟨Array.replicate 32 2⟩)
  let ref : OutputReference := ⟨id, 0⟩
  let resolved ← native (UTxO.create ref refOutput)
  let second ← native (UTxO.create ⟨id, 1⟩ refOutput)
  let ordinary ← native (UTxO.create ⟨id, 2⟩ output)
  check ((← native (Fee.referenceScriptsWithPrice [resolved] one)).value == 5) "default reference tier"
  check ((← native (Fee.referenceScripts [resolved, second, ordinary] params)).value == 10) "each reference UTxO is charged"
  reject (Fee.referenceScripts [resolved, resolved] params) "duplicate references"
  let tiered ← native (ProtocolParameters.create { params.view with refScriptCostStride := 2, refScriptCostMultiplier := some multiplier })
  check ((← native (Fee.referenceScripts [resolved] tiered)).value == 7) "custom exact tier pricing floors total"
  let fractional ← native (ProtocolParameters.create { tiered.view with refScriptCostPerByte := third })
  check ((← native (Fee.referenceScripts [resolved] fractional)).value == 2) "fractional reference pricing"
  for (length, expected) in [(25600, 25600), (25601, 25601), (25605, 25606)] do
    let bigScript ← native (Script.ofPlutus .v3 ⟨Array.replicate length 1⟩)
    let bigOutput ← native (Output.create address (Value.lovelace 2000000) .none (some bigScript))
    let big ← native (UTxO.create ref bigOutput)
    check ((← native (Fee.referenceScriptsWithPrice [big] one)).value == expected) "native 25,600-byte tier boundary"
  let inputs ← native (InputSet.ofList [])
  let refs ← native (InputSet.ofList [ref])
  let fee ← pureValue (Lovelace.ofNat 0)
  let body ← native (TransactionBody.create { inputs, outputs := #[output], fee, referenceInputs := some refs })
  let tx ← native (Transaction.ofBody body)
  let size ← native (Fee.transactionSize tx)
  check (size.toNat == tx.toCbor.size) "native full transaction size"
  let linear ← native (Fee.linear tx 155381 44)
  check (linear.value == 155381 + 44 * (tx.toCbor.size - 1)) "fee frame excludes isValid"
  check ((← native (Fee.minimum tx [resolved] params)).value == linear.value + 5) "total native fee"
  reject (Fee.minimum tx [] params) "missing reference resolution"
  reject (Fee.minimum tx [second] params) "wrong reference resolution"
  reject (Fee.minimum tx [resolved, second] params) "extra reference resolution"
  reject (Fee.minimum tx [resolved, resolved] params) "repeated reference resolution"
  reject (Fee.linear tx 18446744073709551615 1) "linear fee addition overflow"
  reject (Fee.linear tx 0 18446744073709551615) "linear fee multiplication overflow"
  let datum ← native (EncodedPlutusData.ofData (.integer 0))
  let redeemer ← native (Redeemer.create .spend 0 datum ⟨1, 1⟩)
  let redeemers ← native (Redeemers.ofList [redeemer])
  check ((← native (Fee.totalExUnits redeemers)) == ⟨1, 1⟩) "native execution totals"
  let scriptTx ← assembled body redeemers
  check ((← native (Fee.scripts scriptTx [resolved] ⟨third, third⟩ zero)).value == 1) "ceil sum of execution fractions"
  check ((← native (Fee.scripts scriptTx [resolved] ⟨third, third⟩ one)).value == 6) "execution plus reference fee"
  let scriptLinear ← native (Fee.linear scriptTx 155381 44)
  check ((← native (Fee.minimum scriptTx [resolved] params)).value == scriptLinear.value + 6) "full fee includes declared budgets"
  let maximum ← native (Redeemer.create .spend 0 datum ⟨18446744073709551615, 18446744073709551615⟩)
  let maxSet ← native (Redeemers.ofList [maximum])
  check ((← native (Fee.totalExUnits maxSet)).memory == 18446744073709551615) "maximum exact aggregate"
  let additional ← native (Redeemer.create .mint 0 datum ⟨1, 1⟩)
  let overflow ← native (Redeemers.ofList [maximum, additional])
  reject (Fee.totalExUnits overflow) "redeemer total overflow"
  let overflowTx ← assembled body overflow
  reject (Fee.minimum overflowTx [resolved] params) "fee aggregate overflow"
  reject (Fee.scripts overflowTx [resolved] ⟨third, third⟩ one) "script fee aggregate overflow"
  let precise ← native (Redeemer.create .spend 0 datum ⟨9007199254740993, 0⟩)
  let preciseTx ← assembled body (← native (Redeemers.ofList [precise]))
  check ((← native (Fee.scripts preciseTx [resolved] ⟨one, zero⟩ zero)).value == 9007199254740993)
    "execution pricing stays exact above double precision"
  let tiny ← pureValue (NonnegativeRational.ofFraction 1 18446744073709551615)
  let maxTx ← assembled body maxSet
  check ((← native (Fee.scripts maxTx [resolved] ⟨tiny, tiny⟩ zero)).value == 2)
    "exact UInt64 denominator pricing"
  let expensive ← pureValue (NonnegativeRational.ofFraction 18446744073709551615 1)
  reject (Fee.referenceScriptsWithPrice [resolved] expensive) "reference fee overflow"
  let two ← native (Redeemer.create .spend 0 datum ⟨2, 2⟩)
  let twoTx ← assembled body (← native (Redeemers.ofList [two]))
  reject (Fee.scripts twoTx [resolved] ⟨expensive, expensive⟩ zero) "execution pricing overflow"
  let extra ← native (TransactionBody.ofCbor (← hex ("a40080018002001819a1581de0" ++ String.ofList (List.replicate 56 '0') ++ "01")))
  reject (Fee.minimum (← native (Transaction.ofBody extra)) [] params) "unmodeled contextual body"

/-- Native protocol setter/getter, fee rounding, resolution and overflow checks. -/
def run : IO Unit := do
  testParameters
  testFees
  IO.println "Full protocol and native fee conformance passed"
end Tests.Fees
