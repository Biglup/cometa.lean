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

import Cometa.ProtocolParameters
import Cometa.Transaction
import Cometa.UTxO

/-! Native size and minimum-cost calculations for the supplied transaction bytes.
These operations do not estimate missing witnesses, evaluate scripts, select inputs,
balance outputs, fetch protocol context or establish ledger acceptance. -/
namespace Cometa.Fee

-- INTERNAL TRANSPORT ---------------------------------------------------------

private def node (bytes : ByteArray := ByteArray.empty) (number : UInt64 := 0)
    (children : List Internal.Component := []) : Internal.Component :=
  .node 0 number bytes ByteArray.empty "" children

private def scalar (family : UInt8) (fields : Internal.Component) : EIO Error UInt64 := do
  let .node _ number _ _ _ _ ← (Internal.fee family fields).adapt (.native "Fee.calculate")
  return number

private def coin (family : UInt8) (fields : Internal.Component) : EIO Error Lovelace := do
  EIO.ofExcept (Lovelace.ofNat (← scalar family fields).toNat)

private def utxos (values : List UTxO) : Except Error Internal.Component := do
  unless (values.map UTxO.reference).Nodup do throw (.invalidInput "Duplicate resolved reference input")
  return node ByteArray.empty 0 (values.map fun value => node value.toCbor)

private def references (transaction : Transaction) (values : List UTxO) : EIO Error Internal.Component := do
  let body ← transaction.body
  if body.hasAdditionalFields || body.view.subTransactions.isSome || body.view.requiredTopLevelGuards.isSome ||
      body.view.directDeposits.isSome || body.view.accountBalanceIntervals.isSome ||
      body.view.startingAccountBalanceIntervals.isSome then
    throw (.invalidInput "Contextual transaction fee resolution is not yet supported")
  let required := body.view.referenceInputs.map InputSet.references |>.getD []
  let supplied := values.map UTxO.reference
  unless supplied.length == required.length && required.all supplied.contains do
    throw (.invalidInput "Resolved reference inputs must exactly match the transaction")
  EIO.ofExcept (utxos values)

-- DEFINITIONS ----------------------------------------------------------------

/-- Native CBOR byte width of an unsigned lovelace amount. -/
def coinSize (value : Lovelace) : EIO Error UInt64 := scalar 0 (node ByteArray.empty value.value.toUInt64)

/-- Native serialized output size, including datum and reference script. -/
def outputSize (output : Output) : EIO Error UInt64 := scalar 1 (node output.toCbor)

/-- Script bytes charged by native reference-script pricing: native-script CBOR
or raw Plutus bytes, without the outer Script language wrapper. -/
def scriptSize (script : Script) : EIO Error UInt64 := scalar 2 (node script.toCbor)

/-- Native full transaction serialization size. Fee sizing excludes the isValid
flag and can therefore differ from this full-frame size. -/
def transactionSize (transaction : Transaction) : EIO Error UInt64 := scalar 3 (node transaction.toCbor)

/-- Native fixed-point minimum output lovelace for an explicit per-byte price.
Rejects any price whose maximum possible intermediate product could exceed UInt64;
this conservative guard protects the pinned native unchecked multiplication. -/
def minimumAda (output : Output) (coinsPerUtxoByte : UInt64) : EIO Error Lovelace :=
  coin 4 (node output.toCbor coinsPerUtxoByte)

/-- Native linear fee for the actual body/witnesses/auxiliary payload, excluding
script charges. Coefficient is lovelace per byte; constant is lovelace. Missing
future witnesses are not estimated. Native checked overflow returns an error. -/
def linear (transaction : Transaction) (constant coefficient : UInt64) : EIO Error Lovelace :=
  coin 5 (.node constant coefficient transaction.toCbor ByteArray.empty "" [])

/-- Price each distinct resolved reference UTxO using native default tiers
(25,600 bytes and multiplier 6/5). Different UTxOs with identical scripts each
contribute their bytes. Duplicate references are rejected. -/
def referenceScriptsWithPrice (resolved : List UTxO) (price : NonnegativeRational) : EIO Error Lovelace := do
  coin 6 (node (← price.toCbor) 0 [← EIO.ofExcept (utxos resolved)])

/-- Native reference-script charge using the full parameter snapshot. A zero
stride or absent multiplier selects the native default for that component. -/
def referenceScripts (resolved : List UTxO) (parameters : ProtocolParameters) : EIO Error Lovelace := do
  coin 7 (node ByteArray.empty 0 [← EIO.ofExcept (utxos resolved), Internal.protocolParametersFields parameters])

/-- Execution-budget and reference-script charges using native default tiers.
Declared budgets are priced, not evaluated. Resolution must exactly cover this
transaction's reference inputs; contextual bodies are rejected until supported. -/
def scripts (transaction : Transaction) (resolved : List UTxO)
    (prices : ExUnitPrices) (referencePrice : NonnegativeRational) : EIO Error Lovelace := do
  let refs ← references transaction resolved
  coin 8 (.node 0 0 transaction.toCbor (← prices.toCbor) "" [refs, node (← referencePrice.toCbor)])

/-- Native total minimum fee for the current serialized transaction and declared
budgets. Requires exact, unique reference-input resolution. No missing-witness
estimate or balancing is performed; recompute after any transaction change. -/
def minimum (transaction : Transaction) (resolved : List UTxO)
    (parameters : ProtocolParameters) : EIO Error Lovelace := do
  let refs ← references transaction resolved
  coin 9 (node transaction.toCbor 0 [refs, Internal.protocolParametersFields parameters])

/-- Sum native declared redeemer budgets, rejecting UInt64 overflow before the
pinned unchecked aggregate helper runs. This does not execute the scripts. -/
def totalExUnits (redeemers : Redeemers) : EIO Error ExUnits := do
  let .node _ _ _ _ _ [.node _ memory _ _ _ _, .node _ steps _ _ _ _] ←
    (Internal.fee 10 (node redeemers.toCbor)).adapt (.native "Fee.totalExUnits")
    | throw (.invalidInput "Invalid native execution-unit total")
  return ⟨memory, steps⟩
end Cometa.Fee
