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

import Cometa.Internal.Component

/-! Borrowed-input native witness, commitment and assembly operations. All references stay inside C;
only copied encodings and native verification results cross the boundary.
-/

namespace Cometa.Internal

-- FOREIGN IMPORTS ------------------------------------------------------------

/-- Verify a parsed witness against arbitrary message bytes using native Ed25519. -/
@[extern "cometa_lean_vkey_verify"]
opaque vkeyVerify (witness : @& ByteArray) (message : @& ByteArray) : EIO UInt32 Bool

/-- Extract the native key-witness collection; empty bytes mean the field is absent. -/
@[extern "cometa_lean_transaction_vkeys"]
opaque transactionVkeys (transaction : @& ByteArray) : EIO UInt32 ByteArray

/-- Apply a native key-witness collection to a transaction. Check native body,
auxiliary payload, other witness fields and declared validity remain unchanged.
-/
@[extern "cometa_lean_transaction_apply_vkeys"]
opaque transactionApplyVkeys (transaction : @& ByteArray) (witnesses : @& ByteArray) :
    EIO UInt32 ByteArray

/-- Snapshot native script collections, including their presence and tagging. -/
@[extern "cometa_lean_transaction_scripts"]
opaque transactionScripts (transaction : @& ByteArray) : EIO UInt32 Component

/-- Append scripts using native sets and verify preserved fields after serialization. -/
@[extern "cometa_lean_transaction_apply_scripts"]
opaque transactionApplyScripts (transaction : @& ByteArray) (scripts : @& List ByteArray)
    (tagged : Bool) : EIO UInt32 ByteArray

/-- Compute the native script-data hash; empty bytes represent no commitment. -/
@[extern "cometa_lean_script_data_hash"]
opaque scriptDataHash (witnesses models : @& ByteArray) : EIO UInt32 ByteArray

/-- Extract the native complete witness-set encoding. -/
@[extern "cometa_lean_transaction_witnesses"]
opaque transactionWitnesses (transaction : @& ByteArray) : EIO UInt32 ByteArray

/-- Assemble and check a complete native transaction without rewriting the body. -/
@[extern "cometa_lean_assemble_transaction"]
opaque assembleTransaction (body witnesses auxiliary : @& ByteArray) (valid : Bool) : EIO UInt32 ByteArray

/-- Get the cached body encoding through the native getter. -/
@[extern "cometa_lean_transaction_body"]
opaque transactionBody (transaction : @& ByteArray) : EIO UInt32 ByteArray

/-- Native canonical position of an existing redeemer pointer. -/
@[extern "cometa_lean_redeemer_index"]
opaque redeemerIndex (transaction : @& ByteArray) (tag : UInt8) (index : UInt64) : EIO UInt32 UInt64

/-- Native certificate position, matching native serialized contents. -/
@[extern "cometa_lean_certificate_index"]
opaque certificateIndex (transaction certificate : @& ByteArray) : EIO UInt32 UInt64

/-- Native voter purpose position, which differs from voting-map encoding order. -/
@[extern "cometa_lean_vote_index"]
opaque voteIndex (transaction : @& ByteArray) (kind : UInt8) (hash : @& ByteArray) : EIO UInt32 UInt64

/-- Native proposal position, matching native serialized contents. -/
@[extern "cometa_lean_proposal_index"]
opaque proposalIndex (transaction proposal : @& ByteArray) : EIO UInt32 UInt64

end Cometa.Internal
