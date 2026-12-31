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

import Cometa.Internal.Component

/-! Borrowed standalone script-evaluation inputs and copied outcome transport. -/
namespace Cometa.Internal

/-- Evaluate one CBOR-wrapped Plutus program with explicit costs, arguments and
limits. The result node carries status, CPU, optional encoded value, memory and
encoding status. All native references are released before this call returns. -/
@[extern "cometa_lean_script_evaluate"]
opaque scriptEvaluate (script : @& ByteArray) (language : UInt8) (protocolMajor : UInt64)
    (costModels : @& ByteArray) (arguments : @& Array ByteArray)
    (cpuBudget memoryBudget : UInt64) : EIO UInt32 Component

end Cometa.Internal
