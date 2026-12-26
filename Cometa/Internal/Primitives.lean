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

/-! Copied native address, encoding and script operations. All references are
call-local; scalar selectors and borrowed snapshots match the generated C ABI. -/
namespace Cometa.Internal

-- FOREIGN IMPORTS ------------------------------------------------------------
/-- Invoke one native primitive and return copied observations. -/
@[extern "cometa_lean_primitive_call"]
opaque primitiveCall (operation : UInt8) (fields : @& Component) : EIO UInt32 Component
end Cometa.Internal
