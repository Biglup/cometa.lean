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

/-! Native address/encoding/parameter conformance. Parameter byte vectors come
from the pinned Apache-2.0 cardano-c binding corpus; addresses use synthetic hashes.
No private keys, networking or ledger-acceptance claims are involved. -/
namespace Tests.Primitives
open Cometa

-- HELPERS --------------------------------------------------------------------
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def check (value : Bool) (message : String) : EIO Error Unit :=
  unless value do throw (.invalidInput message)
private def reject (action : EIO Error α) (message : String) : EIO Error Unit := do
  match ← action.toBaseIO with
  | .error _ => pure ()
  | .ok _ => throw (.invalidInput message)
private def bytes (text : String) : EIO Error ByteArray := EIO.ofExcept (Hex.toBytes text)
private def hash (n : UInt8) : EIO Error (Hash 28) := EIO.ofExcept (Hash.ofBytes ⟨Array.replicate 28 n⟩)
private def roundtrip (view : AddressView) : EIO Error Address := do
  let label := match view with
    | .base _ _ _ => "base" | .enterprise _ _ => "enterprise"
    | .pointer _ _ pointer => s!"pointer {pointer.slot}"
    | .reward _ _ => "reward"
    | .byron _ _ attributes => s!"Byron path length {attributes.encryptedPath.size}, magic {attributes.networkMagic}"
  let address ← (Address.create view).adapt (fun error => .invalidInput s!"{label}: {error}")
  check ((← Address.ofString address.toString).toBytes == address.toBytes) "address text roundtrip"
  check ((← Address.create (← address.inspect)).toBytes == address.toBytes) "address native view roundtrip"
  return address

-- ADDRESSES AND RELAY IP ------------------------------------------------------
private def addresses : EIO Error Unit := do
  let first ← hash 1
  let second ← hash 2
  for network in [Network.testnet, .mainnet] do
    let nibble := if network == .mainnet then 1 else 0
    for paymentScript in [false, true] do
      let payment := if paymentScript then Credential.script first else .key first
      for stakeScript in [false, true] do
        let stake := if stakeScript then Credential.script second else .key second
        let address ← roundtrip (.base network payment stake)
        let header := ((if paymentScript then 1 else 0) + (if stakeScript then 2 else 0))*16+nibble
        check (address.toBytes == ⟨#[header.toUInt8]⟩ ++ first.bytes ++ second.bytes) "base-address credential layout"
      let enterprise ← roundtrip (.enterprise network payment)
      check (enterprise.toBytes == ⟨#[((if paymentScript then 7 else 6)*16+nibble).toUInt8]⟩ ++ first.bytes) "enterprise-address layout"
      let pointer ← roundtrip (.pointer network payment ⟨0, 0, 0⟩)
      check (pointer.toBytes == ⟨#[((if paymentScript then 5 else 4)*16+nibble).toUInt8]⟩ ++ first.bytes ++ ⟨#[0,0,0]⟩) "pointer-address zero coordinates"
      for value in [127, 128, 16384, 4294967295, 4294967296, 18446744073709551615] do
        let _ ← roundtrip (.pointer network payment ⟨value, value, value⟩)
        let _ ← roundtrip (.pointer network payment ⟨value, 0, 0⟩)
        let _ ← roundtrip (.pointer network payment ⟨0, value, 0⟩)
        let _ ← roundtrip (.pointer network payment ⟨0, 0, value⟩)
      let reward ← roundtrip (.reward network payment)
      check (reward.toBytes == (← RewardAccount.create network payment).toBytes && !reward.isPayment) "reward factory interoperability"
  for kind in [ByronKind.publicKey, .script, .redeem] do
    for magic in [none, some 0, some 1097911063, some 4294967295] do
      for length in [0,1,64] do
        let _ ← roundtrip (.byron kind first ⟨⟨Array.replicate length 42⟩,magic⟩)
  reject (Address.create (.byron .publicKey first ⟨⟨Array.replicate 65 0⟩,none⟩)) "oversized Byron path accepted"
  let wide ← Address.ofBytes (⟨#[0x40]⟩ ++ first.bytes ++ (← bytes "90808080000000"))
  match ← wide.inspect with
  | .pointer .testnet _ location =>
    check (location == ⟨4294967296, 0, 0⟩) "imported wide pointer coordinates"
  | _ => throw (.invalidInput "wide pointer imported as another address type")
  let reserved ← Address.ofBytes (⟨#[0x62]⟩ ++ first.bytes)
  reject reserved.inspect "unsupported network discriminator accepted"
  let v4 ← IPv4.ofString "192.0.2.1"
  check (v4.bytes == ⟨#[192,0,2,1]⟩ && (← v4.toString) == "192.0.2.1") "IPv4 text conversion"
  let v6 ← IPv6.ofString "2001:0db8:0000:0000:0000:0000:0000:0001"
  check (v6.bytes == (← bytes "20010db8000000000000000000000001")) "IPv6 byte order"
  check ((← IPv6.ofString (← v6.toString)).bytes == v6.bytes) "IPv6 display roundtrip"
  for text in ["", "256.1.1.1", "1.2.3.4junk", "1.2.3.4:80", "localhost", "1.2.3.4" ++ String.singleton (Char.ofNat 0)] do
    reject (IPv4.ofString text) "invalid IPv4 text accepted"
  for text in ["", "::1", "gg::1", "[::1]:80", "::1junk", "::1" ++ String.singleton (Char.ofNat 0)] do
    reject (IPv6.ofString text) "invalid IPv6 text accepted"

-- NATIVE SCRIPT PARAMETERIZATION ---------------------------------------------
private def parameters : EIO Error Unit := do
  let zero ← EncodedPlutusData.ofData (.integer 0)
  let huge ← EncodedPlutusData.ofData (.integer 18446744073709551616)
  let binary ← EncodedPlutusData.ofData (.bytes ⟨#[255]⟩)
  for version in [PlutusVersion.v1,.v2,.v3,.v4] do
    let script ← Script.ofPlutus version (← bytes "450100002499")
    for (params, expected) in [([],"450100002499"),([zero],"4b0100003249930101000001"),
        ([huge],"55010000324993010bc2490100000000000000000001"),
        ([zero,binary],"5201000033249930010100004c010241ff0001")] do
      let applied ← script.applyParameters params
      let .plutus language program := applied.view | throw (.invalidInput "parameterization changed script family")
      check (language == version && program == (← bytes expected)) "native binding parameter vector"
      check (script.toCbor == (← Script.ofPlutus version (← bytes "450100002499")).toCbor) "application mutated source"
    let together ← script.applyParameters [zero,binary]
    let sequential ← (← script.applyParameters [zero]).applyParameters [binary]
    check (together.toCbor == sequential.toCbor) "parameter application ordering"
    reject (script.applyParameters (List.replicate 65 zero)) "parameter count bound"
  reject ((← Script.ofNative (.signature (← hash 1))).applyParameters []) "native script parameterization accepted"
  reject ((← Script.ofPlutus .v3 ⟨#[255]⟩).applyParameters []) "malformed program accepted"

-- ENCODING CHOICES ------------------------------------------------------------
private def encodings : EIO Error Unit := do
  let body := Tests.TransactionFixtures.body
  let tx ← Transaction.ofHex ("84" ++ body ++ "a0f5f6")
  for (frame, expected) in [(TransactionFrame.shelley,"83"++body++"a0f6"),
      (.mempool,"84"++body++"a0f5f6"),(.block,"84"++body++"a0f6f5")] do
    let framed ← tx.withFrame frame
    check (framed.toHex == expected && framed.id == tx.id) "transaction envelope vector"
  let invalid ← Transaction.ofHex ("84" ++ body ++ "a0f4f6")
  reject (invalid.withFrame .shelley) "script-failure flag discarded"
  check ((← invalid.withFrame .block).toHex == "84"++body++"a0f6f4") "block validity placement"
  let metadata ← Metadata.ofList [⟨0,.text "test"⟩]
  let auxiliary ← AuxiliaryData.create { metadata := some metadata }
  let legacy ← auxiliary.withEncoding .metadata
  check (legacy.toCbor == metadata.toCbor && legacy.hash != auxiliary.hash) "metadata-only native encoding/hash"
  check ((← legacy.withEncoding .tagged).toCbor == auxiliary.toCbor) "tagged auxiliary roundtrip"
  reject (auxiliary.withEncoding .shelleyMA) "missing native-script presence accepted"
  let paired ← AuxiliaryData.create { metadata := some metadata, nativeScripts := some [] }
  let historical ← paired.withEncoding .shelleyMA
  check (historical.toCbor == (⟨#[0x82]⟩ ++ metadata.toCbor ++ ⟨#[0x80]⟩)) "historical pair vector"
  reject (paired.withEncoding .metadata) "script field dropped"
  let nativeScript := NativeScript.signature (← hash 3)
  let scripted ← AuxiliaryData.create { metadata := some metadata, nativeScripts := some [nativeScript] }
  let scriptPair ← scripted.withEncoding .shelleyMA
  check ((← scriptPair.withEncoding .tagged).toCbor == scripted.toCbor) "historical script payload changed"
  let committed ← TransactionBody.create {
    inputs := ← InputSet.ofList [], outputs := #[], fee := ← EIO.ofExcept (Lovelace.ofNat 0),
    auxiliaryDataHash := some historical.hash }
  let withAux ← Transaction.withAuxiliaryData committed historical
  for frame in [TransactionFrame.shelley,.mempool,.block] do
    let framed ← withAux.withFrame frame
    check ((← framed.auxiliaryData).map AuxiliaryData.toCbor == some historical.toCbor) "framing changed committed auxiliary bytes"
  let plutus ← AuxiliaryData.create { metadata := some metadata, plutusV3 := some [] }
  reject (plutus.withEncoding .metadata) "empty Plutus field dropped"
  let data ← EncodedPlutusData.ofData (.integer 0)
  let redeemers ← Redeemers.ofList [← Redeemer.create .spend 0 data ⟨1,2⟩]
  check ((← redeemers.withEncoding .legacy).toCbor == (← bytes "8184000000820102")) "legacy redeemer vector"
  check ((← redeemers.withEncoding .map).toCbor == (← bytes "a18200008200820102")) "map redeemer vector"
  let nonminimal ← EncodedPlutusData.ofCbor (← bytes "1800")
  let tags := [RedeemerTag.spend,.mint,.certifying,.reward,.voting,.proposing,.guarding]
  let members ← tags.mapM fun tag => Redeemer.create tag 4294967295 nonminimal ⟨18446744073709551615,18446744073709551615⟩
  reject (Redeemer.create .spend 4294967296 nonminimal ⟨0, 0⟩)
    "redeemer index above UInt32 accepted"
  let allTags ← Redeemers.ofList members
  for format in [RedeemerEncoding.legacy,.map] do
    let converted ← allTags.withEncoding format
    check (converted.redeemers.length == 7 && converted.redeemers.all (fun member =>
      member.data.toCbor == nonminimal.toCbor && member.index == 4294967295)) "redeemer purpose/bounds/nonminimal data changed"

    let empty ← (← Redeemers.ofList []).withEncoding format
    check (empty.redeemers.isEmpty) "empty redeemer conversion"

/-- Run grouped native primitive, script and encoding conformance. -/
def run : IO Unit := do
  native addresses
  native parameters
  native encodings
  IO.println "Native address construction, IP text, script parameters and encoding choices passed"
end Tests.Primitives
