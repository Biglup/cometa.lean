<!--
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
-->

<div align="center">
  <a href="https://cometa.dev/" target="_blank">
    <img align="center" width="300" src="assets/cometa_lean.png" alt="Cometa.lean">
  </a>
</div>

<br>

<div align="center">

![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)
[![Twitter Follow](https://img.shields.io/twitter/follow/BiglupLabs?style=social)](https://x.com/BiglupLabs)

</div>

<hr>

# Cometa.lean

Native Cardano transaction construction and inspection for Lean 4.
The native adapter uses cardano-c **2.0.0-rc.9**; the toolchain is pinned to
**Lean 4.36.0**.

The API constructs typed ledger components, complete witnesses and contextual
transaction batches through cardano-c. Whole-batch building, encrypted wallets,
replaceable signers and bounded Blockfrost workflows support preparation, signing,
submission and confirmation. Native address factories, Plutus parameter application
and explicit historical encodings are also available. See the
[coverage ledger](docs/api-coverage.md) for the remaining parity gaps and limits.
Proofs describe Lean models and checked observations; they do not verify all
cardano-c behavior or establish ledger acceptance.

## Build

Install the pinned Lean toolchain with Elan, Python 3.12+, and a C11 compiler.
Linux x86_64 requires glibc 2.33 or newer.

```sh
lake build
lake test
```

Lake prepares the native dependency automatically, including when Cometa is used
from another package. Downloads are version-pinned and SHA256-checked; subsequent
builds verify and reuse the local installation. See the
[development guide](docs/development.md) for offline setup, platform scope,
independent-consumer checks, memory checks, and API documentation generation.

## Examples

| Program | Workflow |
| --- | --- |
| [InspectAddress.lean](Examples/InspectAddress.lean) | Parse a recipient and amount, then construct an ordered payment plan. |
| [InspectTransaction.lean](Examples/InspectTransaction.lean) | Read transaction CBOR, calculate its ID, and inspect its fee, inputs, and output summaries. |
| [BuildOutput.lean](Examples/BuildOutput.lean) | Construct a multi-asset output, check its encoding through C, and decode its assets, inline datum and reference script. |
| [BuildTransaction.lean](Examples/BuildTransaction.lean) | Read a supplied UTxO, create payment and change outputs, and assemble an unsigned transaction with explicit fee and validity. |
| [InspectTransactionCosts.lean](Examples/InspectTransactionCosts.lean) | Calculate native fees, output minimum ADA and serialized sizes from caller-supplied prices and resolved reference inputs. |
| [BuildProposalTransaction.lean](Examples/BuildProposalTransaction.lean) | Propose a protocol update, account for an explicit deposit/fee, and inspect the proposing redeemer index. |
| [BuildPoolRegistration.lean](Examples/BuildPoolRegistration.lean) | Construct pool parameters, owners and relays, optionally attach public BLS material, and assemble with an explicit deposit and fee. |
| [BuildGovernanceTransaction.lean](Examples/BuildGovernanceTransaction.lean) | Register/delegate stake, attach governance votes, account for an explicit deposit/fee, and inspect purpose indices. |
| [BuildPlutusTransaction.lean](Examples/BuildPlutusTransaction.lean) | Build datum/redeemer/script witnesses, calculate the native commitment, and assemble with explicit fee/budgets. |
| [AttachBootstrapWitnesses.lean](Examples/AttachBootstrapWitnesses.lean) | Verify external Byron bootstrap signatures and replace witnesses with commitment checks. |
| [AttachScriptWitnesses.lean](Examples/AttachScriptWitnesses.lean) | Attach typed native/Plutus script envelopes while preserving body identity and other payloads. |
| [AttachKeyWitnesses.lean](Examples/AttachKeyWitnesses.lean) | Verify externally supplied key signatures and merge them while preserving the transaction body and other payloads. |
| [BuildMetadataTransaction.lean](Examples/BuildMetadataTransaction.lean) | Build labeled metadata, commit its native hash, and attach the exact payload to an unsigned transaction. |
| [WithdrawRewards.lean](Examples/WithdrawRewards.lean) | Add a reward withdrawal to a supplied UTxO and return the combined value, less an explicit fee, in an unsigned transaction. |

All are complete single-file programs. Construction examples produce unsigned
transactions; signing and connected workflows appear below. No example output
implies network submission unless its explicit delivery operation succeeds.

### Inspect an address

[InspectAddress.lean](Examples/InspectAddress.lean) contains the complete program,
including argument validation and error reporting:

```sh
lake exe inspectAddress \
  addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz \
  2000000
```

Address parsing returns `EIO Error Address`. Amount validation and payment
construction return `Except Error ...`; combine that pure validation before
lifting it once into the effectful workflow. Parsed addresses are ordinary
Lean-owned values, with no native handles for callers to release.

`Plan.payTo` constructs a single-payment plan; `++` appends plans while retaining
order and duplicate payments. `Plan.totalLovelace_append` proves that composition
adds their requested lovelace totals. These totals exclude fees and deposits.

### Inspect a transaction

Run the example with the included synthetic, unsigned transaction:

```sh
lake exe inspectTransaction Examples/transaction.cbor.hex
```

It prints the transaction ID, declared fee and script-validity flag, spending
inputs, and each ordinary output's address and lovelace component. The fixture
spends a nonexistent input; it is for offline inspection, not submission.

The library API keeps the effectful parsing step separate from pure observations:

```lean
def inspect (cborHex : String) : EIO Cometa.Error String := do
  let transaction ← Cometa.Transaction.ofHex cborHex

  let identifier := transaction.id
  let fee := transaction.fee
  return s!"{identifier}: {fee} lovelace in fees"
```

`Transaction.toCbor` preserves every supplied byte, including body encoding,
witnesses, and outer framing. Output summaries retain complete native-reserialized
CBOR through `output.toCbor`; their `lovelace` field is only the ada component.
Parsing does not validate signatures, scripts, balances, or ledger acceptance.

### Construct a multi-asset output

```sh
lake exe buildOutput \
  addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz \
  11111111111111111111111111111111111111111111111111111111 \
  616263 1 2000000
```

This constructs an output holding 2 ADA and one unit of asset name `abc` under the
supplied synthetic policy. It attaches constructor data and a native timelock
reference script. It does not mint that asset or submit a transaction.

`Value` supports exact signed addition, subtraction, and scaling. Duplicate assets
add and zero totals disappear when inspecting or encoding the bundle. An output
must pass `Value.checkOutput`; mint/burn serialization uses separate signed bounds.
`Output.create` accepts all three datum forms and an optional reference script.
It returns `EIO Error Output`: cardano-c constructs the output and writes its CBOR.

`Script.ofNative` covers signatures, all/any/threshold combinations, and validity
bounds, and require-guard credentials. `Script.ofPlutus` supports V1 through V4 as opaque compiled programs, with
native-computed hashes. `PlutusData` covers constructors, ordered maps/lists,
arbitrary integers, and bytes; imported datum encodings retain their identity.
Language support does not imply activation on a particular network.

`Value.quantity_add` proves per-asset conservation under addition, and
`Value.checkOutput_sound` proves the validator's quantity guarantee.
`Output.checkNativeEncoding` runs the real C codec and returns bytes with evidence
of equality to this output's cached native encoding. That evidence is specific to the
checked result, not a universal proof of the C serializer.

## Documentation and conventions

Public definitions document their units, bounds, errors, and effects in Lean doc
comments. [CODING_CONVENTIONS.md](CODING_CONVENTIONS.md) describes layout, section
separators, validation, FFI ownership, and proof boundaries. The
[development guide](docs/development.md#api-documentation) explains how to build
the doc-gen4 reference locally.

The [implementation plan](docs/implementation-plan.md) records this milestone
and the remaining work toward complete transaction assembly, wallets, providers, and a
complete build/sign/submit workflow. The [coverage contract](docs/api-coverage.md)
requires full transaction-building parity, replaceable providers/evaluators/coin
selectors, and direct access to native instances with explicit proof boundaries.

Licensed under [Apache-2.0](LICENSE).

Release archives and the manual publication workflow are described in
[Releasing](docs/releasing.md). Reservoir indexes the GitHub repository; there is
no separate package upload to Reservoir.

### Inspect complete output fields

`Output.ofCbor` decodes legacy arrays and map outputs into checked addresses,
asset quantities, datum forms, and reference scripts. Use `EncodedOutput` when
the original representation must survive inspection:

```lean
def inspectOutput (bytes : ByteArray) : IO Unit := do
  let encoded ← (EncodedOutput.ofCbor bytes).toIO (IO.userError ∘ toString)
  let output := encoded.toOutput

  IO.println s!"Recipient: {output.address}"
  for (asset, quantity) in output.value.val.toList do
    IO.println s!"{asset}: {quantity}"

  if let some script := output.referenceScript then
    IO.println s!"Reference script: {script.hash.toHex}"
  IO.println s!"Original CBOR: {Hex.ofBytes encoded.toCbor}"
```

`encoded.toCbor` returns the exact imported bytes; `output.toCbor` produces a
cached map encoding produced by the native writer. `Script.ofCbor` and `EncodedPlutusData.ofCbor` likewise retain
imported bytes and their native-computed hashes while exposing `view` and
`toData`. Native-backed semantic decoders return `EIO Error` through `Value.ofOutputCbor`,
`Value.ofMintCbor`, `NativeScript.ofCbor`, and `PlutusData.ofCbor`.
These checks validate component structure and representable bounds, not ledger
acceptance. Native scripts include all seven pinned alternatives, including
Dijkstra require-guard scripts; availability still depends on the target era.

### Native implementation and Lean proofs

Parsing and serialization use cardano-c constructors, readers, getters, and
writers for credentials, values, mint maps, Plutus data, scripts, and outputs.
Lean owns copied snapshots and checks their public invariants; there is no Lean
CBOR encoder or decoder. `PlutusData.toCbor`, `NativeScript.toCbor`,
`Credential.toCbor`, and value codecs expose native effects through `EIO`.
Byte accessors on already encoded objects simply return cached bytes.

`Value` arithmetic and `Plan` composition are pure specification/convenience
models. Their theorems describe those models and executable validators, not the
native algorithms. Native parsing is not ledger validation: the pinned datum
reader accepts oversized byte leaves, and its multi-asset reader coalesces
repeated policy maps. Imported encoded wrappers retain the supplied bytes.

## Assemble an unsigned transaction

The single-file example uses a synthetic 5 ADA UTxO fixture and the native input,
output, body, and transaction constructors:

```sh
lake exe buildTransaction Examples/utxo.cbor.hex \
  addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz \
  2000000 170000 100000000
```

It prints an unsigned transaction containing the payment and change. The fixture
is offline and does not identify a real spendable output. Fee, validity, minimum
ada, UTxO freshness, script evaluation and witnesses must be handled before a
transaction can be submitted.

`TransactionBody.create` exposes explicit fee/validity, signed minting, auxiliary
and script-data hashes, collateral and return/total, reference inputs, key/script
guards, reward withdrawals, network, treasury value and donation. Native code performs construction,
serialization and inspection. `Transaction.ofBody` creates an empty native witness
set and assembles the transaction while retaining the original body encoding.

`InputSet` checks uniqueness of the actual native result. `checkDisjoint` returns
evidence about two observed sets; the caller chooses when an era/workflow requires
that relationship. `UTxO` pairs a reference with a complete resolved output without
asserting that it is unspent on chain.

Imported bodies preserve all bytes, including fields not yet covered by typed
constructors. `hasAdditionalFields` reports those fields; `toConfig` refuses a
reconstruction that would drop them. Rebuilding modeled fields can still normalize
encodings. The native writer omits empty guards, so construction explicitly rejects
`guards := some []`; imported empty guards remain preserved during assembly.

### Reward withdrawals

Construct key or script reward accounts with `RewardAccount.create`, or parse an
existing Bech32 account with `RewardAccount.ofString`. `Withdrawals.ofList` binds
the native withdrawal map and rejects duplicate accounts. Zero withdrawals are
retained, which also permits the zero-amount script-withdrawal pattern.

```lean
let account ← RewardAccount.ofString rewardAddress
let amount ← EIO.ofExcept (Lovelace.ofNat 2000000)
let withdrawals ← Withdrawals.ofList [⟨account, amount⟩]

let body ← TransactionBody.create {
  inputs, outputs, fee
  withdrawals := some withdrawals
  invalidAfter := some 100000000 }
let transaction ← Transaction.ofBody body
```

The complete example includes input loading, output construction and error handling:

```sh
lake exe withdrawRewards Examples/utxo.cbor.hex \
  stake_test1uqehkck0lajq8gr28t9uxnuvgcqrc6070x3k9r8048z8y5gssrtvn \
  2000000 170000 100000000
```

It uses an explicit 2 ADA reward amount and returns 6.83 ADA from the synthetic
5 ADA input after the supplied fee. Actual rewards, registration, input freshness,
fees, witnesses and script execution must be resolved for a live transaction.
`Withdrawals.accounts_unique` proves uniqueness of the checked native snapshot;
it does not prove that the accounts have rewards or that withdrawal is authorized.

### Metadata and auxiliary data

`Metadatum` supports integers, binary leaves, UTF-8 text, ordered lists and maps.
`Metadata.ofList` checks unique UInt64 labels and the 64-byte byte/text leaf limit.
All CBOR construction and parsing use cardano-c.

```lean
let metadata ← Metadata.ofList [(674, .text "Hello from Lean")]
let auxiliary ← AuxiliaryData.create { metadata := some metadata }

let body ← TransactionBody.create {
  inputs, outputs, fee
  auxiliaryDataHash := some auxiliary.hash }
let transaction ← Transaction.withAuxiliaryData body auxiliary
```

Assembly rejects a missing or mismatched body commitment and checks that the
native result preserved the body ID and exact auxiliary payload. The complete
program reads a UTxO, builds its return output and handles errors:

```sh
lake exe buildMetadataTransaction Examples/utxo.cbor.hex \
  674 "Hello from Lean" 170000 100000000
```

`AuxiliaryData.Config` also accepts native scripts and Plutus V1–V4 programs,
keeping absent fields distinct from present empty collections. Auxiliary scripts
are payloads, not witnesses. `Transaction.auxiliaryData` inspects imported payloads;
`AuxiliaryData.checkCommitment` returns evidence of equality with a supplied hash.
These checks do not establish schema validity, script execution or ledger acceptance.

### Externally supplied key witnesses

Each external signer signs the exact transaction ID bytes. Construct a witness
from its public key/signature or import a CBOR witness collection:

```lean
let witness ← VKeyWitness.create verificationKey signature
let additions ← VKeyWitnessSet.ofList [witness]
let witnessed ← transaction.addKeyWitnesses additions
```

`addKeyWitnesses` verifies existing and new signatures through cardano-c, rejects
conflicting signatures, and runs the native merge. It checks the body, auxiliary
data, declared validity and other native-serialized witness fields are unchanged.
Adding an identical witness is idempotent. Key-witness CBOR framing can normalize.

Run the complete file-based example with public synthetic fixtures:

```sh
lake exe attachKeyWitnesses Examples/transaction.cbor.hex \
  Examples/key-witnesses.cbor.hex
```

The two signatures verify cryptographically, but this fixture spends a nonexistent
input. Signature checks do not establish signer completeness, spending authority,
script execution or ledger acceptance. `VKeyWitnessSet.checkMerge` supplies proved
contents-preservation evidence for observed results; it does not prove the native
Ed25519 implementation. Wallet signing remains separate implementation work; complete witness construction
and checked assembly are described below.

### Script witnesses

Attach existing `Script` values as witnesses, independently of auxiliary and reference
scripts. Script hashes include the language discriminator; repeated hashes in a
request are rejected, and hashes already present in the transaction are idempotent.

```lean
let script ← Script.ofNative (.signature keyHash)
let witnessed ← transaction.addScriptWitnesses [script]
let snapshot ← witnessed.scriptWitnesses
```

New collections use CBOR tag 258 by default; pass `false` to create untagged
collections. Existing tags are retained. Inspection distinguishes absent and empty
collections through `snapshot.tagged`; native serialization can omit empty fields.
The checked snapshot has unique script hashes, and the merge validator proves the
observed hash union. It does not prove collision resistance or native correctness.

The file-based example accepts one or more `[language, script]` envelope files:

```sh
lake exe attachScriptWitnesses Examples/transaction.cbor.hex \
  Examples/script-native.cbor.hex Examples/script-plutus-v3.cbor.hex
```

These are synthetic serialization fixtures. The native script references a public
test key; the Plutus bytes are an opaque test payload, not an evaluated program.
Attachment preserves body/auxiliary bytes and checks other native-serialized
witness fields. It does not compute script-data hashes, add datums/redeemers,
evaluate scripts, establish spending authority, balance or submit a transaction.

### Complete witness assembly and script-data commitments

`WitnessSet` covers all nine native witness fields, including `BootstrapWitnessSet`,
`DatumSet` and `Redeemers`. `RedeemerTag` includes spend, mint, certifying, reward,
voting, proposing and guarding. `ExUnits` stores declared memory and CPU budgets;
these are not measured execution costs.

```lean
let datum ← EncodedPlutusData.ofData (.integer 1)
let redeemer ← Redeemer.create .spend 0 datum { memory := 10, steps := 20 }
let witnesses ← WitnessSet.create {
  scripts := [script]
  datums := some (← DatumSet.ofList [datum])
  redeemers := some (← Redeemers.ofList [redeemer]) }
let models ← protocolModels.select [.v3]
let commitment ← witnesses.scriptDataHash models
let body ← TransactionBody.create {
  inputs, outputs, fee, scriptDataHash := commitment }
let transaction ← Transaction.withWitnesses body witnesses models
```

Select the actual executed languages' cost models, including reference scripts.
The native hash handles cached legacy redeemers, datum-only transactions and V1's
special language-view encoding. Empty script data returns no commitment. Unknown
imported cost-model IDs are retained for inspection and rejected for hashing.

`WitnessSet.merge` rejects conflicting signatures or redeemer pointers and checks
all observed members against a proved union validator. It reconstructs collections,
which can change the script-data commitment. `Transaction.replaceWitnesses` checks
that commitment against the existing body and rejects a change; it never rewrites
a signed body. `Transaction.body` extracts the exact cached body and
`Transaction.redeemerIndex` finds a supplied pointer in native canonical order.
Signature verification remains explicit through `WitnessSet.verifySignatures`.

Both complete file-based workflows run with public synthetic fixtures:

```sh
lake exe buildPlutusTransaction Examples/utxo.cbor.hex \
  Examples/script-plutus-v3.cbor.hex Examples/datum.cbor.hex \
  Examples/redeemer-data.cbor.hex Examples/cost-models.cbor.hex \
  addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz 170000 10 20
lake exe attachBootstrapWitnesses Examples/transaction.cbor.hex \
  Examples/bootstrap-witnesses.cbor.hex Examples/empty-cost-models.cbor.hex
```

The Plutus fixture uses opaque program bytes and a short synthetic cost model; it
is an assembly demonstration, not an executable or submit-ready transaction.
Neither example evaluates scripts, checks input/address authority, supplies
collateral, balances protocol fees, unlocks a wallet or submits. The bootstrap
fixture uses a public external signature; address association and complete signer
coverage remain contextual checks.

## Certificates and governance voting

`Certificate.create` accepts nineteen `CertificateView` alternatives: legacy stake
registration/deregistration, stake delegation, pool retirement, genesis delegation,
explicit-deposit registration/unregistration, vote delegation and combined
stake/vote registration/delegation, committee authorization/resignation, and DRep
registration/unregistration/update, pool registration and both MIR forms. `DRep` represents credential, always-abstain and
always-no-confidence targets. Optional `Anchor` values carry a metadata URL and
32-byte content hash; construction does not fetch or verify metadata.

`Certificates.ofList` preserves order and duplicates using the native tagged
writer. `Certificate.ofCbor` retains exact bytes and provides typed views for all
nineteen native variants, including pool registration and MIR.
`VotingProcedures.ofList` accepts all five voter identities and three vote choices,
rejecting duplicate voter/action pairs before native map insertion. Imported empty
per-voter maps are rejected because the native parser drops them; the empty outer
map is supported. Anchor URLs require 1–128 UTF-8 bytes without embedded NULs.

Set `TransactionBody.Config.certificates` and `.votingProcedures` to include these
components. `Transaction.certificateIndex` and `.voteIndex` call the native purpose
index functions. Voter purpose order differs from CBOR map order: script voters
precede key voters within each role. These indices support redeemer construction;
they do not assert voting eligibility, stake state or witness completeness.

```sh
lake exe buildGovernanceTransaction Examples/utxo.cbor.hex \
  11111111111111111111111111111111111111111111111111111111 \
  2222222222222222222222222222222222222222222222222222222222222222 \
  0 2000000 170000
```

This offline example uses synthetic identities and an asserted deposit. It emits
an unsigned transaction; protocol-aware balancing and governance-state validation
remain separate work. Contextual
body fields are still tracked in the [coverage matrix](docs/api-coverage.md).

## Pool registration and MIR certificates

`PoolParameters.create` combines operator/VRF hashes, pledge and fixed cost,
a checked `UnitInterval` margin, reward account, `PoolOwners`, `Relays`, optional
`PoolMetadata` and optional `BlsKey`. `Relay.create` supports address relays with
optional IPv4/IPv6 and port, DNS host relays, and service-record DNS relays.
`IPv4.ofBytes` and `IPv6.ofBytes` check the address width. Ports retain the
important distinction between absent and zero. DNS strings require 1–64 UTF-8
bytes without NUL; pool metadata accepts the native 0–128-byte URL range without
NUL. Neither API performs network requests or verifies remote metadata hashes.

`BlsKey.create` checks the native 96-byte public-key and 48-byte proof widths. It
does not verify curve membership or proof of possession. Adding a BLS key selects
the native extended pool-certificate encoding; applicability to a particular era
is a separate ledger question. The example's BLS fixture contains synthetic public
bytes and is only a serialization fixture.

`PoolParameters.toCborGroup/ofCborGroup` expose the native embedded sequence of
nine fields (ten with a BLS key or explicit null slot), without an enclosing array.
Imported groups and certificates retain exact bytes. Reconstruction follows the
native writer and omits an explicit null BLS slot; it can also normalize collection
framing. Use `Certificate.create (.poolRegistration parameters)` to construct the
complete certificate, then include it in `TransactionBody.Config.certificates`.

```sh
lake exe buildPoolRegistration Examples/utxo.cbor.hex \
  11111111111111111111111111111111111111111111111111111111 \
  2222222222222222222222222222222222222222222222222222222222222222 \
  stake_test1uqehkck0lajq8gr28t9uxnuvgcqrc6070x3k9r8048z8y5gssrtvn \
  11111111111111111111111111111111111111111111111111111111 \
  relay.example 1000000 340000000 1 20 2000000 170000
```

Append `Examples/pool-bls.cbor.hex` to exercise the extended encoding. The explicit
deposit and fee are synthetic caller inputs, not protocol estimates. The program
constructs an unsigned transaction without signing or submission.

`Mir.create` supports `.toOtherPot` and `.toStakeCredentials`, with either reserves
or treasury as the source. `MirRewards.ofList` proves credential uniqueness,
checks the signed CBOR integer range and `total` sums in unbounded `Int`.
Transfers between pots use UInt64; reward-map adjustments can be negative.
`Certificate.create (.mir mir)` adds the result to ordinary body assembly.
No genesis authority, pot balance or era-validity check is implied.

## Proposals and protocol updates

`ProtocolUpdate.create` accepts a sparse `ProtocolUpdate.Config` covering all 56
fields supported by the pinned native library (keys 0–56 except 15). Every field
is optional. `some none` represents an explicitly unbounded `maxPledgeLeverage`,
an explicit null `perasBootstrapRound`, or neutral `extraEntropy`; `none` omits
those fields entirely. Non-neutral entropy is a checked 32-byte hash.
`NonnegativeRational` permits values above one and checks a positive denominator.
Voting thresholds use `UnitInterval`; protocol-specific bounds and era activation
remain the caller's responsibility.

`ProposalAction` supports parameter changes, hard forks, treasury withdrawals,
no-confidence motions, committee updates, new constitutions and informational
actions. `Constitution`, `CommitteeCredentials` and `CommitteeMembers` provide
their typed dependencies. `Proposal.create` combines an explicit deposit, reward
return account, action and anchor. `Proposals.ofList` retains order and repeated
entries, matching the native collection; it does not establish ledger uniqueness.
`TransactionBody.Config.proposals` binds body key 20, and
`Transaction.proposalIndex` finds the first native serialized match for a proposing
redeemer. Missing proposals return an error.

```lean
let update ← ProtocolUpdate.create { maxTxSize := some 16384 }
let proposal ← Proposal.create deposit rewardAccount
  (.parameterChange update none none) anchor
let proposals ← Proposals.ofList [proposal]
let body ← TransactionBody.create {
  inputs, outputs, fee, proposals := some proposals }
let transaction ← Transaction.ofBody body
let index ← transaction.proposalIndex proposal
```

`ProposedUpdates.ofList` and `LegacyUpdate.create` bind genesis-delegate updates
and their epoch at body key 6. These are distinct ledger workflows; support in
the codec does not imply both are accepted in the same era. Imported wrappers
retain their original bytes; reconstruction uses native writers and may normalize
inner encodings. Sparse update import rejects unknown/duplicate keys and requires
a definite-length map, matching the pinned native reader.

```sh
lake exe buildProposalTransaction Examples/utxo.cbor.hex \
  stake_test1uqehkck0lajq8gr28t9uxnuvgcqrc6070x3k9r8048z8y5gssrtvn \
  https://example.com/proposal \
  2222222222222222222222222222222222222222222222222222222222222222 \
  16384 2000000 170000
```

The example prints an unsigned transaction. Deposits, fees, parameter values and
anchor commitments are supplied by the caller; no network, eligibility, signing
or submission check is performed. Contextual body construction is available below; protocol-aware balancing remains open.

## Protocol snapshots and transaction costs

`ProtocolParameters.create` constructs all 56 native parameter fields from an
explicit `Config`, then reads them back into an immutable snapshot. The fields
include the complete sparse-update families above, with native optional values
preserved. `applyUpdate` changes only fields present in a `ProtocolUpdate`.
`nativeDefaults` exposes constructor placeholders for tests and examples: it does
not fetch current parameters or identify a network. The native full snapshot has
no CBOR codec, so this API does not invent one.

The native full-snapshot setters impose additional bounds on newer fields:
UInt32 for reference-script sizes/stride, Leios period lengths and endorser sizes,
Peras candidate age/bootstrap round; UInt16 for Leios committee size and Peras
boost/committee size. `maxValueSize` must fit nonnegative Int64, with a checked
proof on every snapshot. Zero stride retains the native constructor's default-tier
sentinel. Sparse updates can therefore contain a value that full-context
construction rejects; the error is propagated.

The `Fee` API calls the native fee and size functions:

| API | Result |
| --- | --- |
| `coinSize`, `outputSize`, `scriptSize`, `transactionSize` | Native byte sizes; script size excludes the language envelope |
| `minimumAda` | Fixed-point minimum output lovelace for an explicit per-byte price |
| `linear` | Constant plus per-byte fee for actual body, witnesses and auxiliary data |
| `referenceScriptsWithPrice` | Reference-script charge using native 25,600-byte tiers and multiplier 6/5 |
| `referenceScripts` | Reference-script charge using the parameter snapshot's tier settings |
| `scripts` | Declared execution-budget price plus reference-script charges, with native default tiers |
| `minimum` | Native total fee for the actual transaction and full parameter snapshot |
| `totalExUnits` | Native aggregate of declared redeemer budgets, with overflow protection |

`minimum` and `scripts` require an exact, duplicate-free resolution of the
transaction's reference inputs. Distinct UTxOs containing the same script each
contribute bytes. These legacy top-level helpers reject contextual bodies; use
`batchQuote` for complete spending/reference resolution across a batch. No witness estimates, evaluation or balancing are implied. Recompute
a fee after changing the transaction: the native fee frame excludes the validity
flag, while `transactionSize` measures the full native serialization.

Execution charges use native exact rational arithmetic and ceiling of the sum;
reference charges floor the total tiered price. The adapter rejects overflowing
redeemer sums before the native unchecked aggregator, and applies a conservative
maximum-intermediate-product bound before native minimum-ADA multiplication.
Native fee overflow errors are propagated.

```sh
lake exe inspectTransactionCosts Examples/transaction.cbor.hex \
  44 155381 4310 577/10000 721/10000000 15/1
```

These are illustrative caller-supplied prices, not a claim about current network
parameters. The fixture reports 90 serialized bytes, a 159297-lovelace minimum fee,
and an 857690-lovelace output minimum. Optional trailing arguments are public UTxO
files resolving every reference input. The example only inspects costs; it does
not sign or submit anything.


## Contextual batches

`SubTransactionBody.Config` exposes every pinned native subtransaction field.
`SubTransaction.create` assembles witnesses and optional auxiliary data after
checking their commitments; `SubTransactions.ofList` preserves application order
and rejects repeated body IDs. Top-level `TransactionBody.Config` now includes
`subTransactions`, `requiredTopLevelGuards`, `directDeposits`,
`accountBalanceIntervals`, and `startingAccountBalanceIntervals`.

`DirectDeposits`, `RequiredGuards`, and `AccountBalanceIntervals` construct
nonempty native maps with unique identities. Required guards carry optional
Plutus datums. Balance constraints support exact amounts or half-open ranges,
with independently optional lower and upper bounds; at least one bound is required.
These are caller-supplied assertions, not fetched balances or executed guards.

```sh
lake exe buildContextualTransaction Examples/contextual-fee-utxo.cbor.hex \
  Examples/utxo.cbor.hex \
  stake_test1uqehkck0lajq8gr28t9uxnuvgcqrc6070x3k9r8048z8y5gssrtvn \
  1000000 170000 0
```

The example builds a deposit subtransaction and a separate fee-funded top-level
transaction, with a required guard and starting-balance constraint. It prints
unsigned CBOR and both IDs. It checks distinct spending references and nonnegative
change, but does not establish current balances, fee sufficiency, authorization,
script validity, contextual-era activation or ledger acceptance. `Fee.batchQuote` supports full native fee quotation with all spending/reference
inputs resolved.


## Checked coin selection

`CoinSelector` is an injectable effectful interface. Use `selector.select request`
to validate results from a native or custom backend. `selectRaw` deliberately
exposes untrusted observations for inspection and testing.

```lean
let selector := CoinSelector.randomImproveWithOptions 42 .minimal
let checked ← selector.select {
  available := walletUtxos
  preselected := requiredUtxos
  target := paymentValue + Value.lovelace explicitFee.value
  changeAddress
  parameters
  outputsToCover := some paymentOutputs
  maxInputs := some 20 }
let inputs ← InputSet.ofList (checked.result.selected.map UTxO.reference)
```

Native factories include `largestFirst`, `randomImprove`, `randomImproveWithSeed`,
and `randomImproveWithOptions` (`minimal` or `optimal`). Each request creates and
releases a real native instance. Seeded calls restart the supplied seed, so repeatable
results require identical inputs, ordering, hints and parameters. The unseeded
factory uses native default seeding. Failures never silently switch strategies.

`available` is the complete pool and includes `preselected` with identical resolved
outputs. The adapter accounts for the pinned native factories' different pool
conventions. `outputsToCover` supplies distribution hints; `target` remains the
sole balance requirement. `maxValueSize = 0` disables the native size limit.

Custom backends are ordinary closures:

```lean
let custom : CoinSelector := { selectRaw := mySelectionFunction }
let checked ← custom.select request
let checkedThroughC ← custom.throughNative.select request
```

`throughNative` invokes the closure through an actual native selector interface,
copying the native request to Lean and the result back through native collections.
Calls are synchronous and reentrant; structured callback errors propagate unchanged.
No callback or native handle survives a call.

Checked results carry proofs of unique references, complete pool partition,
preselection retention, exact signed-model conservation, destination and count
constraints. They also record native minimum-ADA and value-size observations and
proofs that change satisfies those observations. These proofs do not assert native
algorithm correctness, optimality, input availability or ledger validity. Native
aggregate coin is conservatively limited to nonnegative Int64; extreme minimum-ADA
products are rejected before native unchecked arithmetic.

The sixteenth complete consumer workflow selects inputs and constructs an unsigned
payment using explicit protocol price, value-size limit, fee and seed:

```sh
lake exe selectTransactionInputs \
  addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz \
  addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz \
  2000000 170000 4310 5000 42 \
  Examples/utxo.cbor.hex Examples/contextual-fee-utxo.cbor.hex
```

Only the two selector-relevant protocol fields are populated in this example;
other constructor defaults remain placeholders. The example checks payment/change
minimum ADA and local conservation. It does not estimate witness fees, sign,
submit, query a provider or establish ledger acceptance.


## Evaluate scripts and apply budgets

`TxEvaluator.native` binds the native top-level and subtransaction evaluators.
Requests provide the exact transaction, resolved spending/reference inputs for
all levels, cost models, protocol major, slot-time mapping and an aggregate cap
for the returned level. `TxEvaluator.evaluate` checks unique complete resolution,
safe time conversion, unchanged redeemer pointers/data and both budget totals.
`Evaluation.Result` carries proofs about those observations, not about C execution.

```lean
let request : Evaluation.Request := {
  transaction, resolvedInputs, costModels, protocolMajor := 12,
  slots := ⟨0, 0, 1000⟩, maximumExUnits := ⟨1000000, 1000000000⟩ }
let evaluated ← TxEvaluator.native.evaluate request
let updated ← evaluated.applyBudgets commitmentModels
```

Both native targets execute the **whole batch**, under the native shared hard limit
of 100 billion CPU steps / 100 million memory units. Only the selected level's
budgets are returned and checked against `maximumExUnits`. Use
`target := .subTransaction index` for a zero-based ordered subtransaction target.
Subtransaction budget updates additionally require explicit enclosing language
views: `evaluated.applyBudgets subModels (some parentModels)`.

Execution models and commitment language views are separate caller inputs. The
native backend conservatively requires models for every available Plutus language
in witnesses and resolved/created reference scripts. Set `allowNativeDefaults := true`
only to explicitly request the pinned native built-in costs for missing languages.
Custom backends own their execution-model semantics. No default network is inferred.

Replace the evaluator with `{ evaluateRaw := myEvaluationFunction }`, or adapt it
through `TxEvaluator.throughNative` or `TxEvaluator.throughProvider`. These construct
actual native evaluator/provider instances with synchronous, reentrant Lean
callbacks. The provider adapter supports evaluation only. Each call copies the
native transaction and UTxOs; outer encoding can normalize, and other explicit
request context is captured per call. Domain errors survive unchanged and no
native handle escapes. Use `evaluate` for shared result checks, not `evaluateRaw`.

Applying budgets explicitly recomputes the selected script-data hash and rebuilds
the enclosing transaction through native codecs. It rejects key/bootstrap witness
fields anywhere in the batch. Body/collection encodings and IDs can change; fees,
balance, evaluation outcomes and signatures need reconsideration afterwards.
This is not an automatic convergence loop or a ledger acceptance claim.

The seventeenth standalone workflow uses public synthetic inputs, a V4 lambda
returning unit, and a 251-entry uniform cost model (all costs 200):

```sh
lake exe evaluateTransaction Examples/evaluation-transaction.cbor.hex \
  Examples/evaluation-cost-models.cbor.hex 12 0 0 1000 1000000 1000000000 \
  Examples/evaluation-utxo.cbor.hex
```

It prints 1,000 memory / 1,000 CPU steps and unsigned CBOR with updated budgets
and commitment. No transaction is submitted. The fixtures are generated by native
constructors and do not claim that the input exists on any network.

`StandaloneEvaluation.evaluate` executes one Plutus program with an explicit
matching cost model, protocol major, ordered data arguments and CPU/memory limits.
It returns script success, failure or budget exhaustion separately from native
host errors, with spent units and a copied result encoding when available. The
caller supplies any script context and checks ledger-specific conditions such as
the V3/V4 unit result rule. This call does not validate or submit a transaction.


## Replaceable providers and checked resolution

`Provider` exposes all ten core provider capabilities as optional typed callbacks:
protocol parameters, address UTxOs, rewards, address/asset UTxOs, NFT lookup, input
resolution, datum lookup, confirmation, submission and evaluation. The public
`name` and `networkMagic` describe the configured backend; network magic is not
the address network discriminator and is not independently authenticated.

```lean
let backend : Provider := {
  name := "Application provider", networkMagic := 2,
  resolveUnspentOutputsRaw := some myInputResolver,
  evaluateRaw := some myEvaluationFunction }
let provider ← backend.throughNative
let resolved ← provider.resolveAll requestedInputs
let budgets ← provider.asEvaluator.evaluate evaluationRequest
```

`throughNative` constructs an actual scoped `cardano_provider_t` and routes each
supplied operation through its C function and a Lean callback. Native arguments
and results are copied through native objects. Errors retain their original Lean
payload, callbacks can reenter on the calling thread, and all references are
released before returning. No pointer or handle escapes. Evaluation's additional
target/protocol/slot context is captured per call. Transaction/set outer encodings
may normalize during native serialization. Names must fit 255 UTF-8 bytes with no
NUL; metadata construction invokes no effect callback.

Use checked methods instead of the raw fields:

| Operation | Result checks and absence semantics |
| --- | --- |
| `getUnspentOutputs`, `getUnspentOutputsWithAsset` | Unique references, exact destination, positive requested asset quantity; empty success is allowed |
| `resolveUnspentOutputs` | Unique requested references only; `.missing` reports unresolved inputs in request order |
| `resolveAll` | Additionally rejects any missing input |
| `getUnspentOutputByNft` | Optional result, native asset only, exactly one unit in the returned output |
| `resolveDatum` | Optional result whose exact encoding hashes to the requested digest |
| `getParameters`, `getRewards` | Typed complete parameter snapshot and bounded lovelace; zero rewards are valid |
| `asEvaluator.evaluate` | Existing shared input, redeemer-identity and budget validation |
| `submitTransaction` | Explicit effect followed by checking the reported transaction ID |
| `confirmTransaction` | Explicit millisecond timeout; successful false means unconfirmed |

Absent callbacks return `Error.unsupported`. Optional lookup absence, empty query
success and backend failure remain distinct, including across C. The scoped
adapter represents optional absence as native success with a null output; it does
not reinterpret native error codes as absence. `Provider.UTxOResult` carries a
proof about copied query constraints, not chain truth, completeness or freshness.

Backends own pagination, waiting/deadline enforcement and service-specific errors.
Calls do not create an atomic chain snapshot or automatically retry, poll or submit.
Submission errors or returned-ID mismatches can occur after acceptance, so callers
must determine status before retrying. Confirmation is not a proof of finality.
The pinned Linux core supplies the generic provider constructor, not hosted-service
factories. Applications supply those integrations; long-lived native builder and
external-factory adoption remain future work.

The eighteenth standalone workflow resolves every spending/reference input across
a transaction batch from caller-supplied local snapshots:

```sh
lake exe resolveTransactionContext 2 Examples/evaluation-transaction.cbor.hex \
  Examples/evaluation-utxo.cbor.hex
```

It uses the real native provider adapter, requires complete resolution and prints
one resolved input / 5,000,000 observed lovelace for the synthetic fixture. It does
not contact a service or submit a transaction. Replace the resolver callback to
connect an application backend without changing the workflow's validation.

## Inspect batch accounting and required key hashes

`Accounting.topLevel`, `subTransaction` and `batch` call the native imbalance
operations. Positive quantities are surplus; negative quantities are deficits.
The batch result includes each level, the once-per-pool deposit correction, and
the actual native balance predicate. `implicitCoin` and
`subTransactionImplicitCoin` expose withdrawals, deposits and refunds separately.
Resolve every spending input across the batch; collateral and reference inputs
are excluded from ordinary conservation. Pool registrations assume unknown/new
pools, and pool retirement refunds are excluded.

```sh
lake exe inspectTransactionBalance Examples/transaction.cbor.hex \
  2000000 500000000 Examples/utxo.cbor.hex
```

Deposit prices and input snapshots are explicit caller inputs. The example reports
signed lovelace and the number of nonzero asset quantities. A conservative
per-asset magnitude guard protects the pinned native signed arithmetic; extreme
cancelling values may be rejected. Result proofs establish agreement with copied
observations, not correctness of C or chain state. Conservation does not establish
fee sufficiency, minimum ada, authorization, script success or ledger validity.

`Signers.topLevel` resolves spending and collateral payment keys and collects the
native top-level required key hashes. `topLevelWithPoolState` accepts the protocol
major and caller-supplied latest pool parameters (one entry per operator; prefer
pending registration state). `poolRequiresOwnerWitnesses` exposes the protocol-12
owner exemption comparison; unknown pools and earlier protocols require owners.
This exemption does not waive pool deposits. These functions inspect only the
top level: subtransaction signers, complete native-script alternatives and Byron
bootstrap witnesses are outside this collector. Its hash count is not a complete
witness fee estimate. Automatic balancing and wallet signing remain separate work.

## Prepare redeemers from a transaction draft

`TransactionIndex` exposes the native spending-input, reference-input, output,
mint-policy, withdrawal, certificate, proposal, voter and redeemer-position
lookups. Each returns `none` for absence and propagates native failures. Positions
belong to the enclosing draft only and can change after edits. Withdrawal/voter
indices use ledger order; the redeemer lookup returns its rank among all pointers,
which is distinct from its purpose index. Output lookup selects the first matching
address with enough lovelace and rejects coin values outside the native signed range.

`RedeemerPreparation.reindexSpending` uses stable input references and the native
association map to update spending indices after inputs change. It returns detached
redeemers with checked payload/budget preservation. Duplicate old indices are
allowed when the references differ; duplicate references and missing inputs fail.

`RedeemerPreparation.resolve` runs the native deferred list once for any of the
seven redeemer purposes. Each callback receives the same immutable draft and its
resolved spending inputs in canonical order. Callbacks must be deterministic
functions of that snapshot and immutable captures. EIO allows native data creation
and lookups; it is not permission to rely on mutable state or external effects.
Returned results carry checked pointer/budget preservation. Failure discards partial
results and leaves the caller's draft unchanged. New payloads remain detached until
explicit witness installation and script-data commitment recomputation.

```sh
lake exe prepareRedeemers Examples/evaluation-transaction.cbor.hex \
  Examples/evaluation-cost-models.cbor.hex Examples/evaluation-utxo.cbor.hex
```

This unsigned demonstration installs payloads `[fee, redeemer rank, input count]`
and recomputes the commitment with supplied cost models. Use your validator's own
payload schema in an application. Preparation does not establish script success,
fee/balance convergence, or ledger acceptance. Automatic balancing, subtransaction
builder integration and automatic non-spending purpose reassociation remain open.

## Balance an unsigned payment or non-Plutus batch

`Balancing.balance` calls the native pool-state-aware fee/change loop. Supply an
immutable draft, unique resolved UTxOs, a change address and full protocol parameters.
Original spending inputs are mandatory preselection; original outputs keep their
order and bytes. The native loop adds inputs, appends multi-asset change and adjusts
the fee, retaining the draft's fee as a lower bound. It accounts for withdrawals,
deposits/refunds, mint/burn, donations, direct deposits and whole-batch imbalances,
including repeated pool deposits. Top-level references and subtransaction inputs
are reserved from top-level selection.

The selector is replaceable: pass any `CoinSelector`, including largest-first,
seeded random-improve or a custom implementation. Every iteration runs the shared
selection validators. Seeded factories restart their seed for each call. Failures
propagate without algorithm fallback. Iteration and byte envelopes bound the loop
and native fee arithmetic. Results carry checked intent, selection, output, cost,
size and conservation observations; original drafts never mutate on failure.

```sh
lake exe balancePayment RECIPIENT_ADDRESS CHANGE_ADDRESS 2000000 \
  44 155381 4310 5000 16384 0 Examples/utxo.cbor.hex
```

The example takes explicit fee coefficient/constant, ADA per byte, maximum value
and transaction sizes, and extra signature count. It prints unsigned balanced bytes.
The API supports pool-state owner exemptions for witness fee estimation. Supply
`foreignSignatures` for additional keys, including native-script alternatives the
native collector cannot determine. This estimate is not a completeness proof.

This balancing workflow requires absent redeemer, key/bootstrap witness and
collateral fields at every applicable level. Top-level public-key Byron spending inputs are
priced by the native balancer with conservative bootstrap space reserved in the
result checks; change still requires a Shelley payment address. Byron key
derivation, signing and complete authorization remain open. Selectors require
nonnegative funding targets, so excess implicit/minted value can be rejected.
Conservative arithmetic bounds may reject extreme representable requests. Protocol
and UTxO freshness, era rules, native-script satisfaction and final witness sizing
remain the application's responsibility; no signing or submission occurs.


## Whole-batch fees and reference-script balancing

`Fee.batchQuote` accepts a transaction, a unique resolved UTxO pool, and full
protocol parameters. It requires every spending and reference input at every level,
allows unused pool entries, deduplicates within each body, and retains multiplicity
across bodies. Identical scripts on distinct UTxOs each contribute bytes. The result
exposes linear, execution, reference and total fees, aggregate declared budgets,
charged script bytes and proof-checked resolution/component observations.

`Balancing.balance` now supports reference scripts on resolved inputs and original
outputs. It prices every spent or referenced script, including repeated use across
subtransactions. Creating an output with a script affects linear fees and minimum
ADA but adds no reference charge by itself. Callback-added change still cannot add
datums or reference scripts. The conservative price envelope includes all available
top-level inputs and fixed subtransaction inputs. Both APIs cap pricing at 65,536
tiers; balancing also rejects unsafe rounded-price fallback intermediates.

```sh
lake exe inspectBatchCosts Examples/evaluation-transaction.cbor.hex \
  44 155381 25600 6/5 577/10000 721/10000000 15/1 \
  Examples/evaluation-utxo.cbor.hex
```

The 22nd standalone workflow takes explicit fees, stride, multiplier and execution
prices, and reports the component breakdown. Declared budgets are priced without
execution. Input authenticity, ledger limits, missing witnesses and acceptance are
not established by fee inspection. Whole-batch Plutus balancing is provided by `Building.build` below.


## Complete unsigned transaction building

`Building.build` integrates native fee/change/collateral balancing with deferred
redeemer preparation and checked whole-batch evaluation. Supply a `Building.Request`
containing the original `Balancing.Request`, a separate collateral pool, explicit
slot mapping, and one `Building.Level` per top/subtransaction. Each level provides
its commitment language views, complete redeemer recipes and any additional key
hashes. Protocol execution models and caps come from the full parameter snapshot.

Recipes identify spending inputs, mint policies, certificates, reward accounts,
voters, proposals or script guards. Their pointers are resolved against each draft;
callbacks receive an immutable enclosing batch, local native projection and ordered
resolved inputs. They must be deterministic and have no external effects. Every
recipe replaces its level's redeemer set; spend targets must be mandatory inputs
of that level. Script witnesses/datums and other body fields remain explicit typed
construction inputs. Required top-level guard membership is checked before building.

Each round uses the actual native balancer with declared budgets, resolves all
payloads, evaluates every level against the same batch snapshot, and recomputes all
commitments. Success requires the resulting bytes to equal the balanced draft.
This also supports batches where only subtransactions contain Plutus. Evaluators
and top-level selectors are replaceable; native collateral selection uses its
largest-first implementation over the explicit dedicated pool. Errors propagate
without trying another backend. No signatures may be present anywhere.

Final checks cover original intent/outputs/input retention, native batch accounting,
fees, output/transaction size, global execution caps, and collateral conservation,
percentage, address and count. Per-level key estimates include native discovery,
all native-script signature alternatives and application keys. Extra witness slots
conservatively cover subtransaction framing. These are size estimates, not proof
of script satisfaction, complete authorization or final signed size.

The builder caps rounds (default 16, maximum 64), evaluator calls (default 256,
maximum 4096), native selection iterations, serialized bytes and arithmetic.
Collateral must use Shelley key payment credentials, be disjoint from the ordinary
pool, and have no more candidates than `maxCollateralInputs`. Its return uses the
change address. Selected inputs and the fee floor are retained between rounds;
prior change/collateral are rebuilt. Nonconvergent callbacks/budgets fail explicitly.
Complete Byron signing and final fee checks, network/era acceptance, chain-state
freshness and wallet signing remain separate work.

The 23rd standalone example runs a spending-script payment with explicit synthetic
protocol-12 parameters and supplied execution models:

```sh
lake exe buildScriptPayment Examples/evaluation-transaction.cbor.hex \
  Examples/evaluation-cost-models.cbor.hex Examples/evaluation-utxo.cbor.hex \
  Examples/contextual-fee-utxo.cbor.hex CHANGE_ADDRESS 2000000
```

It prints stable unsigned bytes, fees and collateral; it does not sign or submit.

## Encrypted wallets and checked signing

`Wallet.fromEntropy`, `Wallet.fromEntropyWithPassphrase` and `Wallet.fromEd25519` use the native encrypted software key
handler. `Wallet.ofEncrypted`/`toEncrypted` exchange its encrypted binary format.
`Wallet.accountKey` and `ExtendedPublicKey.derive` expose public BIP32 derivation;
raw and extended Ed25519 wallets expose `Wallet.publicKey`. The storage password
is separate from BIP39 root derivation: `fromEntropy` uses an empty derivation
passphrase and `fromEntropyWithPassphrase` accepts a separate scoped secret.

Plaintext enters through `Secret.withFile`, which reads 1–128 raw binary bytes in
native code and wipes/revokes the buffer on success or failure. Handles captured
outside that scope reject later operations. The application owns source files,
permissions and deletion; this is not a promise to erase operating-system copies,
swap or crash dumps. Native operations already in progress may finish after closure
using temporary copies that are wiped before returning.

`MessageSigning.sign` signs exact bytes with a scoped 32-byte normal or 64-byte
extended Ed25519 key. Its copied public result supports native verification.
`MessageSigning.signForAddress` and `signForKeyHash` produce CIP-8 COSE_Sign1 and
COSE_Key bytes. Key-hash signing checks that the binding matches the signing key;
address authority remains application policy. The pinned native library does not
provide CIP-8 verification or message signing through encrypted wallet handlers.

`Signing.Signer` accepts application, hardware or external callbacks.
`Signing.software` uses the actual native handler; `Signing.routed` combines
backends by explicitly assigned key hashes. `Signer.run` checks exact expected key
coverage and native Ed25519 verification against the requested body ID. The
`Signing.Checked` result contains a proved membership relation; native cryptography
is tested, not asserted as an axiom. Empty requests do not invoke a backend.

The 24th standalone example encrypts an explicitly supplied raw Ed25519 key in a
native wallet, signs an existing transaction and checks the expected credential:

```sh
lake exe signTransaction TRANSACTION_HEX_FILE RAW_KEY_FILE RAW_PASSWORD_FILE EXPECTED_KEY_HASH
```

The raw key file must contain 32 bytes; the password file contains 1–128 bytes
with no newline trimming. Neither file is loaded into a Lean byte array. The
example prints only the signed transaction. It does not infer spending authority,
evaluate scripts or submit anything. Use `Signing.checkFee` with complete resolved
inputs and explicit protocol parameters to check the actual signed fee and size.

For contextual batches, sign subtransactions with `Signing.signSubTransaction`,
install those signed frames into the parent, then reevaluate the final parent
body as needed before requesting its signatures. Changing subtransaction witnesses
can change the parent body ID. Rebuilding or rebalancing any signed body requires
new signatures. The connected build/sign/submit workflow remains the next group.

## Connected preparation, signing and delivery

`Workflow.prepare` refreshes protocol parameters, commitment cost models and
required UTxOs, optionally queries funding addresses, checks network/rewards and
runs the whole-batch builder. `Workflow.sign` signs subtransactions before their
parent, evaluates the exact signed frame, and checks actual fees/size. Neither
operation submits. `Workflow.submitAndConfirm` refreshes selected inputs and
parameters, submits once and returns confirmed, pending, submission-unknown or
confirmation-unknown. An uncertain submission is never automatically retried.
Provider observations are non-atomic; acceptance, authorization and finality are
not proved. Pool/account state beyond provider capabilities remains explicit.

The 25th standalone example runs the complete sequence against a simulated chain
with disposable synthetic keys. It contacts no public service:

```sh
lake exe connectedPayment
```

`NativeProvider.withFactory` adopts an actual native provider from an explicitly
selected trusted local plugin. Its scope revokes escaped aliases and releases
native objects before unloading the library. One instance permits one operation
at a time; use separate scopes for parallel requests. Plugin ABI 1 is documented
in `cbits/cometa_provider_plugin.h` and targets the exact pinned cardano-c ABI.

The optional `Blockfrost.withProvider` backend builds pinned native provider/parser
sources with a bounded libcurl transport:

```sh
# Ubuntu dependency: libcurl4-openssl-dev and pkg-config
python3 scripts/build-blockfrost.py
```

Supply the absolute plugin path, network magic, request/response limits and a
project token through `Secret.withFile`. Tokens stay in scoped native buffers;
error messages omit response bodies and credentials. Address queries paginate,
input resolution checks current unspent outputs, and confirmation uses a bounded
monotonic deadline. HTTPS is required except explicit loopback HTTP test endpoints;
redirects are disabled. Budget exhaustion fails without returning partial pages.
The hosted parameter schema currently supports protocol majors 9–10. Remote
evaluation accepts explicit resolved UTxOs with ADA, native assets, datum hashes,
inline data and Plutus V1–V3 reference scripts. Native and Plutus V4 reference
scripts are rejected. Evaluation uses the same scoped HTTP limits and returns
budgets matched to the transaction's redeemers.
The optional backend is tested on loopback HTTP, not a live Blockfrost account.

```sh
lake build hostedTests
python3 scripts/check-hosted.py
```


### Native addresses, parameters and encoding choices

[NativeWorkflow.lean](Examples/NativeWorkflow.lean) applies a Plutus parameter,
constructs a script enterprise address, attaches a reference script and historical
auxiliary data, then selects block framing:

```sh
lake exe nativeWorkflow
```

This synthetic transaction is unsigned and unfunded. `Address.create/inspect`
cover base, enterprise, pointer, reward and public Byron fields. Relay IP text
uses `IPv4/IPv6.ofString/toString`; native IPv6 requires expanded text.
`Script.applyParameters` transforms program syntax. `Transaction.withFrame`,
`AuxiliaryData.withEncoding` and `Redeemers.withEncoding` select explicit encodings;
recheck final fees and rebuild changed commitments before signing.


### Wallet generation and recovery

[RecoverWallet.lean](Examples/RecoverWallet.lean) restores an encrypted BIP32 wallet
from an English mnemonic file and displays public testnet base, enterprise and
reward addresses:

```sh
lake exe recoverWallet MNEMONIC_FILE RAW_STORAGE_PASSWORD_FILE
```

`Secret.withGenerated` supplies scoped OS-random entropy for a new wallet.
`Secret.writeMnemonicFile` and `Secret.writeFile` explicitly persist plaintext
recovery material to new owner-only files, refusing existing paths. Recovery uses
`Secret.withMnemonicFile` or `Wallet.fromMnemonicFile`. Phrase/entropy buffers stay
in native code; file lifecycle remains application-owned. The storage password is
distinct from a BIP39 derivation passphrase. `Wallet.fromMnemonicFileWithPassphrase`
accepts a separate scoped derivation secret and produces a version-2 encrypted
wallet. `Wallet.fromMnemonicFile` keeps the empty-passphrase version-1 behavior.
Process memory, swap and crash dumps are outside the file/handle wiping contract.

Mnemonic support is English-only by project policy; additional wordlists are not planned.
