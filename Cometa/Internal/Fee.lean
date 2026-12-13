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

/-! Internal synchronous snapshots and native cost calculations. No native handles
escape a call; all input objects are borrowed for that call only. -/
namespace Cometa.Internal

-- FOREIGN IMPORTS ------------------------------------------------------------

/-- Construct full native parameters and copy every getter; an empty node selects
explicit native constructor defaults, never current network parameters. -/
@[extern "cometa_lean_protocol_parameters"]
opaque protocolParameters (fields : @& Component) : EIO UInt32 Component

/-- Native cost/size dispatch. Families 0 coin size, 1 output size, 2 script size,
3 transaction size, 4 minimum ada, 5 linear fee, 6 legacy-tier reference fee,
7 parameterized reference fee, 8 script fee, 9 total fee, 10 redeemer totals, 11 checked whole-batch fee components/totals. -/
@[extern "cometa_lean_fee"]
opaque fee (family : UInt8) (fields : @& Component) : EIO UInt32 Component
end Cometa.Internal
