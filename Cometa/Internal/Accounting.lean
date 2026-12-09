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

/-! Copied native accounting and signer observations. Native arithmetic safety is
checked by the public layer before entering the signed value calculations. -/
namespace Cometa.Internal

-- FOREIGN IMPORTS ------------------------------------------------------------

/-- Modes 0/1 implicit top/sub coin, 2/3 top/sub imbalance, 4 batch imbalance,
5 batch balance predicate, 6 default signers, 7 pool-state signers, 8 pool-owner
comparison. Inputs are borrowed; all native references are released per call. -/
@[extern "cometa_lean_accounting"]
opaque accounting (mode : UInt8) (fields : @& Component) : EIO UInt32 Component

end Cometa.Internal
