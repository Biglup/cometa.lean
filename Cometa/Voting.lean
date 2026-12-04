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

import Cometa.Governance

/-! Governance voting with checked voter/action uniqueness. Native map ordering
is observable. Construction does not check governance eligibility or action state. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Voting identity; stake-pool voters can only use a key hash. -/
inductive Voter where
  /-- Constitutional committee hot credential. -/
  | committee (credential : Credential)
  /-- Delegated representative credential. -/
  | drep (credential : Credential)
  /-- Stake-pool operator key hash. -/
  | stakePool (hash : Hash 28)
  deriving DecidableEq

/-- Governance action reference: transaction hash and proposal index. -/
structure GovernanceActionId where
  /-- Hash of the transaction that proposed the action. -/
  transactionHash : Hash 32
  /-- Proposal index within that transaction. -/
  index : UInt64
  deriving DecidableEq

/-- One of the three native vote choices. -/
inductive Vote where
  /-- Vote against the action. -/
  | no
  /-- Vote in favor of the action. -/
  | yes
  /-- Abstain on the action. -/
  | abstain
  deriving DecidableEq

/-- One vote, optionally carrying a metadata anchor. -/
structure VotingEntry where
  /-- Voting identity. -/
  voter : Voter
  /-- Proposed action being voted on. -/
  action : GovernanceActionId
  /-- Vote choice. -/
  vote : Vote
  /-- Optional explanatory metadata. -/
  anchor : Option Anchor := none

namespace VotingEntry
-- DEFINITIONS ----------------------------------------------------------------

/-- Map identity; votes and metadata do not affect identity. -/
def identity (entry : VotingEntry) : Voter × GovernanceActionId := (entry.voter, entry.action)

private def toNative (entry : VotingEntry) : Internal.Component :=
  let (kind, hash) : UInt64 × Hash 28 := match entry.voter with
    | .committee (.key hash) => (0, hash)
    | .committee (.script hash) => (1, hash)
    | .drep (.key hash) => (2, hash)
    | .drep (.script hash) => (3, hash)
    | .stakePool hash => (4, hash)
  let vote := match entry.vote with | .no => 0 | .yes => 1 | .abstain => 2
  .node kind entry.action.index hash.bytes entry.action.transactionHash.bytes ""
    [.node vote 0 (entry.anchor.map Anchor.toCbor |>.getD ByteArray.empty) ByteArray.empty "" []]

private def ofNative : Internal.Component → EIO Error VotingEntry
  | .node kind index hash actionHash _ [.node vote _ anchor _ _ _] => do
    let hash ← EIO.ofExcept (Hash.ofBytes (size := 28) hash)
    let voter ← match kind with
      | 0 => pure (Voter.committee (.key hash))
      | 1 => pure (Voter.committee (.script hash))
      | 2 => pure (Voter.drep (.key hash))
      | 3 => pure (Voter.drep (.script hash))
      | 4 => pure (Voter.stakePool hash)
      | _ => throw (.invalidInput "Unknown voter type")
    let vote ← match vote with
      | 0 => pure Vote.no
      | 1 => pure Vote.yes
      | 2 => pure Vote.abstain
      | _ => throw (.invalidInput "Unknown vote")
    let anchor ← if anchor.isEmpty then pure none else pure (some (← Anchor.ofCbor anchor))
    return { voter, action := ⟨← EIO.ofExcept (Hash.ofBytes actionHash), index⟩, vote, anchor }
  | _ => throw (.invalidInput "Invalid native voting snapshot")
end VotingEntry

-- TYPES ----------------------------------------------------------------------

/-- Native voting map with unique observed voter/action pairs. -/
structure VotingProcedures where
  private mk ::
  /-- Entries in native observation order. -/
  entries : List VotingEntry
  /-- Checked uniqueness of voter/action pairs. -/
  unique : (entries.map VotingEntry.identity).Nodup
  private cbor : ByteArray

namespace VotingProcedures
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse native voting procedures, retaining the original encoding. -/
def ofCbor (bytes : ByteArray) : EIO Error VotingProcedures := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 30 bytes).adapt (.native "VotingProcedures.ofCbor")
  let entries ← children.mapM VotingEntry.ofNative
  if unique : (entries.map VotingEntry.identity).Nodup then return ⟨entries, unique, bytes⟩
  else throw (.invalidInput "Duplicate voter/action pair")

/-- Construct votes, rejecting duplicate identities before native map insertion. -/
def ofList (entries : List VotingEntry) : EIO Error VotingProcedures := do
  unless (entries.map VotingEntry.identity).Nodup do
    throw (.invalidInput "Duplicate voter/action pair")
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty "" (entries.map VotingEntry.toNative)
  let bytes ← (Internal.componentEncode 30 fields).adapt (.native "VotingProcedures.ofList")
  ofCbor bytes

/-- Exact original or native-produced bytes. -/
def toCbor (votes : VotingProcedures) : ByteArray := votes.cbor

-- THEOREMS -------------------------------------------------------------------

/-- Accepted observations contain each voter/action identity at most once. -/
theorem identities_unique (votes : VotingProcedures) :
    (votes.entries.map VotingEntry.identity).Nodup := votes.unique
end VotingProcedures
end Cometa
