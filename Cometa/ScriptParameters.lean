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

import Cometa.Script
import Cometa.PlutusData
import Cometa.Internal.Primitives

/-! Native left-to-right application of Plutus-data parameters to a CBOR-wrapped
flat program. This transforms syntax without executing or proving script behavior. -/
namespace Cometa.Script

-- NATIVE PARAMETER APPLICATION ------------------------------------------------
/-- Apply up to 64 parameters using cardano-c's arena-backed UPLC operation.
Input program plus encoded parameters and output program are each bounded by
1 MiB. Empty parameter lists still validate and canonicalize the program. Native
scripts are rejected. The declared Plutus version is preserved; applying too many
arguments or using an unsupported builtin remains an evaluation error later. -/
def applyParameters (script : Script) (parameters : List EncodedPlutusData) : EIO Error Script := do
  let .plutus version program := script.view
    | throw (.invalidInput "Parameter application requires a Plutus script")
  let size := program.size + (parameters.map (fun data => data.toCbor.size)).sum
  unless parameters.length ≤ 64 && size ≤ 1048576 do throw (.invalidInput "Script parameter resource bound exceeded")
  let .node _ _ bytes _ _ _ ← (Internal.primitiveCall 6 (.node 0 0 program ByteArray.empty ""
    (parameters.map fun data => .node 0 0 data.toCbor ByteArray.empty "" []))).adapt (.native "Script.applyParameters")
  ofPlutus version bytes
end Cometa.Script
