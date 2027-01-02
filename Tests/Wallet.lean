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
import Tests.WitnessFixtures

/-! Offline wallet/signing conformance. Synthetic secrets are generated at runtime
from counters, never funded and never suitable for real use. Only public expected
outputs are stored. Temp files are removed on success and failure. -/
namespace Tests.Wallet
open Cometa

-- HELPERS --------------------------------------------------------------------
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def check (condition : Bool) (message : String) : EIO Error Unit :=
  unless condition do throw (.invalidInput message)
private def reject (action : EIO Error α) (message : String) : EIO Error Unit := do
  let result ← action.toBaseIO
  match result with
  | .error _ => pure ()
  | .ok _ => throw (.invalidInput message)
private def material (size : Nat) : ByteArray := ⟨(Array.range size).map Nat.toUInt8⟩
private def withFile (bytes : ByteArray) (action : System.FilePath → IO α) : IO α :=
  IO.FS.withTempFile fun handle path => do
    handle.write bytes
    handle.flush
    action path
private def withSecret (bytes : ByteArray) (action : Secret → EIO Error α) : IO α :=
  withFile bytes fun path => native (Secret.withFile path action)
private def transaction : EIO Error Transaction := do
  Transaction.ofCbor (← EIO.ofExcept (Hex.toBytes ("84" ++ Tests.TransactionFixtures.body ++ "a0f5f6")))

-- CONFORMANCE ----------------------------------------------------------------
private def ed25519 : IO Unit := withFile (material 32) fun keyFile =>
  withFile (material 24) fun passwordFile =>
  withFile (material 23) fun wrongFile => native do
    let (wallet, closedPassword) ← Secret.withFile passwordFile fun password => do
      let wallet ← Secret.withFile keyFile fun key => Wallet.fromEd25519 key password
      let verificationKey ← wallet.publicKey password
      check (verificationKey.bytes.toHex == "03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8")
        "independent synthetic Ed25519 public key"
      let imported ← Wallet.ofEncrypted wallet.toEncrypted
      check ((← imported.publicKey password).bytes == verificationKey.bytes) "encrypted wallet roundtrip"
      let message : ByteArray := ⟨#[0, 1, 0, 255]⟩
      let messageSignature ← MessageSigning.signWithWallet imported password message
      check (messageSignature.publicKey.bytes == verificationKey.bytes) "encrypted message signer key"
      check (← messageSignature.verify message) "encrypted exact message signature"
      check (!(← messageSignature.verify ⟨#[0, 1, 0, 254]⟩)) "changed encrypted message verified"
      check (← (← MessageSigning.signWithWallet wallet password ByteArray.empty).verify ByteArray.empty)
        "empty encrypted message"
      reject (MessageSigning.signWithWallet wallet password ⟨Array.replicate 1048577 0⟩)
        "oversized encrypted message accepted"
      reject (MessageSigning.signWithWallet wallet password message (some {}))
        "raw wallet accepted a derivation path"
      reject (Wallet.ofEncrypted (wallet.toEncrypted ++ ⟨#[0]⟩)) "trailing encrypted envelope accepted"
      reject (Wallet.ofEncrypted (wallet.toEncrypted.extract 0 10)) "truncated encrypted envelope accepted"
      let corrupt := wallet.toEncrypted.set! 0 0
      reject (Wallet.ofEncrypted corrupt) "corrupt encrypted envelope accepted"
      Secret.withFile wrongFile fun wrong => do
        reject (wallet.publicKey wrong) "wrong password accepted"
        reject (MessageSigning.signWithWallet wallet wrong message) "wrong message password accepted"
      reject (wallet.accountKey password) "raw wallet accepted account derivation"
      let tx ← transaction
      let credential : Signing.Credential := ⟨verificationKey.keyHash, none⟩
      let signer := Signing.software imported password
      let request : Signing.Request := ⟨.transaction tx, [credential]⟩
      let result ← signer.run request
      check (result.witnesses.witnesses.length == 1) "native Ed25519 witness count"
      let signed ← Signing.signTransaction signer tx [credential]
      check (signed.id == tx.id && (← signed.body).toCbor == (← tx.body).toCbor) "signed body identity"
      check ((← signed.keyWitnesses).map (·.identities) == some result.witnesses.identities) "signed keys"
      for frame in [TransactionFrame.shelley, .mempool, .block] do
        let framed ← signed.withFrame frame
        let some kept ← framed.keyWitnesses | throw (.invalidInput "framing lost signatures")
        check (← kept.verifyTransaction framed.id) "framing invalidated a native signature"
      check ((← signed.addKeyWitnesses result.witnesses).toCbor == signed.toCbor) "idempotent signature attachment"
      let empty ← VKeyWitnessSet.ofList []
      reject ((Signing.Signer.mk fun _ => pure empty).run request) "missing signature accepted"
      let bypass : Signing.Signer := ⟨fun _ => throw (.invalidInput "empty request called backend")⟩
      check ((← bypass.run { request with credentials := [] }).witnesses.witnesses.isEmpty) "empty request"
      reject (signer.run { request with credentials := [credential, credential] }) "duplicate requested key accepted"
      let wrongKey ← EIO.ofExcept (Hash.ofBytes (size := 28) ⟨Array.replicate 28 0⟩)
      reject (signer.run { request with credentials := [⟨wrongKey, none⟩] }) "wrong requested hash accepted"
      let script ← Script.ofPlutus .v3 (← EIO.ofExcept (Hex.toBytes "450100002499"))
      let scriptWitnesses ← WitnessSet.create { scripts := [script] }
      let models ← CostModels.ofList []
      let scripted ← Transaction.withWitnesses (← tx.body) scriptWitnesses models
      let signedScript ← Signing.signTransaction signer scripted [credential]
      check ((← signedScript.witnesses).scripts.hashes == (← scripted.witnesses).scripts.hashes)
        "signing changed script witnesses"
      let auxiliary ← AuxiliaryData.ofCbor (← EIO.ofExcept (Hex.toBytes Tests.WitnessFixtures.auxiliary))
      let committed ← Transaction.withAuxiliaryData
        (← TransactionBody.ofCbor (← EIO.ofExcept (Hex.toBytes Tests.WitnessFixtures.committedBody))) auxiliary
      let signedAux ← Signing.signTransaction signer committed [credential]
      check ((← signedAux.auxiliaryData).map AuxiliaryData.toCbor == some auxiliary.toCbor) "signing changed auxiliary payload"
      let changed ← Transaction.ofCbor (← EIO.ofExcept (Hex.toBytes ("84" ++ Tests.TransactionFixtures.nonminimalBody ++ "a0f5f6")))
      reject (Signing.check ⟨.transaction changed, [credential]⟩ result.witnesses) "replayed signature accepted"
      let nonminimal ← Signing.signTransaction signer changed [credential]
      check (nonminimal.id == changed.id && (← nonminimal.body).toCbor == (← changed.body).toCbor)
        "nonminimal body changed during signing"
      let inputs ← InputSet.ofList []
      let models ← CostModels.ofList []
      let sub ← SubTransaction.create (← SubTransactionBody.create { inputs, outputs := #[] })
        (← WitnessSet.create {}) models
      let signedSub ← Signing.signSubTransaction signer sub [credential]
      check (signedSub.id == sub.id && signedSub.body.toCbor == sub.body.toCbor) "subtransaction body preservation"
      let some subKeys := signedSub.witnesses.keys | throw (.invalidInput "missing subtransaction signature")
      check (← subKeys.verifyTransaction sub.id) "subtransaction native signature"
      reject (Signing.addSubWitnesses sub result.witnesses) "top-level witness replayed into subtransaction"
      reject (Signing.check request subKeys) "subtransaction witness replayed into top level"
      check ((← Signing.addSubWitnesses signedSub subKeys).toCbor == signedSub.toCbor) "sub signature idempotence"
      let routed := Signing.routed [(verificationKey.keyHash, signer)]
      check ((← routed.run request).witnesses.identities == result.witnesses.identities) "routed signer"
      reject ((Signing.routed []).run request) "unrouted key accepted"
      reject ((Signing.routed [(verificationKey.keyHash, signer), (verificationKey.keyHash, signer)]).run request) "duplicate routes accepted"
      let defaults ← ProtocolParameters.nativeDefaults
      let parameters ← ProtocolParameters.create { defaults with minFeeA := 1, minFeeB := 1, maxTxSize := 16384 }
      -- Complete resolution is mandatory even when no reference scripts exist.
      reject (Signing.checkFee signed [] parameters) "unresolved signed inputs accepted"
      let some reference := tx.inputs[0]? | throw (.invalidInput "missing test input")
      let some output := (← tx.body).view.outputs[0]? | throw (.invalidInput "missing test output")
      let resolved := [← UTxO.create reference output]
      let quote ← Signing.checkFee signed resolved parameters
      check (quote.total.value > 0) "signed fee quote"
      reject (Signing.checkFee signed resolved (← ProtocolParameters.create { defaults with minFeeB := 170001 }))
        "insufficient signed fee accepted"
      reject (Signing.checkFee signed resolved (← ProtocolParameters.create { defaults with maxTxSize := 1 }))
        "oversized signed transaction accepted"
      let firstTask ← BaseIO.asTask (wallet.publicKey password).toBaseIO
      let secondTask ← BaseIO.asTask (Secret.withFile wrongFile fun wrong => wallet.publicKey wrong).toBaseIO
      let parallelKey ← EIO.ofExcept firstTask.get
      check (parallelKey.keyHash == verificationKey.keyHash && !secondTask.get.isOk)
        "thread-local password callbacks interfered"
      return (wallet, password)
    reject (wallet.publicKey closedPassword) "escaped password remained usable after scope"
    reject (MessageSigning.signWithWallet wallet closedPassword ⟨#[1]⟩)
      "escaped message password remained usable after scope"
    Secret.withFile passwordFile fun password => do
      check ((← wallet.publicKey password).bytes.toHex == "03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8")
        "reopened password failed"

private def bip32 : IO Unit := withFile (material 20) fun entropyFile =>
  withFile (material 16) fun passwordFile => native <| Secret.withFile passwordFile fun password => do
    let wallet ← Secret.withFile entropyFile fun entropy => Wallet.fromEntropy entropy password
    reject (wallet.publicKey password) "BIP32 wallet accepted raw key operation"
    let account ← wallet.accountKey password
    let accountCopy ← ExtendedPublicKey.ofBytes account.bytes.bytes
    let (_, first) ← account.derive 0 0
    let (_, second) ← accountCopy.derive 2 5
    check (first.keyHash != second.keyHash) "distinct public derivation paths"
    let message : ByteArray := ⟨#[0, 2, 0, 255]⟩
    let firstSignature ← MessageSigning.signWithWallet wallet password message (some {})
    check (firstSignature.publicKey.bytes == first.bytes && (← firstSignature.verify message))
      "BIP32 encrypted message signer"
    let secondSignature ← MessageSigning.signWithWallet wallet password message
      (some { role := 2, index := 5 })
    check (secondSignature.publicKey.bytes == second.bytes && (← secondSignature.verify message))
      "BIP32 encrypted message path"
    check (firstSignature.publicKey.keyHash != secondSignature.publicKey.keyHash)
      "BIP32 message paths selected the same key"
    reject (MessageSigning.signWithWallet wallet password message) "BIP32 wallet accepted no path"
    reject (MessageSigning.signWithWallet wallet password message (some { role := 6 }))
      "BIP32 message accepted unsupported role"
    reject (MessageSigning.signWithWallet wallet password message (some { account := 2147483648 }))
      "BIP32 message accepted a prehardened account"
    reject (account.derive 0 2147483648) "hardened public derivation accepted"
    reject (account.derive 6 0) "unsupported role accepted"
    reject (wallet.accountKey password { account := 2147483648 }) "pre-hardened account accepted"
    reject (ExtendedPublicKey.ofBytes (material 63)) "short extended public key accepted"
    let tx ← transaction
    let credentials : List Signing.Credential := [⟨first.keyHash, some {}⟩, ⟨second.keyHash, some { role := 2, index := 5 }⟩]
    let signer := Signing.software wallet password
    let result ← signer.run ⟨.transaction tx, credentials⟩
    check (result.witnesses.witnesses.length == 2) "native BIP32 multi-path signature count"
    reject (Signing.check ⟨.transaction tx, [⟨first.keyHash, some {}⟩]⟩ result.witnesses) "extra signer witness accepted"
    let signed ← Signing.signTransaction signer tx credentials
    check (signed.id == tx.id) "BIP32 signing changed ID"
    reject (signer.run ⟨.transaction tx, [⟨first.keyHash, none⟩]⟩) "BIP32 pathless signing accepted"
    reject (signer.run ⟨.transaction tx, [⟨first.keyHash, some { index := 1 }⟩]⟩) "incorrect derivation association accepted"
    reject (signer.run ⟨.transaction tx, [⟨first.keyHash, some {}⟩, ⟨second.keyHash, none⟩]⟩) "mixed derivation paths accepted"
    let routes := Signing.routed [(first.keyHash, signer), (second.keyHash, signer)]
    check ((← routes.run ⟨.transaction tx, credentials⟩).witnesses.identities == result.witnesses.identities)
      "multiple BIP32 routes"
    let models ← CostModels.ofList []
    let sub ← SubTransaction.create (← SubTransactionBody.create { inputs := ← InputSet.ofList [], outputs := #[] })
      (← WitnessSet.create {}) models
    let signedSub ← Signing.signSubTransaction signer sub credentials
    check (signedSub.witnesses.keys.map (·.witnesses.length) == some 2) "BIP32 subtransaction signatures"

private def rootBackedMessage : IO Unit := withFile (material 20) fun entropyFile =>
  withFile (material 8) fun derivationFile =>
  withFile (material 16) fun passwordFile => native <|
    Secret.withFile passwordFile fun password =>
      Secret.withFile entropyFile fun entropy =>
        Secret.withFile derivationFile fun derivation => do
          let wallet ← Wallet.fromEntropyWithPassphrase entropy derivation password
          let message : ByteArray := ⟨#[0, 7, 0, 8]⟩
          let signature ← MessageSigning.signWithWallet wallet password message
            (some { role := 1, index := 7 })
          let account ← wallet.accountKey password
          let (_, expected) ← account.derive 1 7
          check (signature.publicKey.bytes == expected.bytes && (← signature.verify message))
            "root-backed encrypted message signing"

private def lifetime : IO Unit := do
  for size in [0, 129] do
    withFile (material size) fun path => native do
      reject (Secret.withFile path fun _ => pure ()) "invalid secret length accepted"
  withFile (material 32) fun path => native do
    let retained ← IO.mkRef (none : Option Secret)
    reject (Secret.withFile path fun secret => do
      retained.set (some secret)
      throw (.invalidInput "intentional scope failure") : EIO Error Unit) "intentional error swallowed"
    let some secret ← retained.get
      | throw (.invalidInput "no escaped secret")
    reject (Wallet.fromEd25519 secret secret) "exception failed to revoke secret"
  withSecret (material 15) fun secret => do
    reject (Wallet.fromEntropy secret secret) "invalid entropy length accepted"
    reject (Wallet.fromEd25519 secret secret) "invalid Ed25519 length accepted"
  withSecret (material 128) fun password => do
    reject (Wallet.fromEd25519 password password true) "invalid extended key length accepted"
  -- Synthetic extended scalar is clamped and the second half is nonce material.
  let extended : ByteArray := ⟨(Array.replicate 64 1).set! 0 8 |>.set! 31 64⟩
  withSecret extended fun key => do
    let wallet ← Wallet.fromEd25519 key key true
    let verificationKey ← wallet.publicKey key
    let signature ← MessageSigning.signWithWallet wallet key ⟨#[0, 1, 0]⟩
    check (signature.publicKey.bytes == verificationKey.bytes && (← signature.verify ⟨#[0, 1, 0]⟩))
      "extended encrypted message signing"
    let signed ← Signing.signTransaction (Signing.software wallet key) (← transaction) [⟨verificationKey.keyHash, none⟩]
    check ((← signed.keyWitnesses).map (·.witnesses.length) == some 1) "extended Ed25519 signing"

private def messageSigning : IO Unit := do
  let message := ⟨#[0, 1, 2, 255]⟩
  let different := ⟨#[0, 1, 2, 254]⟩

  withSecret (material 32) fun key => do
    let signature ← MessageSigning.sign key message
    check (signature.publicKey.bytes.toHex ==
      "03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8")
      "message signing public key"
    check (← signature.verify message) "message signature verification"
    check (!(← signature.verify different)) "changed message verified"
    check (← (← MessageSigning.sign key ByteArray.empty).verify ByteArray.empty)
      "empty Ed25519 message"

    let hashBound ← MessageSigning.signForKeyHash key message signature.publicKey.keyHash
    check (!hashBound.sign1.isEmpty && !hashBound.key.isEmpty) "key-hash COSE output"
    check ((← MessageSigning.signForKeyHash key different signature.publicKey.keyHash).sign1 != hashBound.sign1)
      "COSE signature ignored changed message"

    let wrongHash ← EIO.ofExcept (Hash.ofBytes (size := 28) ⟨Array.replicate 28 0⟩)
    reject (MessageSigning.signForKeyHash key message wrongHash) "unrelated COSE hash accepted"
    reject (MessageSigning.signForKeyHash key ByteArray.empty signature.publicKey.keyHash)
      "empty CIP-8 message accepted"

    let address ← Address.ofString
      "addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz"
    let addressBound ← MessageSigning.signForAddress key message address
    check (!addressBound.sign1.isEmpty && !addressBound.key.isEmpty) "address COSE output"

  let extended : ByteArray := ⟨(Array.replicate 64 1).set! 0 8 |>.set! 31 64⟩
  withSecret extended fun key => do
    reject (MessageSigning.sign key message) "extended key accepted as normal key"
    let signature ← MessageSigning.sign key message true
    check (← signature.verify message) "extended message signature verification"
    check (!(← signature.verify different)) "extended message changed"
    check (!(← MessageSigning.signForKeyHash key message signature.publicKey.keyHash true).sign1.isEmpty)
      "extended COSE output"

  withFile (material 32) fun path => native do
    let escaped ← Secret.withFile path fun key => pure key
    reject (MessageSigning.sign escaped message) "closed signing key accepted"

/-- Run native wallet creation, derivation, signing, rejection and lifetime checks. -/
def run : IO Unit := do
  ed25519
  bip32
  rootBackedMessage
  lifetime
  messageSigning
  IO.println "Encrypted wallets, scoped secrets and checked native signing passed"
end Tests.Wallet
