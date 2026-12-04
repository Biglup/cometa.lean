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

import Cometa.UnitInterval
import Cometa.Redeemer
import Cometa.CostModels

/-! Native protocol values and sparse updates. Numeric units follow the named
ledger parameter. Encoding support does not establish activation in any era or
validate network-specific parameter bounds. Omitted fields remain absent. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Nonnegative rational with a positive denominator; values may exceed one. -/
structure NonnegativeRational where
  private mk ::
  /-- Unsigned numerator, without fraction reduction. -/
  numerator : UInt64
  /-- Positive denominator. -/
  denominator : UInt64
  /-- Checked denominator positivity. -/
  positive : denominator.toNat > 0

namespace NonnegativeRational
-- DEFINITIONS ----------------------------------------------------------------

/-- Check denominator positivity without reducing the fraction. -/
def ofFraction (numerator denominator : UInt64) : Except Error NonnegativeRational :=
  if positive : denominator.toNat > 0 then .ok ⟨numerator, denominator, positive⟩
  else .error (.invalidInput "Zero rational denominator")

/-- Native tagged rational encoding. -/
def toCbor (value : NonnegativeRational) : EIO Error ByteArray :=
  (Internal.componentEncode 31 (.node value.numerator value.denominator ByteArray.empty ByteArray.empty "" [])).adapt (.native "NonnegativeRational.toCbor")

/-- Parse through the native rational reader, checking denominator positivity. -/
def ofCbor (bytes : ByteArray) : EIO Error NonnegativeRational := do
  let .node numerator denominator _ _ _ _ ←
    (Internal.componentDecode 31 bytes).adapt (.native "NonnegativeRational.ofCbor")
  EIO.ofExcept (ofFraction numerator denominator)

-- THEOREMS -------------------------------------------------------------------

/-- Every checked rational has a positive denominator. -/
theorem denominator_positive (value : NonnegativeRational) : value.denominator.toNat > 0 := value.positive
end NonnegativeRational

-- TYPES ----------------------------------------------------------------------

/-- Native protocol version fields. -/
structure ProtocolVersion where
  /-- major; unsigned protocol version component. -/
  major : UInt64
  /-- minor; unsigned protocol version component. -/
  minor : UInt64

namespace ProtocolVersion
-- DEFINITIONS ----------------------------------------------------------------

/-- Serialize with the native protocol version writer. -/
def toCbor (value : ProtocolVersion) : EIO Error ByteArray := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 value.major ByteArray.empty ByteArray.empty "" [],
     .node 0 value.minor ByteArray.empty ByteArray.empty "" []]
  (Internal.componentEncode 39 fields).adapt (.native "ProtocolVersion.toCbor")

/-- Parse using native getters and validate copied rational values. -/
def ofCbor (bytes : ByteArray) : EIO Error ProtocolVersion := do
  let .node _ _ _ _ _ [.node _ major _ _ _ _, .node _ minor _ _ _ _] ←
    (Internal.componentDecode 39 bytes).adapt (.native "ProtocolVersion.ofCbor")
    | throw (.invalidInput "Invalid native ProtocolVersion snapshot")
  return { major := major, minor := minor }
end ProtocolVersion

namespace ExUnits
-- DEFINITIONS ----------------------------------------------------------------

/-- Serialize with the native ex units writer. -/
def toCbor (value : ExUnits) : EIO Error ByteArray := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 value.memory ByteArray.empty ByteArray.empty "" [],
     .node 0 value.steps ByteArray.empty ByteArray.empty "" []]
  (Internal.componentEncode 40 fields).adapt (.native "ExUnits.toCbor")

/-- Parse using native getters and validate copied rational values. -/
def ofCbor (bytes : ByteArray) : EIO Error ExUnits := do
  let .node _ _ _ _ _ [.node _ memory _ _ _ _, .node _ steps _ _ _ _] ←
    (Internal.componentDecode 40 bytes).adapt (.native "ExUnits.ofCbor")
    | throw (.invalidInput "Invalid native ExUnits snapshot")
  return { memory := memory, steps := steps }
end ExUnits

-- TYPES ----------------------------------------------------------------------

/-- Native ex unit prices fields. -/
structure ExUnitPrices where
  /-- memoryPrices; native rational value. -/
  memoryPrices : NonnegativeRational
  /-- stepsPrices; native rational value. -/
  stepsPrices : NonnegativeRational

namespace ExUnitPrices
-- DEFINITIONS ----------------------------------------------------------------

/-- Serialize with the native ex unit prices writer. -/
def toCbor (value : ExUnitPrices) : EIO Error ByteArray := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 0 (← value.memoryPrices.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.stepsPrices.toCbor) ByteArray.empty "" []]
  (Internal.componentEncode 41 fields).adapt (.native "ExUnitPrices.toCbor")

/-- Parse using native getters and validate copied rational values. -/
def ofCbor (bytes : ByteArray) : EIO Error ExUnitPrices := do
  let .node _ _ _ _ _ [.node _ _ memoryPrices _ _ _, .node _ _ stepsPrices _ _ _] ←
    (Internal.componentDecode 41 bytes).adapt (.native "ExUnitPrices.ofCbor")
    | throw (.invalidInput "Invalid native ExUnitPrices snapshot")
  return { memoryPrices := (← NonnegativeRational.ofCbor memoryPrices), stepsPrices := (← NonnegativeRational.ofCbor stepsPrices) }
end ExUnitPrices

-- TYPES ----------------------------------------------------------------------

/-- Native pool voting thresholds fields. -/
structure PoolVotingThresholds where
  /-- motionNoConfidence; native rational value. -/
  motionNoConfidence : UnitInterval
  /-- committeeNormal; native rational value. -/
  committeeNormal : UnitInterval
  /-- committeeNoConfidence; native rational value. -/
  committeeNoConfidence : UnitInterval
  /-- hardForkInitiation; native rational value. -/
  hardForkInitiation : UnitInterval
  /-- securityRelevantParam; native rational value. -/
  securityRelevantParam : UnitInterval

namespace PoolVotingThresholds
-- DEFINITIONS ----------------------------------------------------------------

/-- Serialize with the native pool voting thresholds writer. -/
def toCbor (value : PoolVotingThresholds) : EIO Error ByteArray := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 0 (← value.motionNoConfidence.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.committeeNormal.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.committeeNoConfidence.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.hardForkInitiation.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.securityRelevantParam.toCbor) ByteArray.empty "" []]
  (Internal.componentEncode 42 fields).adapt (.native "PoolVotingThresholds.toCbor")

/-- Parse using native getters and validate copied rational values. -/
def ofCbor (bytes : ByteArray) : EIO Error PoolVotingThresholds := do
  let .node _ _ _ _ _ [.node _ _ motionNoConfidence _ _ _, .node _ _ committeeNormal _ _ _, .node _ _ committeeNoConfidence _ _ _, .node _ _ hardForkInitiation _ _ _, .node _ _ securityRelevantParam _ _ _] ←
    (Internal.componentDecode 42 bytes).adapt (.native "PoolVotingThresholds.ofCbor")
    | throw (.invalidInput "Invalid native PoolVotingThresholds snapshot")
  return { motionNoConfidence := (← UnitInterval.ofCbor motionNoConfidence), committeeNormal := (← UnitInterval.ofCbor committeeNormal), committeeNoConfidence := (← UnitInterval.ofCbor committeeNoConfidence), hardForkInitiation := (← UnitInterval.ofCbor hardForkInitiation), securityRelevantParam := (← UnitInterval.ofCbor securityRelevantParam) }
end PoolVotingThresholds

-- TYPES ----------------------------------------------------------------------

/-- Native drep voting thresholds fields. -/
structure DRepVotingThresholds where
  /-- motionNoConfidence; native rational value. -/
  motionNoConfidence : UnitInterval
  /-- committeeNormal; native rational value. -/
  committeeNormal : UnitInterval
  /-- committeeNoConfidence; native rational value. -/
  committeeNoConfidence : UnitInterval
  /-- updateConstitution; native rational value. -/
  updateConstitution : UnitInterval
  /-- hardForkInitiation; native rational value. -/
  hardForkInitiation : UnitInterval
  /-- ppNetworkGroup; native rational value. -/
  ppNetworkGroup : UnitInterval
  /-- ppEconomicGroup; native rational value. -/
  ppEconomicGroup : UnitInterval
  /-- ppTechnicalGroup; native rational value. -/
  ppTechnicalGroup : UnitInterval
  /-- ppGovernanceGroup; native rational value. -/
  ppGovernanceGroup : UnitInterval
  /-- treasuryWithdrawal; native rational value. -/
  treasuryWithdrawal : UnitInterval

namespace DRepVotingThresholds
-- DEFINITIONS ----------------------------------------------------------------

/-- Serialize with the native drep voting thresholds writer. -/
def toCbor (value : DRepVotingThresholds) : EIO Error ByteArray := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 0 (← value.motionNoConfidence.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.committeeNormal.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.committeeNoConfidence.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.updateConstitution.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.hardForkInitiation.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.ppNetworkGroup.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.ppEconomicGroup.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.ppTechnicalGroup.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.ppGovernanceGroup.toCbor) ByteArray.empty "" [],
     .node 0 0 (← value.treasuryWithdrawal.toCbor) ByteArray.empty "" []]
  (Internal.componentEncode 43 fields).adapt (.native "DRepVotingThresholds.toCbor")

/-- Parse using native getters and validate copied rational values. -/
def ofCbor (bytes : ByteArray) : EIO Error DRepVotingThresholds := do
  let .node _ _ _ _ _ [.node _ _ motionNoConfidence _ _ _, .node _ _ committeeNormal _ _ _, .node _ _ committeeNoConfidence _ _ _, .node _ _ updateConstitution _ _ _, .node _ _ hardForkInitiation _ _ _, .node _ _ ppNetworkGroup _ _ _, .node _ _ ppEconomicGroup _ _ _, .node _ _ ppTechnicalGroup _ _ _, .node _ _ ppGovernanceGroup _ _ _, .node _ _ treasuryWithdrawal _ _ _] ←
    (Internal.componentDecode 43 bytes).adapt (.native "DRepVotingThresholds.ofCbor")
    | throw (.invalidInput "Invalid native DRepVotingThresholds snapshot")
  return { motionNoConfidence := (← UnitInterval.ofCbor motionNoConfidence), committeeNormal := (← UnitInterval.ofCbor committeeNormal), committeeNoConfidence := (← UnitInterval.ofCbor committeeNoConfidence), updateConstitution := (← UnitInterval.ofCbor updateConstitution), hardForkInitiation := (← UnitInterval.ofCbor hardForkInitiation), ppNetworkGroup := (← UnitInterval.ofCbor ppNetworkGroup), ppEconomicGroup := (← UnitInterval.ofCbor ppEconomicGroup), ppTechnicalGroup := (← UnitInterval.ofCbor ppTechnicalGroup), ppGovernanceGroup := (← UnitInterval.ofCbor ppGovernanceGroup), treasuryWithdrawal := (← UnitInterval.ofCbor treasuryWithdrawal) }
end DRepVotingThresholds

namespace ProtocolUpdate
-- TYPES ----------------------------------------------------------------------

/-- Sparse native update. None omits a field. Nested options distinguish explicit
null/unbounded values from omission. No network or era bounds are inferred. -/
structure Config where
  /-- Ledger key 0: min fee a. -/
  minFeeA : Option (UInt64) := none
  /-- Ledger key 1: min fee b. -/
  minFeeB : Option (UInt64) := none
  /-- Ledger key 2: max block body size. -/
  maxBlockBodySize : Option (UInt64) := none
  /-- Ledger key 3: max tx size. -/
  maxTxSize : Option (UInt64) := none
  /-- Ledger key 4: max block header size. -/
  maxBlockHeaderSize : Option (UInt64) := none
  /-- Ledger key 5: key deposit. -/
  keyDeposit : Option (UInt64) := none
  /-- Ledger key 6: pool deposit. -/
  poolDeposit : Option (UInt64) := none
  /-- Ledger key 7: max epoch. -/
  maxEpoch : Option (UInt64) := none
  /-- Ledger key 8: n opt. -/
  nOpt : Option (UInt64) := none
  /-- Ledger key 9: pool pledge influence. -/
  poolPledgeInfluence : Option (NonnegativeRational) := none
  /-- Ledger key 10: expansion rate. -/
  expansionRate : Option (NonnegativeRational) := none
  /-- Ledger key 11: treasury growth rate. -/
  treasuryGrowthRate : Option (NonnegativeRational) := none
  /-- Ledger key 12: d. -/
  d : Option (NonnegativeRational) := none
  /-- Ledger key 13: extra entropy. -/
  extraEntropy : Option (Option (Hash 32)) := none
  /-- Ledger key 14: protocol version. -/
  protocolVersion : Option (ProtocolVersion) := none
  /-- Ledger key 16: min pool cost. -/
  minPoolCost : Option (UInt64) := none
  /-- Ledger key 17: ada per utxo byte. -/
  adaPerUtxoByte : Option (UInt64) := none
  /-- Ledger key 18: cost models. -/
  costModels : Option (CostModels) := none
  /-- Ledger key 19: execution costs. -/
  executionCosts : Option (ExUnitPrices) := none
  /-- Ledger key 20: max tx ex units. -/
  maxTxExUnits : Option (ExUnits) := none
  /-- Ledger key 21: max block ex units. -/
  maxBlockExUnits : Option (ExUnits) := none
  /-- Ledger key 22: max value size. -/
  maxValueSize : Option (UInt64) := none
  /-- Ledger key 23: collateral percentage. -/
  collateralPercentage : Option (UInt64) := none
  /-- Ledger key 24: max collateral inputs. -/
  maxCollateralInputs : Option (UInt64) := none
  /-- Ledger key 25: pool voting thresholds. -/
  poolVotingThresholds : Option (PoolVotingThresholds) := none
  /-- Ledger key 26: drep voting thresholds. -/
  drepVotingThresholds : Option (DRepVotingThresholds) := none
  /-- Ledger key 27: min committee size. -/
  minCommitteeSize : Option (UInt64) := none
  /-- Ledger key 28: committee term limit. -/
  committeeTermLimit : Option (UInt64) := none
  /-- Ledger key 29: governance action validity period. -/
  governanceActionValidityPeriod : Option (UInt64) := none
  /-- Ledger key 30: governance action deposit. -/
  governanceActionDeposit : Option (UInt64) := none
  /-- Ledger key 31: drep deposit. -/
  drepDeposit : Option (UInt64) := none
  /-- Ledger key 32: drep inactivity period. -/
  drepInactivityPeriod : Option (UInt64) := none
  /-- Ledger key 33: ref script cost per byte. -/
  refScriptCostPerByte : Option (NonnegativeRational) := none
  /-- Ledger key 34: max ref script size per block. -/
  maxRefScriptSizePerBlock : Option (UInt64) := none
  /-- Ledger key 35: max ref script size per tx. -/
  maxRefScriptSizePerTx : Option (UInt64) := none
  /-- Ledger key 36: ref script cost stride. -/
  refScriptCostStride : Option (UInt64) := none
  /-- Ledger key 37: ref script cost multiplier. -/
  refScriptCostMultiplier : Option (NonnegativeRational) := none
  /-- Ledger key 38: max pledge leverage. -/
  maxPledgeLeverage : Option (Option NonnegativeRational) := none
  /-- Ledger key 39: min pool margin. -/
  minPoolMargin : Option (NonnegativeRational) := none
  /-- Ledger key 40: leios announcement period length. -/
  leiosAnnouncementPeriodLength : Option (UInt64) := none
  /-- Ledger key 41: leios vote period length. -/
  leiosVotePeriodLength : Option (UInt64) := none
  /-- Ledger key 42: leios diffusion period length. -/
  leiosDiffusionPeriodLength : Option (UInt64) := none
  /-- Ledger key 43: leios committee size. -/
  leiosCommitteeSize : Option (UInt64) := none
  /-- Ledger key 44: leios quorum stake threshold. -/
  leiosQuorumStakeThreshold : Option (NonnegativeRational) := none
  /-- Ledger key 45: max endorser block references size. -/
  maxEndorserBlockReferencesSize : Option (UInt64) := none
  /-- Ledger key 46: max endorser block txs size. -/
  maxEndorserBlockTxsSize : Option (UInt64) := none
  /-- Ledger key 47: max endorser block execution units. -/
  maxEndorserBlockExecutionUnits : Option (ExUnits) := none
  /-- Ledger key 48: max ref script size per endorser block. -/
  maxRefScriptSizePerEndorserBlock : Option (UInt64) := none
  /-- Ledger key 49: peras min candidate block age. -/
  perasMinCandidateBlockAge : Option (UInt64) := none
  /-- Ledger key 50: peras healing factor. -/
  perasHealingFactor : Option (NonnegativeRational) := none
  /-- Ledger key 51: peras cert boost. -/
  perasCertBoost : Option (UInt64) := none
  /-- Ledger key 52: peras target committee size. -/
  perasTargetCommitteeSize : Option (UInt64) := none
  /-- Ledger key 53: peras bootstrap round. -/
  perasBootstrapRound : Option (Option UInt64) := none
  /-- Ledger key 54: peras quorum threshold safety margin. -/
  perasQuorumThresholdSafetyMargin : Option (NonnegativeRational) := none
  /-- Ledger key 55: ref inputs cost per multi asset byte. -/
  refInputsCostPerMultiAssetByte : Option (UInt64) := none
  /-- Ledger key 56: ref inputs cost per datum byte. -/
  refInputsCostPerDatumByte : Option (UInt64) := none
end ProtocolUpdate

/-- Validated native sparse update, retaining its exact original bytes. -/
structure ProtocolUpdate where
  private mk ::
  /-- Copied supported fields. -/
  view : ProtocolUpdate.Config
  private cbor : ByteArray

namespace ProtocolUpdate
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse all 56 pinned fields. Reject unknown and duplicate keys; native update
maps must be definite length. Extra entropy must be neutral or a 32-byte nonce. -/
def ofCbor (bytes : ByteArray) : EIO Error ProtocolUpdate := do
  let .node _ _ _ _ _ fields ← (Internal.componentDecode 44 bytes).adapt (.native "ProtocolUpdate.ofCbor")
  let mut view : Config := {}
  for field in fields do
    let .node key number payload _ _ _ := field
    match key with
    | 0 => view := { view with minFeeA := some (number) }
    | 1 => view := { view with minFeeB := some (number) }
    | 2 => view := { view with maxBlockBodySize := some (number) }
    | 3 => view := { view with maxTxSize := some (number) }
    | 4 => view := { view with maxBlockHeaderSize := some (number) }
    | 5 => view := { view with keyDeposit := some (number) }
    | 6 => view := { view with poolDeposit := some (number) }
    | 7 => view := { view with maxEpoch := some (number) }
    | 8 => view := { view with nOpt := some (number) }
    | 9 => view := { view with poolPledgeInfluence := some (← NonnegativeRational.ofCbor payload) }
    | 10 => view := { view with expansionRate := some (← NonnegativeRational.ofCbor payload) }
    | 11 => view := { view with treasuryGrowthRate := some (← NonnegativeRational.ofCbor payload) }
    | 12 => view := { view with d := some (← NonnegativeRational.ofCbor payload) }
    | 13 =>
      let entropy ← if payload.isEmpty then pure none else do pure (some (← EIO.ofExcept (Hash.ofBytes payload)))
      view := { view with extraEntropy := some entropy }
    | 14 => view := { view with protocolVersion := some (← ProtocolVersion.ofCbor payload) }
    | 16 => view := { view with minPoolCost := some (number) }
    | 17 => view := { view with adaPerUtxoByte := some (number) }
    | 18 => view := { view with costModels := some (← CostModels.ofCbor payload) }
    | 19 => view := { view with executionCosts := some (← ExUnitPrices.ofCbor payload) }
    | 20 => view := { view with maxTxExUnits := some (← ExUnits.ofCbor payload) }
    | 21 => view := { view with maxBlockExUnits := some (← ExUnits.ofCbor payload) }
    | 22 => view := { view with maxValueSize := some (number) }
    | 23 => view := { view with collateralPercentage := some (number) }
    | 24 => view := { view with maxCollateralInputs := some (number) }
    | 25 => view := { view with poolVotingThresholds := some (← PoolVotingThresholds.ofCbor payload) }
    | 26 => view := { view with drepVotingThresholds := some (← DRepVotingThresholds.ofCbor payload) }
    | 27 => view := { view with minCommitteeSize := some (number) }
    | 28 => view := { view with committeeTermLimit := some (number) }
    | 29 => view := { view with governanceActionValidityPeriod := some (number) }
    | 30 => view := { view with governanceActionDeposit := some (number) }
    | 31 => view := { view with drepDeposit := some (number) }
    | 32 => view := { view with drepInactivityPeriod := some (number) }
    | 33 => view := { view with refScriptCostPerByte := some (← NonnegativeRational.ofCbor payload) }
    | 34 => view := { view with maxRefScriptSizePerBlock := some (number) }
    | 35 => view := { view with maxRefScriptSizePerTx := some (number) }
    | 36 => view := { view with refScriptCostStride := some (number) }
    | 37 => view := { view with refScriptCostMultiplier := some (← NonnegativeRational.ofCbor payload) }
    | 38 =>
      let leverage ← if number == 0 then pure none else do pure (some (← NonnegativeRational.ofCbor payload))
      view := { view with maxPledgeLeverage := some leverage }
    | 39 => view := { view with minPoolMargin := some (← NonnegativeRational.ofCbor payload) }
    | 40 => view := { view with leiosAnnouncementPeriodLength := some (number) }
    | 41 => view := { view with leiosVotePeriodLength := some (number) }
    | 42 => view := { view with leiosDiffusionPeriodLength := some (number) }
    | 43 => view := { view with leiosCommitteeSize := some (number) }
    | 44 => view := { view with leiosQuorumStakeThreshold := some (← NonnegativeRational.ofCbor payload) }
    | 45 => view := { view with maxEndorserBlockReferencesSize := some (number) }
    | 46 => view := { view with maxEndorserBlockTxsSize := some (number) }
    | 47 => view := { view with maxEndorserBlockExecutionUnits := some (← ExUnits.ofCbor payload) }
    | 48 => view := { view with maxRefScriptSizePerEndorserBlock := some (number) }
    | 49 => view := { view with perasMinCandidateBlockAge := some (number) }
    | 50 => view := { view with perasHealingFactor := some (← NonnegativeRational.ofCbor payload) }
    | 51 => view := { view with perasCertBoost := some (number) }
    | 52 => view := { view with perasTargetCommitteeSize := some (number) }
    | 53 => view := { view with perasBootstrapRound := some (if payload.isEmpty then none else some number) }
    | 54 => view := { view with perasQuorumThresholdSafetyMargin := some (← NonnegativeRational.ofCbor payload) }
    | 55 => view := { view with refInputsCostPerMultiAssetByte := some (number) }
    | 56 => view := { view with refInputsCostPerDatumByte := some (number) }
    | _ => throw (.invalidInput "Unknown protocol field")
  return ⟨view, bytes⟩

/-- Construct through native setters, preserving omitted and explicit null fields. -/
def create (view : Config) : EIO Error ProtocolUpdate := do
  let mut fields : List Internal.Component := []
  if let some value := view.minFeeA then
    fields := fields ++ [.node 0 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.minFeeB then
    fields := fields ++ [.node 1 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxBlockBodySize then
    fields := fields ++ [.node 2 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxTxSize then
    fields := fields ++ [.node 3 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxBlockHeaderSize then
    fields := fields ++ [.node 4 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.keyDeposit then
    fields := fields ++ [.node 5 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.poolDeposit then
    fields := fields ++ [.node 6 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxEpoch then
    fields := fields ++ [.node 7 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.nOpt then
    fields := fields ++ [.node 8 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.poolPledgeInfluence then
    fields := fields ++ [.node 9 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.expansionRate then
    fields := fields ++ [.node 10 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.treasuryGrowthRate then
    fields := fields ++ [.node 11 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.d then
    fields := fields ++ [.node 12 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.extraEntropy then
    fields := fields ++ [.node 13 0 (value.map Hash.bytes |>.getD ByteArray.empty) ByteArray.empty "" []]
  if let some value := view.protocolVersion then
    fields := fields ++ [.node 14 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.minPoolCost then
    fields := fields ++ [.node 16 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.adaPerUtxoByte then
    fields := fields ++ [.node 17 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.costModels then
    fields := fields ++ [.node 18 0 value.toCbor ByteArray.empty "" []]
  if let some value := view.executionCosts then
    fields := fields ++ [.node 19 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxTxExUnits then
    fields := fields ++ [.node 20 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxBlockExUnits then
    fields := fields ++ [.node 21 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxValueSize then
    fields := fields ++ [.node 22 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.collateralPercentage then
    fields := fields ++ [.node 23 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxCollateralInputs then
    fields := fields ++ [.node 24 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.poolVotingThresholds then
    fields := fields ++ [.node 25 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.drepVotingThresholds then
    fields := fields ++ [.node 26 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.minCommitteeSize then
    fields := fields ++ [.node 27 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.committeeTermLimit then
    fields := fields ++ [.node 28 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.governanceActionValidityPeriod then
    fields := fields ++ [.node 29 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.governanceActionDeposit then
    fields := fields ++ [.node 30 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.drepDeposit then
    fields := fields ++ [.node 31 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.drepInactivityPeriod then
    fields := fields ++ [.node 32 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.refScriptCostPerByte then
    fields := fields ++ [.node 33 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxRefScriptSizePerBlock then
    fields := fields ++ [.node 34 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxRefScriptSizePerTx then
    fields := fields ++ [.node 35 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.refScriptCostStride then
    fields := fields ++ [.node 36 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.refScriptCostMultiplier then
    fields := fields ++ [.node 37 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxPledgeLeverage then
    fields := fields ++ [.node 38 (if value.isSome then 1 else 0) (← value.mapM NonnegativeRational.toCbor |>.map (·.getD ByteArray.empty)) ByteArray.empty "" []]
  if let some value := view.minPoolMargin then
    fields := fields ++ [.node 39 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.leiosAnnouncementPeriodLength then
    fields := fields ++ [.node 40 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.leiosVotePeriodLength then
    fields := fields ++ [.node 41 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.leiosDiffusionPeriodLength then
    fields := fields ++ [.node 42 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.leiosCommitteeSize then
    fields := fields ++ [.node 43 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.leiosQuorumStakeThreshold then
    fields := fields ++ [.node 44 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxEndorserBlockReferencesSize then
    fields := fields ++ [.node 45 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxEndorserBlockTxsSize then
    fields := fields ++ [.node 46 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.maxEndorserBlockExecutionUnits then
    fields := fields ++ [.node 47 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.maxRefScriptSizePerEndorserBlock then
    fields := fields ++ [.node 48 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.perasMinCandidateBlockAge then
    fields := fields ++ [.node 49 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.perasHealingFactor then
    fields := fields ++ [.node 50 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.perasCertBoost then
    fields := fields ++ [.node 51 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.perasTargetCommitteeSize then
    fields := fields ++ [.node 52 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.perasBootstrapRound then
    fields := fields ++ [.node 53 (value.getD 0) (if value.isSome then ByteArray.mk #[1] else ByteArray.empty) ByteArray.empty "" []]
  if let some value := view.perasQuorumThresholdSafetyMargin then
    fields := fields ++ [.node 54 0 (← value.toCbor) ByteArray.empty "" []]
  if let some value := view.refInputsCostPerMultiAssetByte then
    fields := fields ++ [.node 55 value ByteArray.empty ByteArray.empty "" []]
  if let some value := view.refInputsCostPerDatumByte then
    fields := fields ++ [.node 56 value ByteArray.empty ByteArray.empty "" []]
  ofCbor (← (Internal.componentEncode 44 (.node 0 0 ByteArray.empty ByteArray.empty "" fields)).adapt (.native "ProtocolUpdate.create"))

/-- Exact imported or native-produced encoding. -/
def toCbor (value : ProtocolUpdate) : ByteArray := value.cbor
end ProtocolUpdate
end Cometa
