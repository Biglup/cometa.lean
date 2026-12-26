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

import Cometa.UnitInterval
import Cometa.Internal.Primitives

/-! Native IP text conversion for pool relays. These operations do not resolve
hostnames, contact a network or establish routability. -/
namespace Cometa

-- NATIVE IP TEXT --------------------------------------------------------------
private def ipText (operation : UInt8) (bytes : ByteArray) (text : String) : EIO Error (ByteArray × String) := do
  unless text.toUTF8.size ≤ 45 && !text.contains (Char.ofNat 0) do throw (.invalidInput "Invalid IP text length or NUL")
  let .node _ _ bytes _ text _ ← (Internal.primitiveCall operation (.node 0 0 bytes ByteArray.empty text []))
    |>.adapt (.native "IpText")
  return (bytes, text)

/-- Parse IPv4 text with the native parser; DNS names and ports are not accepted. -/
def IPv4.ofString (text : String) : EIO Error IPv4 := do
  EIO.ofExcept (IPv4.ofBytes (← ipText 2 ByteArray.empty text).1)
/-- Native normalized display for a checked IPv4 address. -/
def IPv4.toString (address : IPv4) : EIO Error String := return (← ipText 3 address.bytes "").2
/-- Parse the native IPv6 format: eight colon-separated groups of four hexadecimal
digits (39 characters). Compressed, IPv4-mapped and scoped forms are unsupported. -/
def IPv6.ofString (text : String) : EIO Error IPv6 := do
  EIO.ofExcept (IPv6.ofBytes (← ipText 4 ByteArray.empty text).1)
/-- Native fully expanded, lowercase display for a checked IPv6 address. -/
def IPv6.toString (address : IPv6) : EIO Error String := return (← ipText 5 address.bytes "").2
end Cometa
