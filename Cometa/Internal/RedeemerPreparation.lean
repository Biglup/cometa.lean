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

/-! Synchronous native draft lookup, input association and deferred callbacks.
Inputs are borrowed, results copied; no native handles or callbacks escape. -/
namespace Cometa.Internal

/-- Native lookup modes 0–8: spending, reference, output, mint, withdrawal,
certificate, proposal, voter, redeemer. Missing entries use a zero kind flag. -/
@[extern "cometa_lean_transaction_index"]
opaque transactionIndex (mode : UInt8) (fields : @& Component) : EIO UInt32 Component

/-- Structured native error constructor and generated ABI witness. -/
@[export cometa_lean_preparation_failure]
def preparationFailure (code : UInt32) : EIO Error Component :=
  throw (.native "RedeemerPreparation" code)

/-- Mode 0 reindexes detached spend redeemers; mode 1 resolves detached payloads.
Callbacks consume a copied snapshot and world; direct calls have no world argument. -/
@[extern "cometa_lean_prepare_redeemers"]
opaque prepareRedeemers (mode : UInt8) (fields : @& Component)
    (callback : @& (Component → EIO Error Component)) : EIO Error Component := preparationFailure 7

end Cometa.Internal
