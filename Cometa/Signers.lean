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

import Cometa.Transaction
import Cometa.UTxO
import Cometa.Internal.Accounting

/-! Native top-level key-hash inspection and Dijkstra pool-owner comparison.
These observations are not a complete signing plan, witness fee or authority proof. -/
namespace Cometa.Signers

-- TYPES ----------------------------------------------------------------------

/-- Copied native key-hash set with checked widths and uniqueness. -/
structure KeyHashes where
  private mk ::
  /-- Native traversal order; no canonical ordering promise. -/
  hashes : List (Hash 28)
  /-- Proof that no observed key hash occurs twice. -/
  unique : hashes.Nodup

-- NATIVE INSPECTION -----------------------------------------------------------

private def node (bytes : ByteArray := ByteArray.empty) (children : List Internal.Component := []) : Internal.Component :=
  .node 0 0 bytes ByteArray.empty "" children
private def request (transaction : Transaction) (resolved : List UTxO) (protocol : UInt64)
    (pools : List PoolParameters) : EIO Error Internal.Component := do
  let body ← transaction.body
  let references := body.view.inputs.references ++ (body.view.collateral.map InputSet.references).getD []
  unless (resolved.map UTxO.reference).Nodup && references.all (resolved.map UTxO.reference).contains do
    throw (.invalidInput "Signer inspection requires unique resolved top-level spending/collateral inputs")
  unless (pools.map fun pool => pool.view.operatorKeyHash).Nodup do
    throw (.invalidInput "Duplicate pool state operator")
  return .node 0 protocol transaction.toCbor ByteArray.empty ""
    [node, node ByteArray.empty (resolved.map fun item => node item.toCbor),
      node ByteArray.empty (pools.map fun pool => node pool.toCborGroup)]
private def readHashes : Internal.Component → EIO Error KeyHashes
  | .node _ _ _ _ _ children => do
    let hashes ← EIO.ofExcept (children.mapM fun | .node _ _ bytes _ _ _ => Hash.ofBytes (size := 28) bytes)
    if unique : hashes.Nodup then return ⟨hashes, unique⟩
    else throw (.invalidInput "Native signer set contains duplicate hashes")

/-- Actual default native key-hash collector for the top level only. Requires
resolved spending/collateral inputs. Native script alternatives, Plutus authority,
Byron bootstrap witnesses and subtransaction signers are not a complete part of
this collector; never use its length as a complete witness count or authorization
proof. It inspects body key requirements, payment keys, withdrawals, certificates
and votes. Pool owners are conservatively included without registered state. -/
def topLevel (transaction : Transaction) (resolved : List UTxO) : EIO Error KeyHashes := do
  let fields ← request transaction resolved 0 []
  readHashes (← (Internal.accounting 6 fields).adapt (.native "Signers.topLevel"))

/-- Actual pool-state-aware native collector. From protocol major 12, matching
latest pool parameters can exempt owners, but never the operator or owners needed
by other purposes. Supply at most one latest (pending preferred) parameter set per
pool. State is caller asserted. This has the same top-level completeness limits
as `topLevel` and does not change deposit accounting. -/
def topLevelWithPoolState (transaction : Transaction) (resolved : List UTxO)
    (protocolMajor : UInt64) (latestPools : List PoolParameters) : EIO Error KeyHashes := do
  let fields ← request transaction resolved protocolMajor latestPools
  readHashes (← (Internal.accounting 7 fields).adapt (.native "Signers.topLevelWithPoolState"))

/-- Native Dijkstra owner-exemption comparison, gated by explicit protocol major.
Before version 12 owners remain required. At/after 12, unknown state requires
owners; equivalent parameters differing only in BLS material can exempt them.
Owner order and equivalent margins are compared semantically. This does not prove
chain state or waive the pool operator's signature, and affects no deposits. -/
def poolRequiresOwnerWitnesses (proposed : PoolParameters) (latest : Option PoolParameters)
    (protocolMajor : UInt64) : EIO Error Bool := do
  if protocolMajor < 12 then return true
  let fields := Internal.Component.node 0 0 proposed.toCborGroup
    ((latest.map PoolParameters.toCborGroup).getD ByteArray.empty) "" [node, node, node]
  let .node _ required _ _ _ _ ← (Internal.accounting 8 fields).adapt (.native "Signers.poolRequiresOwnerWitnesses")
  return required != 0

end Cometa.Signers
