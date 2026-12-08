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

/-! Synchronous native selectors and scoped Lean callback adaptation. Native
instances are created per call; no handle or borrowed request escapes. -/
namespace Cometa.Internal

/-- Construct a structured native failure using Lean's generated Error layout. -/
@[export cometa_lean_selection_failure]
def selectionFailure (code : UInt32) : EIO Error Component :=
  throw (.native "CoinSelector.select" code)

/-- Modes 0 largest-first, 1 random default, 2 seeded random, 3 seeded/options,
4 scoped custom callback. Callback execution is synchronous on the calling thread.
The seed initializes a fresh instance per request, never hidden persistent state. -/
@[extern "cometa_lean_coin_select"]
opaque coinSelect (mode : UInt8) (seed : UInt64) (strategy : UInt8)
    (fields : @& Component) (callback : @& (Component → EIO Error Component)) : EIO Error Component := selectionFailure 7

end Cometa.Internal
