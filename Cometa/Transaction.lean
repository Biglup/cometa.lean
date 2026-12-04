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

import Cometa.WitnessSet
import Cometa.ScriptWitnesses
import Cometa.VKeyWitnessSet
import Cometa.AuxiliaryData
import Cometa.Address
import Cometa.Lovelace
import Cometa.OutputReference
import Cometa.TransactionBody
import Cometa.Internal.Transaction

/-! Immutable transaction inspection through cardano-c.

Parsing checks the native serialization format, not signatures, script execution,
ledger rules, balance, or network availability. The full input CBOR is retained
exactly: re-encoding a body could change its transaction ID. Native references
are released within each call; observations use only Lean-owned values.
-/

namespace Cometa

-- TYPES ----------------------------------------------------------------------

namespace Transaction

/-- Read-only summary of an ordinary output. This is not a complete value model. -/
structure OutputSummary where
  private mk ::
  /-- Parsed recipient address. No payment or network validity is asserted. -/
  address : Address
  /-- Lovelace component only; native assets are retained in `toCbor`. -/
  lovelace : Lovelace
  private cbor : ByteArray

/-- Complete output CBOR reserialized by cardano-c, including native assets,
datum, and reference script where present. Output framing may be normalized;
use `Transaction.toCbor` to retain the original transaction representation.
-/
def OutputSummary.toCbor (output : OutputSummary) : ByteArray := output.cbor

end Transaction

/-- A parsed transaction and immutable inspection snapshot. -/
structure Transaction where
  private mk ::
  private cbor : ByteArray
  private identifier : TransactionId
  private feeAmount : Lovelace
  private validity : Bool
  private spendingInputs : Array OutputReference
  private ordinaryOutputs : Array Transaction.OutputSummary

namespace Transaction

-- DEFINITIONS ----------------------------------------------------------------

private def inputOfRaw (input : Internal.RawInput) : Except Error OutputReference := do
  let (hash, index) := input
  return ⟨← TransactionId.ofBytes hash, index⟩

private def outputOfRaw (output : Internal.RawOutput) : EIO Error OutputSummary := do
  let (addressBytes, coin, cbor) := output
  let address ← Address.ofBytes addressBytes
  let lovelace ← EIO.ofExcept (Lovelace.ofNat coin.toNat)
  return ⟨address, lovelace, cbor⟩

/-- Parse exactly one native-supported transaction, rejecting empty, malformed,
or trailing data. Historical, mempool, and block frames use the native parser.
Acceptance does not establish ledger validity. The original bytes are preserved.
-/
def ofCbor (bytes : ByteArray) : EIO Error Transaction := do
  if bytes.isEmpty then
    throw (.invalidInput "Transaction CBOR must be nonempty")

  let (hash, fee, validity, inputs, outputs) ←
    (Internal.transactionFromCbor bytes).adapt (.native "Transaction.ofCbor")
  let identifier ← EIO.ofExcept (TransactionId.ofBytes hash)
  let feeAmount ← EIO.ofExcept (Lovelace.ofNat fee.toNat)
  let spendingInputs ← EIO.ofExcept (inputs.mapM inputOfRaw)
  let ordinaryOutputs ← outputs.mapM outputOfRaw
  return ⟨bytes, identifier, feeAmount, validity, spendingInputs, ordinaryOutputs⟩

/-- Assemble an unsigned transaction through native constructors with an empty
witness set and no auxiliary data. This preserves the exact body and checks its
observed native ID. A declared script-validity flag is not an evaluation result.
The transaction is not balanced, signed, or ready for submission by this operation.
-/
def ofBody (body : TransactionBody) (scriptValidity : Bool := true) : EIO Error Transaction := do
  let bytes ← (Internal.unsignedTransaction body.toCbor scriptValidity ByteArray.empty).adapt (.native "Transaction.ofBody")
  let transaction ← ofCbor bytes
  if transaction.identifier != body.id then
    throw (.invalidInput "Native assembly changed the transaction body ID")
  return transaction

/-- Assemble an unsigned transaction with auxiliary data whose exact hash must
match body field 7. Neither the body nor auxiliary cache is rebuilt. A mismatch
or missing commitment fails before assembly; scripts are not evaluated.
-/
def withAuxiliaryData (body : TransactionBody) (auxiliary : AuxiliaryData)
    (scriptValidity : Bool := true) : EIO Error Transaction := do
  let _ ← EIO.ofExcept (auxiliary.checkCommitment body.view.auxiliaryDataHash)
  let bytes ← (Internal.unsignedTransaction body.toCbor scriptValidity auxiliary.toCbor)
    |>.adapt (.native "Transaction.withAuxiliaryData")
  let transaction ← ofCbor bytes
  unless transaction.identifier == body.id do
    throw (.invalidInput "Native assembly changed the transaction body ID")
  let observed ← (Internal.transactionAuxiliary bytes).adapt (.native "Transaction.withAuxiliaryData")
  unless observed == auxiliary.toCbor do
    throw (.invalidInput "Native assembly changed the auxiliary data")
  return transaction

/-- Inspect the optional exact auxiliary payload using native transaction getters.
Metadata bounds and duplicate labels are checked; body-commitment agreement is
not implied for arbitrary imported transactions.
-/
def auxiliaryData (transaction : Transaction) : EIO Error (Option AuxiliaryData) := do
  let bytes ← (Internal.transactionAuxiliary transaction.cbor).adapt (.native "Transaction.auxiliaryData")
  if bytes.isEmpty then return none
  return some (← AuxiliaryData.ofCbor bytes)

/-- Inspect the optional native key-witness collection. Repeated public keys are
rejected by the collection validator; signature validity is checked separately.
The native snapshot can normalize witness framing; `toCbor` retains the original
complete transaction bytes.
-/
def keyWitnesses (transaction : Transaction) : EIO Error (Option VKeyWitnessSet) := do
  let bytes ← (Internal.transactionVkeys transaction.cbor).adapt (.native "Transaction.keyWitnesses")
  if bytes.isEmpty then return none
  return some (← VKeyWitnessSet.ofCbor bytes)

/-- Verify existing and incoming key signatures against this body, then call the
native transaction witness merge. Conflicting signatures for the same key fail;
identical witnesses are idempotent. Validate the observed result's contents.

Body bytes, auxiliary data, other native-serialized witness fields and declared
validity must remain unchanged. Outer framing and key-witness encoding can
normalize. Existing set tagging is retained; a new set uses `additions.tagged`.
This does not establish signer completeness, script validity or spending authority.
-/
def addKeyWitnesses (transaction : Transaction) (additions : VKeyWitnessSet) : EIO Error Transaction := do
  let before ← match ← transaction.keyWitnesses with
    | some witnesses => pure witnesses
    | none => VKeyWitnessSet.ofList []
  for existing in before.witnesses do
    for incoming in additions.witnesses do
      if existing.verificationKey == incoming.verificationKey && existing.signature != incoming.signature then
        throw (.invalidInput "Conflicting signatures for one verification key")
  unless ← before.verifyTransaction transaction.identifier do
    throw (.invalidInput "An existing key witness does not verify against this body")
  unless ← additions.verifyTransaction transaction.identifier do
    throw (.invalidInput "An added key witness does not verify against this body")
  if additions.witnesses.isEmpty then return transaction

  let bytes ← (Internal.transactionApplyVkeys transaction.cbor additions.toCbor)
    |>.adapt (.native "Transaction.addKeyWitnesses")
  let merged ← ofCbor bytes
  unless merged.identifier == transaction.identifier do
    throw (.invalidInput "Native witness merge changed the transaction ID")
  let some observed ← merged.keyWitnesses
    | throw (.invalidInput "Native witness merge omitted key witnesses")
  let _ ← EIO.ofExcept (VKeyWitnessSet.checkMerge before additions observed)
  return merged

/-- Inspect native and Plutus V1–V4 script witnesses, rejecting duplicate hashes.
Collection presence and tagging are observed before native writer normalization.
-/
def scriptWitnesses (transaction : Transaction) : EIO Error ScriptWitnesses := do
  let fields ← (Internal.transactionScripts transaction.cbor).adapt (.native "Transaction.scriptWitnesses")
  ScriptWitnesses.ofNative fields

/-- Attach typed native/Plutus scripts through native witness-set operations.
Repeated hashes in the request are rejected. Already-present hashes are idempotent;
new collections use `tagged`, while existing collections retain their tags.

Check the observed hash union and retain each existing script's native envelope.
Body and auxiliary bytes, other native-serialized witness fields, and declared
validity must remain unchanged. Outer framing can normalize and empty sets can
be omitted by the native writer. No script evaluation, signer-completeness check,
script-data-hash calculation, balancing or ledger validation is performed.
-/
def addScriptWitnesses (transaction : Transaction) (scripts : List Script)
    (tagged : Bool := true) : EIO Error Transaction := do
  unless (scripts.map (fun script => script.hash.bytes)).Nodup do
    throw (.invalidInput "Duplicate requested script witness hash")
  let before ← transaction.scriptWitnesses
  let additions := scripts.filter (fun script => !before.hashes.contains script.hash.bytes)
  if additions.isEmpty then return transaction

  let bytes ← (Internal.transactionApplyScripts transaction.cbor (additions.map Script.toCbor) tagged)
    |>.adapt (.native "Transaction.addScriptWitnesses")
  let merged ← ofCbor bytes
  unless merged.identifier == transaction.identifier do
    throw (.invalidInput "Native script attachment changed the transaction ID")
  let observed ← merged.scriptWitnesses
  let _ ← EIO.ofExcept (ScriptWitnesses.checkMerge before scripts observed)
  for script in before.scripts do
    unless observed.scripts.any (fun value => value.toCbor == script.toCbor) do
      throw (.invalidInput "Native script attachment changed an existing script encoding")
  for language in [none, some .v1, some .v2, some .v3, some .v4] do
    let hasMembers := observed.scripts.any fun script => match script.view, language with
      | .native _, none => true
      | .plutus version _, some expected => version == expected
      | _, _ => false
    if hasMembers then
      unless observed.tagged language == some ((before.tagged language).getD tagged) do
        throw (.invalidInput "Native script attachment changed collection tagging")
  return merged

/-- Inspect every supported witness family using native codecs and checked types.
Collection framing can normalize; exact full transaction bytes remain in `toCbor`.
-/
def witnesses (transaction : Transaction) : EIO Error WitnessSet := do
  let bytes ← (Internal.transactionWitnesses transaction.cbor).adapt (.native "Transaction.witnesses")
  WitnessSet.ofCbor bytes

/-- Assemble a complete transaction with typed witnesses and checked commitments.
The supplied cost models must be selected for the executed languages. Require exact
agreement of both script-data and auxiliary commitments before native assembly.
Preserve the exact body and auxiliary bytes and native-serialized witness fields.

This operation does not verify signatures or evaluate scripts. Use
`WitnessSet.verifySignatures` separately; completeness, authority, fees, budgets
and ledger validity still require their corresponding contextual checks.
-/
def withWitnesses (body : TransactionBody) (witnesses : WitnessSet) (models : CostModels)
    (auxiliary : Option AuxiliaryData := none) (scriptValidity : Bool := true) : EIO Error Transaction := do
  let observed ← witnesses.scriptDataHash models
  let _ ← EIO.ofExcept (WitnessSet.checkCommitment observed body.view.scriptDataHash)
  match auxiliary with
  | some payload => let _ ← EIO.ofExcept (payload.checkCommitment body.view.auxiliaryDataHash); pure ()
  | none =>
    if body.view.auxiliaryDataHash.isSome then
      throw (.invalidInput "Body commits to missing auxiliary data")
  let bytes ← (Internal.assembleTransaction body.toCbor witnesses.toCbor
    ((auxiliary.map AuxiliaryData.toCbor).getD ByteArray.empty) scriptValidity)
    |>.adapt (.native "Transaction.withWitnesses")
  let result ← ofCbor bytes
  unless result.identifier == body.id do throw (.invalidInput "Native assembly changed the body ID")
  let actual ← result.witnesses
  let actualHash ← actual.scriptDataHash models
  let _ ← EIO.ofExcept (WitnessSet.checkCommitment actualHash body.view.scriptDataHash)
  return result

/-- Extract the complete exact native body, including unmodeled fields. -/
def body (transaction : Transaction) : EIO Error TransactionBody := do
  let bytes ← (Internal.transactionBody transaction.cbor).adapt (.native "Transaction.body")
  TransactionBody.ofCbor bytes

/-- Replace the complete witness set without changing the body or auxiliary data.
Require the new set's script-data commitment to match the existing body. Rebuilt
redeemers or datums that change it are rejected; construct a fresh body instead.
-/
def replaceWitnesses (transaction : Transaction) (replacement : WitnessSet) (models : CostModels) :
    EIO Error Transaction := do
  withWitnesses (← transaction.body) replacement models (← transaction.auxiliaryData) transaction.validity

/-- Native certificate purpose index by serialized contents; absent certificates
return a native error. The first matching occurrence wins when duplicates exist.
-/
def certificateIndex (transaction : Transaction) (certificate : Certificate) : EIO Error UInt64 :=
  (Internal.certificateIndex transaction.cbor certificate.toCbor).adapt (.native "Transaction.certificateIndex")

/-- Native proposal position for a proposing redeemer. Repeated identical proposals
resolve to the first matching serialized entry; absent proposals return an error. -/
def proposalIndex (transaction : Transaction) (proposal : Proposal) : EIO Error UInt64 :=
  (Internal.proposalIndex transaction.cbor proposal.toCbor).adapt (.native "Transaction.proposalIndex")

/-- Native voter purpose index. Ledger order puts scripts before keys within a
role; it differs from CBOR map order. An absent voter returns a native error.
-/
def voteIndex (transaction : Transaction) (voter : Voter) : EIO Error UInt64 := do
  let (kind, hash) : UInt8 × Hash 28 := match voter with
    | .committee (.key hash) => (0, hash)
    | .committee (.script hash) => (1, hash)
    | .drep (.key hash) => (2, hash)
    | .drep (.script hash) => (3, hash)
    | .stakePool hash => (4, hash)
  (Internal.voteIndex transaction.cbor kind hash.bytes).adapt (.native "Transaction.voteIndex")

/-- Find an existing redeemer's position in native canonical purpose/index order.
The supplied index is a purpose-relative index, not an arbitrary witness-array
position. Missing pointers return the native element-not-found error.
-/
def redeemerIndex (transaction : Transaction) (tag : RedeemerTag) (index : UInt64) : EIO Error UInt64 :=
  (Internal.redeemerIndex transaction.cbor tag.toUInt64.toUInt8 index).adapt (.native "Transaction.redeemerIndex")

/-- Parse strict hexadecimal transaction CBOR. No prefix or whitespace is accepted. -/
def ofHex (text : String) : EIO Error Transaction := do
  ofCbor (← EIO.ofExcept (Hex.toBytes text))

/-- Exact original transaction bytes, including witnesses and outer framing. -/
def toCbor (transaction : Transaction) : ByteArray := transaction.cbor

/-- Lowercase hexadecimal encoding of the exact original transaction bytes. -/
def toHex (transaction : Transaction) : String := Hex.ofBytes transaction.cbor

/-- BLAKE2b-256 hash of the original transaction-body bytes, computed natively. -/
def id (transaction : Transaction) : TransactionId := transaction.identifier

/-- Declared transaction fee in lovelace; not a minimum-fee calculation. -/
def fee (transaction : Transaction) : Lovelace := transaction.feeAmount

/-- Declared phase-two script-validity flag, not an evaluation result.
Historical three-field transactions implicitly declare `true`.
-/
def scriptValidity (transaction : Transaction) : Bool := transaction.validity

/-- Spending input references sorted by the native parser (hash, then index),
excluding collateral and reference inputs. Duplicate entries are retained;
parsing does not establish the ledger uniqueness rule.
-/
def inputs (transaction : Transaction) : Array OutputReference := transaction.spendingInputs

/-- Ordinary outputs in encoded order, excluding the collateral-return output.
Each summary includes only the lovelace component plus complete reserialized CBOR.
-/
def outputs (transaction : Transaction) : Array OutputSummary := transaction.ordinaryOutputs

instance : BEq Transaction where
  beq left right := left.cbor == right.cbor

end Transaction
end Cometa
