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

import Cometa

/-! Restore an encrypted native wallet from a caller-owned English mnemonic file
and show public account addresses. Recovery material is never printed or read into
Lean text. This program performs no transaction submission or network query. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------
private def restore (mnemonic passwordFile : System.FilePath) : EIO Error ExtendedPublicKey :=
  Secret.withFile passwordFile fun password => do
    let wallet ← Wallet.fromMnemonicFile mnemonic password
    wallet.accountKey password

private def addresses (account : ExtendedPublicKey) : EIO Error (Address × Address × Address) := do
  return (← account.baseAddress .testnet, ← account.enterpriseAddress .testnet,
    ← account.rewardAddress .testnet)

-- ENTRY POINT ----------------------------------------------------------------
/-- Restore one account and display only public testnet addresses, with one error
boundary. Input files remain under the caller's lifecycle and permission policy. -/
def main (args : List String) : IO UInt32 := do
  let [mnemonicFile, passwordFile] := args
    | IO.eprintln "Usage: recoverWallet MNEMONIC_FILE RAW_STORAGE_PASSWORD_FILE"; return 1
  try
    let account ← (restore mnemonicFile passwordFile).toIO (IO.userError ∘ toString)
    let (base, enterprise, reward) ← (addresses account).toIO (IO.userError ∘ toString)
    IO.println s!"Account 0, external address 0: {base}"
    IO.println s!"Enterprise address 0: {enterprise}"
    IO.println s!"Reward address 0: {reward}"
    IO.println "Public testnet addresses only. No chain query or submission occurred."
    return 0
  catch error => IO.eprintln s!"{error}"; return 1
