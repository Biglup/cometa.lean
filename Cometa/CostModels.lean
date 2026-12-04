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

/-! Native cost-model maps. Cost values are signed 64-bit integers transported
as decimal text, not CBOR. Models must come from the caller's protocol context.
Parsing preserves unknown language IDs; hashing rejects them rather than silently
ignoring future language views. This API does not fetch protocol parameters.
-/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Native cost-model map and copied parameters, with original bytes retained. -/
structure CostModels where
  private mk ::
  /-- Raw language IDs (V1 = 0 through V4 = 3) and signed parameter vectors. -/
  models : List (UInt8 × List Int)
  private cbor : ByteArray

namespace CostModels
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse native cost models, including opaque future IDs, preserving input bytes.
Native parsing limits parameter vectors to 2048 entries. No era-specific expected
parameter count is imposed; the caller supplies the protocol's actual models.
-/
def ofCbor (bytes : ByteArray) : EIO Error CostModels := do
  let .node _ _ _ _ _ children ←
    (Internal.componentDecode 24 bytes).adapt (.native "CostModels.ofCbor")
  let models ← children.mapM fun | .node language _ _ _ _ costs => do
    if language > 255 then throw (.invalidInput "Cost-model language ID exceeds UInt8")
    let values ← costs.mapM fun | .node _ _ _ _ text _ => do
      let some value := text.toInt? | throw (.invalidInput "Invalid native cost value")
      if value < -9223372036854775808 || value > 9223372036854775807 then
        throw (.invalidInput "Cost value exceeds Int64")
      pure value
    pure (language.toUInt8, values)
  return ⟨models, bytes⟩

/-- Construct cost models for any of the four pinned Plutus languages. Reject
repeated languages, out-of-range costs and vectors longer than the native bound.
-/
def ofList (models : List (PlutusVersion × List Int)) : EIO Error CostModels := do
  unless (models.map Prod.fst).Nodup do throw (.invalidInput "Duplicate cost-model language")
  let children ← models.mapM fun (version, costs) => do
    if costs.length > 2048 then throw (.invalidInput "Cost model exceeds 2048 parameters")
    let values ← costs.mapM fun cost => do
      if cost < -9223372036854775808 || cost > 9223372036854775807 then
        throw (.invalidInput "Cost value exceeds Int64")
      pure (Internal.Component.node 0 0 ByteArray.empty ByteArray.empty (toString cost) [])
    pure (Internal.Component.node (version.tag - 1) 0 ByteArray.empty ByteArray.empty "" values)
  let bytes ← (Internal.componentEncode 24 (.node 0 0 ByteArray.empty ByteArray.empty "" children))
    |>.adapt (.native "CostModels.ofList")
  let result ← ofCbor bytes
  let expected := models.map fun (version, costs) => ((version.tag - 1).toUInt8, costs)
  unless result.models.length == expected.length && expected.all result.models.contains do
    throw (.invalidInput "Native cost-model construction changed requested parameters")
  return result

/-- Original validated or native-produced map encoding. -/
def toCbor (models : CostModels) : ByteArray := models.cbor

/-- Select exactly the executed languages' models, failing if any are missing.
Include languages of executed reference scripts too; auxiliary scripts are not
executed witnesses. An empty selection constructs an empty native map.
-/
def select (models : CostModels) (languages : List PlutusVersion) : EIO Error CostModels := do
  let selected ← languages.mapM fun language => do
    let some (_, costs) := models.models.find? (fun entry => entry.1.toUInt64 == language.tag - 1)
      | throw (.invalidInput "Missing requested language cost model")
    pure (language, costs)
  ofList selected

end CostModels
end Cometa
