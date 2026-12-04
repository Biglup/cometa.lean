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

import Cometa.Credential

/-! Checked rational unit intervals and IP byte widths, with native interval codecs.
The native rational constructor itself does not enforce the [0,1] constraint. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- A rational in [0,1] with UInt64 numerator/denominator. Fractions are not reduced. -/
structure UnitInterval where
  private mk ::
  /-- Nonnegative numerator. -/
  numerator : UInt64
  /-- Positive denominator. -/
  denominator : UInt64
  /-- The denominator is nonzero. -/
  positive : denominator.toNat > 0
  /-- The represented value is at most one. -/
  bounded : numerator.toNat ≤ denominator.toNat

namespace UnitInterval
-- DEFINITIONS ----------------------------------------------------------------

/-- Check the denominator and upper bound without changing the fraction. -/
def ofFraction (numerator denominator : UInt64) : Except Error UnitInterval :=
  if positive : denominator.toNat > 0 then
    if bounded : numerator.toNat ≤ denominator.toNat then
      .ok ⟨numerator, denominator, positive, bounded⟩
    else .error (.invalidInput "Unit interval exceeds one")
  else .error (.invalidInput "Zero unit-interval denominator")

/-- Serialize the native tagged rational representation. -/
def toCbor (value : UnitInterval) : EIO Error ByteArray :=
  (Internal.componentEncode 31 (.node value.numerator value.denominator ByteArray.empty ByteArray.empty "" [])).adapt (.native "UnitInterval.toCbor")

/-- Parse natively, then check the [0,1] invariant the C constructor does not enforce. -/
def ofCbor (bytes : ByteArray) : EIO Error UnitInterval := do
  let .node numerator denominator _ _ _ _ ←
    (Internal.componentDecode 31 bytes).adapt (.native "UnitInterval.ofCbor")
  EIO.ofExcept (ofFraction numerator denominator)

-- THEOREMS -------------------------------------------------------------------

/-- Every accepted fraction has a nonzero denominator. -/
theorem denominator_positive (value : UnitInterval) : value.denominator.toNat > 0 := value.positive

/-- Every accepted fraction is at most one. -/
theorem numerator_le_denominator (value : UnitInterval) :
    value.numerator.toNat ≤ value.denominator.toNat := value.bounded
end UnitInterval

-- TYPES ----------------------------------------------------------------------

/-- IPv4 address in network byte order. No routability check is implied. -/
structure IPv4 where
  private mk ::
  /-- Raw address octets. -/
  bytes : ByteArray
  /-- Checked address width. -/
  size : bytes.size = 4

namespace IPv4
-- DEFINITIONS ----------------------------------------------------------------

/-- Check the 4-byte address width. -/
def ofBytes (bytes : ByteArray) : Except Error IPv4 :=
  if size : bytes.size = 4 then .ok ⟨bytes, size⟩
  else .error (.invalidInput "Expected 4 IPv4 bytes")
end IPv4

-- TYPES ----------------------------------------------------------------------

/-- IPv6 address in network byte order. No routability check is implied. -/
structure IPv6 where
  private mk ::
  /-- Raw address octets. -/
  bytes : ByteArray
  /-- Checked address width. -/
  size : bytes.size = 16

namespace IPv6
-- DEFINITIONS ----------------------------------------------------------------

/-- Check the 16-byte address width. -/
def ofBytes (bytes : ByteArray) : Except Error IPv6 :=
  if size : bytes.size = 16 then .ok ⟨bytes, size⟩
  else .error (.invalidInput "Expected 16 IPv6 bytes")
end IPv6
end Cometa
