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
import Cometa.Pool
import Cometa.Mir

/-! Typed staking, delegation, DRep and committee certificates. Native constructors
and getters implement all nineteen native alternatives, including pools and MIR. No authority, deposit
sufficiency or era-validity claim follows from construction. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Supported certificate construction fields. Deposits/refunds are lovelace;
epochs are absolute epoch numbers. Hash roles are determined by each constructor.
-/
inductive CertificateView where
  /-- Pool registration, including optional BLS public material. -/
  | poolRegistration (parameters : PoolParameters)
  /-- Move instantaneous rewards between pots or to credentials. -/
  | mir (certificate : Mir)
  /-- Native stake registration certificate. -/
  | stakeRegistration (credential : Credential)
  /-- Native stake deregistration certificate. -/
  | stakeDeregistration (credential : Credential)
  /-- Native stake delegation certificate. -/
  | stakeDelegation (credential : Credential) (poolKeyHash : Hash 28)
  /-- Native pool retirement certificate. -/
  | poolRetirement (poolKeyHash : Hash 28) (epoch : UInt64)
  /-- Native genesis key delegation certificate. -/
  | genesisKeyDelegation (genesisHash : Hash 28) (genesisDelegateHash : Hash 28) (vrfKeyHash : Hash 32)
  /-- Native registration certificate. -/
  | registration (stakeCredential : Credential) (deposit : UInt64)
  /-- Native unregistration certificate. -/
  | unregistration (credential : Credential) (deposit : UInt64)
  /-- Native vote delegation certificate. -/
  | voteDelegation (credential : Credential) (drep : DRep)
  /-- Native stake vote delegation certificate. -/
  | stakeVoteDelegation (credential : Credential) (poolKeyHash : Hash 28) (drep : DRep)
  /-- Native stake registration delegation certificate. -/
  | stakeRegistrationDelegation (credential : Credential) (poolKeyHash : Hash 28) (deposit : UInt64)
  /-- Native vote registration delegation certificate. -/
  | voteRegistrationDelegation (credential : Credential) (deposit : UInt64) (drep : DRep)
  /-- Native stake vote registration delegation certificate. -/
  | stakeVoteRegistrationDelegation (credential : Credential) (deposit : UInt64) (drep : DRep) (poolKeyHash : Hash 28)
  /-- Native auth committee hot certificate. -/
  | authCommitteeHot (coldCred : Credential) (hotCred : Credential)
  /-- Native resign committee cold certificate. -/
  | resignCommitteeCold (credential : Credential) (anchor : Option Anchor)
  /-- Native register drep certificate. -/
  | registerDrep (credential : Credential) (deposit : UInt64) (anchor : Option Anchor)
  /-- Native unregister drep certificate. -/
  | unregisterDrep (credential : Credential) (deposit : UInt64)
  /-- Native update drep certificate. -/
  | updateDrep (credential : Credential) (anchor : Option Anchor)

/-- Native certificate retaining exact bytes, including nonminimal imported encodings. -/
structure Certificate where
  private mk ::
  /-- Ledger certificate discriminator (0–18). -/
  kind : UInt64
  /-- Typed fields; present for all nineteen currently supported native variants. -/
  view : Option CertificateView
  private cbor : ByteArray

namespace Certificate
-- NATIVE FIELD TRANSPORT -----------------------------------------------------

private def field (bytes : ByteArray := ByteArray.empty) (number : UInt64 := 0)
    (kind : UInt64 := 0) : Internal.Component := .node kind number bytes ByteArray.empty "" []

private def readView : Internal.Component → EIO Error (Option CertificateView)
  | .node 0 _ _ _ _ [.node _ _ b0 _ _ _] =>
    return some (.stakeRegistration (← Credential.ofCbor b0))
  | .node 1 _ _ _ _ [.node _ _ b0 _ _ _] =>
    return some (.stakeDeregistration (← Credential.ofCbor b0))
  | .node 2 _ _ _ _ [.node _ _ b0 _ _ _, .node _ _ b1 _ _ _] =>
    return some (.stakeDelegation (← Credential.ofCbor b0) (← EIO.ofExcept (Hash.ofBytes b1)))
  | .node 4 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _] =>
    return some (.poolRetirement (← EIO.ofExcept (Hash.ofBytes b0)) n1)
  | .node 5 _ _ _ _ [.node _ _ b0 _ _ _, .node _ _ b1 _ _ _, .node _ _ b2 _ _ _] =>
    return some (.genesisKeyDelegation (← EIO.ofExcept (Hash.ofBytes b0)) (← EIO.ofExcept (Hash.ofBytes b1)) (← EIO.ofExcept (Hash.ofBytes b2)))
  | .node 7 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _] =>
    return some (.registration (← Credential.ofCbor b0) n1)
  | .node 8 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _] =>
    return some (.unregistration (← Credential.ofCbor b0) n1)
  | .node 9 _ _ _ _ [.node _ _ b0 _ _ _, .node _ _ b1 _ _ _] =>
    return some (.voteDelegation (← Credential.ofCbor b0) (← DRep.ofCbor b1))
  | .node 10 _ _ _ _ [.node _ _ b0 _ _ _, .node _ _ b1 _ _ _, .node _ _ b2 _ _ _] =>
    return some (.stakeVoteDelegation (← Credential.ofCbor b0) (← EIO.ofExcept (Hash.ofBytes b1)) (← DRep.ofCbor b2))
  | .node 11 _ _ _ _ [.node _ _ b0 _ _ _, .node _ _ b1 _ _ _, .node _ n2 _ _ _ _] =>
    return some (.stakeRegistrationDelegation (← Credential.ofCbor b0) (← EIO.ofExcept (Hash.ofBytes b1)) n2)
  | .node 12 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _, .node _ _ b2 _ _ _] =>
    return some (.voteRegistrationDelegation (← Credential.ofCbor b0) n1 (← DRep.ofCbor b2))
  | .node 13 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _, .node _ _ b2 _ _ _, .node _ _ b3 _ _ _] =>
    return some (.stakeVoteRegistrationDelegation (← Credential.ofCbor b0) n1 (← DRep.ofCbor b2) (← EIO.ofExcept (Hash.ofBytes b3)))
  | .node 14 _ _ _ _ [.node _ _ b0 _ _ _, .node _ _ b1 _ _ _] =>
    return some (.authCommitteeHot (← Credential.ofCbor b0) (← Credential.ofCbor b1))
  | .node 15 _ _ _ _ [.node _ _ b0 _ _ _, .node k1 _ b1 _ _ _] =>
    return some (.resignCommitteeCold (← Credential.ofCbor b0) (← if k1 == 0 then pure none else pure (some (← Anchor.ofCbor b1))))
  | .node 16 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _, .node k2 _ b2 _ _ _] =>
    return some (.registerDrep (← Credential.ofCbor b0) n1 (← if k2 == 0 then pure none else pure (some (← Anchor.ofCbor b2))))
  | .node 17 _ _ _ _ [.node _ _ b0 _ _ _, .node _ n1 _ _ _ _] =>
    return some (.unregisterDrep (← Credential.ofCbor b0) n1)
  | .node 18 _ _ _ _ [.node _ _ b0 _ _ _, .node k1 _ b1 _ _ _] =>
    return some (.updateDrep (← Credential.ofCbor b0) (← if k1 == 0 then pure none else pure (some (← Anchor.ofCbor b1))))
  | .node 3 _ bytes _ _ [] => return some (.poolRegistration (← PoolParameters.ofCborGroup bytes))
  | .node 6 _ bytes _ _ [] => return some (.mir (← Mir.ofCbor bytes))
  | _ => throw (.invalidInput "Invalid native certificate snapshot")

private def toNative (view : CertificateView) : EIO Error Internal.Component := do
  let (kind, children) ← match view with
    | .poolRegistration parameters => pure (3, [field parameters.toCborGroup])
    | .mir certificate => pure (6, [field certificate.toCbor])
    | .stakeRegistration credential => pure (0, [field (← credential.toCbor)])
    | .stakeDeregistration credential => pure (1, [field (← credential.toCbor)])
    | .stakeDelegation credential poolKeyHash => pure (2, [field (← credential.toCbor), field poolKeyHash.bytes])
    | .poolRetirement poolKeyHash epoch => pure (4, [field poolKeyHash.bytes, field ByteArray.empty epoch])
    | .genesisKeyDelegation genesisHash genesisDelegateHash vrfKeyHash =>
      pure (5, [field genesisHash.bytes, field genesisDelegateHash.bytes, field vrfKeyHash.bytes])
    | .registration stakeCredential deposit =>
      pure (7, [field (← stakeCredential.toCbor), field ByteArray.empty deposit])
    | .unregistration credential deposit => pure (8, [field (← credential.toCbor), field ByteArray.empty deposit])
    | .voteDelegation credential drep => pure (9, [field (← credential.toCbor), field (← drep.toCbor)])
    | .stakeVoteDelegation credential poolKeyHash drep =>
      pure (10, [field (← credential.toCbor), field poolKeyHash.bytes, field (← drep.toCbor)])
    | .stakeRegistrationDelegation credential poolKeyHash deposit =>
      pure (11, [field (← credential.toCbor), field poolKeyHash.bytes, field ByteArray.empty deposit])
    | .voteRegistrationDelegation credential deposit drep =>
      pure (12, [field (← credential.toCbor), field ByteArray.empty deposit, field (← drep.toCbor)])
    | .stakeVoteRegistrationDelegation credential deposit drep poolKeyHash =>
      pure (13, [field (← credential.toCbor), field ByteArray.empty deposit, field (← drep.toCbor), field poolKeyHash.bytes])
    | .authCommitteeHot coldCred hotCred => pure (14, [field (← coldCred.toCbor), field (← hotCred.toCbor)])
    | .resignCommitteeCold credential anchor =>
      pure (15, [field (← credential.toCbor), field (anchor.map Anchor.toCbor |>.getD ByteArray.empty) 0 (if anchor.isSome then 1 else 0)])
    | .registerDrep credential deposit anchor =>
      pure (16, [field (← credential.toCbor), field ByteArray.empty deposit, field (anchor.map Anchor.toCbor |>.getD ByteArray.empty) 0 (if anchor.isSome then 1 else 0)])
    | .unregisterDrep credential deposit => pure (17, [field (← credential.toCbor), field ByteArray.empty deposit])
    | .updateDrep credential anchor =>
      pure (18, [field (← credential.toCbor), field (anchor.map Anchor.toCbor |>.getD ByteArray.empty) 0 (if anchor.isSome then 1 else 0)])
  return .node kind 0 ByteArray.empty ByteArray.empty "" children

-- DEFINITIONS ----------------------------------------------------------------

/-- Parse a native certificate and copy a typed view of every supported variant. -/
def ofCbor (bytes : ByteArray) : EIO Error Certificate := do
  let fields ← (Internal.componentDecode 28 bytes).adapt (.native "Certificate.ofCbor")
  let .node kind _ _ _ _ _ := fields
  return ⟨kind, ← readView fields, bytes⟩

/-- Construct one of the nineteen typed certificate alternatives natively. -/
def create (view : CertificateView) : EIO Error Certificate := do
  let bytes ← (Internal.componentEncode 28 (← toNative view)).adapt (.native "Certificate.create")
  ofCbor bytes

/-- Exact imported or constructed certificate encoding. -/
def toCbor (certificate : Certificate) : ByteArray := certificate.cbor
end Certificate

-- TYPES ----------------------------------------------------------------------

/-- Ordered native certificate collection. The pinned native implementation emits
tagged arrays and preserves order and duplicates; ledger uniqueness is not implied.
-/
structure Certificates where
  private mk ::
  /-- Certificates in native observation order. -/
  values : List Certificate
  private cbor : ByteArray

namespace Certificates
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse tagged or untagged certificates and retain the exact original collection. -/
def ofCbor (bytes : ByteArray) : EIO Error Certificates := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 29 bytes).adapt (.native "Certificates.ofCbor")
  let values ← children.mapM fun | .node _ _ encoded _ _ _ => Certificate.ofCbor encoded
  return ⟨values, bytes⟩

/-- Construct in the supplied order using the pinned native tagged writer. -/
def ofList (values : List Certificate) : EIO Error Certificates := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    (values.map fun value => .node 0 0 value.toCbor ByteArray.empty "" [])
  ofCbor (← (Internal.componentEncode 29 fields).adapt (.native "Certificates.ofList"))

/-- Exact original collection bytes. Body construction may normalize set framing. -/
def toCbor (certificates : Certificates) : ByteArray := certificates.cbor
end Certificates
end Cometa
