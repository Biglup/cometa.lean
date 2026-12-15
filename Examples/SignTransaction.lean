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

/-! Offline raw Ed25519 wallet creation and checked signing. Secret files contain
raw binary bytes; they are read only by scoped native code. The application owns
the files and their deletion. No network or transaction submission is performed. -/
open Cometa

-- APPLICATION STEPS ----------------------------------------------------------

private def sign (transactionSource keyHashSource : String) (keyFile passwordFile : System.FilePath) :
    EIO Error Transaction := do
  let transaction ← Transaction.ofHex transactionSource.trimAscii.toString
  let expected ← EIO.ofExcept (Hash.ofHex (size := 28) keyHashSource)
  Secret.withFile passwordFile fun password => do
    let wallet ← Secret.withFile keyFile fun key => Wallet.fromEd25519 key password
    let signer := Signing.software wallet password
    Signing.signTransaction signer transaction [⟨expected, none⟩]

-- ENTRY POINT ----------------------------------------------------------------

/-- Encrypt a raw key and sign an exact transaction for an explicit expected key.
No decrypted bytes are printed or returned to Lean. Handle all failures once. -/
def main (args : List String) : IO UInt32 := do
  let [transactionFile, keyFile, passwordFile, expectedKeyHash] := args
    | IO.eprintln "Usage: signTransaction TRANSACTION_HEX_FILE RAW_KEY_FILE RAW_PASSWORD_FILE EXPECTED_KEY_HASH"; return 1
  try
    let source ← IO.FS.readFile transactionFile
    let transaction ← (sign source expectedKeyHash keyFile passwordFile).toIO (IO.userError ∘ toString)
    IO.println s!"Signed transaction ID: {transaction.id}"
    IO.println transaction.toHex
    IO.println "Check the final signed fee/size with resolved inputs and current parameters before submission. Nothing was submitted."
    return 0
  catch error =>
    IO.eprintln s!"{error}"
    return 1
