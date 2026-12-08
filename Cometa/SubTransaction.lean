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

import Cometa.SubTransactionBody
import Cometa.WitnessSet
import Cometa.AuxiliaryData

/-! Native contextual subtransactions with explicit witnesses and optional
auxiliary data. No validity flag or fee belongs to a subtransaction frame.
Assembly checks payload commitments; import alone does not establish validity. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native three-element subtransaction with copied, validated component views. -/
structure SubTransaction where
  private mk ::
  /-- Exact native body and its identifier. -/
  body : SubTransactionBody
  /-- Complete native witness snapshot. -/
  witnesses : WitnessSet
  /-- Optional native auxiliary payload. -/
  auxiliaryData : Option AuxiliaryData
  private cbor : ByteArray

namespace SubTransaction

-- DEFINITIONS ----------------------------------------------------------------

/-- Import exactly one native subtransaction, preserving the complete input bytes.
Component validity, authority, commitments and batch accounting are separate. -/
def ofCbor (bytes : ByteArray) : EIO Error SubTransaction := do
  let .node _ _ bodyBytes witnessBytes _ children ←
    (Internal.componentDecode 59 bytes).adapt (.native "SubTransaction.ofCbor")
  let body ← SubTransactionBody.ofCbor bodyBytes
  let witnesses ← WitnessSet.ofCbor witnessBytes
  let auxiliary ← match children with
    | [] => pure none
    | [.node _ _ bytes _ _ _] => some <$> AuxiliaryData.ofCbor bytes
    | _ => throw (.invalidInput "Invalid native subtransaction snapshot")
  return ⟨body, witnesses, auxiliary, bytes⟩

/-- Exact imported or native constructed frame bytes. -/
def toCbor (transaction : SubTransaction) : ByteArray := transaction.cbor

/-- Native hash of this subtransaction's body, independent of witnesses. -/
def id (transaction : SubTransaction) : TransactionId := transaction.body.id

/-- Assemble a native subtransaction after checking auxiliary and script-data
commitments with explicitly selected cost models. The exact body must survive
assembly; this operation does not execute scripts or establish authorization. -/
def create (body : SubTransactionBody) (witnesses : WitnessSet)
    (models : CostModels) (auxiliary : Option AuxiliaryData := none) : EIO Error SubTransaction := do
  let observed ← witnesses.scriptDataHash models
  let _ ← EIO.ofExcept (WitnessSet.checkCommitment observed body.view.scriptDataHash)
  match auxiliary with
  | some value => let _ ← EIO.ofExcept (value.checkCommitment body.view.auxiliaryDataHash)
  | none => if body.view.auxiliaryDataHash.isSome then
      throw (.invalidInput "Subtransaction auxiliary commitment has no payload")
  let children := auxiliary.toList.map fun value =>
    Internal.Component.node 0 0 value.toCbor ByteArray.empty "" []
  let bytes ← (Internal.componentEncode 59
    (.node 0 0 body.toCbor witnesses.toCbor "" children)).adapt (.native "SubTransaction.create")
  let result ← ofCbor bytes
  unless result.body.id == body.id && result.body.toCbor == body.toCbor do
    throw (.invalidInput "Native subtransaction assembly changed the body")
  unless result.witnesses.toCbor == witnesses.toCbor do
    throw (.invalidInput "Native subtransaction assembly changed witnesses")
  unless result.auxiliaryData.map AuxiliaryData.toCbor == auxiliary.map AuxiliaryData.toCbor do
    throw (.invalidInput "Native subtransaction assembly changed auxiliary data")
  return result

/-- Reassemble with replacement witnesses and verify the existing commitments.
Budget changes require explicitly rebuilding the body commitment first. -/
def replaceWitnesses (transaction : SubTransaction) (witnesses : WitnessSet)
    (models : CostModels) : EIO Error SubTransaction :=
  create transaction.body witnesses models transaction.auxiliaryData

end SubTransaction

/-- Ordered native subtransaction set with unique body identifiers. -/
structure SubTransactions where
  private mk ::
  /-- Transactions in native application order. -/
  transactions : List SubTransaction
  /-- No repeated body identifier, even with different witnesses. -/
  unique : (transactions.map SubTransaction.id).Nodup
  private cbor : ByteArray

namespace SubTransactions

/-- Parse a nonempty native set, retaining the original tagged or untagged bytes. -/
def ofCbor (bytes : ByteArray) : EIO Error SubTransactions := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 60 bytes).adapt (.native "SubTransactions.ofCbor")
  let transactions ← children.mapM fun | .node _ _ bytes _ _ _ => SubTransaction.ofCbor bytes
  if transactions.isEmpty then throw (.invalidInput "Subtransactions must be nonempty")
  if unique : (transactions.map SubTransaction.id).Nodup then
    return ⟨transactions, unique, bytes⟩
  else throw (.invalidInput "Duplicate subtransaction body identifier")

/-- Construct a nonempty ordered native set. Duplicate IDs fail before insertion. -/
def ofList (transactions : List SubTransaction) : EIO Error SubTransactions := do
  if transactions.isEmpty then throw (.invalidInput "Subtransactions must be nonempty")
  unless (transactions.map SubTransaction.id).Nodup do
    throw (.invalidInput "Duplicate subtransaction body identifier")
  let children := transactions.map fun transaction =>
    Internal.Component.node 0 0 transaction.toCbor ByteArray.empty "" []
  let bytes ← (Internal.componentEncode 60 (.node 0 0 ByteArray.empty ByteArray.empty "" children))
    |>.adapt (.native "SubTransactions.ofList")
  ofCbor bytes

/-- Exact imported or native constructed collection bytes. -/
def toCbor (transactions : SubTransactions) : ByteArray := transactions.cbor

/-- Every accepted collection has unique subtransaction body IDs. -/
theorem ids_unique (transactions : SubTransactions) :
    (transactions.transactions.map SubTransaction.id).Nodup := transactions.unique

end SubTransactions
end Cometa
