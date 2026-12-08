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
import Cometa.Error

/-! Scoped native evaluators and callback/provider adaptation. Inputs are borrowed
only during each synchronous call; results contain copied redeemer encodings. -/
namespace Cometa.Internal

/-- Internal fallback and generated structured-error ABI witness. -/
@[export cometa_lean_evaluation_failure]
def evaluationFailure (code : UInt32) : EIO Error Component :=
  throw (.native "TxEvaluator.evaluate" code)

/-- Mode 0 native top/sub target, 1 custom evaluator, 2 provider evaluator adapter.
Boxed callbacks consume a snapshot and world token, unlike the direct extern ABI. -/
@[extern "cometa_lean_evaluate"]
opaque evaluate (mode : UInt8) (fields : @& Component)
    (callback : @& (Component → EIO Error Component)) : EIO Error Component := evaluationFailure 7

end Cometa.Internal
