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

import Cometa.Fee
import Cometa.Internal.CoinSelection

/-! Injectable coin selection with actual native factories, scoped native callback
adaptation, and checked local conservation. Selection does not calculate fees,
balance a transaction, validate input availability, or choose a network provider. -/
namespace Cometa
namespace CoinSelection

-- TYPES ----------------------------------------------------------------------

/-- Complete offline selection context. Available includes every preselected input. -/
structure Request where
  /-- Unique complete pool, including preselected entries with identical outputs. -/
  available : List UTxO
  /-- Inputs that must remain in the final selection. -/
  preselected : List UTxO := []
  /-- Authoritative nonnegative multi-asset amount to cover, including any explicit fee. -/
  target : Value
  /-- Payment destination for every change output. -/
  changeAddress : Address
  /-- Explicit protocol context; no network/default values are fetched. -/
  parameters : ProtocolParameters
  /-- Optional distribution hints; their sum does not replace the target. -/
  outputsToCover : Option (List Output) := none
  /-- Optional postcondition on selected input count; no implicit strategy retry. -/
  maxInputs : Option Nat := none
  /-- Optional postcondition on change count; no silent change dropping. -/
  maxChangeOutputs : Option Nat := none

/-- Untrusted selector observation, available for inspection and validator tests. -/
structure Result where
  /-- Selected input snapshots, including every preselected entry. -/
  selected : List UTxO
  /-- Unselected remainder of the original pool. -/
  remaining : List UTxO
  /-- Locally balanced change outputs. -/
  change : List Output

/-- Exact arbitrary-precision sum of output values. -/
def totalOutputs (outputs : List Output) : Value :=
  outputs.foldl (fun value output => value + output.value.val) Value.zero

/-- Exact arbitrary-precision sum of resolved inputs. -/
def totalInputs (inputs : List UTxO) : Value := totalOutputs (inputs.map UTxO.output)

/-- Identity includes resolved output content, preventing a backend from changing amounts. -/
def identity (utxo : UTxO) : OutputReference × ByteArray := (utxo.reference, utxo.output.toCbor)

/-- Pure relation: complete pool partition, unique references, retained preselection,
nonempty selection, exact normalized asset conservation, requested change address
and caller count bounds. No claim about native algorithm optimality is made. -/
def ModelValid (request : Request) (result : Result) : Prop :=
  ((result.selected ++ result.remaining).map UTxO.reference).Nodup ∧
  ((result.selected ++ result.remaining).map identity).Perm (request.available.map identity) ∧
  (∀ item ∈ request.preselected, identity item ∈ result.selected.map identity) ∧
  result.selected ≠ [] ∧
  ((totalInputs result.selected).difference (request.target + totalOutputs result.change)).toList = [] ∧
  (∀ output ∈ result.change, output.address.toBytes = request.changeAddress.toBytes) ∧
  request.maxInputs.all (fun limit => result.selected.length ≤ limit) = true ∧
  request.maxChangeOutputs.all (fun limit => result.change.length ≤ limit) = true

instance (request : Request) (result : Result) : Decidable (ModelValid request result) :=
  inferInstanceAs (Decidable (_ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _ ∧ _))

/-- Native cost observations, copied before their native parents are released. -/
structure ChangeCost where
  /-- Native minimum output lovelace for the supplied protocol price. -/
  minimumAda : Nat
  /-- Length of the native value encoding, excluding address/datum/script. -/
  valueBytes : Nat

/-- Every cost observation corresponds to one change output and fits its limits.
A zero native maxValueSize disables that limit, matching the pinned selectors. -/
def CostsValid (request : Request) (result : Result) (costs : List ChangeCost) : Prop :=
  costs.length = result.change.length ∧
  ∀ pair ∈ result.change.zip costs,
    pair.2.minimumAda ≤ (pair.1.value.val.quantity .ada).toNat ∧
    (request.parameters.view.maxValueSize = 0 ∨ pair.2.valueBytes ≤ request.parameters.view.maxValueSize.toNat)

instance (request : Request) (result : Result) (costs : List ChangeCost) :
    Decidable (CostsValid request result costs) :=
  inferInstanceAs (Decidable (_ ∧ ∀ pair ∈ result.change.zip costs, _))

/-- Checked selection with proofs about copied model and cost observations. Native
minimum-ADA computation itself is not asserted correct by these proofs. -/
structure Checked (request : Request) where
  private mk ::
  /-- Complete selector observation. -/
  result : Result
  /-- Native size and minimum-ADA observations in change order. -/
  costs : List ChangeCost
  /-- Proof of the declared pure input/result relation. -/
  valid : ModelValid request result
  /-- Proof that the observed costs satisfy the requested limits. -/
  costsValid : CostsValid request result costs

-- VALIDATION -----------------------------------------------------------------

/-- Check the pure request/result relation before trusting any backend. -/
def checkModel (request : Request) (result : Result) : Except Error (PLift (ModelValid request result)) :=
  if h : ModelValid request result then .ok ⟨h⟩
  else .error (.invalidInput "Coin selection violates partition, preselection, conservation, address or count constraints")

/-- Validate model and explicit cost observations without invoking native code. -/
def checkObservations (request : Request) (result : Result) (costs : List ChangeCost) :
    Except Error (Checked request) := do
  let model ← checkModel request result
  if h : CostsValid request result costs then return ⟨result, costs, model.down, h⟩
  else throw (.invalidInput "Coin selection change violates observed minimum ADA or value-size limits")

/-- Validate request uniqueness, native aggregate bounds and conservative arithmetic
safety before invoking a selector. The pinned largest-first path uses signed coin
quantities, so target, pool and hint totals are limited to nonnegative Int64.
The minimum-ADA product bound can reject extreme otherwise-representable requests. -/
def checkRequest (request : Request) : Except Error Unit := do
  unless request.changeAddress.isPayment do throw (.invalidInput "Change requires a payment address")
  unless (request.available.map UTxO.reference).Nodup && (request.preselected.map UTxO.reference).Nodup do
    throw (.invalidInput "Duplicate selection input reference")
  unless request.preselected.all (fun item => (request.available.map identity).contains (identity item)) do
    throw (.invalidInput "Preselected inputs must be present with matching outputs in available")
  let hints := request.outputsToCover.getD []
  for value in [request.target, totalInputs request.available, totalOutputs hints] do
    let _ ← value.checkOutput
    if value.quantity .ada > 9223372036854775807 then
      throw (.invalidInput "Native selector aggregate coin must fit nonnegative Int64")
  let assets := (request.available.map fun utxo => utxo.output.value.val.toList.length).sum
  let bytes := (request.available.map fun utxo => utxo.output.toCbor.size).sum +
    (hints.map fun output => output.toCbor.size).sum + request.changeAddress.toBytes.size + 1024 + 16 * assets
  let count := (assets + 1) * (hints.length + 1) + request.available.length + 1
  if bytes * count * request.parameters.view.adaPerUtxoByte.toNat > 9223372036854775807 then
    throw (.invalidInput "Native selector minimum-ADA arithmetic exceeds conservative safe bound")

-- COPIED NATIVE TRANSPORT ----------------------------------------------------

private def node (children : List Internal.Component) : Internal.Component :=
  .node 0 0 ByteArray.empty ByteArray.empty "" children
private def encoded (bytes : ByteArray) : Internal.Component :=
  .node 0 0 bytes ByteArray.empty "" []
private def inputFields (inputs : List UTxO) : Internal.Component := node (inputs.map fun item => encoded item.toCbor)
private def outputFields (outputs : List Output) : Internal.Component := node (outputs.map fun item => encoded item.toCbor)
private def readInputs : Internal.Component → EIO Error (List UTxO)
  | .node _ _ _ _ _ children => children.mapM fun | .node _ _ bytes _ _ _ => UTxO.ofCbor bytes
private def readOutputs : Internal.Component → EIO Error (List Output)
  | .node _ _ _ _ _ children => children.mapM fun | .node _ _ bytes _ _ _ => Output.ofCbor bytes
private def Request.toNative (request : Request) : Internal.Component :=
  .node (if request.outputsToCover.isSome then 1 else 0) 0 request.changeAddress.toBytes ByteArray.empty ""
    [inputFields request.preselected, inputFields request.available, request.target.toNative,
     outputFields (request.outputsToCover.getD []), Internal.protocolParametersFields request.parameters]
private def readRequest (limits : Request) : Internal.Component → EIO Error Request
  | .node present _ address _ _ [preselected, available, target, hints, parameters] => do
    let preselected ← readInputs preselected
    let available ← readInputs available
    let target ← EIO.ofExcept (Value.ofNative target)
    let changeAddress ← Address.ofBytes address
    let parameters ← Internal.protocolParametersFromFields parameters
    let outputsToCover ← if present == 0 then pure none else some <$> readOutputs hints
    return {
      preselected, available, target, changeAddress, parameters, outputsToCover,
      maxInputs := limits.maxInputs, maxChangeOutputs := limits.maxChangeOutputs }
  | _ => throw (.invalidInput "Invalid native selection request snapshot")
private def Result.toNative (result : Result) : Internal.Component :=
  node [inputFields result.selected, inputFields result.remaining, outputFields result.change]
private def readResult : Internal.Component → EIO Error Result
  | .node _ _ _ _ _ [selected, remaining, change] => do
    return ⟨← readInputs selected, ← readInputs remaining, ← readOutputs change⟩
  | _ => throw (.invalidInput "Invalid native selection result snapshot")

-- THEOREMS -------------------------------------------------------------------

/-- Successful pure validation establishes the declared model relation. -/
theorem checkModel_sound (request : Request) (result : Result)
    (success : (checkModel request result).isOk = true) : ModelValid request result := by
  unfold checkModel at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Every checked result conserves all normalized quantities in the signed model. -/
theorem checked_conserves (request : Request) (checked : Checked request) :
    ((totalInputs checked.result.selected).difference
      (request.target + totalOutputs checked.result.change)).toList = [] := checked.valid.2.2.2.2.1

end CoinSelection

-- SELECTOR INTERFACE ---------------------------------------------------------

/-- Replaceable selection backend. The raw effect is intentionally inspectable;
use `select` to obtain shared validation and proof-bearing results. -/
structure CoinSelector where
  /-- Return an untrusted observation; custom closures may carry application state. -/
  selectRaw : CoinSelection.Request → EIO Error CoinSelection.Result

namespace CoinSelector
open CoinSelection

/-- Run any selector through the same request, conservation and native cost checks.
Failures propagate without retries or switching algorithms. -/
def select (selector : CoinSelector) (request : Request) : EIO Error (Checked request) := do
  let _ ← EIO.ofExcept (checkRequest request)
  let result ← selector.selectRaw request
  let _ ← EIO.ofExcept (checkModel request result)
  let costs ← result.change.mapM fun output => do
    let minimum ← Fee.minimumAda output request.parameters.view.adaPerUtxoByte
    let bytes ← output.value.val.toOutputCbor
    return ChangeCost.mk minimum.value bytes.size
  EIO.ofExcept (checkObservations request result costs)

private def nativeSelector (mode : UInt8) (seed : UInt64 := 0) (strategy : UInt8 := 0) : CoinSelector :=
  ⟨fun request => do
    let _ ← EIO.ofExcept (checkRequest request)
    -- rc.7 largest-first removes preselection from the pool itself; random-improve
    -- concatenates both lists, so its available list must exclude preselection.
    let nativeRequest := if mode == 1 || mode == 2 || mode == 3 then
      { request with available := request.available.filter fun item =>
          !(request.preselected.map UTxO.reference).contains item.reference }
      else request
    let fields ← Internal.coinSelect mode seed strategy nativeRequest.toNative
      (fun _ => throw (.invalidInput "Unexpected native selector callback"))
    readResult fields⟩

/-- Actual native largest-first factory, with a fresh scoped instance per request. -/
def largestFirst : CoinSelector := nativeSelector 0

/-- Actual default native random-improve factory; its seed is not caller controlled.
Use the seeded variants for repeatable offline behavior. -/
def randomImprove : CoinSelector := nativeSelector 1

/-- Actual seeded native factory; every call restarts this seed and native default strategy. -/
def randomImproveWithSeed (seed : UInt64) : CoinSelector := nativeSelector 2 seed

/-- Native random-improve strategy; neither mode silently falls back to the other. -/
inductive Strategy where
  /-- Select enough to cover the target and minimum-ADA change. -/
  | minimal
  /-- Try to improve selection toward twice the target. -/
  | optimal
  deriving BEq, Repr

/-- Actual seeded/options native factory. Repeatability also requires identical
input order, output hints and parameters; no cross-version sequence is promised. -/
def randomImproveWithOptions (seed : UInt64) (strategy : Strategy) : CoinSelector :=
  nativeSelector 3 seed (if strategy == .minimal then 0 else 1)

/-- Adapt a Lean selector through a real scoped `cardano_coin_selector_impl_t`.
C copies the actual native request back to Lean, invokes the closure synchronously,
and copies its result back through native objects. Domain errors survive unchanged.
The callback stays alive until native teardown; no native handle escapes. Calls
are reentrant on the originating thread and have no separate cancellation hook.
-/
def throughNative (selector : CoinSelector) : CoinSelector := ⟨fun request => do
  let _ ← EIO.ofExcept (checkRequest request)
  let callback := fun fields => do
    let observed ← readRequest request fields
    let result ← selector.selectRaw observed
    return result.toNative
  let fields ← Internal.coinSelect 4 0 0 request.toNative callback
  readResult fields⟩

end CoinSelector

namespace Internal

/-- Internal balancer callback: preserve shared selector checks, cap native change
encoding before fee arithmetic, and forbid callback-added datum/reference scripts.
The limits request supplies explicit count limits; all other fields come from C. -/
def balancingSelection (selector : CoinSelector) (limits : CoinSelection.Request)
    (maximumChangeBytes : Nat) (fields : Component) : EIO Error Component := do
  let request ← CoinSelection.readRequest limits fields
  let checked ← selector.select request
  let change := checked.result.change
  unless (change.map fun output => output.toCbor.size).sum ≤ maximumChangeBytes &&
      change.all (fun output => output.referenceScript.isNone && match output.datum with | .none => true | _ => false) do
    throw (.invalidInput "Balancing change exceeds byte envelope or contains datum/reference script")
  return CoinSelection.Result.toNative checked.result

end Internal
end Cometa
