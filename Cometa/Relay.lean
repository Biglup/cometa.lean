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

/-! All three native pool relay alternatives. DNS values are bounded UTF-8 byte
strings; construction performs no DNS lookup or endpoint reachability check. -/
namespace Cometa

-- TYPES ----------------------------------------------------------------------

/-- Fields used by native relay constructors. Port zero differs from absence. -/
inductive RelayView where
  /-- One host with optional port and either or both address families. -/
  | singleHostAddress (port : Option UInt16) (ipv4 : Option IPv4) (ipv6 : Option IPv6)
  /-- One DNS host, with an optional port. -/
  | singleHostName (port : Option UInt16) (dns : String)
  /-- DNS name resolved using service records. -/
  | multiHostName (dns : String)

/-- Checked native relay with exact imported encoding. -/
structure Relay where
  private mk ::
  /-- Fields copied from native getters. -/
  view : RelayView
  private cbor : ByteArray

namespace Relay
-- DEFINITIONS ----------------------------------------------------------------

private def dnsText (bytes : ByteArray) : Except Error String := do
  let some text := String.fromUTF8? bytes | throw (.invalidInput "Relay DNS is not UTF-8")
  if bytes.isEmpty || bytes.size > 64 || bytes.data.contains 0 then
    throw (.invalidInput "Relay DNS requires 1–64 non-NUL UTF-8 bytes")
  return text

/-- Parse one relay, validating IP widths, port bounds and DNS byte constraints. -/
def ofCbor (bytes : ByteArray) : EIO Error Relay := do
  let .node kind port first second _ _ ←
    (Internal.componentDecode 32 bytes).adapt (.native "Relay.ofCbor")
  if port > 65536 then throw (.invalidInput "Relay port exceeds UInt16")
  let port := if port == 0 then none else some (port - 1).toUInt16
  let view ← match kind with
    | 0 => do
      let ipv4 ← if first.isEmpty then pure none else pure (some (← EIO.ofExcept (IPv4.ofBytes first)))
      let ipv6 ← if second.isEmpty then pure none else pure (some (← EIO.ofExcept (IPv6.ofBytes second)))
      pure (RelayView.singleHostAddress port ipv4 ipv6)
    | 1 => pure (.singleHostName port (← EIO.ofExcept (dnsText first)))
    | 2 => pure (.multiHostName (← EIO.ofExcept (dnsText first)))
    | _ => throw (.invalidInput "Unknown relay type")
  return ⟨view, bytes⟩

/-- Construct through native relay variants; DNS limits are checked before insertion. -/
def create (view : RelayView) : EIO Error Relay := do
  let portNumber (port : Option UInt16) : UInt64 := port.map (fun n => n.toUInt64 + 1) |>.getD 0
  let fields ← match view with
    | .singleHostAddress port ipv4 ipv6 =>
      pure (Internal.Component.node 0 (portNumber port)
        (ipv4.map IPv4.bytes |>.getD ByteArray.empty) (ipv6.map IPv6.bytes |>.getD ByteArray.empty) "" [])
    | .singleHostName port dns => do
      let _ ← EIO.ofExcept (dnsText dns.toUTF8)
      pure (.node 1 (portNumber port) dns.toUTF8 ByteArray.empty "" [])
    | .multiHostName dns => do
      let _ ← EIO.ofExcept (dnsText dns.toUTF8)
      pure (.node 2 0 dns.toUTF8 ByteArray.empty "" [])
  ofCbor (← (Internal.componentEncode 32 fields).adapt (.native "Relay.create"))

/-- Exact original or native-produced bytes. -/
def toCbor (relay : Relay) : ByteArray := relay.cbor
end Relay

-- TYPES ----------------------------------------------------------------------

/-- Ordered native relay list; duplicate endpoints are retained. -/
structure Relays where
  private mk ::
  /-- Entries copied in native observation order. -/
  values : List Relay
  private cbor : ByteArray

namespace Relays
-- DEFINITIONS ----------------------------------------------------------------

/-- Parse an ordered native collection. -/
def ofCbor (bytes : ByteArray) : EIO Error Relays := do
  let .node _ _ _ _ _ children ← (Internal.componentDecode 36 bytes).adapt (.native "Relays.ofCbor")
  let values ← children.mapM fun | .node _ _ bytes _ _ _ => Relay.ofCbor bytes
  return ⟨values, bytes⟩

/-- Construct an ordered collection through native append operations. -/
def ofList (values : List Relay) : EIO Error Relays := do
  let fields := Internal.Component.node 0 0 ByteArray.empty ByteArray.empty ""
    (values.map fun value => .node 0 0 value.toCbor ByteArray.empty "" [])
  ofCbor (← (Internal.componentEncode 36 fields).adapt (.native "Relays.ofList"))

/-- Exact original or native-produced collection bytes. -/
def toCbor (relays : Relays) : ByteArray := relays.cbor
end Relays
end Cometa
