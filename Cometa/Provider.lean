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

import Cometa.Evaluation
import Cometa.ProtocolParameters
import Cometa.Internal.Provider

/-! Replaceable provider queries and explicit transaction lifecycle operations.
Checked observations do not establish chain truth, completeness or atomicity.
Adapters invoke actual scoped native providers; no hosted backend is inferred. -/
namespace Cometa
namespace Provider

-- QUERY VALIDATION -----------------------------------------------------------

/-- Constraints on a returned UTxO query; ordering is backend-defined. -/
inductive UTxOQuery where
  /-- Exact address, optionally restricted to a strictly positive asset quantity. -/
  | address (address : Address) (asset : Option AssetId := none)
  /-- Partial resolution of these requested references; no unrelated entries. -/
  | inputs (inputs : InputSet)

/-- Whether one copied UTxO satisfies its query's local identity/quantity constraints. -/
def UTxOQuery.matches : UTxOQuery → UTxO → Bool
  | .address destination asset, item => item.output.address.toBytes == destination.toBytes &&
      asset.all (fun value => item.output.value.val.quantity value > 0)
  | .inputs requested, item => requested.references.contains item.reference

/-- Unique references and every returned item matches the query. This does not
assert that an address query returned every on-chain UTxO. -/
def UTxOsValid (query : UTxOQuery) (items : List UTxO) : Prop :=
  (items.map UTxO.reference).Nodup ∧ ∀ item ∈ items, query.matches item = true

instance (query : UTxOQuery) (items : List UTxO) : Decidable (UTxOsValid query items) :=
  inferInstanceAs (Decidable (_ ∧ ∀ item ∈ items, _))

/-- Provider observations checked against one immutable query. -/
structure UTxOResult (query : UTxOQuery) where
  private mk ::
  /-- Returned snapshots, preserving backend order. -/
  items : List UTxO
  /-- Proof of local identity/quantity constraints only. -/
  valid : UTxOsValid query items

/-- Validate uniqueness and query association without invoking a backend. -/
def checkUTxOs (query : UTxOQuery) (items : List UTxO) : Except Error (UTxOResult query) :=
  if h : UTxOsValid query items then .ok ⟨items, h⟩
  else .error (.invalidInput "Provider returned duplicate or unrelated UTxOs")

/-- Successful validation proves the stated relation on copied outputs. -/
theorem checkUTxOs_sound (query : UTxOQuery) (items : List UTxO)
    (success : (checkUTxOs query items).isOk = true) : UTxOsValid query items := by
  unfold checkUTxOs at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Unresolved references in original request order; absence is distinct from failure. -/
def UTxOResult.missing {inputs : InputSet} (result : UTxOResult (.inputs inputs)) : List OutputReference :=
  inputs.references.filter fun reference => !(result.items.map UTxO.reference).contains reference

end Provider

-- REPLACEABLE PROVIDER -------------------------------------------------------

/-- Application-supplied backend. Absent callbacks are unsupported capabilities;
empty successful queries and optional lookup absence are separate results. Query
callbacks must assemble complete responses themselves if their service paginates.
No atomic snapshot, freshness, retry, polling or cancellation is implied. -/
structure Provider where
  /-- Descriptive public label, not a credential or endpoint secret. -/
  name : String := "Lean provider"
  /-- Caller-asserted network magic; distinct from the address network discriminator. -/
  networkMagic : UInt32
  /-- Full protocol snapshot, with freshness owned by the backend. -/
  getParametersRaw : Option (Unit → EIO Error ProtocolParameters) := none
  /-- Untrusted address query result; successful empty lists are allowed. -/
  getUnspentOutputsRaw : Option (Address → EIO Error (List UTxO)) := none
  /-- Available rewards in lovelace, including legitimate zero. -/
  getRewardsRaw : Option (RewardAccount → EIO Error Lovelace) := none
  /-- Untrusted address/asset query result. -/
  getUnspentOutputsWithAssetRaw : Option (Address → AssetId → EIO Error (List UTxO)) := none
  /-- Optional observed NFT location; no global uniqueness assertion is implied. -/
  getUnspentOutputByNftRaw : Option (AssetId → EIO Error (Option UTxO)) := none
  /-- Partial resolution; missing entries are reported by the checked operation. -/
  resolveUnspentOutputsRaw : Option (InputSet → EIO Error (List UTxO)) := none
  /-- Optional exact datum encoding for a requested hash. -/
  resolveDatumRaw : Option (Hash 32 → EIO Error (Option EncodedPlutusData)) := none
  /-- Confirmation within an explicit millisecond timeout; false means unconfirmed.
  Honoring the deadline is the backend's responsibility; this is not a finality proof. -/
  confirmTransactionRaw : Option (TransactionId → UInt64 → EIO Error Bool) := none
  /-- Explicit submission effect. Failure may occur after network acceptance; no retry is automatic. -/
  submitTransactionRaw : Option (Transaction → EIO Error TransactionId) := none
  /-- Untrusted budgets. Explicit evaluation context travels with the request. -/
  evaluateRaw : Option (Evaluation.Request → EIO Error Redeemers) := none

namespace Provider

-- CHECKED OPERATIONS ---------------------------------------------------------

private def required (operation : String) (capability : Option α) : EIO Error α :=
  match capability with | some callback => pure callback | none => throw (.unsupported operation)
private def paymentAddress (address : Address) : EIO Error Unit :=
  unless address.isPayment do throw (.invalidInput "UTxO query requires a payment address")

/-- Fetch one complete native parameter snapshot. No era/freshness inference is made. -/
def getParameters (provider : Provider) : EIO Error ProtocolParameters := do
  (← required "Provider.getParameters" provider.getParametersRaw) ()

/-- Check unique returned references and exact destination; an empty result is valid. -/
def getUnspentOutputs (provider : Provider) (address : Address) : EIO Error (UTxOResult (.address address)) := do
  paymentAddress address
  let values ← (← required "Provider.getUnspentOutputs" provider.getUnspentOutputsRaw) address
  EIO.ofExcept (checkUTxOs (.address address) values)

/-- Query available reward lovelace without conflating zero with unsupported/failure. -/
def getRewards (provider : Provider) (account : RewardAccount) : EIO Error Lovelace := do
  (← required "Provider.getRewards" provider.getRewardsRaw) account

/-- Check destination, unique references and positive quantities of the requested asset. -/
def getUnspentOutputsWithAsset (provider : Provider) (address : Address) (asset : AssetId) :
    EIO Error (UTxOResult (.address address (some asset))) := do
  paymentAddress address
  let values ← (← required "Provider.getUnspentOutputsWithAsset" provider.getUnspentOutputsWithAssetRaw) address asset
  EIO.ofExcept (checkUTxOs (.address address (some asset)) values)

/-- Locate an optional native NFT output and require exactly one unit in that output.
Ada is rejected. This does not prove uniqueness across the chain. -/
def getUnspentOutputByNft (provider : Provider) (asset : AssetId) : EIO Error (Option UTxO) := do
  if asset == .ada then throw (.invalidInput "NFT lookup requires a native asset")
  let value ← (← required "Provider.getUnspentOutputByNft" provider.getUnspentOutputByNftRaw) asset
  if let some item := value then
    unless item.output.value.val.quantity asset == 1 do throw (.invalidInput "Provider NFT result must contain exactly one unit")
  return value

/-- Resolve a unique requested set, rejecting duplicates/extraneous entries while
retaining partial absence through `UTxOResult.missing`. Backend order is preserved. -/
def resolveUnspentOutputs (provider : Provider) (inputs : InputSet) : EIO Error (UTxOResult (.inputs inputs)) := do
  let values ← (← required "Provider.resolveUnspentOutputs" provider.resolveUnspentOutputsRaw) inputs
  EIO.ofExcept (checkUTxOs (.inputs inputs) values)

/-- Require complete input resolution. No fallback queries or retry is performed. -/
def resolveAll (provider : Provider) (inputs : InputSet) : EIO Error (UTxOResult (.inputs inputs)) := do
  let result ← provider.resolveUnspentOutputs inputs
  unless result.missing.isEmpty do throw (.invalidInput "Provider could not resolve every requested input")
  return result

/-- Resolve an optional datum and verify the native hash of its exact encoding. -/
def resolveDatum (provider : Provider) (hash : Hash 32) : EIO Error (Option EncodedPlutusData) := do
  let value ← (← required "Provider.resolveDatum" provider.resolveDatumRaw) hash
  if let some data := value then
    unless data.hash == hash do throw (.invalidInput "Provider returned a datum with the wrong hash")
  return value

/-- Explicit confirmation call with a caller timeout in milliseconds. The backend
owns waiting/deadline semantics; false is not failure and true is not a finality proof. -/
def confirmTransaction (provider : Provider) (id : TransactionId) (timeoutMs : UInt64) : EIO Error Bool := do
  (← required "Provider.confirmTransaction" provider.confirmTransactionRaw) id timeoutMs

/-- Submit only when explicitly called, then check the reported ID against the
submitted body. An ID mismatch/failure can follow acceptance; never blindly retry.
This operation does not check balance, signatures or ledger validity beforehand. -/
def submitTransaction (provider : Provider) (transaction : Transaction) : EIO Error TransactionId := do
  let result ← (← required "Provider.submitTransaction" provider.submitTransactionRaw) transaction
  unless result == transaction.id do throw (.invalidInput "Provider submission returned a different transaction ID; acceptance is unknown")
  return result

/-- Expose provider evaluation through the common evaluator contract. Use its
`evaluate` method for input preflight and proof-bearing budget validation. -/
def asEvaluator (provider : Provider) : TxEvaluator := ⟨fun request => do
  (← required "Provider.evaluate" provider.evaluateRaw) request⟩

-- COPIED NATIVE TRANSPORT -----------------------------------------------------

private def field (kind : UInt64 := 0) (bytes : ByteArray := ByteArray.empty)
    (number : UInt64 := 0) (children : List Internal.Component := []) : Internal.Component :=
  .node kind number bytes ByteArray.empty "" children
private def readBytes : Internal.Component → ByteArray | .node _ _ bytes _ _ _ => bytes
private def readNumber : Internal.Component → UInt64 | .node _ number _ _ _ _ => number
private def assetFields : AssetId → Internal.Component
  | .ada => field
  | .native policy name => .node 1 0 policy.bytes name.bytes "" []
private def readAsset : Internal.Component → EIO Error AssetId
  | .node 0 _ _ _ _ _ => pure .ada
  | .node 1 _ policy name _ _ => do
    return .native (← EIO.ofExcept (PolicyId.ofBytes policy)) (← EIO.ofExcept (AssetName.ofBytes name))
  | _ => throw (.invalidInput "Invalid native provider asset snapshot")
private def child : Internal.Component → EIO Error Internal.Component
  | .node _ _ _ _ _ [item] => pure item
  | _ => throw (.invalidInput "Invalid native provider child snapshot")
private def utxoFields (items : List UTxO) : Internal.Component := field 0 ByteArray.empty 0 (items.map fun item => field 0 item.toCbor)
private def readUTxOs : Internal.Component → EIO Error (List UTxO)
  | .node _ _ _ _ _ items => items.mapM fun item => UTxO.ofCbor (readBytes item)
private def optionalFields (bytes : Option ByteArray) : Internal.Component :=
  match bytes with | none => field | some value => field 1 value
private def readOptional (parse : ByteArray → EIO Error α) : Internal.Component → EIO Error (Option α)
  | .node 0 _ _ _ _ _ => pure none
  | .node 1 _ bytes _ _ _ => some <$> parse bytes
  | _ => throw (.invalidInput "Invalid native optional provider result")
private def call (provider : Provider) (request : Internal.Component)
    (callback : Internal.Component → EIO Error Internal.Component) : EIO Error Internal.Component :=
  Internal.providerCall provider.networkMagic provider.name request callback

/-- Adapt every supplied capability through an actual scoped `cardano_provider_t`.
Native arguments are copied back into Lean and results cross native constructors/
getters before returning. Optional lookup absence uses success with a null native
output; domain errors survive unchanged. Raw callbacks remain untrusted; call the
checked operations above for validation. Outer transaction/set framing may normalize.
Evaluation's additional protocol/target/slot context is captured per call because
C carries only transaction and UTxOs. Calls are synchronous/reentrant on the caller
thread; no handle escapes, and there is no asynchronous cancellation hook. Names
must fit the native 255-byte UTF-8 buffer with no NUL. No service is contacted by
construction; only the original callbacks supply effects. -/
def throughNative (provider : Provider) : EIO Error Provider := do
  if provider.name.toUTF8.size > 255 || provider.name.contains (Char.ofNat 0) then
    throw (.invalidInput "Provider name must fit 255 UTF-8 bytes without NUL")
  let .node _ magic _ _ name _ ← call provider (field)
    (fun _ => throw (.invalidInput "Unexpected native metadata callback"))
  unless magic == provider.networkMagic.toUInt64 && name == provider.name do
    throw (.invalidInput "Native provider metadata changed")
  return { provider with
    getParametersRaw := provider.getParametersRaw.map fun callback _ => do
      let result ← call provider (field 1) fun _ => Internal.protocolParametersFields <$> callback ()
      Internal.protocolParametersFromFields result
    getUnspentOutputsRaw := provider.getUnspentOutputsRaw.map fun callback address => do
      let result ← call provider (field 2 address.toBytes) fun request => do
        utxoFields <$> callback (← Address.ofBytes (readBytes request))
      readUTxOs result
    getRewardsRaw := provider.getRewardsRaw.map fun callback account => do
      let result ← call provider (field 3 account.toBytes) fun request => do
        let amount ← callback (← RewardAccount.ofBytes (readBytes request))
        return field 0 ByteArray.empty amount.value.toUInt64
      EIO.ofExcept (Lovelace.ofNat (readNumber result).toNat)
    getUnspentOutputsWithAssetRaw := provider.getUnspentOutputsWithAssetRaw.map fun callback address asset => do
      let result ← call provider (field 4 address.toBytes 0 [assetFields asset]) fun request => do
        utxoFields <$> callback (← Address.ofBytes (readBytes request)) (← readAsset (← child request))
      readUTxOs result
    getUnspentOutputByNftRaw := provider.getUnspentOutputByNftRaw.map fun callback asset => do
      let result ← call provider (field 5 ByteArray.empty 0 [assetFields asset]) fun request => do
        let value ← callback (← readAsset (← child request))
        return optionalFields (value.map UTxO.toCbor)
      readOptional UTxO.ofCbor result
    resolveUnspentOutputsRaw := provider.resolveUnspentOutputsRaw.map fun callback inputs => do
      let result ← call provider (field 6 inputs.toCbor) fun request => do
        utxoFields <$> callback (← InputSet.ofCbor (readBytes request))
      readUTxOs result
    resolveDatumRaw := provider.resolveDatumRaw.map fun callback hash => do
      let result ← call provider (field 7 hash.bytes) fun request => do
        let value ← callback (← EIO.ofExcept (Hash.ofBytes (readBytes request)))
        return optionalFields (value.map EncodedPlutusData.toCbor)
      readOptional EncodedPlutusData.ofCbor result
    confirmTransactionRaw := provider.confirmTransactionRaw.map fun callback id timeout => do
      let result ← call provider (field 8 id.bytes timeout) fun request => do
        let confirmed ← callback (← EIO.ofExcept (TransactionId.ofBytes (readBytes request))) (readNumber request)
        return field 0 ByteArray.empty (if confirmed then 1 else 0)
      return readNumber result != 0
    submitTransactionRaw := provider.submitTransactionRaw.map fun callback transaction => do
      let result ← call provider (field 9 transaction.toCbor) fun request => do
        let id ← callback (← Transaction.ofCbor (readBytes request))
        return field 0 id.bytes
      EIO.ofExcept (TransactionId.ofBytes (readBytes result))
    evaluateRaw := provider.evaluateRaw.map fun callback original => do
      let result ← call provider (field 10 original.transaction.toCbor 0 [utxoFields original.resolvedInputs]) fun request => do
        let transaction ← Transaction.ofCbor (readBytes request)
        let resolvedInputs ← readUTxOs (← child request)
        let result ← callback { original with transaction, resolvedInputs }
        return field 0 result.toCbor
      Redeemers.ofCbor (readBytes result) }

-- FACTORY ADAPTER ------------------------------------------------------------

/-- Internal copied transport adapter for an owned native factory instance.
The ten capability bits map to the operations in `cometa_provider_plugin.h`.
Callers should use `NativeProvider.withFactory` to manage the owner lifetime. -/
def ofNativeTransport (networkMagic : UInt32) (name : String) (capabilities : UInt64)
    (invoke : Internal.Component → EIO Error Internal.Component) : Provider :=
  let supported {α : Type} (bit : Nat) (callback : α) : Option α :=
    if capabilities.toNat / 2^bit % 2 == 1 then some callback else none
  { name, networkMagic
    getParametersRaw := supported 0 fun _ => do
      Internal.protocolParametersFromFields (← invoke (field 1))
    getUnspentOutputsRaw := supported 1 fun address => do
      readUTxOs (← invoke (field 2 address.toBytes))
    getRewardsRaw := supported 2 fun account => do
      EIO.ofExcept (Lovelace.ofNat (readNumber (← invoke (field 3 account.toBytes))).toNat)
    getUnspentOutputsWithAssetRaw := supported 3 fun address asset => do
      readUTxOs (← invoke (field 4 address.toBytes 0 [assetFields asset]))
    getUnspentOutputByNftRaw := supported 4 fun asset => do
      readOptional UTxO.ofCbor (← invoke (field 5 ByteArray.empty 0 [assetFields asset]))
    resolveUnspentOutputsRaw := supported 5 fun inputs => do
      readUTxOs (← invoke (field 6 inputs.toCbor))
    resolveDatumRaw := supported 6 fun hash => do
      readOptional EncodedPlutusData.ofCbor (← invoke (field 7 hash.bytes))
    confirmTransactionRaw := supported 7 fun id timeout => do
      return readNumber (← invoke (field 8 id.bytes timeout)) != 0
    submitTransactionRaw := supported 8 fun tx => do
      EIO.ofExcept (TransactionId.ofBytes (readBytes (← invoke (field 9 tx.toCbor))))
    evaluateRaw := supported 9 fun request => do
      -- The generic native ABI has no target/slot/protocol context. A native
      -- provider returns only top-level budgets; never relabel those as a sublevel.
      unless request.target == .topLevel do
        throw (.unsupported "Native provider subtransaction evaluation")
      Redeemers.ofCbor (readBytes (← invoke (field 10 request.transaction.toCbor 0
        [utxoFields request.resolvedInputs]))) }

end Provider
end Cometa
