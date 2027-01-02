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

# API coverage and extension contracts

## Scope and baseline

Full transaction-building parity is the target. Lean now includes typed ledger
components, whole-batch building, wallets/signing and connected provider workflows.
The matrix and evidence below distinguish implemented capabilities from remaining
native, service-era and workflow gaps. Those gaps remain required scope.

The original audit baseline is cardano-c `a6f659d780f17b60ebafa170af919cca8173df09`
(2.0.0-rc.7). The installed native release is `089c543a0d1389ced29549d29db4aa328d822e4d`
(2.0.0-rc.9). Reference binding checkouts reviewed for this plan:

- Haskell: `530692e62dcc467d9206ec66521e30b61a239660`, especially `Cometa.Transaction`,
  `Transaction.Fields`, `Transaction.Building`, `SubTransaction`, `Evaluation`,
  `CoinSelection`, and `Provider`.
- JavaScript: `0f7ae70e33ef82392d3503e9392c3f0abfc54524`, including the public
  `TxEvaluator` interface and provider/native adapter modules.
- Python: `a9ad3657aba56dd2411c017cbdfebe0940fefae0`, including the C evaluator,
  C provider, and C coin-selector wrappers and Python callback adapters.

These pins make comparisons reproducible; they do not assert that every other
binding is correct or complete. Native headers and era schemas remain part of the
audit. Reconcile the baseline whenever upstream changes.

## Required transaction coverage

| Area | Required public capabilities | Current Lean coverage |
| --- | --- | --- |
| Primitive values | Addresses/credentials and their construction, networks, hashes, transaction IDs, asset IDs/names, bounded coin/asset quantities, rationals and slots | Native base/enterprise/pointer/reward/Byron construction and inspection, relay IP text, fixed-size hashes, transaction/policy/asset IDs, quantities and rationals; Byron derivation limits documented below |
| Values and outputs | Multi-asset values, complete outputs, datum hashes/inline datums, reference scripts, exact encodings where required | Signed bundles, output/mint encoding, typed map/legacy output construction, all datum forms and reference scripts; semantic decoding implemented |
| Inputs and UTxOs | Spending/reference/collateral inputs, resolved outputs, uniqueness and disjointness rules | Native reference/input-set/UTxO construction and inspection; checked uniqueness and explicit proved disjointness checks |
| Body fields | Fee, validity interval, network, mint/burn, withdrawals, certificates, required signers/guards, hashes, collateral/return/total, legacy updates and all optional fields | Native construction and getters for all pinned body keys 0–9, 11, 13–27 |
| Scripts and data | Every native-script variant; pinned Plutus V1/V2/V3/V4 support; arbitrary Plutus data, script/datum hashes and language discrimination | Typed native scripts, Plutus V1–V4 wrappers/hashes, all Plutus data constructors, checked imported datum bytes; semantic decoding, native parameter application, standalone script execution and transaction evaluation implemented |
| Witnesses and redeemers | Verification-key and bootstrap witnesses, native/Plutus script witnesses, datums, all redeemer purposes, budgets, purpose/index mapping, merging and signing | Native key witnesses/sets, Ed25519 verification and checked native transaction merging; typed native/Plutus V1–V4 script-witness inspection and attachment; complete typed bootstrap/data/redeemer sets and native commitments/assembly implemented; native draft lookups, spending reassociation and deferred payload hooks implemented; entity-based reassociation for all seven purposes is integrated in `Building`; native encrypted wallets, public derivation and checked top-level/subtransaction signing implemented |
| Metadata and auxiliary data | All metadata forms, scripts, auxiliary-data encoding/hash and body commitment | Native metadata forms and label maps, native/Plutus V1–V4 auxiliary scripts, exact hash and checked attachment; explicit metadata/pair/tagged encoding selection implemented; native parse limits noted below |
| Staking and pools | All certificate variants, registration/deregistration, delegation and combinations, pool registration/retirement, relays/metadata/owners, reward withdrawals and applicable BLS fields | Native key/script reward accounts and checked withdrawal maps; all nineteen native certificate alternatives, pool parameters/owners/relays/metadata, public BLS material, signed MIR adjustments and native certificate indices |
| Governance | DReps, committee credentials, anchors, constitution, all governance actions, votes, proposals, deposits/refunds, treasury/donations and parameter changes | DReps, anchors, committee/DRep certificates, all voters/votes, checked voting maps and native voter indices; all seven actions, proposals, constitutions and all 56 sparse update fields implemented |
| Protocol parameters | Complete snapshots and updates, cost models, prices/budgets, voting thresholds, era-specific fields, version/availability distinctions | All 56 sparse update and full snapshot fields, prices/budgets, version, voting thresholds and sparse application implemented; Blockfrost acquisition for protocol 9–10 implemented; broader protocol/era service rules remain open |
| Contextual transactions | Subtransaction bodies/builders/witnesses, guards and required top-level guards, direct deposits, account-balance intervals, starting-balance requirements, contextual indices and batch accounting | Complete typed native bodies, subtransaction frames/witnesses, ordered sets and all five contextual top-level fields; native per-level and batch accounting implemented; native enclosing-draft indices implemented; whole-batch preparation/evaluation convergence and per-level deferred hooks are implemented in `Building` |
| Transaction assembly | Typed construction of every supported body/witness/auxiliary combination; historical/mempool/block frames; exact imported bytes and safe updates | Native unsigned assembly with empty witnesses and optional checked auxiliary data, exact imported body/payload preservation, and inspection; complete typed witness-set assembly with checked script-data/auxiliary commitments, inspection and replacement; explicit Shelley/mempool/block frame selection implemented |
| Building and balancing | Explicit fees, minimum ada, execution/reference-script fees, deposits/refunds, mint/burn/withdrawal accounting, change, collateral, witness estimates, budgets, hashes and convergence | Native fees/minimum-ADA/size primitives, checked execution totals and native/custom coin selection and transaction evaluation with proved result validation and explicit budget/commitment updates; native deposits/refunds, per-level/batch accounting and top-level pool-state signer inspection implemented; bounded native balancing plus whole-batch Plutus/collateral building and conservative per-level key estimates implemented; public-key Byron spending inputs use native bootstrap pricing with conservative signed-size bounds; Byron signing, authorization completeness and chain-state accounting remain open |
| Keys and wallets | Encrypted wallet interop, derivation, supported signing/witness paths, external signer injection and secret cleanup | Native encrypted entropy/raw/extended Ed25519 wallets, BIP32 public derivation, transaction/subtransaction signing, scoped raw/extended Ed25519 message and CIP-8 signing, replaceable/routed signers and revocable secret buffers implemented; scoped OS entropy generation, English BIP39 recovery/export and wallet-derived addresses implemented; Byron-specific paths remain parity work |
| Providers and lifecycle | All query/evaluation/submission/confirmation operations, built-in backends and custom/native adapters | All ten core typed provider capabilities, checked query/lifecycle operations and scoped native callback adaptation implemented; scoped external native factories, optional bounded Blockfrost queries/evaluation/submission/confirmation and connected preparation/signing/delivery implemented; native and Plutus V4 reference-script evaluation encoding and broader service-era support remain open |

For each row, maintain a per-feature mapping as it is implemented: native symbol
or schema variant; Lean public constructor/accessor/operation; convenience builder
support; positive/negative vectors; proof or conformance evidence; supported era
and network-test status. Enumerate every body field, certificate, governance
action, script language, redeemer purpose, and protocol parameter. A module name
or one example is not sufficient evidence to mark a row complete. Any baseline
limitation preventing a valid transaction must be recorded and resolved, rather
than hidden behind an unsupported-operation result and counted as parity.

## Output-construction implementation evidence

This is a construction slice, not closure of the full component-API rows.

| Feature / native or schema boundary | Public Lean API | Evidence and remaining scope |
| --- | --- | --- |
| 28-byte policy hashes; 0–32-byte names | `Hash`, `PolicyId`, `AssetName`, `AssetId` | Length proofs; binary/UTF-8 boundary tests; typed credentials and address construction are implemented |
| Coin/multi-asset value and mint maps; `cardano_value_new/from_cbor/to_cbor` and `cardano_multi_asset_new/from_cbor/to_cbor` | `Value.ofList`, `quantity`, arithmetic, `checkOutput`, `toOutputCbor`, `toMintCbor` | Aggregation/zero removal, signed limits, canonical policy/name ordering, native output and mint parsing; `quantity_add` and `checkOutput_sound`; native output/mint semantic decoding and checked getter snapshots |
| Output arrays/maps and datum tags 0/1; `cardano_transaction_output_from_cbor` / `to_cbor` | `Output.create`, `toCbor`, `toLegacyCbor`, `toNativeCbor`, `checkNativeEncoding` | Full rich-output fixture, legacy conversion, all datum/reference combinations, truncation/trailing failures; output quantity/payment-header proofs and a checked native-result equality; `Output.ofCbor` and exact `EncodedOutput` imports |
| Native script kinds 0–6 (including require guard); native variant constructors/getters; `cardano_script_from_cbor` / `get_hash` | `NativeScript` and `Script.ofNative` | All constructors, nested scripts, 64-bit threshold/slot boundaries, independent signature-script hash; semantic decoding and exact imported script hashes |
| Script language tags 1–4 | `PlutusVersion`, `Script.ofPlutus`, `view`, `toCbor`, `hash` | Independent language-discriminated hashes and reference-output round trips for every version; semantic decoding, native transaction evaluation, parameter application and standalone script execution are implemented |
| Plutus constructors 121–127 / 1280–1400 / 102; maps/lists/integers/bytes; `cardano_plutus_data_new_*`, `from_cbor`, `to_cbor`, typed getters and `cardano_blake2b_compute_hash` | `PlutusData.toCbor`, `EncodedPlutusData.ofData`, `ofCbor`, `toCbor`, `hash` | Independent vectors, arbitrary signed bignums, 64-byte chunks, preserved nonminimal identity, malformed imports; `PlutusData.ofCbor` and `EncodedPlutusData.toData` semantic views |

### Native transaction construction

| Native boundary | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| `cardano_transaction_input_new/from_cbor/to_cbor` and getters | `OutputReference.toCbor/ofCbor` | Independent input vector, UInt64 index boundary, complete-input rejection |
| Native input-set constructor, insertion, reader, writer and getters | `InputSet.ofList/ofCbor`, `checkDisjoint` | Reject requested/imported duplicate references; native ordering; `references_unique` and checker soundness |
| `cardano_utxo_new/from_cbor/to_cbor`, input/output getters | `UTxO.create/ofCbor` | Complete rich-output vector; truncation/error paths; no unspentness assertion |
| Native body constructor and setters/getters | `TransactionBody.Config`, `create/ofCbor`, `view`, `toConfig` | Combined fee, validity, hashes, mint, collateral, guards, network, reference inputs and treasury fields; independent base body/hash vector |
| `cardano_transaction_new`, empty witness-set constructor, validity setter and writer | `Transaction.ofBody` | Exact nonminimal/imported body bytes and IDs, declared validity flags, unmodeled-field retention, repeated native ownership |

### Reward-account and withdrawal evidence

| Native boundary | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| `cardano_reward_address_from_credentials/from_bytes`, network/credential/byte getters | `RewardAccount.create/ofBytes/ofString/ofAddress`, `network`, `credential`, `toBytes/toString/toAddress` | Key/script × mainnet/testnet vectors; exact 29-byte and reward-header validation; reserved networks rejected; lowercase native Bech32 only |
| `cardano_withdrawal_map_new/insert/from_cbor/to_cbor/get_key_value_at` | `Withdrawals.ofList/ofCbor`, `entries`, `toCbor`, `totalLovelace` | Native ordering; duplicate requested/imported account rejection; zero and UInt64 maximum amounts; unbounded total; truncation/trailing errors; exact imported bytes; `accounts_unique` theorem over checked snapshots |
| `cardano_transaction_body_set_withdrawals/get_withdrawals`, body key 5 | `TransactionBody.Config.withdrawals`, `create/ofCbor/toConfig`, `Transaction.ofBody` | Absent versus present-empty; combined body fields; independent encoding/hash vector; exact imported-body assembly; nested invalid-key and duplicate rejection |

The pinned reward parser can normalize payment headers and ignore extra bytes.
The adapter validates raw map keys and reward bytes before parsing, using the
native CBOR reader for map traversal. Text imports must match the native lowercase
display encoding. Native indexed map getters retain duplicate entries; Lean checks
uniqueness rather than looking up a key and accidentally repeating its first amount.
Original map bytes are retained by `Withdrawals`; embedding a map in a newly built
body normalizes its encoding through the native writer. Existing body bytes remain
unchanged during assembly. No rewards query, registration, authorization, minimum
fee or script execution is established by these offline checks.

### Metadata and auxiliary-data evidence

| Native boundary | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| `cardano_metadatum_new_map/list/integer_from_string/bytes/string`, native codecs and typed getters | `Metadatum` constructors, `toCbor/ofCbor` | All five variants; nested/duplicate map pairs retained; Unicode/NUL text, 64-byte UTF-8 bounds, integers -2^64 through 2^64-1; imported bounds checked |
| Native transaction-metadata constructor, insertion, codec and indexed pair getter | `Metadata.ofList/ofCbor`, `entries/toCbor`, `labels_unique` | Unique UInt64 labels, native ordering, maximum labels, absent/empty and nonminimal input; theorem concerns checked getter snapshots |
| Native auxiliary constructor, metadata/native/Plutus V1–V4 setters/getters, codec and hash | `AuxiliaryData.Config`, `create/ofCbor/view/toCbor/hash` | Combined six-field independent CBOR/hash vector; all empty fields preserved; original cache retained; complete semantic reconstruction |
| `cardano_transaction_new/get_auxiliary_data` with native body/auxiliary caches | `Transaction.withAuxiliaryData/auxiliaryData`, `AuxiliaryData.checkCommitment` | Reject missing/wrong commitments; verify observed body ID and payload bytes; exact historical/nonminimal vectors; `checkCommitment_sound` proves checked equality, not native hashing correctness |

New auxiliary objects use the pinned writer's tag-259 map. Metadata-only and
historical array forms can be imported and retained; `AuxiliaryData.withEncoding`
selects bare metadata, definite historical pairs or tagged maps. The pinned parser also accepts a one-element
historical array and rejects the indefinite two-element historical array. Tests
record these native behaviors without claiming ledger validity. Resolving that
native parse limitation remains part of full encoding parity.

Metadata labels must be unique; nested semantic maps retain duplicate pairs.
Labels and integers are checked independently: labels are UInt64, while negative
metadata integers extend to -2^64. Byte/text leaves are limited to 64 bytes, with
strict UTF-8 and embedded NUL preservation for text. Rebuilding a semantic view
may normalize bytes; keep `toCbor` or the complete imported auxiliary object when
identity matters. Auxiliary scripts are not witnesses and are not evaluated.

### Key-witness implementation evidence

| Native boundary | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| Native Ed25519 key/signature constructors, `cardano_vkey_witness_new/from_cbor/to_cbor`, getters and `cardano_ed25519_public_key_to_hash` | `VKeyWitness.create/ofCbor/toCbor`, `verificationKey/signature/keyHash` | Independent public-key hash and witness vectors; 32/64-byte checks and proofs; exact imported encoding; malformed/truncated/trailing inputs |
| `cardano_ed25519_public_verify` | `VKeyWitness.verify/verifyTransaction`, `VKeyWitnessSet.verifyTransaction` | Published empty-message vector and independent signatures over synthetic body IDs, including nonminimal bodies; wrong message and changed signatures fail |
| Native key-witness collection constructor/add/codec/getters/tag controls | `VKeyWitnessSet.ofList/ofCbor/toCbor`, `witnesses/tagged` | Reject repeated public keys before native insertion could replace signatures; tagged/untagged and empty collections; checked key uniqueness |
| `cardano_transaction_get_witness_set`, `cardano_witness_set_get_vkeys`, `cardano_transaction_apply_vkey_witnesses` | `Transaction.keyWitnesses/addKeyWitnesses` | Verify existing/incoming signatures; reject conflicts; actual C merging; identical-addition idempotence; native field-preservation checks and proved `checkMerge_sound` for observed contents |

`addKeyWitnesses` preserves exact native body/auxiliary caches and checks the
native-serialized representation of every other witness field before/after applying
keys. Tests combine bootstrap, native/Plutus V1–V4 scripts, nonminimal datums and
redeemers with auxiliary data. This preservation coverage does not count as typed
construction coverage for those other witness families. Body ID and script-validity
flags are checked across historical/mempool/block transaction frames.

Duplicate public keys are rejected, including identical duplicates. Native merge
would replace signatures by public key; the public operation rejects conflicts and
validates that the observed result is exactly the union of both inputs. Existing
collection tagging is retained, and a newly introduced collection uses the incoming
tag choice. Witness encoding and outer framing may normalize. Empty additions
return the original transaction after existing-signature validation.

The pinned key-collection reader can leave an allocated child unreleased when its
reader fails at an indefinite-array ending. A narrow preflight calls the same native
child reader and always releases its out-pointer before collection/full-transaction
parsing. It is not a replacement codec. Verification uses only public data; no wallet,
private-key handling, signer completeness or spending-authorization claim is made.

Typed construction and native getter inspection now cover body keys 23–27,
including complete subtransaction bodies and frames. `toConfig` includes these
fields. Exact original bytes remain available independently of reconstruction.

Required signers and guards share native body field 14. `Config.guards` represents
both key and script credentials; the native writer chooses bare-key-hash or
credential form. It omits explicitly empty guard sets. `create` and `toConfig`
reject that unsupported reconstruction case; imported bytes remain usable for
assembly. Other supported optional fields preserve absent versus present-empty
state. Native input-set serialization emits tag 258, so rebuilding normalizes
untagged input-set representations. Imported body bytes are never rebuilt during
`Transaction.ofBody`.

The C value implementation uses signed 64-bit native-asset quantities. This slice
checks that native bound explicitly; it must not be advertised as establishing
all possible ledger quantity ranges. Wider quantities stay representable in the
pure signed model. A native/ledger range mismatch must be resolved before the
full-parity completion claim. Lovelace output encoding retains all unsigned
64-bit bits, with a native round-trip regression.

All component production codecs now delegate to cardano-c. Lean checks copied
hash lengths, asset names, destination kinds, and quantity bounds. The pure
`Value` arithmetic model remains distinct from C operations. The native datum
reader accepts oversized byte leaves; its multi-asset reader can coalesce repeated
policy maps. These behaviors are tested and are not ledger-validity guarantees.
Constructed datum chunking and container choices belong to the native writer.
Duplicate output fields are rejected using the native CBOR reader before invoking
the pinned output parser, whose overwrite path can otherwise leak a reference.
The native output writer only emits maps; the explicit legacy adapter uses the
native CBOR writer plus native value serialization for its array representation.

These checks are offline Linux x86_64 checks. There is no network/era activation
or script-execution claim. Provider and evaluator interfaces/adapters are implemented below; bounded Blockfrost integration is implemented below. Coin-selector factories and scoped
custom callback adaptation now implement the selection contract below. Codec tests
alone are not counted as proof of backend behavior.

## Extension contracts

Use public Lean structures containing functions with typed requests/results and
`EIO Error` effects. Callers must be able to provide closures with application
state, choose a built-in instance, or use an adapter to an existing C instance.
Construction must not require editing internal modules, recompiling cardano-c,
or selecting from a closed enum of built-in implementations. Proof interfaces
may express laws separately; ordinary users need not prove a backend correct
before they can use it through checked operations.

| Extension | Request and result contract | Integration requirements |
| --- | --- | --- |
| Transaction evaluator | Exact transaction, explicit top-level/subtransaction target, resolved UTxOs, protocol/slot context as needed; return budgets keyed by existing redeemer identity and structured failures | Validate full coverage, uniqueness, bounds and unchanged script arguments; apply budgets and recompute commitments explicitly; never silently substitute another evaluator |
| Coin selector | Preselected/available UTxOs, complete multi-asset target, change address, output hints, constraints and protocol snapshot; return selected inputs and change | Check membership, uniqueness, preselection retention, coin/asset conservation and applicable size/minimum-ada constraints; expose deterministic configuration/seeding where supported |
| Provider | Network identity, parameters, address/asset UTxOs, NFT lookup, input/datum resolution, rewards, evaluation, submission and confirmation | Distinguish absence, empty success, unsupported capability and failure; document pagination/timeouts and non-atomic query observations; submission is explicit |
| Signer/key handler | Exact signing payload and required credentials/derivation context; return witnesses without mutating the body | Support encrypted software wallets and external/hardware/application signers; validate witness association and preserve body identity |
| Deferred building hooks | Resolved transaction context and stable purpose/index mappings for redeemer construction where supported by the baseline | Define ordering, permitted effects, failure propagation and when balancing may invoke a hook again |

Builder configuration explicitly accepts the provider, evaluator, selector and
signer dependencies appropriate to that stage. Offline assembly and balancing
must accept caller-supplied resolved data; they must not require a hosted provider
or wallet implicitly. Protocol context and randomness are explicit inputs where
needed. No hidden global instance chooses a strategy on behalf of a caller.

## Concrete C instances and bidirectional adapters

The generic interfaces must expose the actual native implementations, not Lean
reimplementations with similar names:

- `cardano_large_first_coin_selector_new` and the random-improve selector factories,
  including supported seed/options variants.
- `cardano_tx_evaluator_new_native`,
  `cardano_tx_evaluator_new_native_sub_transaction`, and
  `cardano_tx_evaluator_from_provider`.
- The `cardano_provider_t` interface and concrete provider objects supplied by C
  integrations. The core header inventory does not imply it ships a concrete
  implementation for every hosted backend; record factory/module availability.
- Lean-defined callbacks adapted to `cardano_provider_impl_t`,
  `cardano_coin_selector_impl_t`, and `cardano_tx_evaluator_impl_t` when a native
  builder consumes those interfaces.

Keep native handles opaque and use audited factory/adoption boundaries with
explicit owned/borrowed-reference contracts. Do not expose integer-to-pointer
casts as a normal API. Keep callback closures alive for the entire native use,
release them exactly once, propagate failures across the boundary, and define
thread affinity, reentrancy, cancellation and teardown behavior. Native instance
wrappers must be usable directly from Lean tests, not only buried inside builders.

Tests must demonstrate injection with a custom Lean implementation, direct use of
each available C factory, and Lean-to-C-to-Lean callback round trips. Cover success,
errors, partial results, teardown, and memory ownership without live credentials.

## Proof contract for native execution

Calling C through `EIO` does not make its behavior kernel-verified. The proof and
testing design must nevertheless let users exercise the concrete native instances
from Lean and obtain meaningful, checked guarantees about returned values.

1. Define pure request/result models and predicates such as selection conservation,
   input membership/disjointness, budget coverage/bounds, and body preservation.
2. Implement executable validators and prove their soundness in Lean: successful
   validation implies the specified predicate. Checked result types may pair a
   result with evidence for those predicates. Keep the raw snapshot accessible
   through an explicitly named inspection/testing boundary where appropriate.
3. Run the real C instance through the adapter, copy its result into Lean-owned
   data, and pass that data through the proved validator. Reject violations with
   structured errors. The guarantee concerns the checked request/result relation;
   it is not a theorem that the C algorithm always succeeds or is optimal.
4. Exercise deterministic fixtures and generated cases against the real native
   implementations, custom implementations, and independent references. For
   randomized selection, record the supported seed/configuration. Export selected
   public result fixtures when kernel-replayed concrete proofs are useful.
5. Keep distinct claims distinct: model theorems, checker soundness, proofs about
   concrete captured values, runtime conformance tests, and any future verified
   C-to-model refinement. No axiom or opaque FFI declaration may assert native
   correctness. Compiling or running a native decision procedure alone is not a
   universal proof of the C implementation.

Provider authenticity/freshness cannot be established from a well-shaped response
alone. Script budget coverage is not a proof that the evaluator executed the
ledger semantics correctly. Those stronger claims require appropriate evidence,
a formally related implementation, or an explicitly stated trust assumption.
Do not manufacture proofs for them from successful HTTP or FFI calls.

## Completion gates

Full parity requires all transaction coverage rows closed at the recorded baseline,
public custom/native extension paths, direct native-instance conformance tests,
proved validators for the declared invariants, differential serialization/hash/
fee/evaluation tests, complete single-file workflows, and supported-network tests.
Advanced fields must be tested in combination, including contextual transactions;
isolated constructors alone are insufficient. Preserve licenses, documentation,
formatting, ABI audits and the existing release/consumer checks throughout.

### Script-witness implementation evidence

| Native boundary | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| Native witness getters, script-set getters, `cardano_script_new_*`, script codecs and hash | `Transaction.scriptWitnesses`, `ScriptWitnesses.scripts/tagged/hashes` | All five language families, distinct hashes for equal programs across versions, native payload caches, duplicate-hash rejection, absent/empty/tagged/untagged fields |
| Native set constructors/tag controls and `cardano_witness_set_add_script` | `Transaction.addScriptWitnesses` | Typed script attachment, idempotent existing hashes, duplicate request rejection, native payload/other-field preservation and round-trip result checking |
| Pure observed hash-union validator | `ScriptWitnesses.checkMerge`, `checkMerge_sound`, `hashes_unique` | Kernel-checked statements about observed hashes, without axioms about C or collision resistance |

Attachment checks the serialized result's exact body/auxiliary bytes, declared
validity and other native-serialized witness fields. Existing native script
envelopes must survive unchanged. Outer transaction/witness framing can normalize;
the native writer omits empty collections. Existing tags are retained for every
nonempty resulting language, including when an imported empty collection is filled.
The script-only slice does not provide a standalone script-set codec. Complete
bootstrap/data/redeemer construction and commitments are covered below; evaluation,
wallet signing and ledger acceptance remain separate.

### Complete witness and commitment implementation evidence

| Native boundary | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| Bootstrap constructors/codecs/getters and native Ed25519 verifier | `BootstrapWitness`, `BootstrapWitnessSet`, `verifyTransaction` | Checked 32/64/32-byte key/signature/chain lengths; public signature fixture; Byron identity includes key, chain code and attributes; duplicate/conflict rejection; attributes remain opaque |
| Native datum-set reader/writer/add/getters | `DatumSet` | Native datum bytes/hashes retained, unique hashes, tagged/untagged sets and exact original container bytes |
| Native redeemer/ex-unit constructors, list/map reader and map writer | `RedeemerTag`, `ExUnits`, `Redeemer`, `Redeemers` | All seven purposes; UInt32 construction indices and UInt64 budgets; cached wider imported indices; duplicate purpose/index rejection; cached legacy lists; explicit budget reconstruction |
| Native cost-model constructors/map codecs/language views | `CostModels.ofList/ofCbor/select` | All four languages, signed Int64 bounds, 2048-element native bound, duplicate language rejection, unknown imported IDs retained but rejected for hashing; models are caller supplied |
| `cardano_compute_script_data_hash` | `WitnessSet.scriptDataHash/checkCommitment` | Independent empty-view/V1/V4/datum-only/cached-legacy preimages; absent hash for empty script data; exact observed commitment equality |
| Complete witness-set constructors/getters/setters and transaction constructor | `WitnessSet.create/ofCbor/merge`, `Transaction.withWitnesses/witnesses/body/replaceWitnesses` | All nine fields together; native payload/commitment checks, full-content merge validator with kernel-checked soundness; no body rewrite on replacement |
| `cardano_transaction_find_redeemer_index` | `Transaction.redeemerIndex` | Native canonical pointer position and missing-pointer errors; certificate/voter purpose lookup is now implemented; proposal lookup is implemented; contextual mappings are implemented in `Building` |

This closes typed construction/inspection for the pinned witness families, not the
remaining transaction-building scope. `Transaction.withFrame` and
`Redeemers.withEncoding` provide explicit frame/container selection; imported bytes
remain retained.
Cryptographic verification does not prove Byron address association, completeness
or spending authority. Evaluation, protocol budget limits, script-data language
selection, automatic pointer assignment, wallet signing and fee/balance logic
are implemented in the corresponding modules below. `WitnessSet.merge` deliberately reconstructs sets;
recompute commitments before signing. Checked replacement rejects any hash change.

## Certificate and governance voting evidence

The ledger-component delivery group now includes one complete registration,
delegation and voting workflow. This does not close all ledger-component parity.

| Native boundary / discriminator | Public Lean API | Evidence / remaining scope |
| --- | --- | --- |
| `cardano_anchor_new/from_cbor/to_cbor`, URL/hash getters | `Anchor.create/ofCbor/toCbor`, `url`, `hash` | Literal vector, 128-byte boundary, UTF-8 and NUL protection, exact import; no remote metadata check |
| `cardano_drep_new/from_cbor/to_cbor`, kinds 0–3 | `DRep.credential/alwaysAbstain/alwaysNoConfidence`, codecs | Key/script and both built-in targets, hash bounds and truncations |
| Certificate kinds 0, 1, 2 | `CertificateView.stakeRegistration/stakeDeregistration/stakeDelegation` | Native constructors and credential/pool getters; literal vectors |
| Certificate kinds 4, 5 | `poolRetirement/genesisKeyDelegation` | Native pool-key/epoch and genesis/delegate/VRF hash fields; literal vectors |
| Certificate kinds 7, 8 | `registration/unregistration` | Explicit deposit/refund fields in lovelace |
| Certificate kinds 9, 10 | `voteDelegation/stakeVoteDelegation` | All DRep targets; combined pool and voting delegation |
| Certificate kinds 11, 12, 13 | `stakeRegistrationDelegation/voteRegistrationDelegation/stakeVoteRegistrationDelegation` | Native constructor ordering versus serialized field ordering tested independently |
| Certificate kinds 14, 15 | `authCommitteeHot/resignCommitteeCold` | Cold/hot credentials and optional metadata anchor |
| Certificate kinds 16, 17, 18 | `registerDrep/unregisterDrep/updateDrep` | Deposits/refunds through UInt64 maximum; present/absent anchors |
| Certificate kinds 3, 6 | `CertificateView.poolRegistration/mir`, `Certificate.create/ofCbor/toCbor` | Complete typed native variants; pool and MIR evidence below |
| `cardano_certificate_set_*`, body key 4 setters/getters | `Certificates.ofList/ofCbor/toCbor`, `TransactionBody.Config.certificates` | All nineteen native variants; order/duplicate retention; writer always emits tag 258; exact imported body cache preserved |
| `cardano_voter_new`, kinds 0–4 | `Voter.committee/drep/stakePool` | Both credential kinds for committee/DRep; key-only pool voters |
| `cardano_governance_action_id_new`, `cardano_voting_procedure_new`, vote kinds 0–2 | `GovernanceActionId`, `VotingEntry`, `Vote.no/yes/abstain` | Multiple actions per voter, optional anchor, literal map vector |
| `cardano_voting_procedures_*`, body key 19 setters/getters | `VotingProcedures.ofList/ofCbor/toCbor`, `TransactionBody.Config.votingProcedures` | Unique voter/action pairs before insertion and on import, native map order, present-empty versus absent, pure `identities_unique` theorem |
| `cardano_transaction_find_certificate_index/find_vote_index` | `Transaction.certificateIndex/voteIndex` | Native certificate order, all five voter purpose ranks distinct from encoding order, absent-object errors |

`Tests/Governance.lean` tests exact constructor vectors, every truncated prefix,
trailing data, malformed nested certificates, duplicate vote-map entries, preserved
nonminimal body bytes and an independently computed BLAKE2b-256 body ID. Constructor
and record-update privacy are checked separately in `Tests/Invariants.lean`.
`BuildGovernanceTransaction` is the eleventh clean-source/package consumer example.
Validation is offline Linux x86_64. Eligibility, authority, ledger acceptance,
protocol-dependent deposits/refunds and balancing are not established by these tests.

The native certificate collection does not enforce ledger uniqueness. Its writer
normalizes set framing; original imported `Certificates.toCbor` and transaction body
bytes remain exact. Native voting insertion allows repeated identities while key-based lookup returns
the first matching value, so the adapter rejects duplicate pairs before parsing
or construction. Empty per-voter
maps are rejected because native parsing drops them. Empty outer voting maps remain
supported. Anchors reject embedded NULs before the native parser can truncate URLs.

Contextual purpose mappings, batch accounting, automatic builders and explicit
historical frame selection are implemented in the corresponding sections below.

## Pool and MIR implementation evidence

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_unit_interval_new/from_cbor/to_cbor`, numerator/denominator getters | `UnitInterval.ofFraction/ofCbor/toCbor` | Positive denominator and numerator ≤ denominator proofs, rational-tag vector, non-reduced fractions; C accepts invalid margins, so Lean validates both creation and import |
| `cardano_ipv4_new`, `cardano_ipv6_new` and byte getters in relay construction | `IPv4.ofBytes`, `IPv6.ofBytes`, `bytes` | 4/16-byte width proofs, both families and absence; native `ofString`/`toString` implemented; IPv6 requires expanded eight-group text |
| All three relay variant constructors, envelope and getters | `RelayView`, `Relay.create/ofCbor/toCbor` | Optional ports including zero/65535, IPv4/IPv6/both/neither, DNS host/service variants, UTF-8/NUL and byte bounds, malformed nested cleanup |
| `cardano_relays_new/add/get/from_cbor/to_cbor` | `Relays.ofList/ofCbor/toCbor` | Ordered list, duplicate endpoints retained, all alternatives together |
| `cardano_pool_metadata_new/from_cbor/to_cbor` and URL/hash getters | `PoolMetadata.create/ofCbor/toCbor` | 0–128-byte native URL range, checked 32-byte content hash, no remote hash verification; embedded NUL rejected before native truncation |
| `cardano_bls_key_new/from_cbor/to_cbor` and buffer getters | `BlsKey.create/ofCbor/toCbor` | 96/48-byte length proofs and literal synthetic vector; no possession/subgroup verification |
| `cardano_pool_owners_new/add/get/from_cbor/to_cbor` | `PoolOwners.ofList/ofCbor/toCbor`, `hashes_unique` | Unique 28-byte owner hashes checked before insertion and after import; native order and tagged reconstruction |
| `cardano_pool_params_new`, BLS setter, all field getters and embedded-group codecs | `PoolParameters.Config/create/ofCborGroup/toCborGroup`, `view` | All ten semantic fields, nine/ten-item native group, explicit-null BLS import preserved but normalized on reconstruction, reward-address preflight, UInt64 amounts |
| `cardano_pool_registration_cert_new/get_params`, generic certificate constructor | `CertificateView.poolRegistration`, `Certificate.create/ofCbor` | Legacy and BLS-extended vectors, exact nonminimal imports, complete body assembly and certificate purpose lookup |
| `cardano_mir_to_pot_cert_new` and getters | `MirView.toOtherPot`, `Mir.create/ofCbor/toCbor` | Reserves/treasury sources, zero through UInt64 maximum; no authority or accounting-state claim |
| `cardano_mir_to_stake_creds_cert_new/insert_delta/get_delta_at` | `MirRewards.ofList/total`, `MirView.toStakeCredentials` | Unique key/script credentials, exact signed indexed observations, pure uniqueness proof and unbounded sum; adjustment bounds −2^64 through 2^64−1 |
| `cardano_mir_cert_new_to_other_pot/new_to_stake_creds`, typed casts, generic certificate constructor | `CertificateView.mir` | Both alternatives in full certificates/bodies, exact imported bytes and typed views |

`Tests/Pools.lean` contains literal constructor vectors, each truncated prefix,
trailing items, optional/null/BLS fields, URL/DNS/port/hash bounds, duplicate owner
and MIR-key failures, native getter reconstruction, malformed nested relays and
metadata, payment-address reward rejection, and repeated ownership paths. The
privacy suite checks every new private constructor and record-update boundary.
`BuildPoolRegistration` is the twelfth clean/package consumer workflow; both its
legacy and extended paths are exercised. All fixtures are public synthetic data.
Validation is offline Linux x86_64. Textual IP utilities, era/state checks and
ledger authority or pot sufficiency are not inferred from these construction bindings.

## Proposal and protocol-update implementation evidence

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| Native rational codec | `NonnegativeRational.ofFraction/ofCbor/toCbor` | Positive denominator theorem, greater-than-one vector; fractions are not reduced |
| Version, execution units/prices, pool/DRep threshold constructors/codecs/getters | `ProtocolVersion`, `ExUnits`, `ExUnitPrices`, `PoolVotingThresholds`, `DRepVotingThresholds` | Literal vectors, copied fields, bounded voting thresholds, malformed rational-array cleanup |
| All 56 `protocol_param_update` setters/getters and codecs | `ProtocolUpdate.Config/create/ofCbor/toCbor` | Individual field vectors and complete combined update; absence/null distinctions; unknown/duplicate keys rejected; definite maps only |
| Proposed updates and epoch update | `ProposedUpdates`, `LegacyUpdate` | Checked unique delegate hashes, native map order, body key 6; no era inference |
| Constitution, action IDs, credential set and committee map | `Constitution`, `GovernanceActionId`, `CommitteeCredentials`, `CommitteeMembers` | Native codecs, optional policy hash, unique credentials/committee keys and corresponding pure theorems |
| Action discriminators 0–6 | `ProposalAction.parameterChange/hardFork/treasuryWithdrawals/noConfidence/updateCommittee/newConstitution/info` | Literal action vectors, present/absent prior action and policy fields, typed getter reconstruction |
| Proposal envelope and collection | `Proposal.create/ofCbor/toCbor`, `Proposals.ofList/ofCbor/toCbor` | Explicit deposit/return/anchor; order and duplicates retained; exact imported bytes |
| Body setters/getters for keys 6 and 20 | `TransactionBody.Config.legacyUpdate/proposals` | Complete configuration reconstruction; imported body bytes retained through transaction assembly |
| `cardano_transaction_find_proposal_index` | `Transaction.proposalIndex` | Each action index, missing proposal error, first matching duplicate |

Sparse fields below are exposed as optional Config fields. UInt64 retains the
native unsigned range; network-specific bounds are not inferred. Rational fields
outside voting-threshold objects use `NonnegativeRational` so protocol values
above one remain representable. Threshold records use checked unit intervals.

| Ledger key | Config field | Payload |
| --- | --- | --- |
| 0 | `minFeeA` | UInt64 |
| 1 | `minFeeB` | UInt64 |
| 2 | `maxBlockBodySize` | UInt64 |
| 3 | `maxTxSize` | UInt64 |
| 4 | `maxBlockHeaderSize` | UInt64 |
| 5 | `keyDeposit` | UInt64 |
| 6 | `poolDeposit` | UInt64 |
| 7 | `maxEpoch` | UInt64 |
| 8 | `nOpt` | UInt64 |
| 9 | `poolPledgeInfluence` | NonnegativeRational |
| 10 | `expansionRate` | NonnegativeRational |
| 11 | `treasuryGrowthRate` | NonnegativeRational |
| 12 | `d` | NonnegativeRational |
| 13 | `extraEntropy` | neutral or Hash 32 |
| 14 | `protocolVersion` | ProtocolVersion |
| 16 | `minPoolCost` | UInt64 |
| 17 | `adaPerUtxoByte` | UInt64 |
| 18 | `costModels` | CostModels |
| 19 | `executionCosts` | ExUnitPrices |
| 20 | `maxTxExUnits` | ExUnits |
| 21 | `maxBlockExUnits` | ExUnits |
| 22 | `maxValueSize` | UInt64 |
| 23 | `collateralPercentage` | UInt64 |
| 24 | `maxCollateralInputs` | UInt64 |
| 25 | `poolVotingThresholds` | PoolVotingThresholds |
| 26 | `drepVotingThresholds` | DRepVotingThresholds |
| 27 | `minCommitteeSize` | UInt64 |
| 28 | `committeeTermLimit` | UInt64 |
| 29 | `governanceActionValidityPeriod` | UInt64 |
| 30 | `governanceActionDeposit` | UInt64 |
| 31 | `drepDeposit` | UInt64 |
| 32 | `drepInactivityPeriod` | UInt64 |
| 33 | `refScriptCostPerByte` | NonnegativeRational |
| 34 | `maxRefScriptSizePerBlock` | UInt64 |
| 35 | `maxRefScriptSizePerTx` | UInt64 |
| 36 | `refScriptCostStride` | UInt64 |
| 37 | `refScriptCostMultiplier` | NonnegativeRational |
| 38 | `maxPledgeLeverage` | NonnegativeRational or explicit null |
| 39 | `minPoolMargin` | NonnegativeRational |
| 40 | `leiosAnnouncementPeriodLength` | UInt64 |
| 41 | `leiosVotePeriodLength` | UInt64 |
| 42 | `leiosDiffusionPeriodLength` | UInt64 |
| 43 | `leiosCommitteeSize` | UInt64 |
| 44 | `leiosQuorumStakeThreshold` | NonnegativeRational |
| 45 | `maxEndorserBlockReferencesSize` | UInt64 |
| 46 | `maxEndorserBlockTxsSize` | UInt64 |
| 47 | `maxEndorserBlockExecutionUnits` | ExUnits |
| 48 | `maxRefScriptSizePerEndorserBlock` | UInt64 |
| 49 | `perasMinCandidateBlockAge` | UInt64 |
| 50 | `perasHealingFactor` | NonnegativeRational |
| 51 | `perasCertBoost` | UInt64 |
| 52 | `perasTargetCommitteeSize` | UInt64 |
| 53 | `perasBootstrapRound` | UInt64 or explicit null |
| 54 | `perasQuorumThresholdSafetyMargin` | NonnegativeRational |
| 55 | `refInputsCostPerMultiAssetByte` | UInt64 |
| 56 | `refInputsCostPerDatumByte` | UInt64 |

`Tests/Proposals.lean` exercises all fields and actions, nested/truncated/trailing
encodings, nonce discriminators and widths, duplicate maps, all nullable cases,
body integration and lookup. Parser preflight uses native CBOR readers to protect
parent-reader cleanup and prevent silent normalization of invalid nonce/URL data.
The empty neutral nonce avoids the pinned buffer writer's zero-capacity realloc
path. These guards do not replace native production serialization or parsing.

`BuildProposalTransaction` is the thirteenth clean-source/package consumer workflow.
All tests are offline Linux x86_64 using synthetic public data. Full non-sparse snapshots are implemented below. Contextual body construction is implemented below. Purpose mappings,
explicit historical frames, balancing and evaluator coverage are implemented below.

## Full parameter context and fee implementation evidence

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_protocol_parameters_new`, all field setters/getters | `ProtocolParameters.Config/create/view/nativeDefaults` | All 56 fields, nullable defaults, neutral nonce, full copied ownership; no native CBOR codec exists |
| Full-context reconstruction after sparse application | `ProtocolParameters.applyUpdate` | Omitted fields retained; explicit null/unbounded/neutral cases preserved; native range failures propagated |
| Signed `max_value_size` setter | `maxValueSizeBound`, `max_value_size_fits` | Nonnegative Int64 range checked before narrowing; constructor and record-update privacy tested |
| Newer UInt16/UInt32 setter checks | Full parameter construction | Exact boundaries and rejection at maximum + 1; zero stride retains the native constructor sentinel |
| `cardano_get_serialized_{coin,output,script,transaction}_size` | `Fee.coinSize/outputSize/scriptSize/transactionSize` | Every coin-width boundary, native/Plutus V1–V4 payload sizing, actual transaction frame |
| `cardano_compute_min_ada_required` | `Fee.minimumAda` | Literal output vector, shrinking/growing coin widths, zero price, conservative overflow guard |
| `cardano_compute_min_fee_without_scripts` | `Fee.linear` | Literal formula excluding isValid, multiplication/addition overflow |
| `cardano_compute_script_ref_fee` and `_with_params` | `Fee.referenceScriptsWithPrice/referenceScripts` | Native default and custom tiers, 25,600-byte transition, exact fractional flooring, duplicate-reference rejection |
| `cardano_compute_min_script_fee` | `Fee.scripts` | Ceiling of combined execution prices, reference charges, exact values above double precision, overflow failures |
| `cardano_compute_transaction_fee` | `Fee.minimum` | Full native fee, exact reference-input coverage and uniqueness; no contextual body quotation yet |
| `cardano_get_total_ex_units_in_redeemers` | `Fee.totalExUnits` | Exact UInt64 maximum, overflowing sums rejected before native aggregation |

The full-snapshot field list matches the 56 update fields above. The deprecated
`ref_inputs_cost_per_multi_asset_policy` getter/setter aliases the per-byte field
in rc.7 and is not a distinct parameter. Full setters accept UInt32 values for
keys 34–36, 40–42, 45–46, 48–49 and present key 53; keys 43, 51 and 52 fit UInt16.
Key 22 is restricted to nonnegative Int64. Nullable snapshot ratios are keys 37,
38 and 50; nullable bootstrap round is key 53. The zero stride constructor default
is preserved without invoking the native positive-only setter. Constructor
placeholders are explicitly exposed as such, never treated as network state.

All native getters are copied while their parent is live. Native fee helpers
remain the production implementation; preflight only rejects unsafe aggregate
sums/products and validates resolution. The minimum-ADA guard bounds the output
size plus 160 overhead bytes and at most eight extra coin bytes before multiplying.
It can reject extreme prices whose final result would fit but whose conservative
bound would not. Contextual bodies are rejected by full/script quotation rather
than assuming top-level reference inputs describe a whole batch. Linear fee and
size inspection do not imply contextual balancing coverage.

`Tests/Fees.lean` uses synthetic parameters and literal/independent arithmetic
vectors. `InspectTransactionCosts` is the fourteenth clean-source/archive consumer
workflow. Validation is offline Linux x86_64. Fee sufficiency for supplied bytes
and budgets does not establish witness completeness, script validity, current
protocol context, balance or ledger acceptance.


## Contextual transaction implementation evidence

| Native boundary / body key | Public Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_direct_deposit_map_*`, key 25 | `DirectDeposit`, `DirectDeposits.ofList/ofCbor/toCbor/totalLovelace` | Native ordering, unique reward identities, nonempty maps, raw reward-header validation, unbounded pure total |
| `cardano_account_balance_interval_new/new_exact`, native codecs/getters | `BalanceConstraint`, `AccountBalanceInterval.create/ofCbor/toCbor/accepts` | Exact UInt64 amounts; inclusive-lower/exclusive-upper optional bounds; at least one range bound; pure snapshot predicate, no balance query |
| `cardano_account_balance_intervals_map_*`, keys 26 and 27 | `AccountBalanceIntervals`; body `accountBalanceIntervals/startingAccountBalanceIntervals` | Unique reward accounts, nonempty maps, independent current/starting requirements |
| `cardano_required_guards_map_*`, key 24 | `RequiredGuard`, `RequiredGuards`; body `requiredTopLevelGuards` | Key/script credentials, optional null or encoded Plutus datum, native ordering, unique credentials; no execution/authorization inference |
| All `cardano_sub_transaction_body` setters/getters and codecs | `SubTransactionBody.Config/create/ofCbor/toConfig/toCbor/id` | All nineteen supported keys: 0, 1, 3–5, 7–9, 11, 14–15, 18–22, 24–26; native exact body hash and retained imports |
| `cardano_sub_transaction_new/from_cbor/to_cbor`, component getters | `SubTransaction.create/ofCbor/toCbor/id/replaceWitnesses` | Three-element frame, complete witnesses, optional auxiliary payload; checked script-data and auxiliary commitments on assembly; exact body/ID and payload preservation |
| `cardano_sub_transaction_set_*`, key 23 | `SubTransactions.ofList/ofCbor/toCbor`; body `subTransactions` | Nonempty ordered collections, duplicate body-ID rejection even if witnesses differ; `ids_unique` theorem |
| All five top-level contextual setters/getters | `TransactionBody.Config/create/ofCbor/toConfig` | Combined nested batch reconstruction and unsigned transaction assembly; no contextual field is silently omitted |

Native subtransaction bodies have no fee, legacy update, collateral, nested
subtransactions or starting-balance map. They reject present-empty certificates,
withdrawals and mint; callers omit those fields instead. Empty guard sets cannot
be reconstructed because the native writer omits them. Contextual maps and
subtransaction collections must be nonempty; absence remains `none`. Empty or
inverted balance ranges retain native representation but satisfy no amount;
`accepts` interprets a getter snapshot and does not assert a ledger balance.

Body preflight rejects duplicate keys before native setters can overwrite them.
Nested subtransaction bodies, witnesses and auxiliary data are preflighted with
native readers before parent parsing. Native object getters return owned references;
all are released in the adapter, and scalar/buffer observations are copied while
parents remain live. No native handles escape into public Lean values.

Imports retain their exact outer bytes. Extracting nested components uses native
serialization and may normalize their framing. `create` checks the assembled
body bytes/ID, witness bytes and auxiliary bytes; imported objects do not implicitly
validate commitments or signatures. Public maps and collections carry kernel-checked
uniqueness properties over the copied observations, not axioms about native code.

`Tests/Context.lean` covers literal encodings, an independent BLAKE2b body vector,
UInt64 and half-open boundaries, null datums, forbidden keys, duplicates, every
truncated prefix and trailing data, combined bodies, payload commitments and
repeated ownership. `BuildContextualTransaction` is the fifteenth clean-source and
archive-consumer workflow. Fixtures are synthetic public inputs; validation is
offline Linux x86_64. Remaining contextual scope includes native automatic builders,
purpose/index association, guard execution,
whole-batch fee/reference resolution and era/network acceptance. Native evaluation is implemented below.


## Coin-selection implementation evidence

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_large_first_coin_selector_new/select` | `CoinSelector.largestFirst` | Literal largest-input/change fixture, preselection, exact coverage, additional ADA for token change, native change splitting |
| `cardano_random_improve_coin_selector_new` | `CoinSelector.randomImprove` | Actual unseeded native factory, ADA and multi-asset conformance |
| `cardano_random_improve_coin_selector_new_with_seed` | `randomImproveWithSeed` | Seeds including zero and UInt64 maximum; repeatability restarts seed per request |
| `cardano_random_improve_coin_selector_new_with_options` | `randomImproveWithOptions`, `Strategy.minimal/optimal` | Both native strategies, generated amount/seed matrix, no automatic fallback |
| `cardano_coin_selector_new` and `cardano_coin_selector_impl_t.select` | `CoinSelector.throughNative` | Actual Lean→C→Lean callback, full native request snapshot, structured error preservation, nested calls, repeated teardown |
| Pure result relation and native change observations | `CoinSelection.ModelValid/checkModel/checkObservations/Checked`, `CoinSelector.select` | Kernel-checked checker soundness and conservation; pool partition includes resolved-output bytes, unique references, preselection, destination/count constraints; minimum-ADA and value-size checks |

The public pool includes preselected inputs. rc.7 largest-first removes those
entries itself; random-improve concatenates preselection and available, so the
adapter excludes preselection from its native available argument. This is request
adaptation, not an alternative selection algorithm. Remaining results must partition
the complete public pool with selected results, without replacing output contents.

Requests provide target, complete pool, preselection, payment change address, full
protocol snapshot, optional output hints and optional input/change count limits.
The target is authoritative; hints influence native change shape only. Parameter
zero `maxValueSize` means no size limit. Request validation bounds pool, target and
hint totals to the native signed coin path and signed token range, preventing
unchecked native aggregate overflow. A conservative size/count/product bound also
protects native minimum-ADA multiplication and aggregation; it can reject extreme
otherwise-representable inputs. These are adapter safety bounds, not ledger limits.

Each call constructs and releases a native selector. The custom context owns one
Lean closure reference until native destruction and copies all request/result fields.
There are no escaping pointers, integer handle casts, global callbacks or implicit
persistent RNG state. Callbacks run synchronously on the calling thread and can
reenter selection through a distinct context; there is no asynchronous cancellation
API. `Building` integrates scoped callbacks through repeated native passes;
hosted-provider integration and balancing are implemented below.

`Checked` proves the explicitly declared relation about copied observations.
Conservation is emptiness of the normalized signed difference for every asset;
minimum-ADA/size proofs concern the recorded native observations. `checkObservations`
accepts explicit observations for testing, whereas `select` obtains actual native
measurements. No axiom asserts C correctness, randomness quality or optimality.

`Tests/CoinSelection.lean` exercises every available factory, deterministic seeds,
preselection conventions, generated cases, multi-asset change/top-up/splitting,
insufficient funds, overflow guards, adversarial custom results, callback state,
structured errors and nested teardown. `SelectTransactionInputs` is the sixteenth
clean-source/archive consumer. All fixtures and validation are offline Linux x86_64.
Convergence, conservative witness estimates, contextual accounting and bounded
hosted integration are implemented below. Live-network validation remains open. Evaluators and the full provider interface follow below.


## Transaction-evaluation implementation evidence

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_tx_evaluator_new_native` | `TxEvaluator.native`, top-level target | Actual V1–V4 execution, explicit protocol/slot/models/resolution, upstream V4 budget vectors and native failures |
| `cardano_tx_evaluator_new_native_sub_transaction` | `Evaluation.Target.subTransaction` | Ordered zero-based target, bounds rejection, V4 subcontext, whole-batch execution with selected-level output |
| `cardano_tx_evaluator_new/evaluate` | `TxEvaluator.throughNative` | Actual scoped Lean→C→Lean callback, copied native request, errors and nested reentrancy |
| `cardano_tx_evaluator_from_provider` | `TxEvaluator.throughProvider` | Actual evaluation-only provider implementation and retaining adapter; all ten core provider capabilities are implemented below |
| Checked backend result | `Evaluation.Valid/checkBudgets/Result`, `TxEvaluator.evaluate` | Kernel-checked validator soundness; exact pointer/data coverage and aggregate Nat memory/CPU caps |
| Native witness/body reconstruction | `WitnessSet.withRedeemers`, `Evaluation.Result.applyBudgets` | Explicit top/sub budget and script-data hash updates; unsigned guard across all levels, parent commitment check, changed IDs |

Requests require unique complete resolved spending/reference inputs for all levels;
extra resolved inputs are allowed. Supplied outputs are caller assertions. Slot
mapping uses explicit POSIX milliseconds, positive slot length and guards every
validity bound against underflow/overflow. Native execution requires available
language models unless missing-language built-ins are explicitly enabled. This
conservative check includes witness and resolved/created reference scripts even
when unused. Cost-vector semantic validation remains native.

Both native factories evaluate the entire batch under a shared hard limit of
100 billion CPU steps and 100 million memory units. The result and caller cap
cover only the selected level. A failing unselected level still fails evaluation.
No ledger batch-budget compliance is inferred from a selected-level result.
Custom backends own execution semantics; identity/cap checks are shared. Callback
snapshots may normalize outer encodings while preserving native cached bodies.
Other request context is captured per call because the native callback signature
carries only transaction and UTxOs.

The proof-bearing result binds copied observations to an immutable request. Its
proof states identity/data preservation and budget bounds; it does not certify
script success or native correctness. Applying results uses explicit commitment
language views, rejects any key/bootstrap field in the batch and rebuilds only the
selected level's budgets/hash plus enclosing body. Collection framing can normalize.
Fees, balances, script outcomes and signatures must be reconsidered afterwards;
`Building` implements bounded iterative convergence and native builder integration.

The seventeenth consumer example evaluates and updates an unsigned synthetic V4
transaction with explicit uniform models. Tests cover all four languages, upstream
cost vectors, malformed models, failed scripts, preflight failures, adversarial
callbacks, structured errors, reentrancy, explicit updates and whole-batch failure.
Checks remain offline Linux x86_64. Hosted integration, balancing, wallet
signing and contextual accounting are implemented below; live-network validation
remains open.


## Full provider interface implementation evidence

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_provider_new`, name/network-magic getters | `Provider.throughNative`, explicit metadata | Real adopted callback context per call; Unicode/buffer bounds, full UInt32 magic; no service contacted during construction |
| `cardano_provider_get_parameters` | `getParameters` | All-field native protocol snapshot transport, caller/backend freshness |
| `cardano_provider_get_unspent_outputs` | `getUnspentOutputs` | Unique returned references and exact address; no chain-completeness claim |
| `cardano_provider_get_rewards_available` | `getRewards` | Zero through UInt64 maximum, explicit reward account |
| `cardano_provider_get_unspent_outputs_with_asset` | `getUnspentOutputsWithAsset` | Positive asset quantity and destination, ADA/native asset constructors, binary and boundary asset names |
| `cardano_provider_get_unspent_output_by_nft` | `getUnspentOutputByNft` | Optional absence, native asset only, exactly one unit locally; no global uniqueness claim |
| `cardano_provider_resolve_unspent_outputs` | `resolveUnspentOutputs`, `resolveAll`, `UTxOResult.missing` | Partial absence distinct from failure; duplicate/extraneous rejection; complete-resolution helper |
| `cardano_provider_resolve_datum` | `resolveDatum` | Optional exact datum, native observed hash checked against requested hash |
| `cardano_provider_confirm_transaction` | `confirmTransaction` | Explicit timeout milliseconds, true/false/error distinct; backend owns deadline and confirmation semantics |
| `cardano_provider_submit_transaction` | `submitTransaction` | Explicit effect only, returned body ID checked, no retries; failures may follow acceptance |
| `cardano_provider_evaluate_transaction` | `asEvaluator`, optional evaluation callback | Native provider dispatch and existing shared evaluation validators; extra request context captured per call |
| Pure query validator | `UTxOsValid`, `checkUTxOs`, `UTxOResult` | Kernel-checked soundness and private result construction; proofs concern copied observations |

Each capability is an optional typed closure; unsupported returns
`Error.unsupported`. Empty successful collections, optional lookup absence and
backend errors remain distinct. The native adapter maps `none` to successful null
NFT/datum output, never translating an error code into absence. Direct and adapted
providers share validators. Raw callbacks are intentionally inspectable and do not
promise validated observations until the checked method is used.

The installed native core exposes the generic constructor, not a hosted Blockfrost,
Ogmios or similar factory. The actual C provider instance is created from the
application's callbacks and torn down per synchronous operation. Callbacks receive
copied native request objects, may reenter on the originating thread, and retain
original domain errors. Native serialization can normalize outer transaction/set
framing; bodies retain their cached native bytes. No external native pointer is
accepted by the public API. Scoped external factories, bounded hosted services and builder integration are
implemented below. Asynchronous cancellation remains open.

Providers own pagination and deadline behavior. Network magic is a configured
assertion; queries are not authenticated, atomic or guaranteed fresh by these
validators. Confirmation is not finality. Submission is never triggered by query,
construction, validation, evaluation or confirmation; callers must invoke it
explicitly and resolve uncertain acceptance before retrying failures.

`Tests.Provider` exercises all operations with offline callbacks, errors/absence,
boundary values, invalid observations, native evaluation composition and repeated
reentrant teardown. The eighteenth consumer resolves complete whole-batch input
context through a local snapshot provider. Its fixture reports one input and
5,000,000 observed lovelace without asserting chain availability or submitting.
Balancing, signing, all-purpose reassociation and hosted integration are
implemented below. Live-network validation remains open.

## Accounting and signer implementation evidence

| Native operation | Lean surface | Contract |
|---|---|---|
| `cardano_compute_implicit_coin`, `cardano_compute_sub_transaction_implicit_coin` | `Accounting.implicitCoin/subTransactionImplicitCoin` | Native checked UInt64 withdrawal/deposit/refund totals |
| `cardano_compute_transaction_imbalance`, `cardano_compute_sub_transaction_imbalance` | `Accounting.topLevel/subTransaction` | Signed values checked against explicit copied inputs/outputs, mint and implicit totals |
| `cardano_compute_transaction_batch_imbalance`, `cardano_is_transaction_balanced` | `Accounting.batch` | All levels plus repeated pool deposit credit; actual native zero predicate checked against snapshot |
| `cardano_transaction_get_unique_signers` | `Signers.topLevel` | Spending/collateral, explicit keys, withdrawals, certificates and votes; unique Hash28 observations |
| `cardano_transaction_get_unique_signers_with_pool_state` | `Signers.topLevelWithPoolState` | Latest caller-supplied pool state; protocol-12 owner exemption; duplicate operators rejected |
| `cardano_pool_params_requires_owner_witnesses` | `Signers.poolRequiresOwnerWitnesses` | Native normalized parameter comparison, explicit earlier-protocol gating |

Accounting requires unique resolution of every selected spending input. Extras
are allowed; collateral/reference inputs and collateral return are excluded.
Native pool deposits assume pools are unknown/new, deduplicate within a body and
across the batch, and exclude retirement refunds. This is not chain-state-aware
deposit computation. A whole-batch per-asset magnitude preflight prevents unchecked
native signed arithmetic overflow; extreme cancelling values may be rejected.

`LevelResult` and `BatchResult` prove agreement with the stated observation model,
not native implicit-coin correctness or chain state. The native signer collector
is top-level only and omits subtransaction signer plans, full native-script
alternatives and Byron bootstrap collection. Its size is not a complete witness
fee estimate. Unknown pools require owners; unchanged normalized parameters and
BLS-only changes can exempt owners at protocol 12, but independently required
owners remain present. Pool-state witness exemptions never waive deposits.

The conformance suite exercises signed/multiasset conservation, batch credits,
all implicit categories, overflow rejection and pool-state rules. The nineteenth
single-file workflow builds and runs from clean source and release archives.
Balancing/change/convergence, signing, all-purpose reassociation and hosted
backends are implemented below. Full authorization completeness remains open.

## Draft indices and deferred redeemer implementation evidence

| Native operation | Lean surface | Contract |
|---|---|---|
| `cardano_transaction_find_input_index/find_reference_input_index` | `TransactionIndex.input/referenceInput` | Native canonical input positions; full UInt64 output reference indices |
| `cardano_transaction_find_output_index` | `TransactionIndex.output` | First matching address/minimum coin; reject all coin amounts above INT64_MAX |
| `cardano_transaction_find_mint_policy_index/find_withdrawal_index` | `TransactionIndex.mintPolicy/withdrawal` | Canonical policy order and ledger reward-account order |
| `cardano_transaction_find_certificate_index/find_proposal_index` | `TransactionIndex.certificate/proposal` | First native-serialized-byte match in body order |
| `cardano_transaction_find_vote_index/find_redeemer_index` | `TransactionIndex.voter/redeemer` | Ledger voter order and tag/index rank, not a purpose index |
| `cardano_input_to_redeemer_map_new/insert/update_redeemer_index` | `RedeemerPreparation.reindexSpending` | Actual native association map, independent parsed entries, checked new pointers/data/budgets |
| `cardano_deferred_redeemer_list_new/add/resolve` | `RedeemerPreparation.resolve` | Actual native callbacks, all seven purposes, detached payload results and checked pointer/budget preservation |

All positions and callbacks refer to the enclosing draft, with no implicit recursion
into subtransactions. Only ELEMENT_NOT_FOUND becomes `none`; other native errors
propagate. Certificate/proposal matching follows native bytes, not a promised
semantic equality. Input resolution requires unique complete spending coverage;
extras are omitted before callbacks, which receive canonical order. The callback
contract requires determinism and no external effects; Lean's EIO type permits
native lookups/data construction but cannot prove user callbacks pure.

Callbacks run in registration order, each against the unchanged draft. The native
list updates detached redeemers, so neither successful preparation nor partial
failure mutates the caller's transaction. Structured callback errors survive the
boundary. Synchronous calls support reentrancy; contexts and native references are
call-scoped. No callback handle escapes. Installation, commitment recomputation,
new script evaluation and balancing are explicit later steps.

`Reindexed`/`Preserved`, sound validators and private result constructors establish
relations between copied observations. They do not prove native ledger ordering,
callback purity or application payload correctness. Tests cover native ledger order,
absent positions, unsigned/signed bounds, spending index shifts, shared old indices,
all purpose payloads, wrong observations, repeated partial failure and reentrancy.
The twentieth clean-source/archive workflow runs unsigned preparation and commitment
rebuilding. `Building` adds convergence, all-purpose association and subtransaction
hooks. Live-network validation remains open.

## Native balancing implementation evidence

| Native operation | Lean surface | Contract |
|---|---|---|
| `cardano_balance_transaction_with_pool_state` | `Balancing.balance` | Actual bounded native fee/input/change loop; original fee floor and requested outputs retained |
| `cardano_coin_selector_new` and native selector factories | Injected `CoinSelector` through `Internal.balancingSelection` | Shared checked selection on every iteration; native factories, custom and reentrant callbacks; original errors preserved |
| Native accounting, signer/pool-state and fee routines used by the loop | `Balancing.Request/Result` | Multi-asset and batch conservation, implicit amounts, repeated pool credit and native witness estimation |
| `cardano_transaction_body_clear_cbor_cache` | Internal working-copy preparation | Clear only unsigned top-level body cache so fee iteration/serialization reflect setters; caller bytes unchanged |

`Balancing.Valid/checkObservations` and its soundness theorem validate native-normalized
intent preservation, original outputs, mandatory available inputs and reservation,
change address, observed minimum costs, fee floor, maximum size and conservation.
Private results retain those observations and the checked batch accounting result.
The proof is about observations; it does not prove C execution, signer completeness,
UTxO freshness or ledger acceptance. Original top-level inputs are mandatory; all
spending/reference inputs at every level need unique caller-supplied resolution.

This workflow handles unsigned bodies/batches without redeemers or collateral.
Top-level public-key Byron spending inputs use native bootstrap pricing and a
conservative 512-byte signed-size reserve per distinct root; subtransaction,
script/redeem Byron inputs and Byron change are excluded. This reserve is a size guard, not an authorization
claim. Reference scripts are supported as described below. Native-script signature
alternatives require caller-supplied extra witness counts. Pool-state exemptions
reduce owner estimates at protocol 12 but do not waive deposits. Native selection
must receive a nonnegative funding target; excess implicit/minted value may be
rejected. Iterations are capped, and conservative byte/asset/fee envelopes reject
unsafe native arithmetic before it runs. No alternative selector is tried on failure.

The native suite covers fee convergence, all available seeded selector modes,
custom/reentrant selection, failure cleanup, input/intent/output preservation,
multi-asset mint/burn, batch funding, pool corrections, unsupported fields and
arithmetic boundaries. `BalancePayment` is the 21st standalone consumer workflow.
Plutus/collateral/deferred integration, all-purpose reassociation, wallets and
hosted backends are implemented below. Byron root derivation and signing remain open.


## Whole-batch fee and reference-script evidence

| Native operation | Lean API | Evidence and boundaries |
| --- | --- | --- |
| `cardano_compute_transaction_fee`, linear/script/reference fee helpers | `Fee.batchQuote` | Native component breakdown, checked equality, complete unique spending/reference resolution at every level |
| Native per-body priced-input collection | `Fee.ResolutionValid/checkResolution` | Deduplication within a body; multiplicity across bodies; unchanged resolved output snapshots |
| Whole-batch execution-unit traversal | `BatchQuote.exUnits` | Guarded within-level and across-level UInt64 sums before native unchecked additions |
| Reference-aware native balancing loop | `Balancing.balance` | Resolved and original-output scripts supported; conservative fallback-intermediate and fee envelopes; final fee includes references |

Pure validator soundness and private result construction are kernel checked.
Conformance tests separately cover shared and identical scripts, tier boundaries,
spent-input scripts, created-output preservation, budget overflow and extreme
pricing. `InspectBatchCosts` is the 22nd clean-source/archive consumer workflow.
Reference pricing is capped at 65536 tiers. These APIs do not establish ledger
reference-size/execution limits, actual script use, input freshness or witness
completeness. `Building` implements Plutus/collateral/deferred balancing; native
balancing prices public-key Byron inputs as described above. Validation is offline Linux x86_64.


## Integrated unsigned builder implementation evidence

| Boundary | Lean API | Evidence and limits |
| --- | --- | --- |
| Actual pool-state-aware native balancing loop and collateral helper | `Building.build`, internal declared-budget pass | Repeated native selection/fee/collateral convergence with unchanged declared budgets; execution is separately required before completion |
| Native purpose index functions and copied guard order | `Building.Purpose`, `pointer`, `project` | All seven purposes use stable entities; top/sub local projections use native codecs; missing/duplicate targets fail |
| Actual native deferred list | `Building.Recipe`, per-level preparation | Immutable enclosing/local snapshots, canonical resolved local inputs, repeatable callbacks and preserved errors |
| Native/custom/provider evaluators | Injected `TxEvaluator` | Every level evaluated against one snapshot, aggregate whole-batch caps, all commitments installed together; exact-byte fixed point required |
| Native key collector and script snapshots | `Building.witnessKeys` | Per-level native keys, all native-script signature alternatives, application keys and conservative sub-frame padding; no authorization proof |
| Native collateral and checked snapshots | `CollateralValid/checkCollateral` | Dedicated disjoint key-address pool, count/percentage, all-asset conservation and return output costs/address |
| Existing pure balancing validator | Private `Building.Result` | Global original intent/outputs/input retention, costs/size/conservation, explicit collateral proof and byte equality proof |

Native tests cover V1–V4, changed spending indices, final-fee deferred data, mixed
batches and sub-only Plutus, all seven pointer mappings, native callback adapters,
evaluation and payload failures, wrong returned budgets, execution caps, missing or
overlapping collateral and bounded nonconvergence. Proof/privacy checks remain
separate. `BuildScriptPayment` is the 23rd clean-source/archive workflow.

The safety domain is intentionally conservative: no signatures or initial collateral
fields, Shelley input/change addresses, explicit commitment models, complete resolved
inputs and complete recipe sets, collateral candidate count capped by protocol,
nonnegative native funding targets and bounded resources. Rebuilding normalizes
native encodings. Required top-level guard membership is checked; actual ledger
acceptance and authorization are not claimed. Scripts, datums and ordinary body
fields use the existing typed construction APIs. Provider-backed acquisition and
wallets/signing are implemented below. Historical encoding selection is implemented;
Byron workflow and native limitations remain open. Validation remains offline Linux x86_64.

## Remaining grouped delivery plan

1. Integrated unsigned building: implemented in this change, with the explicit
   supported domain and remaining ledger/native limitations recorded above.
2. Wallets and signing: implemented with native encrypted software handlers,
   public derivation, replaceable/routed signers, exact witness association and
   explicit secret cleanup; supported domain and remaining limits appear below.
3. Connected workflows: implemented with scoped native factories, bounded
   Blockfrost queries, chain-state refresh and explicit build/sign/submit/confirm
   integration. Remote hosted evaluation is now covered in group 4;
   later service eras remain open.
4. Parity completion: address/IP primitives, parameter application and explicit
   historical encodings and standalone program execution are implemented.
   Byron workflows, key utilities, native limitations and
   additional platform coverage remain required (see the current gap list below).

Tests, kernel checks, ownership audits and documentation accompany each group.
Live-network validation requires suitable network context and explicit submission
instructions; it is not inferred from successful offline construction.


## Wallets and signing group

`Secret`, `Wallet` and `Signing` implement the second grouped delivery. Software
wallets use the actual native encrypted factories and serialization. Supported
material is BIP39 entropy (16/20/24/28/32 bytes), normal Ed25519 keys (32 bytes),
and extended Ed25519 keys (64 bytes). Storage passwords contain 1–128 raw bytes;
`Wallet.fromEntropy` uses an empty BIP39 derivation passphrase, while
`Wallet.fromEntropyWithPassphrase` accepts a separate scoped passphrase. No plaintext
accessor returns Lean strings or byte arrays. The recovery group below adds scoped
generation and explicit native mnemonic/file import/export. Native buffers have explicit
scoped revocation and wiping, with a finalizer only as fallback. Escaped handles
fail after closure; an already-running operation may complete from its wiped-on-exit
copy. Source files, backups, operating-system copies and process protections are
application responsibilities.

Public account derivation hardens purpose/coin/account and permits nonhardened
role/index derivation for roles 0–5. Inputs are bounded before native conversion.
Encrypted envelope import checks exact native roundtripping and size; password
authentication occurs during an operation. Public keys carry native credential
hashes. Native signature results from all four top/subtransaction and raw/BIP32
handler paths are subject to the same checks as external signers.

The replaceable `Signing.Signer` receives the exact frame and explicit credential
hashes/paths. `Signer.run` rejects malformed requests before callback invocation,
then checks exact hash coverage and every signature against the exact body ID.
Empty requests bypass the backend. `Signing.routed` supports independent wallets
and external/hardware/application backends without changing internal modules.
Checked results carry proved copied membership; cryptographic/native correctness
remains a conformance claim. Attachment preserves exact body identity and native
non-key field snapshots and rejects conflicts/replay. `Signing.checkFee` prices
the actual signed whole batch and checks protocol size, using complete resolution.

Signing does not establish authority, satisfy native/Plutus scripts or certify
ledger acceptance. BIP32 paths are explicit; automatic wallet discovery is not
implied. Signed subtransactions must be installed before parent signing, followed
by any required reevaluation of the changed parent body. Connected final-body
validation/build/sign/submit/confirm orchestration is implemented below. Scoped
raw/extended Ed25519 and encrypted-wallet exact-message signing, plus CIP-8
address or matching-key-hash signing, are implemented with copied public outputs.
The native CIP-8 API has no verification operation; address binding does not prove
address authority. Byron signing and remaining native/historical limitations
remain group 4. Hardware
interaction is supplied by application callbacks and was not exercised against a
device. Conformance,
private-constructor/kernel checks and the downstream example run offline on Linux
x86_64; no live transaction was submitted.

## Connected workflows and scoped native providers (group 3)

| Boundary | Lean API | Evidence and limits |
| --- | --- | --- |
| Owned `cardano_provider_t` factory/plugin ABI | `NativeProvider.withFactory`, `Provider.ofNativeTransport` | Native creation/network/capability checks; explicit close, alias revocation, deferred in-flight destruction; plugin trust is caller policy |
| Native Blockfrost example provider/parsers | `Blockfrost.withProvider` | Nine query/lifecycle capabilities, pinned source/hash, bounded HTTPS/pagination/response size, redacted errors and native credential wiping; loopback HTTP fixtures only |
| Refreshed building context | `Workflow.prepare` | Provider magic and Shelley network checks, exact input refresh, duplicate/conflicting observation rejection, aggregate withdrawal balance checks, fresh cost-model selection, existing bounded whole-batch builder |
| Final-body wallet orchestration | `Workflow.sign` | Explicit per-level signer plans, signed children installed before parent signing, exact final-frame reevaluation, declared-budget validator/soundness theorem, signed fee/size checks |
| Explicit delivery | `Workflow.preflight`, `submitAndConfirm`, `Delivery` | Exact protocol/input freshness checks before any submission; one submission and one confirmation call; separate uncertain outcomes, no retries |

Prepared/Ready constructors and record updates are private. Pure proofs concern
copied budget observations only. Signatures do not establish spending authority;
non-atomic provider snapshots do not establish chain truth, ledger acceptance or
finality. Reward queries bound requested batch withdrawals but do not supply all
pool/account/contextual state. Shelley payment addresses are required; Byron and
intra-batch references to outputs absent from the provider are not resolved here.

Blockfrost protocol majors 9–10 are the supported parameter schema. The native
example evaluation/JSON encoder is replaced with bounded request encoding and
strict redeemer budget association. Native and Plutus V4 reference scripts are
not encoded for remote evaluation. Later service-era fields, remaining
native/historical encoding constraints, Byron workflows, standalone VM introspection and key
utilities remain group 4; this grouped PR does not redefine those goals away.

`Tests.Workflow`, `Tests.Hosted`, private-constructor/kernel checks and the 25th
standalone consumer provide offline evidence. Linux arm64 validation runs on the
Mac through OrbStack; hosted CI additionally targets Linux x86_64. No public
service, funded wallet or hardware signer is exercised.


## Address, parameter and encoding parity group

| Native boundary | Public Lean API | Evidence and limits |
| --- | --- | --- |
| Base/enterprise/pointer/reward `*_from_credentials`, `*_from_address` and getters | `AddressView`, `Address.create/inspect` | Both networks and credential kinds, independent header/byte vectors, pointer zero/127/128/16384/UInt32-max/UInt32+1/UInt64-max boundaries for all three coordinates, exact constructor/getter/text roundtrip |
| Byron root/type/attributes factories and getters | `ByronKind`, `ByronAttributes`, `.byron` | All three kinds, optional UInt32 magic, encrypted path lengths 0/1/64 and rejected 65; root derivation and spending authority are not established |
| Native address parser/display | `Address.ofBytes/ofString` | Reject serialization changes instead of accepting native truncation; text accepts canonical display or case-only Bech32 differences |
| `cardano_ipv4/ipv6_from_string/new/get_string/get_bytes` | `IPv4/IPv6.ofString/toString` | Literal byte vectors, malformed/NUL/port rejection, native display roundtrip; IPv6 requires eight four-digit groups and rejects compressed forms |
| `cardano_uplc_apply_params_to_script` | `Script.applyParameters` | Pinned binding-corpus vectors, V1–V4 version preservation, empty/multiple/bignum/byte parameters, sequential ordering and malformed program rejection; 64 parameters and 1 MiB input/output bounds; no VM execution |
| Native transaction getters/codecs and CBOR writer | `Transaction.withFrame` | Exact Shelley/mempool/block vectors, script-failure rejection for Shelley, preserved body ID/witness/auxiliary bytes, signatures verify after conversion |
| Native auxiliary getters/cache control/codecs and CBOR writer | `AuxiliaryData.withEncoding` | Bare metadata, definite or indefinite metadata/native-script pair and tagged map; explicit field-presence checks, semantic roundtrip and changed commitment hash |
| Native redeemer getters/data/unit codecs and CBOR writer | `Redeemers.withEncoding` | Legacy arrays and maps, all seven purposes, UInt32 construction index boundary, UInt64 budgets, nonminimal data and empty containers; exact data/pointer/budget preservation |

`Tests.Primitives`, signed-frame regressions in `Tests.Wallet` and the 26th
standalone example `NativeWorkflow` cover this group. The example is offline,
unsigned and unfunded. A parameterized program is not thereby a valid validator.
Changing transaction framing may change size/fees; recheck the final frame.
Changing auxiliary or redeemer encoding changes commitment inputs: rebuild the
body/witness commitments before signing. Encoding selection does not establish
era compatibility. Native conformance is separate from kernel-checked facts.

### Current gaps retained in scope

- Standalone VM introspection beyond the public program evaluator; transaction
  context and ledger acceptance remain caller responsibilities.
- Remaining key utilities, including Byron root derivation, signing and complete
  fee/balancing workflows beyond top-level public-key input pricing. Encrypted-wallet
  arbitrary-message signing is implemented through the native secure key handler.
  Scoped entropy/normal-key seed generation and English mnemonic recovery are implemented.
- Blockfrost protocol majors beyond the validated 9–10 schema, native and
  Plutus V4 reference scripts in remote evaluation, live-network validation
  and asynchronous cancellation.
- Further historical-encoding conformance across nested transaction components.
  Pointer addresses and signed MIR maps now use rc.8's full native ranges, and
  indefinite auxiliary pairs are accepted. Redeemer indices remain limited to
  the ledger's UInt32 range.
- Full authorization completeness, chain-state accounting rules and broader
  platform/era validation. Linux arm64 development and Linux x86_64 CI coverage
  do not establish native macOS or Windows support.

These are required parity work, including upstream/native repairs where needed;
rejection of unsupported input does not close the corresponding gap.

### Upstream repair groups

The following native repairs are included in the verified rc.8 pin. Lean adapter
and conformance work remains for capabilities not listed as implemented below:

- [cardano-c #228](https://github.com/Biglup/cardano-c/pull/228): UInt64 pointer
  codecs, signed MIR accessors, indefinite historical auxiliary pairs, consistent
  UInt32 redeemer limits, duplicate output-field rejection and BIP39 temporary
  cleanup. UInt32 redeemer indices are the ledger limit; wider indices are not a
  missing capability.
- [cardano-c #230](https://github.com/Biglup/cardano-c/pull/230): an
  owned public standalone-evaluation boundary and a software-wallet factory with
  separate BIP39 derivation and storage passwords. The wallet adapter below
  supports version-2 derived roots; `StandaloneEvaluation.evaluate` binds the public
  owned result, including separate script outcome, spent units and encoding errors.

Mnemonic words are English-only by project policy. Additional wordlists are not
part of either group or of the remaining parity backlog.



## Scoped wallet recovery group

| Native/OS boundary | Lean API | Evidence and limits |
| --- | --- | --- |
| Linux `getrandom`; macOS `arc4random_buf` | `EntropySize`, `Secret.withGenerated` | Five BIP39 lengths, explicit error propagation without fallback, scoped alias revocation; enum-size proof only, not an RNG quality theorem; 32 bytes also seed `Wallet.fromEd25519` |
| `cardano_bip39_mnemonic_words_to_entropy` | `Secret.withMnemonicFile`, `Wallet.fromMnemonicFile` | English lowercase words, ASCII whitespace, 256-byte regular-file bound; native count/vocabulary/checksum errors, NUL/oversize/directory/FIFO rejection; malformed partial entropy wiped in adapter |
| `cardano_bip39_entropy_to_mnemonic_words` | `Secret.writeMnemonicFile` | All five sizes, pinned public zero-entropy vectors and roundtrips; single-space lowercase output with final newline |
| POSIX exclusive file creation, write/fsync/close | `Secret.writeFile`, `writeMnemonicFile` | Mode 0600 or stricter, refusal to overwrite existing files/symlinks, no Lean plaintext result; partial files can remain on failure; parent paths, persistence and cleanup remain caller-owned |
| Native account/child derivation and address factories | `ExtendedPublicKey.baseAddress/enterpriseAddress/rewardAddress` | Explicit mainnet/testnet; payment roles 0/1 and staking role 2; index bounds, restored public identity and native signing/verification |

The 27th standalone consumer `RecoverWallet` reads caller-owned recovery/password
files and prints only public testnet addresses. `Tests.Recovery` creates synthetic
material at runtime in a temporary directory; generated-entropy tests compare
public identities and verify signatures without reading random secrets into Lean.
The adapter wipes owned buffers and pointer arrays on all paths, including native
checksum failure after a partial output. rc.8 wipes native BIP39 conversion
temporaries; no complete process-memory erasure guarantee is claimed. Existing
OS/swap/crash and application-file limitations still apply.

A supplied extended key is assumed to be account-level; its derivation depth is
not encoded in `ExtendedPublicKey`. Address convenience methods do not prove wallet
ownership, stake registration or chain availability. Native storage encryption
uses the supplied storage password. `Wallet.fromEntropyWithPassphrase` and
`Wallet.fromMnemonicFileWithPassphrase` accept a separate scoped 1–128-byte BIP39
derivation passphrase and return version-2 envelopes; the original factories retain
empty-passphrase version-1 behavior. Mnemonic support is intentionally English-only; other wordlists
are outside project scope. Extended-key generation beyond existing native
derivation and Byron workflows remain in scope.

## Standalone script evaluation

| Native boundary | Lean API | Evidence and limits |
| --- | --- | --- |
| `cardano_script_evaluate` | `StandaloneEvaluation.evaluate` | Explicit Plutus V1–V4 language, protocol major, matching cost model, ordered encoded data arguments and Int64 CPU/memory limits; no implicit defaults or transaction context |
| `cardano_script_evaluation_get_status/get_spent` | `StandaloneEvaluation.Result` | Native success, failure and budget exhaustion remain separate from host errors; spent units are copied before reference release |
| `cardano_script_evaluation_to_cbor` | `Result.encodedResult` | Successful result encoding or a separate encoding error; failed scripts have no encoded value |

The adapter owns and releases the model map, selected model, argument list and
elements, native result and encoded buffer. Native argument and result snapshots
are copied before release. Conformance uses public native unit, error and identity
program fixtures, bad protocol/model/budget cases and Valgrind ownership checks.
The evaluator does not apply transaction script context or enforce the ledger's
V3/V4 unit-result condition. Successful FFI execution is not a proof of native
correctness or ledger acceptance.
