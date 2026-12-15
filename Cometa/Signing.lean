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

import Cometa.Wallet
import Cometa.Transaction
import Cometa.SubTransaction
import Cometa.BatchFee

/-! Replaceable signers with exact credential coverage and native signature checks.
Checks establish observed association and preservation, not spending authority,
script satisfaction, ledger acceptance, or correctness of native cryptography. -/
namespace Cometa.Signing

-- REQUESTS AND CHECKED RESPONSES ---------------------------------------------

/-- Exact frame to sign. Subtransaction IDs hash their own bodies. -/
inductive Target where
  /-- A complete top-level transaction. -/
  | transaction (value : Transaction)
  /-- A complete contextual subtransaction. -/
  | subTransaction (value : SubTransaction)

/-- Exact body ID that each returned signature must verify against. -/
def Target.id : Target → TransactionId
  | .transaction value => value.id
  | .subTransaction value => value.id

/-- Exact frame bytes made available to an external or hardware signer. -/
def Target.toCbor : Target → ByteArray
  | .transaction value => value.toCbor
  | .subTransaction value => value.toCbor

/-- Requested credential and optional derivation context. No key is inferred
from an address or a private wallet without explicit application policy. -/
structure Credential where
  /-- Expected native BLAKE2b-224 verification-key hash. -/
  keyHash : Hash 28
  /-- Five-level path for BIP32 backends; absent for raw Ed25519 backends. -/
  path : Option DerivationPath := none

/-- Untrusted signer request. `Signer.run` rejects duplicate credentials,
invalid paths, and more than 256 requested witnesses before calling the backend. -/
structure Request where
  /-- Exact immutable target frame. -/
  target : Target
  /-- Exact expected keys, with optional paths. Empty requests need no backend. -/
  credentials : List Credential

/-- User-replaceable signer. A callback may contact an external/hardware signer.
It receives the exact frame and returns untrusted witnesses. Errors propagate;
Cometa does not retry callbacks, submit transactions, or own callback resources. -/
structure Signer where
  /-- Produce only the requested key witnesses without changing the target. -/
  sign : Request → EIO Error VKeyWitnessSet

/-- Set equality between requested credentials and observed witness hashes,
including uniqueness on both sides. Order is irrelevant. -/
def Matches (expected observed : List (Hash 28)) : Prop :=
  expected.Nodup ∧ observed.Nodup ∧
  (∀ key ∈ expected, key ∈ observed) ∧ (∀ key ∈ observed, key ∈ expected)

instance (expected observed : List (Hash 28)) : Decidable (Matches expected observed) :=
  inferInstanceAs (Decidable (expected.Nodup ∧ observed.Nodup ∧
    (∀ key ∈ expected, key ∈ observed) ∧ (∀ key ∈ observed, key ∈ expected)))

/-- Pure validator for exact key-hash coverage; it makes no cryptographic claim. -/
def checkMatches (expected observed : List (Hash 28)) : Except Error (PLift (Matches expected observed)) :=
  if h : Matches expected observed then .ok ⟨h⟩
  else .error (.invalidInput "Signer returned missing, extra, or duplicate key hashes")

/-- Successful pure validation establishes exactly the stated membership relation. -/
theorem checkMatches_sound (expected observed : List (Hash 28))
    (success : (checkMatches expected observed).isOk = true) : Matches expected observed := by
  unfold checkMatches at success
  split at success <;> simp_all [Except.isOk, Except.toBool]

/-- Witnesses accepted for one exact request. Native signature verification is a
runtime check, not a theorem asserting correctness of the C cryptography. -/
structure Checked (request : Request) where
  private mk ::
  /-- Verified witness collection. -/
  witnesses : VKeyWitnessSet
  /-- Pure association evidence on the copied native public-key hashes. -/
  association : Matches (request.credentials.map Credential.keyHash)
    (witnesses.witnesses.map VKeyWitness.keyHash)

/-- Validate both exact credentials and every signature over the requested ID.
Useful when witnesses arrive asynchronously from an external signer. -/
def check (request : Request) (witnesses : VKeyWitnessSet) : EIO Error (Checked request) := do
  let relation ← EIO.ofExcept (checkMatches (request.credentials.map Credential.keyHash)
    (witnesses.witnesses.map VKeyWitness.keyHash))
  unless ← witnesses.verifyTransaction request.target.id do
    throw (.invalidInput "Signer witness does not verify against the exact requested body ID")
  return ⟨witnesses, relation.down⟩

private def validateRequest (request : Request) : Except Error Unit := do
  unless request.credentials.length ≤ 256 && (request.credentials.map Credential.keyHash).Nodup do
    throw (.invalidInput "Signing requires at most 256 unique credentials")
  for credential in request.credentials do
    if let some path := credential.path then
      let _ ← path.indices
  return ()

/-- Invoke a signer once, then validate its result. Empty requests return an empty
collection without invoking the backend. Exceptions propagate without retries. -/
def Signer.run (signer : Signer) (request : Request) : EIO Error (Checked request) := do
  let _ ← EIO.ofExcept (validateRequest request)
  let witnesses ← if request.credentials.isEmpty then VKeyWitnessSet.ofList [] else signer.sign request
  check request witnesses

-- BACKENDS -------------------------------------------------------------------

/-- Actual native encrypted software handler adapter. A raw Ed25519 wallet accepts
one credential without a path; a BIP32 wallet requires a path for every credential.
Capture a live scoped password: using this signer after scope closure fails. -/
def software (wallet : Wallet) (password : Secret) : Signer := ⟨fun request => do
  let _ ← EIO.ofExcept (validateRequest request)
  let paths := request.credentials.filterMap Credential.path
  unless paths.length == request.credentials.length ||
      (paths.isEmpty && request.credentials.length == 1) do
    throw (.invalidInput "Software signer requires all BIP32 paths or one pathless Ed25519 credential")
  let indices ← EIO.ofExcept (paths.mapM DerivationPath.indices)
  let sub := match request.target with | .subTransaction _ => true | _ => false
  let bytes ← (Internal.walletSign wallet.toEncrypted password request.target.toCbor sub
    (indices.foldl (· ++ ·) #[])).adapt (.native "Signing.software")
  VKeyWitnessSet.ofCbor bytes⟩

/-- Route credentials to independent signers by key hash. Duplicate routes and
unknown keys fail before any backend runs. Each backend response is checked for
its individual request before combining; routes run sequentially in input order. -/
def routed (routes : List (Hash 28 × Signer)) : Signer := ⟨fun request => do
  let _ ← EIO.ofExcept (validateRequest request)
  unless (routes.map Prod.fst).Nodup &&
      request.credentials.all (fun credential => (routes.map Prod.fst).contains credential.keyHash) do
    throw (.invalidInput "Signing routes must be unique and cover every requested credential")
  let mut witnesses := []
  for (key, signer) in routes do
    let credentials := request.credentials.filter (·.keyHash == key)
    unless credentials.isEmpty do
      let result ← signer.run ⟨request.target, credentials⟩
      witnesses := witnesses ++ result.witnesses.witnesses
  VKeyWitnessSet.ofList witnesses⟩

-- ATTACHMENT -----------------------------------------------------------------

/-- Sign and attach only verified key witnesses to a transaction, preserving its
body ID, body bytes, non-key witnesses, auxiliary data and validity. This operation
does not infer authority or check the final signed size/fee; use `checkFee` next. -/
def signTransaction (signer : Signer) (transaction : Transaction)
    (credentials : List Credential) : EIO Error Transaction := do
  let result ← signer.run ⟨.transaction transaction, credentials⟩
  transaction.addKeyWitnesses result.witnesses

/-- Attach verified key witnesses using the actual native subtransaction merge.
Reject conflicts and check the preserved body and exact merged key membership.
Native snapshots also check unchanged auxiliary data and non-key witness fields. -/
def addSubWitnesses (transaction : SubTransaction) (additions : VKeyWitnessSet) : EIO Error SubTransaction := do
  let before ← match transaction.witnesses.keys with
    | some value => pure value
    | none => VKeyWitnessSet.ofList []
  for existing in before.witnesses do
    for incoming in additions.witnesses do
      if existing.verificationKey == incoming.verificationKey && existing.signature != incoming.signature then
        throw (.invalidInput "Conflicting subtransaction signatures")
  unless (← before.verifyTransaction transaction.id) && (← additions.verifyTransaction transaction.id) do
    throw (.invalidInput "Subtransaction signature does not verify against its body ID")
  if additions.witnesses.isEmpty then return transaction
  let bytes ← (Internal.subApplyVkeys transaction.toCbor additions.toCbor)
    |>.adapt (.native "Signing.addSubWitnesses")
  let result ← SubTransaction.ofCbor bytes
  unless result.id == transaction.id && result.body.toCbor == transaction.body.toCbor do
    throw (.invalidInput "Native signing changed the subtransaction body")
  let some observed := result.witnesses.keys
    | throw (.invalidInput "Native signing omitted subtransaction keys")
  let _ ← EIO.ofExcept (VKeyWitnessSet.checkMerge before additions observed)
  return result

/-- Sign the exact subtransaction body, then attach through checked native merging.
Install signed subtransactions into the parent before requesting parent signatures;
rebuilding the parent can change its ID and requires renewed script evaluation. -/
def signSubTransaction (signer : Signer) (transaction : SubTransaction)
    (credentials : List Credential) : EIO Error SubTransaction := do
  let result ← signer.run ⟨.subTransaction transaction, credentials⟩
  addSubWitnesses transaction result.witnesses

/-- Price the actual signed whole batch with native fee logic and check its
serialized size against protocol limits. Complete spending/reference resolution is
required. This neither rebalances a signed body nor establishes ledger validity. -/
def checkFee (transaction : Transaction) (resolved : List UTxO)
    (parameters : ProtocolParameters) : EIO Error Fee.BatchQuote := do
  let quote ← Fee.batchQuote transaction resolved parameters
  let size ← Fee.transactionSize transaction
  unless transaction.fee.value ≥ quote.total.value &&
      (parameters.view.maxTxSize == 0 || size ≤ parameters.view.maxTxSize) do
    throw (.invalidInput "Signed transaction exceeds its fee or maximum-size allowance; rebuild before signing again")
  return quote
end Cometa.Signing
