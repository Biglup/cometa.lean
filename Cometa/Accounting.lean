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
import Cometa.ProtocolParameters
import Cometa.UTxO
import Cometa.Internal.Accounting

/-! Native top-level, subtransaction and batch accounting, checked against a pure
model of copied observations. No balancing mutation or ledger acceptance follows.
Pool deposits assume pools are not already registered on chain. -/
namespace Cometa.Accounting

-- OBSERVATIONS AND PURE MODEL ------------------------------------------------

/-- Native implicit coin totals for one body, in lovelace. -/
structure ImplicitCoin where
  /-- Reward withdrawals counted as consumed coin. -/
  withdrawals : UInt64
  /-- Certificate/proposal deposits counted as produced coin. -/
  deposits : UInt64
  /-- Stake/DRep deposit refunds counted as consumed coin; retirement refunds are excluded. -/
  refunds : UInt64
  deriving BEq

/-- Explicit body values and native implicit-coin observations for one level. -/
structure Breakdown where
  /-- Sum of resolved spending inputs only; excludes collateral and references. -/
  inputValue : Value
  /-- Sum of ordinary outputs only; excludes collateral return. -/
  outputValue : Value
  /-- Signed mint/burn quantities, with no ada. -/
  mintValue : Value
  /-- Native deposit/refund/withdrawal observations. -/
  implicitCoin : ImplicitCoin
  /-- Declared fee; zero for a subtransaction. -/
  fee : Nat
  /-- Treasury donation, excluding current treasury value. -/
  donation : Nat
  /-- Sum of direct reward-account deposits. -/
  directDeposits : Nat

/-- Pure consumed-minus-produced model. A positive quantity is surplus; a negative
quantity is deficit. Deposit observations do not certify registration state. -/
def Breakdown.imbalance (value : Breakdown) : Value :=
  (value.inputValue + value.mintValue + Value.lovelace
    (value.implicitCoin.withdrawals.toNat + value.implicitCoin.refunds.toNat)).difference
  (value.outputValue + Value.lovelace (value.implicitCoin.deposits.toNat + value.fee + value.donation + value.directDeposits))

/-- Equality of every normalized signed asset quantity. -/
def Agrees (observed expected : Value) : Prop := (observed.difference expected).toList = []

instance (observed expected : Value) : Decidable (Agrees observed expected) := inferInstanceAs (Decidable (_ = _))

/-- Native imbalance checked against the copied body and implicit-coin model. -/
structure LevelResult where
  private mk ::
  /-- Copied explicit values and native implicit totals. -/
  breakdown : Breakdown
  /-- Native signed consumed-minus-produced result. -/
  imbalance : Value
  /-- Proof of model agreement, not correctness of native implicit accounting. -/
  agrees : Agrees imbalance breakdown.imbalance

/-- Validate an explicit native observation against a body breakdown. -/
def checkLevel (breakdown : Breakdown) (observed : Value) : Except Error LevelResult :=
  if h : Agrees observed breakdown.imbalance then .ok ⟨breakdown, observed, h⟩
  else .error (.invalidInput "Native level imbalance disagrees with the copied accounting model")

/-- Successful level validation proves quantity agreement. -/
theorem checkLevel_sound (breakdown : Breakdown) (observed : Value)
    (success : (checkLevel breakdown observed).isOk = true) : Agrees observed breakdown.imbalance := by
  unfold checkLevel at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Whole-batch model: all level imbalances plus duplicate pool-deposit credit. -/
def batchModel (top : LevelResult) (subs : List LevelResult) (poolCredit : Nat) : Value :=
  subs.foldl (fun total result => total + result.imbalance) top.imbalance + Value.lovelace poolCredit

/-- Checked whole-batch observations. The pool credit deduplicates registrations
across bodies, not against preexisting chain state. -/
structure BatchResult where
  private mk ::
  /-- Top-level body accounting, ignoring subtransactions. -/
  topLevel : LevelResult
  /-- Subtransaction results in original ordered-set order. -/
  subTransactions : List LevelResult
  /-- Deposits counted by individual bodies but charged only once across the batch. -/
  repeatedPoolDepositCredit : Nat
  /-- Native whole-batch signed imbalance. -/
  imbalance : Value
  /-- Native whole-batch zero-value predicate, not ledger validity. -/
  balanced : Bool
  /-- Proof that the native batch result matches the stated level/credit model. -/
  agrees : Agrees imbalance (batchModel topLevel subTransactions repeatedPoolDepositCredit)
  /-- Proof that the native balance predicate agrees with the copied imbalance. -/
  balanceAgrees : balanced = imbalance.isZero

/-- Validate explicit batch observations without executing native code. -/
def checkBatch (top : LevelResult) (subs : List LevelResult) (credit : Nat)
    (observed : Value) (balanced : Bool) : Except Error BatchResult :=
  if h : Agrees observed (batchModel top subs credit) then
    if z : balanced = observed.isZero then .ok ⟨top, subs, credit, observed, balanced, h, z⟩
    else .error (.invalidInput "Native balance predicate disagrees with observed imbalance")
  else .error (.invalidInput "Native batch imbalance disagrees with level and pool-deposit observations")

-- NATIVE TRANSPORT AND SAFETY -------------------------------------------------

private def node (bytes : ByteArray := ByteArray.empty) (number : UInt64 := 0)
    (children : List Internal.Component := []) : Internal.Component :=
  .node 0 number bytes ByteArray.empty "" children
private def fields (bytes : ByteArray) (resolved : List UTxO) (parameters : ProtocolParameters) : Internal.Component :=
  node bytes 0 [Internal.protocolParametersFields parameters,
    node ByteArray.empty 0 (resolved.map fun item => node item.toCbor), node]
private def call (mode : UInt8) (bytes : ByteArray) (resolved : List UTxO) (parameters : ProtocolParameters) :
    EIO Error Internal.Component :=
  (Internal.accounting mode (fields bytes resolved parameters)).adapt (.native "Accounting.inspect")
private def readImplicit : Internal.Component → EIO Error ImplicitCoin
  | .node _ _ _ _ _ [.node _ w _ _ _ _, .node _ d _ _ _ _, .node _ r _ _ _ _] => pure ⟨w, d, r⟩
  | _ => throw (.invalidInput "Invalid native implicit-coin snapshot")
private def readSigned : Internal.Component → EIO Error Value
  | .node _ _ _ _ coin [assets] => do
    let some signed := coin.toInt? | throw (.invalidInput "Invalid native signed coin")
    if signed < -9223372036854775808 || signed > 9223372036854775807 then
      throw (.invalidInput "Native signed coin exceeds Int64")
    return (← EIO.ofExcept (Value.ofNative assets)) + Value.lovelace signed
  | _ => throw (.invalidInput "Invalid native signed value snapshot")
private def absolute (value : Value) : Value := Value.ofList (value.toList.map fun (asset, amount) => (asset, amount.natAbs))
private def magnitude (value : Breakdown) : Value :=
  absolute value.inputValue + absolute value.outputValue + absolute value.mintValue + Value.lovelace
    (value.implicitCoin.withdrawals.toNat + value.implicitCoin.refunds.toNat + 2 * value.implicitCoin.deposits.toNat +
      value.fee + value.donation + value.directDeposits)

/-- Conservative per-asset sum-of-absolute-terms guard for rc.7's unchecked signed
value arithmetic. Deposits are counted twice to cover whole-batch pool credit.
This may reject extreme cancelling values that would have a representable result. -/
def checkArithmetic (levels : List Breakdown) : Except Error Unit := do
  let total := levels.foldl (fun total level => total + magnitude level) Value.zero
  unless total.toList.all (fun item => item.2 ≤ 9223372036854775807) do
    throw (.invalidInput "Native accounting aggregate magnitude exceeds safe Int64 bound")

private def resolvedValue (inputs : InputSet) (resolved : List UTxO) : Except Error Value := do
  unless (resolved.map UTxO.reference).Nodup do throw (.invalidInput "Duplicate accounting input resolution")
  let mut total := Value.zero
  for reference in inputs.references do
    let some item := resolved.find? (fun item => item.reference == reference)
      | throw (.invalidInput "Missing accounting spending input")
    total := total + item.output.value.val
  return total
private def outputValue (outputs : Array Output) : Value :=
  outputs.foldl (fun value output => value + output.value.val) Value.zero

-- PUBLIC NATIVE OPERATIONS ---------------------------------------------------

/-- Native top-level withdrawals/deposits/refunds, with checked UInt64 aggregation.
Pool deposits are charged once per pool in this body, assuming unknown/new pools.
Pool retirement does not refund its deposit in this transaction. -/
def implicitCoin (transaction : Transaction) (parameters : ProtocolParameters) : EIO Error ImplicitCoin := do
  readImplicit (← call 0 transaction.toCbor [] parameters)

/-- Native subtransaction implicit coin, using the same per-body assumptions. -/
def subTransactionImplicitCoin (transaction : SubTransaction) (parameters : ProtocolParameters) : EIO Error ImplicitCoin := do
  readImplicit (← call 1 transaction.toCbor [] parameters)

private def topBreakdown (transaction : Transaction) (resolved : List UTxO) (parameters : ProtocolParameters) : EIO Error Breakdown := do
  let body ← transaction.body
  let inputValue ← EIO.ofExcept (resolvedValue body.view.inputs resolved)
  let implicit ← implicitCoin transaction parameters
  return ⟨inputValue, outputValue body.view.outputs, body.view.mint.getD Value.zero, implicit,
    body.view.fee.value, (body.view.donation.map Lovelace.value).getD 0,
    (body.view.directDeposits.map DirectDeposits.totalLovelace).getD 0⟩
private def subBreakdown (transaction : SubTransaction) (resolved : List UTxO) (parameters : ProtocolParameters) : EIO Error Breakdown := do
  let config := transaction.body.view
  let inputValue ← EIO.ofExcept (resolvedValue config.inputs resolved)
  let implicit ← subTransactionImplicitCoin transaction parameters
  return ⟨inputValue, outputValue config.outputs, config.mint.getD Value.zero, implicit, 0,
    (config.donation.map Lovelace.value).getD 0, (config.directDeposits.map DirectDeposits.totalLovelace).getD 0⟩
private def level (mode : UInt8) (bytes : ByteArray) (resolved : List UTxO) (parameters : ProtocolParameters)
    (breakdown : Breakdown) : EIO Error LevelResult := do
  let observed ← readSigned (← call mode bytes resolved parameters)
  EIO.ofExcept (checkLevel breakdown observed)

/-- Native accounting of the enclosing body only, explicitly ignoring any subs.
Resolved inputs must be unique and include every spending input; extras are allowed.
Reference/collateral inputs and collateral return do not enter ordinary conservation. -/
def topLevel (transaction : Transaction) (resolved : List UTxO) (parameters : ProtocolParameters) : EIO Error LevelResult := do
  let breakdown ← topBreakdown transaction resolved parameters
  let _ ← EIO.ofExcept (checkArithmetic [breakdown])
  level 2 transaction.toCbor resolved parameters breakdown

/-- Native accounting of one subtransaction, with no fee. It can be individually
unbalanced while the enclosing batch conserves value. -/
def subTransaction (transaction : SubTransaction) (resolved : List UTxO) (parameters : ProtocolParameters) : EIO Error LevelResult := do
  let breakdown ← subBreakdown transaction resolved parameters
  let _ ← EIO.ofExcept (checkArithmetic [breakdown])
  level 3 transaction.toCbor resolved parameters breakdown

private def poolKeys (certificates : Option Certificates) : List (Hash 28) :=
  ((certificates.map Certificates.values).getD []).filterMap fun certificate =>
    match certificate.view with | some (.poolRegistration params) => some params.view.operatorKeyHash | _ => none

/-- Native whole-batch accounting and actual native balance predicate, checked
against all level observations and once-per-pool deposit charging across bodies.
Requires unique resolution of every spending input at every level. Pool state is
not supplied: already-registered on-chain pools are still charged a deposit.
Balances, guards, signatures, fees, minimum ada and ledger acceptance remain separate. -/
def batch (transaction : Transaction) (resolved : List UTxO) (parameters : ProtocolParameters) : EIO Error BatchResult := do
  let body ← transaction.body
  let subs := (body.view.subTransactions.map SubTransactions.transactions).getD []
  let top ← topBreakdown transaction resolved parameters
  let subModels ← subs.mapM fun sub => subBreakdown sub resolved parameters
  let _ ← EIO.ofExcept (checkArithmetic (top :: subModels))
  let top ← level 2 transaction.toCbor resolved parameters top
  let subResults ← (subs.zip subModels).mapM fun (sub, model) => level 3 sub.toCbor resolved parameters model
  let keys := (poolKeys body.view.certificates).eraseDups ::
    subs.map (fun sub => (poolKeys sub.body.view.certificates).eraseDups)
  let credit := (keys.flatten.length - keys.flatten.eraseDups.length) * parameters.view.poolDeposit.toNat
  let observed ← readSigned (← call 4 transaction.toCbor resolved parameters)
  let .node _ flag _ _ _ _ ← call 5 transaction.toCbor resolved parameters
  EIO.ofExcept (checkBatch top subResults credit observed (flag != 0))

end Cometa.Accounting
