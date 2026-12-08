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

import Cometa.Protocol
import Cometa.Internal.Fee

/-! Full native protocol-parameter snapshots, distinct from sparse ledger updates.
All scalar fields are supplied explicitly; the native constructor defaults are
available separately for testing. Nothing here fetches current network state. -/
namespace Cometa
namespace ProtocolParameters

-- TYPES ----------------------------------------------------------------------

/-- Complete pinned native protocol context. UInt64 fields retain their native
units. Native setters enforce UInt16/UInt32 bounds on newer fields; maxValueSize
uses a signed Int64 setter. Zero refScriptCostStride retains the native constructor
sentinel for default reference-script tiers. None denotes
neutral entropy, unbounded pledge leverage, an unavailable optional multiplier or
healing factor, or an unspecified bootstrap round. Era activation is not inferred. -/
structure Config where
  /-- Linear fee coefficient in lovelace per byte. -/
  minFeeA : UInt64
  /-- Min fee b in lovelace. -/
  minFeeB : UInt64
  /-- Max block body size in bytes. -/
  maxBlockBodySize : UInt64
  /-- Max tx size in bytes. -/
  maxTxSize : UInt64
  /-- Max block header size in bytes. -/
  maxBlockHeaderSize : UInt64
  /-- Key deposit in lovelace. -/
  keyDeposit : UInt64
  /-- Pool deposit in lovelace. -/
  poolDeposit : UInt64
  /-- Max epoch. -/
  maxEpoch : UInt64
  /-- N opt. -/
  nOpt : UInt64
  /-- Pool pledge influence. -/
  poolPledgeInfluence : NonnegativeRational
  /-- Expansion rate. -/
  expansionRate : NonnegativeRational
  /-- Treasury growth rate. -/
  treasuryGrowthRate : NonnegativeRational
  /-- D. -/
  d : NonnegativeRational
  /-- Extra entropy. -/
  extraEntropy : Option (Hash 32)
  /-- Protocol version. -/
  protocolVersion : ProtocolVersion
  /-- Min pool cost in lovelace. -/
  minPoolCost : UInt64
  /-- Ada per utxo byte in lovelace per byte. -/
  adaPerUtxoByte : UInt64
  /-- Cost models. -/
  costModels : CostModels
  /-- Execution costs. -/
  executionCosts : ExUnitPrices
  /-- Max tx ex units. -/
  maxTxExUnits : ExUnits
  /-- Max block ex units. -/
  maxBlockExUnits : ExUnits
  /-- Max value size in bytes. -/
  maxValueSize : UInt64
  /-- Collateral percentage. -/
  collateralPercentage : UInt64
  /-- Max collateral inputs. -/
  maxCollateralInputs : UInt64
  /-- Pool voting thresholds. -/
  poolVotingThresholds : PoolVotingThresholds
  /-- DRep voting thresholds. -/
  drepVotingThresholds : DRepVotingThresholds
  /-- Min committee size. -/
  minCommitteeSize : UInt64
  /-- Committee term limit. -/
  committeeTermLimit : UInt64
  /-- Governance action validity period in epochs. -/
  governanceActionValidityPeriod : UInt64
  /-- Governance action deposit in lovelace. -/
  governanceActionDeposit : UInt64
  /-- DRep deposit in lovelace. -/
  drepDeposit : UInt64
  /-- DRep inactivity period in epochs. -/
  drepInactivityPeriod : UInt64
  /-- Ref script cost per byte. -/
  refScriptCostPerByte : NonnegativeRational
  /-- Max ref script size per block in bytes; native UInt32 bound. -/
  maxRefScriptSizePerBlock : UInt64
  /-- Max ref script size per tx in bytes; native UInt32 bound. -/
  maxRefScriptSizePerTx : UInt64
  /-- Ref script cost stride; native UInt32 bound. -/
  refScriptCostStride : UInt64
  /-- Ref script cost multiplier; none selects the native default tier multiplier. -/
  refScriptCostMultiplier : Option NonnegativeRational
  /-- Max pledge leverage; none means unbounded. -/
  maxPledgeLeverage : Option NonnegativeRational
  /-- Min pool margin. -/
  minPoolMargin : NonnegativeRational
  /-- Leios announcement period length; native UInt32 bound. -/
  leiosAnnouncementPeriodLength : UInt64
  /-- Leios vote period length; native UInt32 bound. -/
  leiosVotePeriodLength : UInt64
  /-- Leios diffusion period length; native UInt32 bound. -/
  leiosDiffusionPeriodLength : UInt64
  /-- Leios committee size; native UInt16 bound. -/
  leiosCommitteeSize : UInt64
  /-- Leios quorum stake threshold. -/
  leiosQuorumStakeThreshold : NonnegativeRational
  /-- Max endorser block references size in bytes; native UInt32 bound. -/
  maxEndorserBlockReferencesSize : UInt64
  /-- Max endorser block txs size in bytes; native UInt32 bound. -/
  maxEndorserBlockTxsSize : UInt64
  /-- Max endorser block execution units. -/
  maxEndorserBlockExecutionUnits : ExUnits
  /-- Max ref script size per endorser block in bytes; native UInt32 bound. -/
  maxRefScriptSizePerEndorserBlock : UInt64
  /-- Peras min candidate block age; native UInt32 bound. -/
  perasMinCandidateBlockAge : UInt64
  /-- Peras healing factor. -/
  perasHealingFactor : Option NonnegativeRational
  /-- Peras cert boost; native UInt16 bound. -/
  perasCertBoost : UInt64
  /-- Peras target committee size; native UInt16 bound. -/
  perasTargetCommitteeSize : UInt64
  /-- Peras bootstrap round; native UInt32 bound. -/
  perasBootstrapRound : Option UInt64
  /-- Peras quorum threshold safety margin. -/
  perasQuorumThresholdSafetyMargin : NonnegativeRational
  /-- Ref inputs cost per multi asset byte. -/
  refInputsCostPerMultiAssetByte : UInt64
  /-- Ref inputs cost per datum byte. -/
  refInputsCostPerDatumByte : UInt64
end ProtocolParameters

/-- Immutable full parameter snapshot checked through native constructors/getters. -/
structure ProtocolParameters where
  private mk ::
  /-- All fields copied from the native object. -/
  view : ProtocolParameters.Config
  /-- The value fits the native signed setter without a narrowing conversion. -/
  maxValueSizeBound : view.maxValueSize.toNat ≤ 9223372036854775807
  private fields : Internal.Component

namespace ProtocolParameters
-- NATIVE TRANSPORT -----------------------------------------------------------

private def Config.toNative (view : Config) : EIO Error Internal.Component := do
  if view.maxValueSize.toNat > 9223372036854775807 then
    throw (.invalidInput "Maximum value size exceeds native Int64 setter")
  let mut fields : List Internal.Component := []
  fields := fields ++ [.node 0 view.minFeeA ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 1 view.minFeeB ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 2 view.maxBlockBodySize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 3 view.maxTxSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 4 view.maxBlockHeaderSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 5 view.keyDeposit ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 6 view.poolDeposit ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 7 view.maxEpoch ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 8 view.nOpt ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 9 0 (← view.poolPledgeInfluence.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 10 0 (← view.expansionRate.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 11 0 (← view.treasuryGrowthRate.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 12 0 (← view.d.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 13 0 (view.extraEntropy.map Hash.bytes |>.getD ByteArray.empty) ByteArray.empty "" []]
  fields := fields ++ [.node 14 0 (← view.protocolVersion.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 16 view.minPoolCost ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 17 view.adaPerUtxoByte ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 18 0 view.costModels.toCbor ByteArray.empty "" []]
  fields := fields ++ [.node 19 0 (← view.executionCosts.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 20 0 (← view.maxTxExUnits.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 21 0 (← view.maxBlockExUnits.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 22 view.maxValueSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 23 view.collateralPercentage ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 24 view.maxCollateralInputs ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 25 0 (← view.poolVotingThresholds.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 26 0 (← view.drepVotingThresholds.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 27 view.minCommitteeSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 28 view.committeeTermLimit ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 29 view.governanceActionValidityPeriod ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 30 view.governanceActionDeposit ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 31 view.drepDeposit ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 32 view.drepInactivityPeriod ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 33 0 (← view.refScriptCostPerByte.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 34 view.maxRefScriptSizePerBlock ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 35 view.maxRefScriptSizePerTx ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 36 view.refScriptCostStride ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 37 (if view.refScriptCostMultiplier.isSome then 1 else 0) (← view.refScriptCostMultiplier.mapM NonnegativeRational.toCbor |>.map (·.getD ByteArray.empty)) ByteArray.empty "" []]
  fields := fields ++ [.node 38 (if view.maxPledgeLeverage.isSome then 1 else 0) (← view.maxPledgeLeverage.mapM NonnegativeRational.toCbor |>.map (·.getD ByteArray.empty)) ByteArray.empty "" []]
  fields := fields ++ [.node 39 0 (← view.minPoolMargin.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 40 view.leiosAnnouncementPeriodLength ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 41 view.leiosVotePeriodLength ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 42 view.leiosDiffusionPeriodLength ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 43 view.leiosCommitteeSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 44 0 (← view.leiosQuorumStakeThreshold.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 45 view.maxEndorserBlockReferencesSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 46 view.maxEndorserBlockTxsSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 47 0 (← view.maxEndorserBlockExecutionUnits.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 48 view.maxRefScriptSizePerEndorserBlock ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 49 view.perasMinCandidateBlockAge ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 50 (if view.perasHealingFactor.isSome then 1 else 0) (← view.perasHealingFactor.mapM NonnegativeRational.toCbor |>.map (·.getD ByteArray.empty)) ByteArray.empty "" []]
  fields := fields ++ [.node 51 view.perasCertBoost ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 52 view.perasTargetCommitteeSize ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 53 (view.perasBootstrapRound.getD 0) (if view.perasBootstrapRound.isSome then ByteArray.mk #[1] else ByteArray.empty) ByteArray.empty "" []]
  fields := fields ++ [.node 54 0 (← view.perasQuorumThresholdSafetyMargin.toCbor) ByteArray.empty "" []]
  fields := fields ++ [.node 55 view.refInputsCostPerMultiAssetByte ByteArray.empty ByteArray.empty "" []]
  fields := fields ++ [.node 56 view.refInputsCostPerDatumByte ByteArray.empty ByteArray.empty "" []]
  return .node 1 0 ByteArray.empty ByteArray.empty "" fields

set_option maxRecDepth 2048 in
private def fromNative (fields : Internal.Component) : EIO Error ProtocolParameters := do
  let .node _ _ _ _ _ children := fields
  let get (key : UInt64) : EIO Error Internal.Component :=
    match children.filter (fun | .node k _ _ _ _ _ => k == key) with
    | [field] => pure field
    | _ => throw (.invalidInput "Incomplete or repeated native protocol field")
  let .node _ minFeeA _ _ _ _ ← get 0
  let .node _ minFeeB _ _ _ _ ← get 1
  let .node _ maxBlockBodySize _ _ _ _ ← get 2
  let .node _ maxTxSize _ _ _ _ ← get 3
  let .node _ maxBlockHeaderSize _ _ _ _ ← get 4
  let .node _ keyDeposit _ _ _ _ ← get 5
  let .node _ poolDeposit _ _ _ _ ← get 6
  let .node _ maxEpoch _ _ _ _ ← get 7
  let .node _ nOpt _ _ _ _ ← get 8
  let .node _ _ payload _ _ _ ← get 9
  let poolPledgeInfluence ← NonnegativeRational.ofCbor payload
  let .node _ _ payload _ _ _ ← get 10
  let expansionRate ← NonnegativeRational.ofCbor payload
  let .node _ _ payload _ _ _ ← get 11
  let treasuryGrowthRate ← NonnegativeRational.ofCbor payload
  let .node _ _ payload _ _ _ ← get 12
  let d ← NonnegativeRational.ofCbor payload
  let .node _ _ payload _ _ _ ← get 13
  let extraEntropy ← if payload.isEmpty then pure none else do pure (some (← EIO.ofExcept (Hash.ofBytes (size := 32) payload)))
  let .node _ _ payload _ _ _ ← get 14
  let protocolVersion ← ProtocolVersion.ofCbor payload
  let .node _ minPoolCost _ _ _ _ ← get 16
  let .node _ adaPerUtxoByte _ _ _ _ ← get 17
  let .node _ _ payload _ _ _ ← get 18
  let costModels ← CostModels.ofCbor payload
  let .node _ _ payload _ _ _ ← get 19
  let executionCosts ← ExUnitPrices.ofCbor payload
  let .node _ _ payload _ _ _ ← get 20
  let maxTxExUnits ← ExUnits.ofCbor payload
  let .node _ _ payload _ _ _ ← get 21
  let maxBlockExUnits ← ExUnits.ofCbor payload
  let .node _ maxValueSize _ _ _ _ ← get 22
  let .node _ collateralPercentage _ _ _ _ ← get 23
  let .node _ maxCollateralInputs _ _ _ _ ← get 24
  let .node _ _ payload _ _ _ ← get 25
  let poolVotingThresholds ← PoolVotingThresholds.ofCbor payload
  let .node _ _ payload _ _ _ ← get 26
  let drepVotingThresholds ← DRepVotingThresholds.ofCbor payload
  let .node _ minCommitteeSize _ _ _ _ ← get 27
  let .node _ committeeTermLimit _ _ _ _ ← get 28
  let .node _ governanceActionValidityPeriod _ _ _ _ ← get 29
  let .node _ governanceActionDeposit _ _ _ _ ← get 30
  let .node _ drepDeposit _ _ _ _ ← get 31
  let .node _ drepInactivityPeriod _ _ _ _ ← get 32
  let .node _ _ payload _ _ _ ← get 33
  let refScriptCostPerByte ← NonnegativeRational.ofCbor payload
  let .node _ maxRefScriptSizePerBlock _ _ _ _ ← get 34
  let .node _ maxRefScriptSizePerTx _ _ _ _ ← get 35
  let .node _ refScriptCostStride _ _ _ _ ← get 36
  let .node _ number payload _ _ _ ← get 37
  let refScriptCostMultiplier ← if number == 0 then pure none else do pure (some (← NonnegativeRational.ofCbor payload))
  let .node _ number payload _ _ _ ← get 38
  let maxPledgeLeverage ← if number == 0 then pure none else do pure (some (← NonnegativeRational.ofCbor payload))
  let .node _ _ payload _ _ _ ← get 39
  let minPoolMargin ← NonnegativeRational.ofCbor payload
  let .node _ leiosAnnouncementPeriodLength _ _ _ _ ← get 40
  let .node _ leiosVotePeriodLength _ _ _ _ ← get 41
  let .node _ leiosDiffusionPeriodLength _ _ _ _ ← get 42
  let .node _ leiosCommitteeSize _ _ _ _ ← get 43
  let .node _ _ payload _ _ _ ← get 44
  let leiosQuorumStakeThreshold ← NonnegativeRational.ofCbor payload
  let .node _ maxEndorserBlockReferencesSize _ _ _ _ ← get 45
  let .node _ maxEndorserBlockTxsSize _ _ _ _ ← get 46
  let .node _ _ payload _ _ _ ← get 47
  let maxEndorserBlockExecutionUnits ← ExUnits.ofCbor payload
  let .node _ maxRefScriptSizePerEndorserBlock _ _ _ _ ← get 48
  let .node _ perasMinCandidateBlockAge _ _ _ _ ← get 49
  let .node _ number payload _ _ _ ← get 50
  let perasHealingFactor ← if number == 0 then pure none else do pure (some (← NonnegativeRational.ofCbor payload))
  let .node _ perasCertBoost _ _ _ _ ← get 51
  let .node _ perasTargetCommitteeSize _ _ _ _ ← get 52
  let .node _ number payload _ _ _ ← get 53
  let perasBootstrapRound ← if payload.isEmpty then pure none else do pure (some (← pure number))
  let .node _ _ payload _ _ _ ← get 54
  let perasQuorumThresholdSafetyMargin ← NonnegativeRational.ofCbor payload
  let .node _ refInputsCostPerMultiAssetByte _ _ _ _ ← get 55
  let .node _ refInputsCostPerDatumByte _ _ _ _ ← get 56
  let view : Config := {
    minFeeA, minFeeB, maxBlockBodySize, maxTxSize, maxBlockHeaderSize, keyDeposit, poolDeposit, maxEpoch, nOpt, poolPledgeInfluence, expansionRate, treasuryGrowthRate, d, extraEntropy, protocolVersion, minPoolCost, adaPerUtxoByte, costModels, executionCosts, maxTxExUnits, maxBlockExUnits, maxValueSize, collateralPercentage, maxCollateralInputs, poolVotingThresholds, drepVotingThresholds, minCommitteeSize, committeeTermLimit, governanceActionValidityPeriod, governanceActionDeposit, drepDeposit, drepInactivityPeriod, refScriptCostPerByte, maxRefScriptSizePerBlock, maxRefScriptSizePerTx, refScriptCostStride, refScriptCostMultiplier, maxPledgeLeverage, minPoolMargin, leiosAnnouncementPeriodLength, leiosVotePeriodLength, leiosDiffusionPeriodLength, leiosCommitteeSize, leiosQuorumStakeThreshold, maxEndorserBlockReferencesSize, maxEndorserBlockTxsSize, maxEndorserBlockExecutionUnits, maxRefScriptSizePerEndorserBlock, perasMinCandidateBlockAge, perasHealingFactor, perasCertBoost, perasTargetCommitteeSize, perasBootstrapRound, perasQuorumThresholdSafetyMargin, refInputsCostPerMultiAssetByte, refInputsCostPerDatumByte }
  if bound : view.maxValueSize.toNat ≤ 9223372036854775807 then
    return ⟨view, bound, fields⟩
  else throw (.invalidInput "Native maximum value size exceeds Int64")

-- DEFINITIONS ----------------------------------------------------------------

/-- Construct and inspect all native fields. This validates representations,
not completeness for a particular era, protocol governance or network freshness. -/
def create (view : Config) : EIO Error ProtocolParameters := do
  fromNative (← (Internal.protocolParameters (← view.toNative)).adapt (.native "ProtocolParameters.create"))

/-- Read the native constructor's placeholder defaults. These are not mainnet,
testnet or any other network's current parameters. Supply explicit context for fees. -/
def nativeDefaults : EIO Error Config := do
  let result ← fromNative (← (Internal.protocolParameters (.node 0 0 ByteArray.empty ByteArray.empty "" [])).adapt (.native "ProtocolParameters.nativeDefaults"))
  return result.view

/-- Apply only the fields present in a sparse update, retaining every other value.
Explicit null/unbounded updates remain distinct from omitted updates. No epoch or
protocol-version transition is inferred. -/
def applyUpdate (parameters : ProtocolParameters) (update : ProtocolUpdate) : EIO Error ProtocolParameters := do
  let mut view := parameters.view
  if let some value := update.view.minFeeA then view := { view with minFeeA := value }
  if let some value := update.view.minFeeB then view := { view with minFeeB := value }
  if let some value := update.view.maxBlockBodySize then view := { view with maxBlockBodySize := value }
  if let some value := update.view.maxTxSize then view := { view with maxTxSize := value }
  if let some value := update.view.maxBlockHeaderSize then view := { view with maxBlockHeaderSize := value }
  if let some value := update.view.keyDeposit then view := { view with keyDeposit := value }
  if let some value := update.view.poolDeposit then view := { view with poolDeposit := value }
  if let some value := update.view.maxEpoch then view := { view with maxEpoch := value }
  if let some value := update.view.nOpt then view := { view with nOpt := value }
  if let some value := update.view.poolPledgeInfluence then view := { view with poolPledgeInfluence := value }
  if let some value := update.view.expansionRate then view := { view with expansionRate := value }
  if let some value := update.view.treasuryGrowthRate then view := { view with treasuryGrowthRate := value }
  if let some value := update.view.d then view := { view with d := value }
  if let some value := update.view.extraEntropy then view := { view with extraEntropy := value }
  if let some value := update.view.protocolVersion then view := { view with protocolVersion := value }
  if let some value := update.view.minPoolCost then view := { view with minPoolCost := value }
  if let some value := update.view.adaPerUtxoByte then view := { view with adaPerUtxoByte := value }
  if let some value := update.view.costModels then view := { view with costModels := value }
  if let some value := update.view.executionCosts then view := { view with executionCosts := value }
  if let some value := update.view.maxTxExUnits then view := { view with maxTxExUnits := value }
  if let some value := update.view.maxBlockExUnits then view := { view with maxBlockExUnits := value }
  if let some value := update.view.maxValueSize then view := { view with maxValueSize := value }
  if let some value := update.view.collateralPercentage then view := { view with collateralPercentage := value }
  if let some value := update.view.maxCollateralInputs then view := { view with maxCollateralInputs := value }
  if let some value := update.view.poolVotingThresholds then view := { view with poolVotingThresholds := value }
  if let some value := update.view.drepVotingThresholds then view := { view with drepVotingThresholds := value }
  if let some value := update.view.minCommitteeSize then view := { view with minCommitteeSize := value }
  if let some value := update.view.committeeTermLimit then view := { view with committeeTermLimit := value }
  if let some value := update.view.governanceActionValidityPeriod then view := { view with governanceActionValidityPeriod := value }
  if let some value := update.view.governanceActionDeposit then view := { view with governanceActionDeposit := value }
  if let some value := update.view.drepDeposit then view := { view with drepDeposit := value }
  if let some value := update.view.drepInactivityPeriod then view := { view with drepInactivityPeriod := value }
  if let some value := update.view.refScriptCostPerByte then view := { view with refScriptCostPerByte := value }
  if let some value := update.view.maxRefScriptSizePerBlock then view := { view with maxRefScriptSizePerBlock := value }
  if let some value := update.view.maxRefScriptSizePerTx then view := { view with maxRefScriptSizePerTx := value }
  if let some value := update.view.refScriptCostStride then view := { view with refScriptCostStride := value }
  if let some value := update.view.refScriptCostMultiplier then view := { view with refScriptCostMultiplier := some value }
  if let some value := update.view.maxPledgeLeverage then view := { view with maxPledgeLeverage := value }
  if let some value := update.view.minPoolMargin then view := { view with minPoolMargin := value }
  if let some value := update.view.leiosAnnouncementPeriodLength then view := { view with leiosAnnouncementPeriodLength := value }
  if let some value := update.view.leiosVotePeriodLength then view := { view with leiosVotePeriodLength := value }
  if let some value := update.view.leiosDiffusionPeriodLength then view := { view with leiosDiffusionPeriodLength := value }
  if let some value := update.view.leiosCommitteeSize then view := { view with leiosCommitteeSize := value }
  if let some value := update.view.leiosQuorumStakeThreshold then view := { view with leiosQuorumStakeThreshold := value }
  if let some value := update.view.maxEndorserBlockReferencesSize then view := { view with maxEndorserBlockReferencesSize := value }
  if let some value := update.view.maxEndorserBlockTxsSize then view := { view with maxEndorserBlockTxsSize := value }
  if let some value := update.view.maxEndorserBlockExecutionUnits then view := { view with maxEndorserBlockExecutionUnits := value }
  if let some value := update.view.maxRefScriptSizePerEndorserBlock then view := { view with maxRefScriptSizePerEndorserBlock := value }
  if let some value := update.view.perasMinCandidateBlockAge then view := { view with perasMinCandidateBlockAge := value }
  if let some value := update.view.perasHealingFactor then view := { view with perasHealingFactor := some value }
  if let some value := update.view.perasCertBoost then view := { view with perasCertBoost := value }
  if let some value := update.view.perasTargetCommitteeSize then view := { view with perasTargetCommitteeSize := value }
  if let some value := update.view.perasBootstrapRound then view := { view with perasBootstrapRound := value }
  if let some value := update.view.perasQuorumThresholdSafetyMargin then view := { view with perasQuorumThresholdSafetyMargin := value }
  if let some value := update.view.refInputsCostPerMultiAssetByte then view := { view with refInputsCostPerMultiAssetByte := value }
  if let some value := update.view.refInputsCostPerDatumByte then view := { view with refInputsCostPerDatumByte := value }
  create view

-- THEOREMS -------------------------------------------------------------------

/-- Every constructed snapshot can pass maxValueSize to the signed native setter. -/
theorem max_value_size_fits (parameters : ProtocolParameters) :
    parameters.view.maxValueSize.toNat ≤ 9223372036854775807 := parameters.maxValueSizeBound
end ProtocolParameters

/-- Internal immutable copied-field transport consumed synchronously by the fee adapter. -/
def Internal.protocolParametersFields (parameters : ProtocolParameters) : Internal.Component := parameters.fields
/-- Internal copied getter validation for native callback requests. -/
def Internal.protocolParametersFromFields (fields : Internal.Component) : EIO Error ProtocolParameters :=
  ProtocolParameters.fromNative fields
end Cometa
