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

/-! Scoped native provider calls. All borrowed input objects and callback closures
remain alive for one synchronous call; snapshots own their copied data. -/
namespace Cometa.Internal

-- FOREIGN IMPORTS ------------------------------------------------------------

/-- Internal generated error-layout witness for the provider boundary. -/
@[export cometa_lean_provider_failure]
def providerFailure (code : UInt32) : EIO Error Component := throw (.native "Provider.call" code)

/-- Modes 0 metadata, 1 parameters, 2 address UTxOs, 3 rewards, 4 asset UTxOs,
5 NFT, 6 input resolution, 7 datum, 8 confirmation, 9 submission, 10 evaluation.
Callbacks use the boxed snapshot/world convention. No native handle escapes. -/
@[extern "cometa_lean_provider_call"]
opaque providerCall (magic : UInt32) (name : @& String) (request : @& Component)
    (callback : @& (Component → EIO Error Component)) : EIO Error Component := providerFailure 7

end Cometa.Internal
