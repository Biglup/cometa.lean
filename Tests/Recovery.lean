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
import Tests.TransactionFixtures

/-! Recovery tests use synthetic, runtime-created entropy and temporary files.
Public zero-entropy expectations come from the pinned Apache-2.0 native BIP39
vectors. No real wallet is opened and no secret is printed. -/
namespace Tests.Recovery
open Cometa

-- HELPERS --------------------------------------------------------------------
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def check (condition : Bool) (message : String) : EIO Error Unit :=
  unless condition do throw (.invalidInput message)
private def reject (action : EIO Error α) (message : String) : EIO Error Unit := do
  match ← action.toBaseIO with
  | .error _ => pure ()
  | .ok _ => throw (.invalidInput message)
private def system (command : String) (args : Array String) : IO String := do
  let result ← IO.Process.output { cmd := command, args }
  unless result.exitCode == 0 do throw (IO.userError "Recovery test helper failed")
  return result.stdout.trimAscii.toString
private def words (count : Nat) (last : String) : String :=
  String.intercalate " " (List.replicate (count - 1) "abandon" ++ [last]) ++ "\n"
private def sizes : List EntropySize := [.bits128,.bits160,.bits192,.bits224,.bits256]

-- NATIVE RECOVERY ------------------------------------------------------------
private def roundtrips (directory passwordFile : System.FilePath) : IO Unit := do
  for size in sizes do
    let source := directory / s!"entropy-{size.byteLength}"
    let phrase := directory / s!"phrase-{size.byteLength}"
    let recovered := directory / s!"raw-{size.byteLength}"
    let material : ByteArray := ⟨(Array.range size.byteLength).map Nat.toUInt8⟩
    IO.FS.writeBinFile source material
    let (original, restored, closed) ← native <| Secret.withFile passwordFile fun password => do
      let original ← Secret.withFile source fun entropy => do
        entropy.writeMnemonicFile phrase
        Wallet.fromEntropy entropy password
      let restored ← Secret.withMnemonicFile phrase fun entropy => do
        entropy.writeFile recovered
        Wallet.fromEntropy entropy password
      let closed ← Secret.withMnemonicFile phrase pure
      return ((← original.accountKey password).bytes, (← restored.accountKey password).bytes, closed)
    native <| check (original == restored) "recovery changed account public key"
    unless (← IO.FS.readBinFile recovered) == material do throw (IO.userError "recovery changed synthetic entropy")
    let text ← IO.FS.readFile phrase
    unless (text.trimAscii.toString.splitOn " ").length == size.wordCount do throw (IO.userError "mnemonic word count")
    unless (← system "stat" #["-c", "%a", phrase.toString]) == "600" do throw (IO.userError "mnemonic file permissions")
    unless (← system "stat" #["-c", "%a", recovered.toString]) == "600" do throw (IO.userError "raw file permissions")
    native <| reject (closed.writeFile (directory / "closed")) "escaped entropy remained usable"
    IO.FS.writeFile phrase (" \t" ++ text.replace " " "\r\n\t" ++ " ")
    native <| Secret.withFile passwordFile fun password => do
      let wallet ← Wallet.fromMnemonicFile phrase password
      check ((← wallet.accountKey password).bytes == original) "ASCII whitespace import changed identity"
  for (length, count, last) in [(16,12,"about"),(24,18,"agent"),(32,24,"art")] do
    let source := directory / s!"zero-{length}"
    let phrase := directory / s!"zero-words-{length}"
    IO.FS.writeBinFile source ⟨Array.replicate length 0⟩
    native <| Secret.withFile source fun entropy => entropy.writeMnemonicFile phrase
    unless (← IO.FS.readFile phrase) == words count last do throw (IO.userError "independent native BIP39 vector")

private def failures (directory passwordFile : System.FilePath) : IO Unit := do
  let phrase := directory / "invalid"
  for text in ["", words 11 "about", words 12 "abandon", words 12 "unknownword",
      (words 12 "about").toUpper, words 25 "about", words 12 "about" ++ String.singleton (Char.ofNat 0),
      String.ofList (List.replicate 257 'a'), (words 12 "about").replace " " "　"] do
    IO.FS.writeFile phrase text
    native <| reject (Secret.withMnemonicFile phrase fun _ => pure ()) "invalid mnemonic accepted"
  let fifo := directory / "fifo"
  let _ ← system "mkfifo" #[fifo.toString]
  native <| reject (Secret.withMnemonicFile fifo fun _ => pure ()) "nonregular mnemonic accepted"
  native <| reject (Secret.withMnemonicFile directory fun _ => pure ()) "directory mnemonic accepted"
  let invalidPath : System.FilePath := directory.toString ++ String.singleton (Char.ofNat 0)
  native <| reject (Secret.withMnemonicFile invalidPath fun _ => pure ()) "NUL path accepted"
  let target := directory / "existing"
  let link := directory / "link"
  IO.FS.writeFile target "preserve"
  let _ ← system "ln" #["-s",target.toString,link.toString]
  native <| Secret.withGenerated .bits128 fun entropy => do
    reject (entropy.writeFile target) "existing file overwritten"
    reject (entropy.writeMnemonicFile link) "symlink overwritten"
    reject (entropy.writeFile invalidPath) "NUL export path accepted"
    reject (entropy.writeFile (directory / "missing" / "file")) "missing parent accepted"
  unless (← IO.FS.readFile target) == "preserve" do throw (IO.userError "existing file changed")
  let invalidEntropy := directory / "bad-entropy"
  IO.FS.writeBinFile invalidEntropy ⟨Array.replicate 17 0⟩
  native <| Secret.withFile invalidEntropy fun entropy =>
    reject (entropy.writeMnemonicFile (directory / "invalid-output")) "invalid entropy length accepted"
  let closed ← native <| Secret.withGenerated .bits256 fun entropy => pure entropy
  native <| reject (closed.writeMnemonicFile (directory / "closed-generated")) "generated scope did not revoke"
  let escaped ← IO.mkRef (none : Option Secret)
  let result ← (Secret.withGenerated .bits128 fun entropy => do
    escaped.set (some entropy)
    throw (.invalidInput "expected callback failure") : EIO Error Unit).toBaseIO
  if result.isOk then throw (IO.userError "callback exception swallowed")
  if let some entropy ← escaped.get then
    native <| reject (entropy.writeFile (directory / "closed-exception")) "exception failed to revoke"
  else throw (IO.userError "callback never ran")
  native <| Secret.withFile passwordFile fun password =>
    reject (Wallet.fromMnemonicFile phrase password) "wallet accepted malformed phrase"

private def generated (directory passwordFile : System.FilePath) : IO Unit := do
  for size in sizes do
    let phrase := directory / s!"generated-{size.byteLength}"
    native <| Secret.withFile passwordFile fun password => Secret.withGenerated size fun entropy => do
      entropy.writeMnemonicFile phrase
      let original ← Wallet.fromEntropy entropy password
      let restored ← Wallet.fromMnemonicFile phrase password
      let account ← original.accountKey password
      check ((← restored.accountKey password).bytes == account.bytes) "generated recovery mismatch"
      let key := (← account.derive 0 0).2
      let tx ← Transaction.ofHex ("84" ++ Tests.TransactionFixtures.body ++ "a0f5f6")
      let signed ← Signing.signTransaction (Signing.software restored password) tx [⟨key.keyHash, some {}⟩]
      let some witnesses ← signed.keyWitnesses | throw (.invalidInput "missing restored signature")
      check (← witnesses.verifyTransaction signed.id) "restored signature failed"
      for network in [Network.mainnet,.testnet] do
        for internal in [false,true] do
          let payment := (← account.derive (if internal then 1 else 0) 7).2
          let stake := (← account.derive 2 3).2
          check ((← account.baseAddress network 7 3 internal).toBytes ==
            (← Address.create (.base network (.key payment.keyHash) (.key stake.keyHash))).toBytes) "base derivation path"
          check ((← account.enterpriseAddress network 7 internal).toBytes ==
            (← Address.create (.enterprise network (.key payment.keyHash))).toBytes) "enterprise derivation path"
          check ((← account.rewardAddress network 3).toBytes ==
            (← RewardAccount.create network (.key stake.keyHash)).toBytes) "reward derivation path"
      reject (account.baseAddress .testnet 2147483648) "hardened payment index accepted"
      reject (account.rewardAddress .testnet 2147483648) "hardened stake index accepted"
      if size == .bits256 then
        let raw ← Wallet.fromEd25519 entropy password
        let _ ← raw.publicKey password
        pure ()

private def derivationPassphrase (directory passwordFile : System.FilePath) : IO Unit := do
  let entropyFile := directory / "derivation-entropy"
  let derivationFile := directory / "derivation-passphrase"
  let wrongFile := directory / "wrong-storage-password"
  let mnemonicFile := directory / "derivation-mnemonic"
  IO.FS.writeBinFile entropyFile ⟨Array.replicate 16 0⟩
  IO.FS.writeFile derivationFile "synthetic derivation phrase"
  IO.FS.writeFile wrongFile "wrong password"
  native <| Secret.withFile entropyFile fun entropy => entropy.writeMnemonicFile mnemonicFile
  native <| Secret.withFile passwordFile fun password =>
    Secret.withFile derivationFile fun derivation => do
      let legacy ← Secret.withFile entropyFile fun entropy => Wallet.fromEntropy entropy password
      let derived ← Secret.withFile entropyFile fun entropy =>
        Wallet.fromEntropyWithPassphrase entropy derivation password
      check (legacy.toEncrypted.data[4]? == some 1 && derived.toEncrypted.data[4]? == some 2)
        "encrypted wallet format version"
      let restored ← Wallet.ofEncrypted derived.toEncrypted
      let mnemonic ← Wallet.fromMnemonicFileWithPassphrase mnemonicFile derivation password
      let legacyKey ← legacy.accountKey password
      let derivedKey ← restored.accountKey password
      check (derivedKey.bytes != legacyKey.bytes) "derivation passphrase did not change the root"
      check ((← mnemonic.accountKey password).bytes == derivedKey.bytes) "mnemonic passphrase changed the root"
      let closedEntropy ← Secret.withFile entropyFile pure
      reject (Wallet.fromEntropyWithPassphrase closedEntropy derivation password) "closed entropy accepted"
      let closedDerivation ← Secret.withFile derivationFile pure
      Secret.withFile entropyFile fun entropy =>
        reject (Wallet.fromEntropyWithPassphrase entropy closedDerivation password)
          "closed derivation passphrase accepted"
      Secret.withFile wrongFile fun wrong =>
        reject (restored.accountKey wrong) "wrong storage password accepted"

/-- Run offline native recovery, file lifecycle, revocation and address checks. -/
def run : IO Unit := IO.FS.withTempDir fun directory => do
  let password := directory / "password"
  IO.FS.writeBinFile password ⟨(Array.range 24).map Nat.toUInt8⟩
  roundtrips directory password
  failures directory password
  generated directory password
  derivationPassphrase directory password
  IO.println "Scoped entropy, mnemonic recovery, exclusive export and wallet address checks passed"
end Tests.Recovery
