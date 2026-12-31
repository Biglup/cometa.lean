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

import Cometa.CostModels
import Cometa.PlutusData
import Cometa.Redeemer
import Cometa.Internal.StandaloneEvaluation

/-! Explicit standalone Plutus execution. The caller supplies context arguments,
protocol version, cost model and budgets. This does not check transaction validity. -/
namespace Cometa.StandaloneEvaluation

-- OUTCOME --------------------------------------------------------------------

/-- Script execution outcome, distinct from native host errors. -/
inductive Status where
  /-- A value was produced. -/
  | success
  /-- The script failed. -/
  | error
  /-- CPU or execution memory budget was exhausted. -/
  | outOfBudget
  /-- The VM reached an unsupported builtin. -/
  | unsupportedBuiltin
  deriving BEq, DecidableEq

/-- Copied execution observation. Encoding failure leaves the script outcome and
spent units available. No proof of ledger acceptance follows from this record. -/
structure Result where
  /-- Native script outcome. -/
  status : Status
  /-- Native spent memory units and CPU steps. Batched charges may exceed limits. -/
  spent : ExUnits
  /-- Successful result as CBOR-wrapped program, or its native encoding error.
  Unsuccessful outcomes have no value to encode. -/
  encodedResult : Option (Except UInt32 ByteArray)

-- NATIVE ADAPTER -------------------------------------------------------------

private def readResult : Internal.Component → EIO Error Result
  | .node status cpu encoded _ _ [.node encodingCode memory _ _ _ []] => do
    if status > 3 || encodingCode > 4294967295 then
      throw (.invalidInput "Unknown native script evaluation outcome")
    let status := match status with
      | 0 => Status.success
      | 1 => Status.error
      | 2 => Status.outOfBudget
      | _ => Status.unsupportedBuiltin
    let encodedResult := if status == .success then
      some (if encodingCode == 0 then .ok encoded else .error encodingCode.toUInt32)
      else none
    return ⟨status, ⟨memory, cpu⟩, encodedResult⟩
  | _ => throw (.invalidInput "Invalid native script evaluation result")

/-- Execute one Plutus script with explicitly ordered data arguments, a matching
cost model, protocol major version and CPU/memory limits. The script must be
CBOR-wrapped flat code. Each argument is validated native Plutus data. The native
host may fail; a script failure is returned in `Result.status` instead.

The caller supplies any datum, redeemer or script context arguments and checks
ledger-specific success conditions, including V3/V4's unit result requirement.
This operation neither validates nor submits a transaction. Native execution
may use up to 512 MB of host memory; threads handling deeply nested untrusted
programs or data need at least a 4 MB stack. -/
def evaluate (script : Script) (arguments : List EncodedPlutusData)
    (models : CostModels) (protocolMajor : UInt64) (maximum : ExUnits) : EIO Error Result := do
  let .plutus version program := script.view
    | throw (.invalidInput "Standalone evaluation requires a Plutus script")
  unless models.models.any (fun model => model.1.toUInt64 == version.tag - 1) do
    throw (.invalidInput "Missing matching standalone cost model")
  if maximum.steps > 9223372036854775807 || maximum.memory > 9223372036854775807 then
    throw (.invalidInput "Standalone execution budget exceeds Int64")
  let observed ← (Internal.scriptEvaluate program (version.tag - 1).toUInt8
    protocolMajor models.toCbor (arguments.map EncodedPlutusData.toCbor).toArray
    maximum.steps maximum.memory).adapt (.native "StandaloneEvaluation.evaluate")
  readResult observed

end Cometa.StandaloneEvaluation
