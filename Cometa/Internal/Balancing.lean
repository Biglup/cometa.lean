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

/-! Call-scoped native balancing with a checked synchronous selection callback.
The parsed transaction and pool state never escape; results copy native bytes. -/
namespace Cometa.Internal

/-- Fallback and generated structured error layout witness. -/
@[export cometa_lean_balancing_failure]
def balancingFailure (code : UInt32) : EIO Error Component := throw (.native "Balancing.native" code)

/-- Bounded native non-Plutus balancing. Fields and closure are borrowed during
this synchronous call. The callback consumes snapshot plus world token. -/
@[extern "cometa_lean_balance"]
opaque balance (fields : @& Component) (callback : @& (Component → EIO Error Component)) :
    EIO Error Component := balancingFailure 7

/-- Native fee/change/collateral pass retaining declared budgets. This performs no
script execution; only the bounded whole-batch builder may treat a stable,
subsequently evaluated draft as completed. Same borrowed ABI as `balance`. -/
@[extern "cometa_lean_balance_declared"]
opaque balanceDeclared (fields : @& Component) (callback : @& (Component → EIO Error Component)) :
    EIO Error Component := balancingFailure 7

end Cometa.Internal
