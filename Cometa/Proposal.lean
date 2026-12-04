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
import Cometa.Voting
import Cometa.Withdrawals

/-! Native governance proposals and legacy updates. These APIs encode caller
supplied deposits, return accounts and governance content. They do not establish
ledger eligibility, authorize governance, or submit transactions. -/
namespace Cometa

namespace GovernanceActionId
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse the native governance action id encoding. -/
def ofCbor (bytes : ByteArray) : EIO Error GovernanceActionId := do
  let .node _ _ _ _ _ [.node _ _ transactionHash _ _ _, .node _ index _ _ _ _] ←
    (Internal.componentDecode 48 bytes).adapt (.native "GovernanceActionId.ofCbor")
    | throw (.invalidInput "Invalid GovernanceActionId snapshot")
  let transactionHash ← EIO.ofExcept (Hash.ofBytes transactionHash)
  return ⟨transactionHash, index⟩

/-- Serialize the native transaction hash and proposal index pair. -/
def toCbor (value : GovernanceActionId) : EIO Error ByteArray := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 0 value.transactionHash.bytes ByteArray.empty "" [], .node 0 value.index ByteArray.empty ByteArray.empty "" []]
  (Internal.componentEncode 48 fields).adapt (.native "GovernanceActionId.toCbor")
end GovernanceActionId

-- TYPES ----------------------------------------------------------------------

/-- Constitution anchor and optional script policy. -/
structure Constitution where
  private mk ::
  /-- Copied anchor. -/
  anchor : Anchor
  /-- Copied scriptHash. -/
  scriptHash : Option (Hash 28)
  private cbor : ByteArray

namespace Constitution
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse the native constitution encoding. -/
def ofCbor (bytes : ByteArray) : EIO Error Constitution := do
  let .node _ _ _ _ _ [.node _ _ anchor _ _ _, .node _ _ scriptHash _ _ _] ←
    (Internal.componentDecode 47 bytes).adapt (.native "Constitution.ofCbor")
    | throw (.invalidInput "Invalid Constitution snapshot")
  let anchor ← Anchor.ofCbor anchor
  let scriptHash ← if scriptHash.isEmpty then pure none else do pure (some (← EIO.ofExcept (Hash.ofBytes scriptHash)))
  return ⟨anchor, scriptHash, bytes⟩

/-- Construct a constitution with a content anchor and optional policy hash. -/
def create (anchor : Anchor) (scriptHash : Option (Hash 28) := none) : EIO Error Constitution := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    [.node 0 0 anchor.toCbor ByteArray.empty "" [], .node 0 0 (scriptHash.map Hash.bytes |>.getD ByteArray.empty) ByteArray.empty "" []]
  ofCbor (← (Internal.componentEncode 47 fields).adapt (.native "Constitution.create"))

/-- Exact original or native-produced encoding. -/
def toCbor (value : Constitution) : ByteArray := value.cbor
end Constitution

-- TYPES ----------------------------------------------------------------------

/-- Native proposed param updates with checked unique keys. -/
structure ProposedUpdates where
  private mk ::
  /-- Native observation order. -/
  entries : List (Hash 28 × ProtocolUpdate)
  /-- No duplicate keys. -/
  unique : (entries.map Prod.fst).Nodup
  private cbor : ByteArray

namespace ProposedUpdates
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse and reject duplicate observed keys. -/
def ofCbor (bytes : ByteArray) : EIO Error ProposedUpdates := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 45 bytes).adapt (.native "ProposedUpdates.ofCbor")
  let entries ← children.mapM fun | .node _ _ key extra _ _ => do
    let key ← EIO.ofExcept (Hash.ofBytes key)
    pure (key, (← ProtocolUpdate.ofCbor extra))
  if unique : (entries.map Prod.fst).Nodup then return ⟨entries, unique, bytes⟩
  else throw (.invalidInput "Duplicate ProposedUpdates key")

/-- Construct through native insertion after validating key uniqueness. -/
def ofList (entries : List (Hash 28 × ProtocolUpdate)) : EIO Error ProposedUpdates := do
  unless (entries.map Prod.fst).Nodup do throw (.invalidInput "Duplicate ProposedUpdates key")
  let children ← entries.mapM fun (key, value) => do
    pure (Internal.Component.node 0 0 key.bytes value.toCbor "" [])
  ofCbor (← (Internal.componentEncode 45 (.node 0 0 ByteArray.empty ByteArray.empty "" children)).adapt (.native "ProposedUpdates.ofList"))

/-- Exact original or native-produced bytes. -/
def toCbor (value : ProposedUpdates) : ByteArray := value.cbor

-- THEOREMS -------------------------------------------------------------------

/-- Checked key uniqueness for every accepted value. -/
theorem entries_unique (value : ProposedUpdates) : (value.entries.map Prod.fst).Nodup := value.unique
end ProposedUpdates

-- TYPES ----------------------------------------------------------------------

/-- Native credential set with checked unique keys. -/
structure CommitteeCredentials where
  private mk ::
  /-- Native observation order. -/
  entries : List Credential
  /-- No duplicate keys. -/
  unique : entries.Nodup
  private cbor : ByteArray

namespace CommitteeCredentials
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse and reject duplicate observed keys. -/
def ofCbor (bytes : ByteArray) : EIO Error CommitteeCredentials := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 49 bytes).adapt (.native "CommitteeCredentials.ofCbor")
  let entries ← children.mapM fun | .node _ _ key _ _ _ => do
    let key ← Credential.ofCbor key
    pure key
  if unique : entries.Nodup then return ⟨entries, unique, bytes⟩
  else throw (.invalidInput "Duplicate CommitteeCredentials key")

/-- Construct through native insertion after validating key uniqueness. -/
def ofList (entries : List Credential) : EIO Error CommitteeCredentials := do
  unless entries.Nodup do throw (.invalidInput "Duplicate CommitteeCredentials key")
  let children ← entries.mapM fun key => do
    pure (Internal.Component.node 0 0 (← key.toCbor) ByteArray.empty "" [])
  ofCbor (← (Internal.componentEncode 49 (.node 0 0 ByteArray.empty ByteArray.empty "" children)).adapt (.native "CommitteeCredentials.ofList"))

/-- Exact original or native-produced bytes. -/
def toCbor (value : CommitteeCredentials) : ByteArray := value.cbor

-- THEOREMS -------------------------------------------------------------------

/-- Checked key uniqueness for every accepted value. -/
theorem entries_unique (value : CommitteeCredentials) : value.entries.Nodup := value.unique
end CommitteeCredentials

-- TYPES ----------------------------------------------------------------------

/-- Native committee members map with checked unique keys. -/
structure CommitteeMembers where
  private mk ::
  /-- Native observation order. -/
  entries : List (Credential × UInt64)
  /-- No duplicate keys. -/
  unique : (entries.map Prod.fst).Nodup
  private cbor : ByteArray

namespace CommitteeMembers
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse and reject duplicate observed keys. -/
def ofCbor (bytes : ByteArray) : EIO Error CommitteeMembers := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 50 bytes).adapt (.native "CommitteeMembers.ofCbor")
  let entries ← children.mapM fun | .node _ number key _ _ _ => do
    let key ← Credential.ofCbor key
    pure (key, number)
  if unique : (entries.map Prod.fst).Nodup then return ⟨entries, unique, bytes⟩
  else throw (.invalidInput "Duplicate CommitteeMembers key")

/-- Construct through native insertion after validating key uniqueness. -/
def ofList (entries : List (Credential × UInt64)) : EIO Error CommitteeMembers := do
  unless (entries.map Prod.fst).Nodup do throw (.invalidInput "Duplicate CommitteeMembers key")
  let children ← entries.mapM fun (key, value) => do
    pure (Internal.Component.node 0 value (← key.toCbor) ByteArray.empty "" [])
  ofCbor (← (Internal.componentEncode 50 (.node 0 0 ByteArray.empty ByteArray.empty "" children)).adapt (.native "CommitteeMembers.ofList"))

/-- Exact original or native-produced bytes. -/
def toCbor (value : CommitteeMembers) : ByteArray := value.cbor

-- THEOREMS -------------------------------------------------------------------

/-- Checked key uniqueness for every accepted value. -/
theorem entries_unique (value : CommitteeMembers) : (value.entries.map Prod.fst).Nodup := value.unique
end CommitteeMembers

-- TYPES ----------------------------------------------------------------------

/-- Legacy epoch update and its genesis-delegate proposals. -/
structure LegacyUpdate where
  private mk ::
  /-- Target epoch. -/
  epoch : UInt64
  /-- Updates keyed by genesis-delegate key hash. -/
  proposals : ProposedUpdates
  private cbor : ByteArray

namespace LegacyUpdate
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse a legacy update with all sparse protocol fields. -/
def ofCbor (bytes : ByteArray) : EIO Error LegacyUpdate := do
  let .node _ epoch updates _ _ _ ← (Internal.componentDecode 46 bytes).adapt (.native "LegacyUpdate.ofCbor")
  return ⟨epoch, ← ProposedUpdates.ofCbor updates, bytes⟩

/-- Construct an update for an explicit epoch without era eligibility checks. -/
def create (epoch : UInt64) (proposals : ProposedUpdates) : EIO Error LegacyUpdate := do
  ofCbor (← (Internal.componentEncode 46 (.node 0 epoch proposals.toCbor ByteArray.empty "" [])).adapt (.native "LegacyUpdate.create"))

/-- Exact original or native-produced encoding. -/
def toCbor (value : LegacyUpdate) : ByteArray := value.cbor
end LegacyUpdate

-- TYPES ----------------------------------------------------------------------

/-- The seven native governance action variants. Previous references and policy
hashes remain optional where the ledger representation allows null. -/
inductive ProposalAction where
  /-- parameter change action. -/
  | parameterChange (update : ProtocolUpdate) (previous : Option (GovernanceActionId)) (policyHash : Option (Hash 28))
  /-- hard fork initiation action. -/
  | hardFork (version : ProtocolVersion) (previous : Option (GovernanceActionId))
  /-- treasury withdrawals action. -/
  | treasuryWithdrawals (withdrawals : Withdrawals) (policyHash : Option (Hash 28))
  /-- no confidence action. -/
  | noConfidence (previous : Option (GovernanceActionId))
  /-- update committee action. -/
  | updateCommittee (removed : CommitteeCredentials) (added : CommitteeMembers) (quorum : UnitInterval) (previous : Option (GovernanceActionId))
  /-- new constitution action. -/
  | newConstitution (constitution : Constitution) (previous : Option (GovernanceActionId))
  /-- info action. -/
  | info

namespace ProposalAction
-- DEFINITIONS ----------------------------------------------------------------

/-- Serialize through the native action constructor and writer. -/
def toCbor (action : ProposalAction) : EIO Error ByteArray := do
  let fields ← match action with
    | .parameterChange update previous policyHash => do
      let previous ← match previous with
        | none => pure ByteArray.empty
        | some value => pure (← value.toCbor)
      let policyHash ← match policyHash with
        | none => pure ByteArray.empty
        | some value => pure value.bytes
      pure (Internal.Component.node 0 0 ByteArray.empty ByteArray.empty "" [.node 0 0 update.toCbor ByteArray.empty "" [], .node 0 0 previous ByteArray.empty "" [], .node 0 0 policyHash ByteArray.empty "" []])
    | .hardFork version previous => do
      let previous ← match previous with
        | none => pure ByteArray.empty
        | some value => pure (← value.toCbor)
      pure (Internal.Component.node 1 0 ByteArray.empty ByteArray.empty "" [.node 0 0 (← version.toCbor) ByteArray.empty "" [], .node 0 0 previous ByteArray.empty "" []])
    | .treasuryWithdrawals withdrawals policyHash => do
      let policyHash ← match policyHash with
        | none => pure ByteArray.empty
        | some value => pure value.bytes
      pure (Internal.Component.node 2 0 ByteArray.empty ByteArray.empty "" [.node 0 0 withdrawals.toCbor ByteArray.empty "" [], .node 0 0 policyHash ByteArray.empty "" []])
    | .noConfidence previous => do
      let previous ← match previous with
        | none => pure ByteArray.empty
        | some value => pure (← value.toCbor)
      pure (Internal.Component.node 3 0 ByteArray.empty ByteArray.empty "" [.node 0 0 previous ByteArray.empty "" []])
    | .updateCommittee removed added quorum previous => do
      let previous ← match previous with
        | none => pure ByteArray.empty
        | some value => pure (← value.toCbor)
      pure (Internal.Component.node 4 0 ByteArray.empty ByteArray.empty "" [.node 0 0 removed.toCbor ByteArray.empty "" [], .node 0 0 added.toCbor ByteArray.empty "" [], .node 0 0 (← quorum.toCbor) ByteArray.empty "" [], .node 0 0 previous ByteArray.empty "" []])
    | .newConstitution constitution previous => do
      let previous ← match previous with
        | none => pure ByteArray.empty
        | some value => pure (← value.toCbor)
      pure (Internal.Component.node 5 0 ByteArray.empty ByteArray.empty "" [.node 0 0 constitution.toCbor ByteArray.empty "" [], .node 0 0 previous ByteArray.empty "" []])
    | .info => do
      pure (Internal.Component.node 6 0 ByteArray.empty ByteArray.empty "" [])
  (Internal.componentEncode 51 fields).adapt (.native "ProposalAction.toCbor")

/-- Parse the native variant and validate all copied dependencies. -/
def ofCbor (bytes : ByteArray) : EIO Error ProposalAction := do
  let .node kind _ _ _ _ children ← (Internal.componentDecode 51 bytes).adapt (.native "ProposalAction.ofCbor")
  match kind, children with
  | 0, [.node _ _ update _ _ _, .node _ _ previous _ _ _, .node _ _ policyHash _ _ _] => do
    let update ← ProtocolUpdate.ofCbor update
    let previous ← if previous.isEmpty then pure none else do pure (some (← GovernanceActionId.ofCbor previous))
    let policyHash ← if policyHash.isEmpty then pure none else do pure (some (← EIO.ofExcept (Hash.ofBytes policyHash)))
    return .parameterChange update previous policyHash
  | 1, [.node _ _ version _ _ _, .node _ _ previous _ _ _] => do
    let version ← ProtocolVersion.ofCbor version
    let previous ← if previous.isEmpty then pure none else do pure (some (← GovernanceActionId.ofCbor previous))
    return .hardFork version previous
  | 2, [.node _ _ withdrawals _ _ _, .node _ _ policyHash _ _ _] => do
    let withdrawals ← Withdrawals.ofCbor withdrawals
    let policyHash ← if policyHash.isEmpty then pure none else do pure (some (← EIO.ofExcept (Hash.ofBytes policyHash)))
    return .treasuryWithdrawals withdrawals policyHash
  | 3, [.node _ _ previous _ _ _] => do
    let previous ← if previous.isEmpty then pure none else do pure (some (← GovernanceActionId.ofCbor previous))
    return .noConfidence previous
  | 4, [.node _ _ removed _ _ _, .node _ _ added _ _ _, .node _ _ quorum _ _ _, .node _ _ previous _ _ _] => do
    let removed ← CommitteeCredentials.ofCbor removed
    let added ← CommitteeMembers.ofCbor added
    let quorum ← UnitInterval.ofCbor quorum
    let previous ← if previous.isEmpty then pure none else do pure (some (← GovernanceActionId.ofCbor previous))
    return .updateCommittee removed added quorum previous
  | 5, [.node _ _ constitution _ _ _, .node _ _ previous _ _ _] => do
    let constitution ← Constitution.ofCbor constitution
    let previous ← if previous.isEmpty then pure none else do pure (some (← GovernanceActionId.ofCbor previous))
    return .newConstitution constitution previous
  | 6, [] => do
    return .info
  | _, _ => throw (.invalidInput "Invalid native proposal action")
end ProposalAction

-- TYPES ----------------------------------------------------------------------

/-- Proposal deposit, return account, action and content anchor, with exact bytes. -/
structure Proposal where
  private mk ::
  /-- Explicit deposit in lovelace. No protocol minimum is inferred. -/
  deposit : UInt64
  /-- Reward account receiving the deposit return. -/
  returnAccount : RewardAccount
  /-- Governance content. -/
  action : ProposalAction
  /-- Off-chain content commitment; the URL is not fetched. -/
  anchor : Anchor
  private cbor : ByteArray

namespace Proposal
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse a complete native proposal envelope and validate its dependencies. -/
def ofCbor (bytes : ByteArray) : EIO Error Proposal := do
  let .node _ deposit _ _ _ [.node _ _ reward _ _ _, .node _ _ anchor _ _ _, .node _ _ action _ _ _] ←
    (Internal.componentDecode 52 bytes).adapt (.native "Proposal.ofCbor")
    | throw (.invalidInput "Invalid native proposal snapshot")
  return ⟨deposit, ← RewardAccount.ofBytes reward, ← ProposalAction.ofCbor action, ← Anchor.ofCbor anchor, bytes⟩

/-- Construct an unsigned proposal. No eligibility, authorization or balance is implied. -/
def create (deposit : UInt64) (returnAccount : RewardAccount) (action : ProposalAction)
    (anchor : Anchor) : EIO Error Proposal := do
  let fields := Internal.Component.node 0 deposit ByteArray.empty ByteArray.empty ""
    [.node 0 0 returnAccount.toBytes ByteArray.empty "" [],
     .node 0 0 anchor.toCbor ByteArray.empty "" [],
     .node 0 0 (← action.toCbor) ByteArray.empty "" []]
  ofCbor (← (Internal.componentEncode 52 fields).adapt (.native "Proposal.create"))

/-- Exact original or native-produced proposal bytes. -/
def toCbor (value : Proposal) : ByteArray := value.cbor
end Proposal

-- TYPES ----------------------------------------------------------------------

/-- Native ordered proposal collection. Like the pinned library, duplicate entries
are retained; this does not establish ledger set uniqueness. -/
structure Proposals where
  private mk ::
  /-- Proposals in native insertion/observation order. -/
  entries : List Proposal
  private cbor : ByteArray

namespace Proposals
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse the native tagged or untagged proposal collection. -/
def ofCbor (bytes : ByteArray) : EIO Error Proposals := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 53 bytes).adapt (.native "Proposals.ofCbor")
  let entries ← children.mapM fun | .node _ _ bytes _ _ _ => Proposal.ofCbor bytes
  return ⟨entries, bytes⟩

/-- Construct a native collection, retaining order and repeated proposals. -/
def ofList (entries : List Proposal) : EIO Error Proposals := do
  let children := entries.map fun value => Internal.Component.node 0 0 value.toCbor ByteArray.empty "" []
  ofCbor (← (Internal.componentEncode 53 (.node 0 0 ByteArray.empty ByteArray.empty "" children)).adapt (.native "Proposals.ofList"))

/-- Exact original or native-produced collection bytes. -/
def toCbor (value : Proposals) : ByteArray := value.cbor
end Proposals
end Cometa
