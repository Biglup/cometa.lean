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

import Cometa.NativeProvider

/-! Optional Blockfrost plugin using pinned native provider/parser sources and a
bounded libcurl transport. Build it with `scripts/build-blockfrost.py`. No service
is contacted until a provider operation runs. Remote evaluation is unsupported;
use the native evaluator or an explicit separate evaluator. -/
namespace Cometa.Blockfrost

-- CONFIGURATION -------------------------------------------------------------

/-- Resource limits for one scoped Blockfrost provider. -/
structure Config where
  /-- Explicit native plugin path built against the pinned core library. -/
  library : System.FilePath
  /-- Cardano network magic: mainnet, preprod, preview or sanchonet. -/
  networkMagic : UInt32
  /-- Per-HTTP request/connect deadline, 1–300000 milliseconds. -/
  requestTimeoutMs : UInt64 := 30000
  /-- Total HTTP requests across the entire scope, including pagination and
  nested script/input queries; 1–8192. Exhaustion fails without partial success. -/
  maximumRequests : UInt64 := 256
  /-- Maximum response bytes per HTTP request, 1–16 MiB. -/
  maximumResponseBytes : UInt64 := 8388608
  /-- Optional explicit HTTPS endpoint ending in `/`. Loopback HTTP with an
  explicit port is accepted for local conformance tests. Redirects are disabled. -/
  endpoint : Option String := none

/-- Acquire the actual pinned native Blockfrost provider inside an explicit
scope. Project tokens contain 1–63 ASCII alphanumeric bytes and remain native.
Native contexts wipe their credential copy on teardown. Queries paginate within
the scope budget. No HTTP retries or redirection occurs; errors exclude service
response text and credentials. Input resolution verifies current address UTxOs,
not just historical transaction outputs. Parameters support protocol majors 9–10. Confirmation has a 300000 ms upper bound.

Remote evaluation is deliberately absent: the pinned example's additional-UTxO
JSON encoder is outside this backend's validated scope. Generic native factories may expose
that capability independently; `Workflow` uses an explicit evaluator. -/
def withProvider (config : Config) (credential : Secret) (action : Provider → EIO Error α) : EIO Error α := do
  unless config.requestTimeoutMs > 0 && config.requestTimeoutMs ≤ 300000 &&
      config.maximumRequests > 0 && config.maximumRequests ≤ 8192 &&
      config.maximumResponseBytes > 0 && config.maximumResponseBytes ≤ 16777216 do
    throw (.invalidInput "Blockfrost resource limits are out of bounds")
  let text := s!"{config.requestTimeoutMs}:{config.maximumRequests}:{config.maximumResponseBytes}:{config.endpoint.getD ""}"
  NativeProvider.withFactory config.library config.networkMagic text.toUTF8 credential action
end Cometa.Blockfrost
