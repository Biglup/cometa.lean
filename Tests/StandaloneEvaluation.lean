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

import Cometa

/-! Offline conformance against the public native standalone evaluator. The
program fixtures come from cardano-c's Apache-2.0 script_evaluation.cpp. -/
namespace Tests.StandaloneEvaluation
open Cometa
open Cometa.StandaloneEvaluation

private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)

private def check (condition : Bool) (message : String) : IO Unit := do
  unless condition do throw (IO.userError message)

private def reject (action : EIO Error α) (message : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError message)

private def script (hex : String) : EIO Error Script := do
  Script.ofPlutus .v3 (← EIO.ofExcept (Hex.toBytes hex))

/-- Exercise script success, failure, budget exhaustion, argument ownership and
host validation without constructing a transaction. -/
def run : IO Unit := do
  let models ← native (CostModels.ofList [(.v3, List.replicate 251 200)])
  let limit : ExUnits := ⟨1000000000, 1000000000⟩
  let unitScript ← native (script "450100004981")
  let unitResult ← native (evaluate unitScript [] models 11 limit)
  check (unitResult.status == .success && unitResult.spent.steps > 0 &&
    unitResult.spent.memory > 0) "standalone unit outcome"
  match unitResult.encodedResult with
  | some (.ok value) => check (Hex.ofBytes value == "450100004981") "standalone unit encoding"
  | _ => throw (IO.userError "standalone unit result missing")

  let failure ← native (evaluate (← native (script "4401000061")) [] models 11 limit)
  check (failure.status == .error && failure.encodedResult.isNone) "script failure became host failure"
  let exhausted ← native (evaluate unitScript [] models 11 ⟨0, 0⟩)
  check (exhausted.status == .outOfBudget && exhausted.encodedResult.isNone)
    "budget exhaustion became host failure"

  let datumBytes ← IO.ofExcept (Hex.toBytes "182a" |>.mapError toString)
  let datum ← native (EncodedPlutusData.ofCbor datumBytes)
  let identity ← native (script "46010000200101")
  let applied ← native (evaluate identity [datum] models 11 limit)
  check (applied.status == .success && applied.encodedResult.isSome) "argument application failed"

  reject (evaluate unitScript [] (← native (CostModels.ofList [])) 11 limit)
    "missing cost model accepted"
  reject (evaluate unitScript [] models 8 limit) "old protocol accepted V3 program"
  reject (evaluate unitScript [] models 11 ⟨0, 9223372036854775808⟩)
    "budget above Int64 accepted"
  IO.println "Standalone native script outcomes and argument ownership passed"
end Tests.StandaloneEvaluation
