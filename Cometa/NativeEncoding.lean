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
import Cometa.Internal.Primitives

/-! Explicit native-writer encoding choices. Historical formats do not establish
era validity. Changing auxiliary/redeemer bytes changes commitments; rebuild those
commitments and signatures before delivery. Transaction framing preserves bodies. -/
namespace Cometa

-- ENCODING CHOICES ------------------------------------------------------------
/-- Supported native transaction envelopes, independently of body-era validity. -/
inductive TransactionFrame where
  /-- Three fields: body, witnesses, auxiliary data. Requires validity=true. -/
  | shelley
  /-- Four fields: body, witnesses, validity, auxiliary data. -/
  | mempool
  /-- Four fields: body, witnesses, auxiliary data, validity. -/
  | block
  deriving BEq

/-- Native auxiliary-data encoding choice; unsupported fields are never dropped. -/
inductive AuxiliaryEncoding where
  /-- Bare metadata map; requires metadata and no script fields. -/
  | metadata
  /-- Two-element metadata/native-script pair; both fields must be present. -/
  | shelleyMA
  /-- Tagged map supporting all current native auxiliary fields. -/
  | tagged
  deriving BEq

/-- Legacy redeemer array or keyed redeemer map. -/
inductive RedeemerEncoding where
  /-- Ordered array of four-element redeemer records. -/
  | legacy
  /-- Map from purpose/index pairs to data/budget pairs. -/
  | map
  deriving BEq

private def encoding (operation : UInt8) (mode : UInt64) (bytes : ByteArray) : EIO Error ByteArray := do
  let .node _ _ result _ _ _ ← (Internal.primitiveCall operation (.node mode 0 bytes ByteArray.empty "" []))
    |>.adapt (.native "NativeEncoding")
  return result

/-- Choose an envelope using the native writer, then verify exact body identity,
witness bytes, auxiliary bytes and validity. Recheck final size/fees after changing
the envelope. No signing or ledger validation occurs. -/
def Transaction.withFrame (transaction : Transaction) (frame : TransactionFrame) : EIO Error Transaction := do
  if frame == .shelley && !transaction.scriptValidity then
    throw (.invalidInput "Shelley framing cannot represent script failure")
  let result ← Transaction.ofCbor (← encoding 7 (match frame with | .shelley => 0 | .mempool => 1 | .block => 2) transaction.toCbor)
  unless result.id == transaction.id && (← result.body).toCbor == (← transaction.body).toCbor &&
      (← result.witnesses).toCbor == (← transaction.witnesses).toCbor &&
      (← result.auxiliaryData).map AuxiliaryData.toCbor == (← transaction.auxiliaryData).map AuxiliaryData.toCbor &&
      result.scriptValidity == transaction.scriptValidity do
    throw (.invalidInput "Native framing changed transaction payload")
  return result

/-- Choose auxiliary encoding without dropping fields. Historical pair encoding
requires an explicitly present native-script list, including an empty list. The
returned native hash is for the new bytes; existing body commitments are unchanged. -/
def AuxiliaryData.withEncoding (auxiliary : AuxiliaryData) (format : AuxiliaryEncoding) : EIO Error AuxiliaryData := do
  if format != .tagged then
    unless auxiliary.view.metadata.isSome && auxiliary.view.plutusV1.isNone && auxiliary.view.plutusV2.isNone &&
        auxiliary.view.plutusV3.isNone && auxiliary.view.plutusV4.isNone do
      throw (.invalidInput "Historical auxiliary encoding requires metadata and no Plutus fields")
    unless (format == .metadata && auxiliary.view.nativeScripts.isNone) ||
        (format == .shelleyMA && auxiliary.view.nativeScripts.isSome) do
      throw (.invalidInput "Historical auxiliary encoding would change native-script presence")
  let result ← AuxiliaryData.ofCbor (← encoding 8 (match format with | .metadata => 0 | .shelleyMA => 1 | .tagged => 2) auxiliary.toCbor)
  unless (← AuxiliaryData.create result.view).toCbor == (← AuxiliaryData.create auxiliary.view).toCbor do
    throw (.invalidInput "Auxiliary encoding changed semantic fields")
  return result

/-- Choose explicit redeemer container encoding and reparse with native code.
Commitments and witness encodings must be rebuilt before signing. -/
def Redeemers.withEncoding (redeemers : Redeemers) (format : RedeemerEncoding) : EIO Error Redeemers := do
  let result ← Redeemers.ofCbor (← encoding 9 (if format == .legacy then 0 else 1) redeemers.toCbor)
  unless result.redeemers.length == redeemers.redeemers.length && redeemers.redeemers.all (fun expected =>
      result.redeemers.any fun actual => actual.pointer == expected.pointer &&
        actual.data.toCbor == expected.data.toCbor && actual.exUnits == expected.exUnits) do
    throw (.invalidInput "Redeemer encoding changed data, pointer or budget")
  return result
end Cometa
