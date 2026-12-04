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

# Implementation plan

## Direction

Grow the binding through complete workflows, using the pinned cardano-c release
for ledger serialization and cryptography. Public values are immutable Lean
snapshots; native effects use `EIO Error`. Pure validation uses `Except Error`.
Proofs describe the Lean model and do not certify the native implementation or
ledger acceptance. Keep examples in one file with named steps and one error
boundary. Preserve Apache-2.0 notices and section separators throughout.

## Completion requirement

The binding must expose all transaction-relevant APIs needed to construct any
valid transaction in the ledger eras and protocol versions covered by the pinned
cardano-c baseline, with capability parity against the other Cometa bindings.
Payment examples are incremental milestones, not the final scope. New upstream
era features require an explicit baseline update and coverage audit; being
serializable does not imply a feature is activated on preprod or mainnet.

Provide both a complete typed assembly API and convenient planning/balancing APIs.
A high-level builder must not restrict callers to its predefined recipes. Every
body field, witness kind, certificate, governance action, supported script language,
and contextual/subtransaction feature must be constructible and inspectable.
Opaque CBOR pass-through alone does not count as typed construction coverage.

[API coverage and extension contracts](api-coverage.md) is the mandatory scope
checklist. Track native adapters, custom Lean implementations, and proof coverage
separately. Each implementation PR must update its affected coverage rows and
record the relevant native exports, public APIs, and tests before claiming parity.

## Completed milestone: inspect a serialized transaction offline

This milestone is the execution scope of the transaction-inspection PR. It supplies
the transaction representation needed by later signing and provider workflows,
without requiring credentials, funding, or a network connection.

1. **Audit and representation.** Inspect the pinned native transaction reader,
   body/hash accessors, input/output collections, and CBOR cache semantics. Check
   Lean 4.36 generated C layouts before implementing the new FFI. Specify ownership
   for every acquired native object and borrowed byte buffer.
2. **Checked bytes and identifiers.** Add strict hexadecimal decoding and lowercase
   encoding, plus a 32-byte transaction identifier with checked constructors and a
   length invariant. Reject odd-length strings and non-hex characters without
   echoing input. Keep output references distinct from whole transactions.
3. **Native transaction snapshot.** Parse exactly one transaction, rejecting trailing
   bytes. Copy its body identifier, fee, declared script-validity flag, spending
   inputs, and ordinary output summaries into Lean; release all native references
   on success and failure. Preserve the original full transaction bytes exactly.
   Output summaries include address, lovelace, and complete output CBOR so assets,
   datum, and reference scripts are retained without pretending they were decoded.
4. **Public API.** Expose `Transaction.ofCbor`, `ofHex`, `toCbor`, `toHex`, and pure
   observations. Document that parsing is structural, input order is the native
   reader's sorted order, summaries exclude collateral returns, and the script-validity
   flag is declared data rather than a validation result. Do not expose mutable
   handles or public constructors that bypass parsing.
5. **Complete example and docs.** Add a single-file CLI that reads a CBOR-hex file,
   parses it, and prints its ID, fee, inputs, and ordinary output summaries. Use
   named read/inspect/report steps. Include a public synthetic fixture and a
   runnable README command; make explicit that the example does not submit.
6. **Regression and ownership checks.** Exercise historical, mempool, and block framing, native body
   hashing against independent BLAKE2b-256 vectors, noncanonical body preservation,
   malformed/truncated/trailing input, identifiers, output summaries, and repeated
   success/error paths. Check constructor privacy and the identifier invariant.
   Audit generated C; run native tests, interpreter checks, kernel checking,
   formatting, source/license checks, packaging tests, Valgrind, docs, and the clean
   downstream consumer. Add the example to CI and check the actual PR run.
7. **Delivery.** Update this plan with results and limitations, commit using the
   repository-local signing identity, verify the signature, push, and open a PR.
   Do not bump the release version, create a tag, or publish a release implicitly.

Acceptance: a fresh consumer can parse the fixture, reproduce its exact bytes,
inspect the expected identifier/fee/input/output data, and receive structured
errors for rejected input. Local and CI memory checks must report no invalid
accesses or definitely lost native allocations. No live-network claim is made.

## Execution record

The inspection milestone is implemented: strict hex conversion, proof-bearing
transaction IDs, immutable transaction snapshots, spending input references, and
ordinary output summaries are exported through `Cometa`. The single-file example
and its synthetic fixture run without a wallet or provider.

Local Linux x86_64 validation covers the native and malformed-input suites,
interpreter execution, private constructor boundaries, kernel checking of model
laws and identifier length, all 17 packaging regression tests, source/license and
format checks, API docs, and both examples in a fresh downstream package. Valgrind
reports zero errors and zero definitely/indirectly lost bytes; Lean runtime
allocations remain at exit. CI repeats these checks and tests the actual release
source archive. There has been no preprod run, wallet access, signing, submission,
version bump, or release publication in this milestone.

## Output-construction slice

Added proof-bearing fixed-size hashes and asset names, arbitrary-precision signed
values, separate checked output/mint encodings, complete typed native-script
construction, Plutus V1–V4 program wrappers, all Plutus data constructors, and
map/legacy output construction with datum/reference-script support.

`Value.quantity_add` and `Value.checkOutput_sound` establish model/validator laws.
`Output.checkNativeEncoding` exercises the concrete C output codec and returns a
checked equality for that observed result. `BuildOutput.lean` is a complete
single-file example using that operation. Native datum/script hashes are checked
against independent vectors; the coverage document maps each implemented family
to its native/schema boundary and records open APIs and quantity-range limits.

Semantic decoding of values, scripts, Plutus data and complete outputs is now
implemented. `EncodedOutput` and imported scripts/datums retain exact original
bytes alongside their semantic views. Native readers and getters provide those
views; Lean validates copied fields. Duplicate output fields are rejected before
native parsing, while native policy-map coalescing is preserved. Native alternative 6 (require guard) is included with typed
key/script credentials; the initial 0–5 inventory was incomplete. VM operations,
complete transaction assembly, and the extension adapters below remain open.

Local Linux x86_64 checks pass: native/encoding tests, interpreter and constructor
checks, kernel checking, packaging regressions, formatting/licenses, API docs,
and all three examples in a clean consumer. Valgrind reports zero errors and
zero definitely/indirectly lost bytes, with Lean runtime allocations remaining.
CI repeats the checks and runs the consumer from the release source archive.
No wallet, live-network, transaction submission or release operation is included.

## Native binding rework

Production component construction, parsing and serialization now delegate to
cardano-c. The Lean CBOR encoder and decoder have been removed. Credential, value,
mint, Plutus-data, script and output codecs use audited native constructors,
readers, getters and writers through explicit `EIO` boundaries. Encoded objects
cache native-produced bytes for pure inspection. A small legacy-output adapter
uses the native CBOR writer because the high-level output writer emits maps only.

Pure Lean code retains semantic models, arithmetic, bounds and result validators.
These are specifications and checked invariants, not replacement native codecs.
Tests record native acceptance/normalization differences, including oversized
Plutus leaves and duplicate policy-map coalescing, without claiming ledger validity.

## Native core-body assembly slice

Added native output-reference/input-set/UTxO codecs, complete resolved-output
snapshots, checked input uniqueness, and an explicit disjointness checker with
soundness evidence over native observations. The core body API binds native
constructors, setters, getters and hashing for inputs/outputs/fees, validity,
mint, commitments, collateral, guards, network, reference inputs and treasury
fields. `Transaction.ofBody` constructs an empty native witness set and assembles
an unsigned transaction while preserving the exact imported body cache.

The new single-file `BuildTransaction` example reads a supplied UTxO, creates a
payment and explicit change, and prints unsigned CBOR. It is not a balancing,
wallet, signing or submission implementation. Tests cover combined fields,
independent body/hash vectors, absent/empty distinctions, native normalization,
truncation/error paths, constructor privacy and native ownership. The clean
consumer and source-archive consumer now run all four examples.

Remaining typed body families are certificates, updates, voting,
proposals and contextual/subtransaction/account fields. They are retained in
imported bytes but block `toConfig` reconstruction. Empty guards also block
reconstruction because the pinned native writer omits them. Witness
assembly and extension adapters remain required; this slice is not full parity.

## Native reward-withdrawal slice

Added native key/script reward-account construction and inspection, checked
withdrawal-map construction/import, and typed transaction-body field 5. Reward
bytes must retain their exact identity instead of relying on native normalization;
map keys receive the same preflight validation before native parsing. Duplicate
accounts are rejected with a proof-bearing snapshot. Zero amounts, maximum
unsigned amounts, and absent versus empty body fields are preserved.

`WithdrawRewards.lean` is a complete offline assembly example with a supplied
UTxO, reward amount, fee and validity slot. It preserves input assets and creates
an output for the combined value less the fee. Tests cover native getters, malformed
and duplicate keys, nonminimal imports, exact body assembly, independent body/hash
vectors, and repeated success/error ownership. The consumer now runs five examples.
Local Linux x86_64 tests, interpreter/privacy checks, kernel checking, formatting,
licenses, packaging regressions, API docs and all five clean-consumer examples
pass. Valgrind reports zero errors and no definitely or indirectly lost bytes.
The consumer used the checksum-verified offline native archive.

Certificates, governance, updates, contextual fields, witnesses,
and the extension adapters remain required. Rewards querying and authorization
are not implemented by this slice.

## Native metadata and auxiliary-data slice

Added all five native metadata forms, checked UInt64 label maps, metadata/native
script/Plutus V1–V4 auxiliary fields, exact native hashing and transaction attachment.
`Transaction.withAuxiliaryData` checks the body commitment and verifies the native
result's body ID and exact payload. `checkCommitment_sound` proves equality between
a supplied commitment and the observed hash; it does not certify native hashing.
The single-file `BuildMetadataTransaction` example runs in clean source and archive
consumers alongside the previous five examples.

Construction uses native codecs throughout. Metadata checks include the ledger
integer range, 64-byte binary/UTF-8 text leaves, strict UTF-8, NUL preservation and
unique top-level labels. Tests cover all variants together, independent CBOR/hash
vectors, empty/absent fields, native historical formats, original-cache retention,
wrong commitments and repeated success/error ownership.

Local Linux x86_64 native tests, interpreter/privacy checks, kernel checking,
format/license checks, 17 packaging regressions, docs and six clean-consumer
examples pass. Valgrind reports zero errors and no definitely/indirectly lost
bytes. Consumer setup uses the checksum-verified offline native archive.

Typed historical auxiliary encoding selection and the native parser's rejection
of indefinite two-element historical arrays remain recorded gaps. Witnesses,
advanced body fields, protocol parameters and extension adapters are still required.
No balancing, signing, script evaluation or live submission is added by this slice.

## Native external key-witness slice

Added native verification-key witness constructors/codecs/getters, native key hashes
and Ed25519 verification, plus checked key-witness collections with explicit tagging.
`Transaction.addKeyWitnesses` verifies both collections, rejects conflicts and calls
`cardano_transaction_apply_vkey_witnesses`. The actual native result must preserve
body/auxiliary bytes, other native-serialized witness fields, declared validity and
the exact union of requested key/signature identities. `checkMerge_sound` proves
that last observed-result relation, not universal native merging or cryptography.

The file-based `AttachKeyWitnesses` example accepts public CBOR files and needs no
wallet. Its fixtures contain only public keys/signatures generated independently
from published native test vectors. Tests cover invalid signatures, signatures over
nonminimal bodies, all existing witness-field kinds together, tag controls, malformed
child cleanup, repeated native merging and constructor privacy. The clean/package
consumers now run seven complete examples.

Validation on Linux x86_64 passed native integration tests, interpreter privacy
checks, kernel checks for both new modules, all seven clean-source consumer
examples, 17 packaging tests, source/format/workflow checks and Valgrind with
zero errors. No live-network or additional-platform validation is claimed.

This completes the external key-witness attachment workflow, not wallet signing or
full witness parity. Typed bootstrap/script/data/redeemer assembly, signer callbacks,
secret lifecycle handling and completeness/authorization checks remain required.

## Native script-witness slice

Added `Transaction.scriptWitnesses/addScriptWitnesses` for typed native scripts and
Plutus V1–V4 programs through native witness-set operations. Checked snapshots reject
duplicate hashes, expose field presence/tagging and retain native script envelopes.
Attachment rejects duplicate requests, filters already-present hashes, retains
existing tags and initializes new sets explicitly. It checks the serialized result's
body/auxiliary bytes, other native-serialized witness fields, declared validity,
body ID, original script encodings, tags and exact observed hash union.

The pure `checkMerge_sound` and `hashes_unique` theorems describe checked snapshots;
they do not establish native hashing correctness, collision resistance, script
execution or ledger validity. `AttachScriptWitnesses` is a complete file-based
workflow using public synthetic fixtures. Bootstrap witnesses, datum/redeemer
assembly and script-data commitments remain open, along with the other scope below.

## Complete witness assembly delivery group

Implemented bootstrap witnesses/sets, datum sets, all seven redeemer purposes and
execution budgets, native cost-model maps/selection, complete witness construction,
all-family checked merging, native script-data hashes and commitment-checked
transaction assembly/replacement. Exact native body extraction and canonical
redeemer-position lookup support inspection. Existing signature verification is
extended to public bootstrap signatures. Two complete file workflows exercise
Plutus assembly and external bootstrap attachment.

The merge validator proves membership preservation and absence of extra observed
members across every witness family. Collection uniqueness and commitment equality
are kernel-checked properties of the actual snapshots. Native codecs, cryptography,
script execution, authority and ledger acceptance are not asserted as axioms.

Validation on Linux x86_64 passed the native integration suite, interpreter and
constructor-privacy checks, kernel checking of all new modules, all ten clean-source
consumer examples, 17 packaging tests, source/format/workflow checks and Valgrind
with zero errors and no definite leaks. Live networks and other platforms are not
claimed. Documentation and packaged-consumer checks are repeated by CI.

## Registration, delegation and governance voting delivery

Added seventeen typed certificate alternatives together with anchors, all DRep
targets, all voter/vote kinds, checked voting maps, certificate collections, body
keys 4/19, native certificate/voter purpose indices and a complete offline
registration/delegation/voting example. Imported pool-registration and MIR remain
opaque, without claiming typed parity. The example accounts for an explicitly
supplied deposit and fee; protocol-state validation and balancing remain open.

This bounds the first ledger-component PR around a usable certificate/voting
workflow. Pool registration brings its own pool/relay/owner/BLS dependency graph;
proposals bring the protocol-update/constitution/action graph; contextual bodies
bring subtransaction and balance-interval dependencies. Those are substantial
follow-on bundles, not individual-type PRs. All remain in delivery group 1 below.
The eleventh consumer workflow, all-variant vectors, malformed-child ownership
regressions, native purpose-order checks and pure uniqueness/privacy checks are
included in this PR.

## Pool registration and MIR delivery

Completed the remaining two native certificate variants in one bundle: typed pool
parameters, all three relay alternatives and IP widths, unique owners, metadata,
checked margins, optional public BLS material, both MIR forms and unique reward
maps. Pool/MIR imports now expose typed views through the existing certificate
API. The complete registration example constructs legacy or extended certificates
with an explicit deposit and fee, bringing consumer coverage to twelve workflows.

Native parameter groups retain their embedded-sequence representation. Imported
null-BLS and nonminimal encodings are exact; reconstruction may normalize them.
BLS handling checks lengths only, and the pinned MIR codec supports unsigned
amounts only. These limits remain explicit in the coverage matrix. The first
ledger-component group still includes proposals/actions/constitutions, protocol
parameters/updates, contextual body families and explicit frame selection; this
bundle does not claim full transaction parity.

## Remaining implementation sequence

Delivery is grouped by complete capabilities, not one PR per type or C function.
Keep related types, constructors, inspection, validation, examples and coverage in
one reviewable PR. Split a group only for a concrete dependency or reviewability
reason; do not create a new PR merely because another bound type is introduced.
The following are delivery groups, not a promise that arbitrary scope can bypass
validation or fit a fixed line count.

1. **Complete ledger components and body assembly.** Bind the remaining body
   fields, all certificates and governance variants, protocol parameters/updates,
   staking/pool/BLS data, contextual/subtransaction families, guards/deposits and
   account-balance requirements. Include native canonical purpose-index mappings
   for those objects and explicit frame/encoding selection. Preserve era/context
   distinctions and complete typed construction independently of balancing.
2. **Extension contracts and native execution services.** Deliver provider,
   evaluator, coin-selector and signer contracts together with audited concrete
   native adapters. Cover C largest-first/random-improve selectors, top-level and
   subtransaction evaluators, provider-backed evaluation and the supported native
   provider adapter. Test custom Lean callbacks, cleanup and errors. Add proved
   validators for actual returned snapshots and shared native/custom conformance.
3. **Wallets and signing workflows.** Encrypted-wallet interoperability, derivation,
   all supported signing paths, external/hardware signer injection, scoped secret
   cleanup and complete signed examples. Include public vectors, wrong-password
   paths, preservation and authority/required-signer checks where context permits.
4. **Balancing and full transaction workflows.** Combine fee/minimum-ada and
   execution/reference-script calculations, deposits/refunds, mint/withdrawal
   accounting, coin/asset conservation, change, collateral, witness estimation,
   evaluation/budget/commitment updates and bounded convergence. Cover script,
   governance and contextual workflows through injected services and signers.
5. **Provider completeness and live conformance.** Complete Blockfrost, Koios,
   Kupmios, Hydra and supported native-provider capabilities together with
   pagination, absence, errors, timeouts and unsupported-operation handling. Run
   preprod and a preprod-backed Hydra deployment where supported; use ledger
   fixtures for capabilities not activated there. Compare other bindings and the
   pinned native baseline across serialization, hashes, fees and evaluation.
6. **Parity and release readiness.** Close every required coverage row, verify
   native/custom proof and conformance evidence, complete user workflows, audit
   platforms and publish accurate feature/version coverage. No partial milestone
   is advertised as full transaction parity.
