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

/-! Literal offline pool/MIR vectors, native ownership and constructor boundaries.
All hashes, IP addresses and BLS bytes are synthetic public data. -/
namespace Tests.Pools
open Cometa

-- HELPERS --------------------------------------------------------------------

private def check (condition : Bool) (message : String) : IO Unit :=
  unless condition do throw (IO.userError message)
private def native (action : EIO Error α) : IO α := action.toIO (IO.userError ∘ toString)
private def pureValue (action : Except Error α) : IO α := IO.ofExcept (action.mapError toString)
private def hex (text : String) : IO ByteArray := pureValue (Hex.toBytes text)
private def reject (action : EIO Error α) (label : String) : IO Unit := do
  match ← action.toIO' with
  | .error _ => pure ()
  | .ok _ => throw (IO.userError ("Invalid pool/MIR accepted: " ++ label))
private def prefixes (bytes : ByteArray) (parse : ByteArray → EIO Error α) : IO Unit := do
  for n in [:bytes.size] do reject (parse (bytes.extract 0 n)) "truncated input"
  reject (parse (bytes.push 0)) "trailing input"

-- CONFORMANCE ----------------------------------------------------------------

/-- Check all pool and MIR alternatives, complete certificate/body assembly,
malformed nested cleanup, and exact imported encodings. No network is contacted. -/
def run : IO Unit := do
  let hash ← pureValue (Hash.ofBytes (size := 28) ⟨Array.replicate 28 17⟩)
  let vrf ← pureValue (Hash.ofBytes (size := 32) ⟨Array.replicate 32 34⟩)
  let h := "581c" ++ hash.toHex
  let h32 := "5820" ++ vrf.toHex
  let margin ← pureValue (UnitInterval.ofFraction 1 5)
  check (Hex.ofBytes (← native margin.toCbor) == "d81e820105") "unit interval vector"
  let fraction ← native (UnitInterval.ofCbor (← hex "d81e820204"))
  check (fraction.numerator == 2 && fraction.denominator == 4) "fraction is not reduced"
  reject (EIO.ofExcept (UnitInterval.ofFraction 1 0)) "zero denominator"
  reject (EIO.ofExcept (UnitInterval.ofFraction 2 1)) "fraction greater than one"
  for value in ["d81e820000", "d81e820201"] do reject (UnitInterval.ofCbor (← hex value)) "invalid imported interval"
  prefixes (← native margin.toCbor) UnitInterval.ofCbor
  let ipv4 ← pureValue (IPv4.ofBytes (← hex "7f000001"))
  let ipv6 ← pureValue (IPv6.ofBytes ⟨Array.replicate 16 0⟩)
  reject (EIO.ofExcept (IPv4.ofBytes ⟨#[1,2,3]⟩)) "short IPv4"
  reject (EIO.ofExcept (IPv6.ofBytes ⟨Array.replicate 15 0⟩)) "short IPv6"
  let relayCases : List (RelayView × String) := [
    (.singleHostAddress (some 6000) (some ipv4) (some ipv6), "8400191770447f00000150" ++ Hex.ofBytes ipv6.bytes),
    (.singleHostAddress none none none, "8400f6f6f6"),
    (.singleHostAddress (some 0) (some ipv4) none, "840000447f000001f6"),
    (.singleHostName (some 65535) "x", "830119ffff6178"),
    (.singleHostName none "x", "8301f66178"),
    (.multiHostName "x", "82026178")]
  let mut relayList := []
  for (view, expected) in relayCases do
    let relay ← native (Relay.create view)
    check (Hex.ofBytes relay.toCbor == expected) "relay vector"
    check ((← native (Relay.create relay.view)).toCbor == relay.toCbor) "relay getter reconstruction"
    prefixes relay.toCbor Relay.ofCbor
    relayList := relayList ++ [relay]
  let relays ← native (Relays.ofList relayList)
  check (relays.values.length == 6) "ordered relay list"
  prefixes relays.toCbor Relays.ofCbor
  reject (Relay.create (.multiHostName "")) "empty DNS"
  reject (Relay.create (.singleHostName none (String.ofList (List.replicate 65 'x')))) "DNS length"
  reject (Relay.ofCbor (← hex "820263610062")) "imported DNS NUL"
  reject (Relay.ofCbor (← hex "83011a000100006178")) "port overflow"
  let badRelay := "9f02" ++ "6178" ++ "00ff"
  reject (Relay.ofCbor (← hex badRelay)) "extra relay field"
  reject (Relays.ofCbor (← hex ("81" ++ badRelay))) "nested extra relay field"
  let metadata ← native (PoolMetadata.create "u" vrf)
  check (Hex.ofBytes metadata.toCbor == "826175" ++ h32) "pool metadata vector"
  prefixes metadata.toCbor PoolMetadata.ofCbor
  let longUrl := String.ofList (List.replicate 128 'u')
  check ((← native (PoolMetadata.create longUrl vrf)).url == longUrl) "native 128-byte URL boundary"
  check ((← native (PoolMetadata.create "" vrf)).url == "") "native empty URL retained"
  reject (PoolMetadata.create (longUrl ++ "u") vrf) "pool URL overflow"
  reject (PoolMetadata.ofCbor (← hex ("8263610062" ++ h32))) "pool URL NUL"
  let bls ← native (BlsKey.create ⟨Array.replicate 96 0⟩ ⟨Array.replicate 48 1⟩)
  let blsHex := "825860" ++ Hex.ofBytes bls.publicKey ++ "5830" ++ Hex.ofBytes bls.possessionProof
  check (Hex.ofBytes bls.toCbor == blsHex) "public BLS vector"
  prefixes bls.toCbor BlsKey.ofCbor
  reject (BlsKey.create ⟨Array.replicate 95 0⟩ bls.possessionProof) "BLS key width"
  reject (BlsKey.create bls.publicKey ⟨Array.replicate 47 1⟩) "BLS proof width"
  let owners ← native (PoolOwners.ofList [hash])
  check (Hex.ofBytes owners.toCbor == "d9010281" ++ h) "owner vector"
  prefixes owners.toCbor PoolOwners.ofCbor
  reject (PoolOwners.ofList [hash, hash]) "duplicate requested owner"
  reject (PoolOwners.ofCbor (← hex ("82" ++ h ++ h))) "duplicate imported owners"
  let reward ← native (RewardAccount.create .testnet (.key hash))
  let emptyRelays ← native (Relays.ofList [])
  let config : PoolParameters.Config := {
    operatorKeyHash := hash, vrfKeyHash := vrf, pledge := 100, cost := 10,
    margin := margin, rewardAccount := reward, owners := owners, relays := emptyRelays,
    metadata := some metadata }
  let pool ← native (PoolParameters.create config)
  let rest := "18640ad81e820105581de0" ++ hash.toHex ++ "d9010281" ++ h ++ "80826175" ++ h32
  let expected := h ++ h32 ++ rest
  check (Hex.ofBytes pool.toCborGroup == expected) "native embedded parameter-group vector"
  prefixes pool.toCborGroup PoolParameters.ofCborGroup
  let poolWithBls ← native (PoolParameters.create { config with blsKey := some bls, relays := relays })
  check (poolWithBls.view.blsKey.isSome && poolWithBls.view.relays.values.length == 6) "BLS and all relays"
  prefixes poolWithBls.toCborGroup PoolParameters.ofCborGroup
  let poolCert ← native (Certificate.create (.poolRegistration pool))
  check (Hex.ofBytes poolCert.toCbor == "8a03" ++ expected) "pool certificate vector"
  let some (.poolRegistration observed) := poolCert.view | throw (IO.userError "missing pool view")
  check (observed.view.pledge == 100 && observed.view.cost == 10 &&
    observed.view.margin.numerator == 1 && observed.view.margin.denominator == 5 &&
    observed.view.operatorKeyHash == hash && observed.view.vrfKeyHash == vrf &&
    observed.view.rewardAccount == reward && observed.view.owners.hashes == [hash] &&
    observed.view.metadata.map PoolMetadata.url == some "u") "pool getters"
  let extended ← native (Certificate.create (.poolRegistration poolWithBls))
  prefixes extended.toCbor Certificate.ofCbor
  let nullGroup := h ++ h32 ++ "f6" ++ rest
  check (Hex.ofBytes (← native (PoolParameters.ofCborGroup (← hex nullGroup))).toCborGroup == nullGroup)
    "explicit null BLS group retains imported bytes"
  let nullCert := "8b03" ++ nullGroup
  check (Hex.ofBytes (← native (Certificate.ofCbor (← hex nullCert))).toCbor == nullCert) "null BLS certificate retains bytes"
  let nonminimal := "8a03" ++ h ++ h32 ++ "1a00000064" ++ (rest.drop 4).toString
  check (Hex.ofBytes (← native (Certificate.ofCbor (← hex nonminimal))).toCbor == nonminimal) "nonminimal certificate retained"
  reject (PoolParameters.ofCborGroup (← hex (h ++ h32 ++ "0000d81e820100581de0" ++ hash.toHex ++ "8080f6")))
    "pool margin zero denominator"
  let badPool := "8a03" ++ h ++ h32 ++ "0000d81e820001581de0" ++ hash.toHex ++ "8081" ++ badRelay ++ "f6"
  reject (Certificate.ofCbor (← hex badPool)) "malformed relay inside pool certificate"
  reject (Transaction.ofHex ("84a40080018002000481" ++ badPool ++ "a0f5f6")) "malformed relay inside transaction"
  let nulPool := "8a03" ++ h ++ h32 ++ "0000d81e820001581de0" ++ hash.toHex ++ "80808263610062" ++ h32
  reject (Certificate.ofCbor (← hex nulPool)) "nested metadata NUL"
  let paymentPool := "8a03" ++ h ++ h32 ++ "0000d81e820001581d60" ++ hash.toHex ++ "8080f6"
  reject (Certificate.ofCbor (← hex paymentPool)) "pool reward payment header"
  let cred := Credential.key hash
  let script := Credential.script hash
  let rewards ← pureValue (MirRewards.ofList [(cred, 5), (script, 7)])
  check (rewards.total == 12) "MIR pure total"
  reject (EIO.ofExcept (MirRewards.ofList [(cred, 1), (cred, 2)])) "duplicate MIR constructor"
  reject (EIO.ofExcept (MirRewards.ofList [(cred, -18446744073709551617)])) "MIR below CBOR integer minimum"
  reject (EIO.ofExcept (MirRewards.ofList [(cred, 18446744073709551616)])) "MIR above CBOR integer maximum"
  let signed ← pureValue (MirRewards.ofList [(cred, -1), (script, -18446744073709551616)])
  check (signed.total == -18446744073709551617) "MIR signed total"
  let mirCases : List (MirView × String) := [
    (.toOtherPot .reserves 10, "820682000a"),
    (.toOtherPot .treasury 18446744073709551615, "820682011bffffffffffffffff"),
    (.toStakeCredentials .treasury rewards, "82068201a28200" ++ h ++ "058201" ++ h ++ "07"),
    (.toStakeCredentials .reserves signed,
      "82068200a28200" ++ h ++ "208201" ++ h ++ "3bffffffffffffffff")]
  let mut mirCerts := []
  for (view, expectedMir) in mirCases do
    let mir ← native (Mir.create view)
    check (Hex.ofBytes mir.toCbor == expectedMir) "MIR literal vector"
    check ((← native (Mir.create mir.view)).toCbor == mir.toCbor) "MIR getters"
    let cert ← native (Certificate.create (.mir mir))
    check (cert.toCbor == mir.toCbor && cert.view.isSome) "MIR generic certificate"
    prefixes mir.toCbor Mir.ofCbor
    prefixes cert.toCbor Certificate.ofCbor
    mirCerts := mirCerts ++ [cert]
  reject (Mir.ofCbor (← hex ("82068200a28200" ++ h ++ "018200" ++ h ++ "02"))) "duplicate imported MIR"
  let negative ← native (Mir.ofCbor (← hex ("82068200a18200" ++ h ++ "20")))
  check ((← native (Mir.create negative.view)).toCbor == negative.toCbor)
    "imported negative MIR adjustment"
  let certs ← native (Certificates.ofList ([poolCert, extended] ++ mirCerts))
  let inputs ← native (InputSet.ofList [])
  let fee ← pureValue (Lovelace.ofNat 0)
  let body ← native (TransactionBody.create {
    inputs, outputs := #[], fee := fee, certificates := some certs })
  let tx ← native (Transaction.ofBody body)
  check ((← native (tx.certificateIndex extended)) == 1) "extended pool purpose index"
  check ((← native tx.body).view.certificates.map (fun cs => cs.values.length) == some 6) "complete body inspection"
  let importedBody := "a40080018002000481" ++ nonminimal
  let imported ← native (TransactionBody.ofCbor (← hex importedBody))
  check (Hex.ofBytes (← native (← native (Transaction.ofBody imported)).body).toCbor == importedBody)
    "exact imported pool body retained"
  for _ in [:15] do
    let rebuilt ← native (PoolParameters.create poolWithBls.view)
    let certificate ← native (Certificate.create (.poolRegistration rebuilt))
    check (certificate.toCbor == extended.toCbor) "repeated owned native references"
end Tests.Pools
