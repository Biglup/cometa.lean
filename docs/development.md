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

# Development

## Build and test

Use Lean **4.36.0**, Python **3.12+**, and a C11 compiler. Validated platforms are Linux x86_64 and Linux arm64 (OrbStack on the Mac),
with glibc 2.33 or newer. Native archive pins are also available for macOS;
availability is not a tested-platform claim.
Windows packaging has not been implemented.

```sh
lake build cometaTests inspectAddress inspectTransaction buildOutput buildTransaction withdrawRewards buildMetadataTransaction attachKeyWitnesses attachScriptWitnesses buildPlutusTransaction attachBootstrapWitnesses buildGovernanceTransaction buildPoolRegistration buildProposalTransaction inspectTransactionCosts buildContextualTransaction selectTransactionInputs evaluateTransaction resolveTransactionContext inspectTransactionBalance prepareRedeemers balancePayment inspectBatchCosts buildScriptPayment signTransaction connectedPayment nativeWorkflow recoverWallet hostedTests
lake test
lake lean Tests/Invariants.lean
lake env leanchecker Cometa.Recovery
lake env leanchecker Cometa.Address
lake env leanchecker Cometa.AddressConstruction
lake env leanchecker Cometa.IpText
lake env leanchecker Cometa.ScriptParameters
lake env leanchecker Cometa.NativeEncoding
lake env leanchecker Cometa.Plan
lake env leanchecker Cometa.TransactionId
lake env leanchecker Cometa.Value
lake env leanchecker Cometa.Output
lake env leanchecker Cometa.InputSet
lake env leanchecker Cometa.Withdrawals
lake env leanchecker Cometa.Metadata
lake env leanchecker Cometa.AuxiliaryData
lake env leanchecker Cometa.VKeyWitness
lake env leanchecker Cometa.VKeyWitnessSet
lake env leanchecker Cometa.ScriptWitnesses
lake env leanchecker Cometa.BootstrapWitness
lake env leanchecker Cometa.BootstrapWitnessSet
lake env leanchecker Cometa.DatumSet
lake env leanchecker Cometa.Redeemer
lake env leanchecker Cometa.Redeemers
lake env leanchecker Cometa.CostModels
lake env leanchecker Cometa.WitnessSet
lake env leanchecker Cometa.Governance
lake env leanchecker Cometa.Certificate
lake env leanchecker Cometa.Voting
lake env leanchecker Cometa.UnitInterval
lake env leanchecker Cometa.Relay
lake env leanchecker Cometa.Pool
lake env leanchecker Cometa.Mir
lake env leanchecker Cometa.Protocol
lake env leanchecker Cometa.Proposal
lake env leanchecker Cometa.ProtocolParameters
lake env leanchecker Cometa.DirectDeposits
lake env leanchecker Cometa.Context
lake env leanchecker Cometa.SubTransactionBody
lake env leanchecker Cometa.SubTransaction
lake env leanchecker Cometa.Workflow
lake env leanchecker Cometa.NativeProvider
lake env leanchecker Cometa.Blockfrost
lake env leanchecker Cometa.Provider
lake env leanchecker Cometa.Evaluation
lake env leanchecker Cometa.StandaloneEvaluation
lake env leanchecker Cometa.CoinSelection
lake env leanchecker Cometa.Accounting
lake env leanchecker Cometa.Hash
lake env leanchecker Cometa.Secret
lake env leanchecker Cometa.Wallet
lake env leanchecker Cometa.Signing
lake env leanchecker Cometa.MessageSigning
lake env leanchecker Cometa.Signers
lake env leanchecker Cometa.TransactionIndex
lake env leanchecker Cometa.RedeemerPreparation
lake env leanchecker Cometa.Balancing
lake env leanchecker Cometa.Building
lake env leanchecker Cometa.BatchFee
lake env leanchecker Cometa.Fee
lake exe inspectTransaction Examples/transaction.cbor.hex
python3 scripts/check-source.py
python3 -m unittest discover -s Tests/Packaging -v
python3 scripts/check-consumer.py
clang-format-18 --dry-run --Werror cbits/cometa_lean.c cbits/cometa_components.h cbits/cometa_primitives.h cbits/cometa_recovery.h cbits/cometa_transaction_build.h cbits/cometa_withdrawals.h cbits/cometa_auxiliary.h cbits/cometa_key_witnesses.h cbits/cometa_script_witnesses.h cbits/cometa_witness_assembly.h cbits/cometa_governance.h cbits/cometa_pool.h cbits/cometa_protocol.h cbits/cometa_proposals.h cbits/cometa_coin_selection.h cbits/cometa_evaluation.h cbits/cometa_standalone_evaluation.h cbits/cometa_provider.h cbits/cometa_accounting.h cbits/cometa_redeemer_preparation.h cbits/cometa_balancing.h cbits/cometa_context.h cbits/cometa_subtransaction.h cbits/cometa_parameters.h cbits/cometa_fees.h cbits/cometa_wallet.h cbits/cometa_message_signing.h cbits/cometa_provider_factory.h cbits/cometa_provider_plugin.h providers/*.h providers/*.c providers/*.inc
```

Lake runs native preparation before compiling the adapter. It downloads cardano-c
**2.0.0-rc.9**, verifies the archive SHA256, and checks the cached library and headers
on later builds. Concurrent builds serialize installation through a package-local
lock; a failed download or verification leaves the previous installation intact.

For offline builds, set `COMETA_NATIVE_ARCHIVE=/path/to/platform-archive.tar.gz`.
The same checksum verification applies. `lake clean` is safe: the next build
prepares missing native files automatically. No native files or toolchain binaries
belong in Git. The Python setup command remains available for explicit preparation.

The consumer check copies source into a fresh directory, excluding all caches.
Pass `--archive .release/cometa-VERSION.tar.gz` to test an actual release archive.
It never runs native setup itself; successful compilation must establish that
Lake resolved the native build dependency.

Run executables with `lake exe` (or `lake env`), which supplies the shared-library
search paths. The adapter links cardano-c directly; consumers load that dependency
at runtime rather than relinking it against Lean's older Linux glibc sysroot.
Use `lake lean Tests/Invariants.lean` for interpreter checks; bare `lake env lean`
does not load Lake's per-file native dependency setup.
Standalone deployment must bundle the shared libraries and configure their loader
paths; the build directory is not a portable binary distribution.

On Linux, check repeated native success/error paths with:

```sh
lake env valgrind --leak-check=full --errors-for-leak-kinds=definite \
  --error-exitcode=99 .lake/build/bin/cometaTests
```

Lean's runtime may retain process/thread allocations at exit. Inspect the report;
do not equate runtime allocations with proven native leaks or suppress errors broadly.

## API documentation

Public contracts live beside the code in Lean doc comments. Build the reference
with the separately pinned doc-gen4 project so consumers do not depend on it:

```sh
python3 scripts/build-docs.py
python3 -m http.server --directory docbuild/.lake/build/doc 8000
```

The helper generates local source links, then rewrites Cometa source anchors to
the public repository at the current commit. It never asks Git for remote URLs
or edits the user's Git configuration. Release
packaging rejects credential patterns and local source links. Only committed code
has valid GitHub source links; no hosted documentation deployment is claimed.

## Native boundary and provenance

Native release revision: `089c543a0d1389ced29549d29db4aa328d822e4d` (cardano-c v2.0.0-rc.9).
The original adapter audit baseline is `a6f659d780f17b60ebafa170af919cca8173df09`
(v2.0.0-rc.7); source notes below record that audit and require review for changed APIs.
The first adapter audits `lib/src/address/address.c` and
`lib/include/cardano/address/address.h` at that revision. The `from_*` functions
transfer an address reference; `get_bytes` and `get_string` borrow buffers. The
adapter copies both buffers and unrefs the address before returning, including
cleanup of any non-null address on errors. No native pointer is stored in Lean.

Lean 4.36 removes the world argument from these compiled extern signatures.
`BaseIO String` returns the string directly; `EIO UInt32 (ByteArray × String)`
returns an IO-result object with either a boxed error code or an owned pair.
Check generated declarations in `.lake/build/ir/Cometa/Internal/Address.c` after
any toolchain change. `@&` parameters remain borrowed, not consumed by the adapter.

The test address strings are CIP-19 vectors, also used in cardano-c's Apache-2.0
address tests and Cometa.hs `test/Fixtures/Address.hs`. The native snapshot above
fixes their provenance. They are public test addresses, not funded-wallet material.

### Transaction snapshot audit

The transaction adapter audits `lib/src/transaction/transaction.c`,
`lib/src/transaction_body/{transaction_body,transaction_input,transaction_input_set,
transaction_output,transaction_output_list,value}.c`, and
`lib/src/collections/array.c` at the same pinned revision. The parser caches the
original body bytes; `cardano_transaction_get_id` hashes that cache. Cometa never
clears it and retains the original full transaction bytes in Lean. Output CBOR
is separately reserialized and may normalize framing.

Body, collection, input/output, address/value, and hash getters acquire references.
Collection `get` calls use `cardano_array_get`, which also increments its element's
reference count. Each acquired reference is released on success and error paths.
Partially populated Lean arrays are decremented on failure. Native buffers are
copied before their owners are released. The input parser sorts by hash/index
and retains duplicates; the output list preserves order.

`RawTransaction` uses right-associated `Prod` values, with boxed UInt64/Bool fields
and owned arrays of products. The generated declarations and product projections
in `.lake/build/ir/Cometa/Transaction.c` confirm a borrowed byte-array argument,
no world argument, and an IO-result return. Numeric projections unbox UInt64;
no native scalar struct-layout assumptions are used at this boundary.

The native value parser reads an unsigned 64-bit coin into signed storage. The
adapter casts it back to uint64, matching the native writer, and tests the maximum
value to prevent sign extension/truncation errors. This is a representation bound,
not a ledger supply or output-validity claim.

`Tests/TransactionFixtures.lean` defines synthetic unsigned CBOR vectors. Their
expected transaction IDs were calculated independently with Python's
`hashlib.blake2b(bytes.fromhex(body), digest_size=32).hexdigest()`. The fixtures
exercise historical/mempool/block and indefinite framing, nonminimal body bytes,
and an asset, inline datum, and reference script. The example fixture has one
2 ADA output, a 170000 lovelace fee, and a nonexistent all-zero input. No wallet
secrets or live transaction data are needed. The suite also checks every proper
byte prefix of the basic transaction, trailing data, collection ordering,
collateral exclusion, 64-bit bounds, and repeated native allocation paths.

### Output construction and checked native results

`Cometa.Value` keeps signed intermediate quantities unbounded. Only output and
mint encodings impose their respective native bounds. Addition is modeled by a
finite sequence of signed entries; observations aggregate duplicates, and zero
aggregates disappear. This representation keeps the quantity law independent of
map normalization. Native constructors receive the checked quantities; native
map writers choose policy/name ordering. Lean contains no production CBOR codec.

The new audit covers `lib/src/assets/asset_name_map.c`,
`lib/src/plutus_data/plutus_data.c`, `lib/src/scripts/script.c`, the native-script
and Plutus V1–V4 implementations, and the existing output/value codecs. Native
script thresholds use `size_t`; the public UInt64 range matches the supported
64-bit platforms. Hash getters return owned references. Datum hashing consumes
exact original bytes after native parsing, including nonminimal encodings.
The pinned reader accepts oversized byte leaves; parsing is not ledger validation.

The three externs in `Cometa.Internal.Output` borrow a byte array and return
`EIO UInt32 ByteArray`. Generated C in the Script, PlutusData and Output modules
confirms a single borrowed argument, no world argument, and the standard IO-result
layout. Readers, writers, parsed data/scripts/outputs and hashes are unreferenced
on every return path. All returned bytes are copied into Lean ownership.

`Output.checkNativeEncoding` calls the actual output codec and compares its result
with the cached native construction encoding. Success returns a subtype carrying equality
for that observed result. The proof does not assert universal correctness of the
C codec, script execution, minimum ada, or ledger acceptance. Value bounds and the
payment-header property have separate model proofs. Provider/evaluator/selector
instances and their future validators remain tracked in `api-coverage.md`.

`Tests/OutputFixtures.lean` contains independent Python hashlib digests for typed
data and language-discriminated script bytes. Tests cover arbitrary signed
bignums, byte chunking, nontext asset names, aggregation, mint/output bounds,
legacy/map outputs, every native-script form, V1–V4 reference scripts, malformed
imports, every truncated prefix of a rich output, and repeated ownership paths.
The single-file `BuildOutput.lean` example is also compiled and run by the clean
consumer test, including from the release source archive.

## Design references

- [Lean 4.36 address types](https://github.com/leanprover/lean4/blob/v4.36.0/src/Std/Net/Addr.lean):
  namespaced `ofString` construction, ordinary structures, and borrowed FFI input.
  Cometa uses `ofString`/`ofBytes` and `toString`/`toBytes`. Unlike the standard IP
  parser's `Option`, native allocation and parse failures remain distinguishable
  structured errors in `EIO`; this adapter has not been given a pure specification.

- [Lean 4.36 IO implementation](https://github.com/leanprover/lean4/blob/v4.36.0/src/Init/System/IO.lean):
  `EIO` and `Except` compose expected failures without per-call transformer wrappers.
- [Lean 4.36 Lake FFI example](https://github.com/leanprover/lean4/blob/v4.36.0/tests/lake/examples/ffi/lib/lakefile.lean):
  declared native build targets and shared-library dependencies. This package uses
  Lake's Lean-aware shared linker and keeps the native library as a runtime dependency.
- [Lean FFI reference](https://lean-lang.org/doc/reference/latest/Run-Time-Code/Foreign-Function-Interface/):
  ownership and ABI constraints. The compiler pin and generated declarations take
  precedence over examples written for earlier Lean versions.
- [doc-gen4 v4.36.0](https://github.com/leanprover/doc-gen4/tree/v4.36.0):
  separate documentation project and version-matched generator.

The ordinary caller workflow is parse address, validate amount and destination,
construct a plan, inspect its payments. Proofs establish accounting and composition
laws for that model only. Wallets, signing, providers, balancing and connected delivery are implemented
in the later workflows documented below. The plan model alone proves none of
those native or network behaviors.

## Native component adapter audit

`Cometa.Internal.Component` transports copied fields, not CBOR syntax or native
handles. `cbits/cometa_components.h` is included once by the bridge translation
unit and tracked as a Lake build input. Families select the concrete credential,
value, multi-asset, Plutus-data, native-script, script, or output implementation.
Encoding calls native constructors and `*_to_cbor`; decoding calls native
`*_from_cbor` and getters. The legacy-output adapter uses the native CBOR writer
because the pinned high-level output writer only emits maps.

Generated C for Lean 4.36 confirms two arguments per entry point: unboxed UInt8
family and borrowed object, with the world erased. `Component.node` has four
owned object fields (bytes, extra bytes, decimal text, children) and two UInt64
scalar fields at offsets `4 * sizeof(void*)` and `4 * sizeof(void*) + 8`.
Decimal text transports arbitrary integers without narrowing; the adapter uses
native bigint conversion. Child lists are copied recursively. Constructors retain
child references; getters returning objects acquire references. Unref can leave a
non-null pointer when another owner retains it, so released locals are reset
before shared cleanup. Native buffers are copied before their owners are released.

The native output parser overwrites duplicate map fields without releasing the
previous reference. A small guard uses the native CBOR reader to reject duplicate
or missing fields before parsing; it does not decode the field payloads. Asset
snapshot validation rejects duplicate asset identities still present in native
getter results. Native policy-map coalescing remains observable and documented.
Plutus map snapshots use parallel key/value lists, preserving duplicate pairs.

The pinned `cardano_script_from_cbor` leaves its outer array ending unread. The
adapter consumes that ending before its complete-input check, allowing indefinite
envelopes while rejecting trailing items. Native-script payload caches remain
intact for hashing. Tests distinguish changes to the outer envelope from changes
to the hashed payload using an independent Python `hashlib.blake2b` vector.

Tests exercise all native variants, every truncated prefix across all seven
families, trailing bytes, repeated getter ownership, exact imported hashes, and
independent construction vectors. Native list construction chooses indefinite
nonempty Plutus lists; imported definite lists retain their original identity.
`Output.checkNativeEncoding` checks native round-trip stability only. It is not an
independent serializer comparison or a universal proof about the native codec.

## Input, UTxO and body assembly audit

The additional component families bind native input, input-set, UTxO and body
constructors/readers/writers/getters. `cbits/cometa_transaction_build.h` is a
tracked Lake source dependency included once after shared component helpers.
All returned native references are released, and reused locals are cleared after
unref. Borrowed scalar pointers from body getters are read while the body lives.
The unsigned-assembly entry point has generated C signature
`lean_object* cometa_lean_unsigned_transaction(lean_object*, uint8_t, lean_object*)`:
borrowed body/auxiliary bytes, unboxed validity flag, erased world and an owned EIO
result. Empty auxiliary bytes indicate absence.

The native body parser caches original CBOR. Assembly passes that object directly
to `cardano_transaction_new` without clearing its cache or rebuilding fields.
Tests compare complete transaction bytes for nonminimal bodies and bodies with
currently unmodeled fields, as well as independently computed BLAKE2b-256 IDs.
The tagged construction vector adds native input-set tag 258 to the existing
rich-output fixture; its digest is computed independently using Python hashlib.
The UTxO example uses a synthetic all-zero reference and the published CIP-19
address vector, with 5 ADA; it is not live wallet material.

The pinned C API represents required signers through key guards. The typed guard
list binds the shared native getter/setter directly, including script credentials.
Native guard serialization omits empty sets; the Lean constructor rejects an
explicit empty request instead of losing presence silently. Native body getters
for the remaining unmodeled field families set `hasAdditionalFields`, preventing a
partial `view` from being offered through `toConfig` for reconstruction.

Body parsing already rejects duplicate body keys. Nested output parsing can hit
the older duplicate-output-key overwrite issue documented above, so a preflight
uses native CBOR reader operations to apply the existing output-key guard to UTxO
outputs, ordinary body outputs and collateral returns. Field codecs remain native.

`InputSet.references_unique` describes the copied native result after validation.
`checkDisjoint_sound` concerns two observed input sets, not native algorithm
correctness or an era-specific spending/reference/collateral policy. No network,
minimum-fee, balancing, script-execution or signature guarantee is inferred.

## Reward-account and withdrawal audit

`cbits/cometa_withdrawals.h` is a tracked Lake build input included before the
body adapter. Component families 12 and 13 use the existing audited ABI; family 12
carries raw address bytes rather than CBOR. The pinned audit covers
`lib/src/address/{reward_address,address}.c`,
`lib/src/address/internals/reward_addr_pack.c`, and
`lib/src/common/withdrawal_map.c`. Reward constructors retain the credential;
credential and indexed map getters acquire references. All getter buffers are
copied and all references released, including partially populated error paths.

The pinned reward unpacker accepts payment headers and ignores bytes after the
credential. A narrow guard requires exactly 29 bytes, reward type 14/15, and
network 0/1 before parsing. Withdrawal map keys receive the same guard through
the native CBOR reader, including when nested in a body. Text parsing requires
the native lowercase display form, preventing accepted text from silently losing
trailing payload bytes. Uppercase Bech32 is rejected by this pinned native parser.
These are validation guards; all construction, serialization and field decoding
remain native. General `Address` parsing retains its existing native semantics.

Native map insertion and parsing retain duplicate accounts. The adapter uses
`get_key_value_at`, not key lookup, to preserve each observed amount before Lean
checks uniqueness. Both zero and all UInt64 bits are retained. The aggregate is
an unbounded Lean `Nat`; output construction separately checks native bounds.
Imported map bytes are cached in Lean, while a new body uses the native map writer
and can normalize them. An imported body retains its exact native cache for assembly.

`Tests/Withdrawals.lean` uses synthetic repeated-byte credential hashes and literal
CBOR vectors. Its body digest was independently computed using Python hashlib
BLAKE2b-256. The malformed Bech32 payload was generated once with the pinned native
Bech32 encoder from a 30-byte address; the account wrapper must reject it. The
example reuses the public CIP-19 reward address and synthetic UTxO fixture.
`Withdrawals.accounts_unique` describes only the checked native snapshot; it is
not a proof of native algorithm correctness, account rewards, or authorization.

## Metadata and auxiliary-data audit

`cbits/cometa_auxiliary.h` is tracked as a Lake input and included after shared
component helpers, before body assembly. Families 14–16 use the existing copied
Component ABI. The source audit covers `lib/src/auxiliary_data/{metadatum,
metadatum_map,metadatum_list,transaction_metadata,auxiliary_data}.c`, all four
auxiliary Plutus script-list implementations and `lib/src/transaction/transaction.c`
at the pinned revision. Constructors retain collection children; getters acquire
references. All references and intermediate Lean snapshots are released on error.

Metadata integers travel as decimal text to native bigint constructors. Metadata
text travels as byte buffers with explicit lengths, preserving embedded NULs;
Lean validates UTF-8 after copying. Indexed map getters preserve duplicate nested
pairs. Top-level metadata labels are checked for uniqueness separately. Native
readers accept broader values than ledger metadata, so Lean checks bounds on
import as well as construction. Production serialization remains entirely native.

The auxiliary writer uses tag 259 and preserves present empty fields. Imported
auxiliary data keeps its native CBOR cache; native hashing and transaction assembly
use that cache without rebuilding. The pinned parser accepts metadata-only maps,
definite historical pairs and one-element historical arrays; it rejects indefinite
two-element historical arrays. This last limitation is recorded for full encoding
parity rather than replaced with a Lean codec.

Generated Lean 4.36 C declares the unsigned constructor with borrowed body and
auxiliary byte arrays plus an unboxed Bool, and the new extraction entry point as
`lean_object* cometa_lean_transaction_auxiliary(lean_object*)`. Both return owned
EIO results with no world argument. Extraction copies native cached auxiliary
bytes and releases the transaction, payload, reader and writer references.

`Tests/Auxiliary.lean` contains literal scalar, nested and six-field auxiliary
vectors. Expected hashes were independently computed with Python
`hashlib.blake2b(bytes.fromhex(vector), digest_size=32)`. Tests include UInt64 labels,
integer endpoints, UTF-8 byte bounds/NULs, all Plutus versions, empty versus absent
fields, malformed/truncated/trailing data, commitment rejection and exact imported
body/payload assembly. Constructor privacy and the metadata uniqueness/commitment
checker laws are checked separately from runtime native conformance.

## Verification-key witness audit

`cbits/cometa_key_witnesses.h` is a tracked Lake source input included after body
and auxiliary helpers. Component families 17/18 bind `vkey_witness` and
`vkey_witness_set`. The pinned audit covers those implementations, `witness_set.c`,
`transaction.c` and native Ed25519 public-key/signature code. Constructors retain
key/signature objects; getters acquire references. Native buffers are copied, and
partial snapshots and references are released on each error path.

`Cometa.Internal.Witness` externs take two borrowed byte arrays (verification/merge)
or one borrowed array (extraction). Lean 4.36 erases the world argument; native
verification returns an owned EIO result containing a boxed Bool. No key material
other than public keys/signatures crosses these interfaces. Key hashing uses the
actual native BLAKE2b-224 public-key operation.

The native merge replaces signatures by public key. Lean rejects duplicates and
conflicting input signatures, verifies all supplied/existing signatures against the
exact body ID, and checks the actual returned contents with a proved union validator.
The C adapter delegates merging to `cardano_transaction_apply_vkey_witnesses`.
It snapshots native body/auxiliary encodings and all other witness fields before
and after merging. To serialize the latter, it temporarily detaches only key
witnesses from the call-local object, retaining and restoring an owned reference
even on serialization failure. It never clears body, datum or auxiliary caches.

The pinned key-set reader does not release a child returned by a failing witness
reader. Malformed indefinite endings can trigger this after allocation. A preflight
uses that same native witness reader and releases its out-pointer on every path;
all full-transaction adapters also invoke this guard. Native parsing/serialization
still performs every production codec operation. Valgrind tests include the nested
failure as well as repeated successful native merges.

`Tests/WitnessFixtures.lean` contains public-only data derived from the first two
vectors in pinned `lib/tests/crypto/ed25519_vectors.h`. Python `cryptography` Ed25519
signed independently computed `hashlib.blake2b(body, digest_size=32)` identifiers.
Only public keys, signatures, synthetic bodies and public-key digests were saved;
no seeds or production secrets are in the new files. The empty-message signature
also matches the published vector. `Examples/key-witnesses.cbor.hex` signs the
existing synthetic transaction fixture with both public test keys.

The suite checks exact nonminimal-body preservation, wrong-body failures, duplicate
and conflicting keys, both tag styles, historical/block frames and all remaining
witness kinds together. These are offline Linux x86_64 conformance tests. The Lean
length/uniqueness/merge-checker proofs describe checked values; signature correctness
and ledger authorization are not claimed as kernel-proved facts.

## Script-witness audit

`cbits/cometa_script_witnesses.h` is a tracked Lake input included after key-witness
helpers. The pinned native audit covers `witness_set/witness_set.c`, all five
`*_script_set.c` implementations, `scripts/script.c`, native/Plutus payload codecs,
and `transaction/transaction.c`. Script sets append without deduplication. Lean
rejects duplicate incoming/observed hashes and filters already-present hashes
before calling `cardano_witness_set_add_script`. A hash includes the language;
no collision-resistance theorem is asserted.

Set getters, element getters and wrapper constructors acquire references; all are
released after copied snapshots are built. The native append helper releases its
local set reference before appending, but the witness object retains that set;
the pinned unref only nulls a pointer when its last reference is released. New
collections are initialized explicitly for tagging. Existing tags remain intact.
No cache-clear call is used. Before mutation, body/auxiliary bytes and the native
serialization of all non-script witness fields are captured. The latter temporarily
detaches script collections on a call-local object, holds owned references, and
restores every field even on errors. After native serialization, a fresh parse is
checked against those snapshots; Lean additionally checks ID, hash union, existing
script envelopes, uniqueness and the resulting collection tags.

Generated Lean 4.36.0 C declares `transaction_scripts(lean_object*)` and
`transaction_apply_scripts(lean_object*, lean_object*, uint8_t)`. The two objects
are borrowed, the Bool is unboxed, and the erased world token is not passed to C.
The result is the existing `EIO UInt32` layout with copied Component/ByteArray
values. Every acquired C reference and recoverable failure path is released.

Tests cover all five families, exact hand-encoded transactions, nonminimal body
and native script encodings, duplicate requests/imports, all other witness kinds
and auxiliary data together, still-valid existing signatures, key attachment after
script attachment, historical/block frames, omitted empty fields, retained tag
choices, truncation, malformed collections and repeated ownership paths. The
file-based example is the eighth clean-source and release-consumer workflow.
Fixtures use only a public test-key hash and opaque synthetic Plutus bytes.

## Complete witness assembly audit

`cbits/cometa_witness_assembly.h` is tracked by Lake. Component families 19–25 bind
bootstrap witnesses/sets, datum sets, redeemers/lists, cost models and full witness
sets. The pinned source audit covers `witness_set/{bootstrap_witness,
bootstrap_witness_set,plutus_data_set,redeemer,redeemer_list,witness_set}.c`,
`common/ex_units.c`, `protocol_params/{cost_model,costmdls}.c`,
`transaction_builder/script_data_hash.c` and `transaction/transaction.c` at
`a6f659d780f17b60ebafa170af919cca8173df09`.

Getters/constructors acquire references; borrowed Lean bytes/lists/Component nodes
are used only during a call. Every copied child envelope is owned by Lean. Native
objects, cached buffers and partially allocated out-pointers are released on
recoverable paths. Bootstrap collections can replace signatures for the same
key/chain-code/attributes identity, so Lean rejects duplicates before construction
and validates imported observations. A native bootstrap reader can allocate before
rejecting an indefinite-array ending: child preflight delegates to that same native
reader and releases its out-pointer. The shared witness-map preflight also checks
unique supported field keys and cleans up native redeemer-list error results.
It is used for standalone sets and every full-transaction parse.

Cost values cross the boundary as range-checked decimal text, parsed with
`strtoimax`/errno/end-pointer checks and copied with `PRId64`. Cost-model map
preflight rejects repeated language IDs before native insertion could replace
parameters. Imported unknown IDs remain visible; hashing refuses them because
the pinned native language-view routine intentionally includes known languages
only. Parameters and executed-language selection remain caller responsibilities.

Datums and redeemers retain their native caches. New redeemer collections use
map encoding; imported legacy lists retain their original cache. The native hash
handles V1 byte-string language views, known later versions, datum-only and empty
script-data branches. Assembly reparses its output, checks body/auxiliary bytes,
complete native witness serialization and declared validity, then Lean checks the
actual script-data commitment again. Complete merge returns checked union evidence
for every family and rejects conflicts. It reconstructs container encodings and
can change commitments; `replaceWitnesses` rejects such changes to an existing body.

Generated Lean 4.36.0 declarations were checked: hash/extraction calls take borrowed
object pointers, assembly takes three pointers plus an unboxed UInt8 Bool, and
redeemer-index lookup takes a pointer, UInt8 tag and UInt64 purpose index. UInt64
results use `lean_box_uint64` inside the existing `EIO UInt32` result layout. World
tokens are erased. No native references or secrets escape these calls.

`Tests/WitnessAssembly.lean` covers all nine fields together, all seven purposes,
public bootstrap signatures, native canonical redeemer ordering, cost bounds and
language selection, independent commitment vectors, cached legacy/nonminimal data,
checked replacement, merge conflicts and membership validators, malformed nested
bootstrap cleanup, truncated standalone/full witnesses and repeated assembly.
The two new single-file workflows bring the clean and packaged consumer checks
to ten examples. They remain offline Linux x86_64 conformance evidence; synthetic
scripts/models are not evaluated and no live-network or other-platform claim is made.

## Certificate and voting adapter audit

`cbits/cometa_governance.h` is tracked by Lake and included before body helpers.
Families 26–30 use the existing copied Component ABI for anchors, DReps,
certificates/collections and voting maps. The pinned native audit covers
`common/{anchor,drep,governance_action_id}.c`, `certs/certificate.c`, the seventeen
bound certificate implementations and `certs/certificate_set.c`,
`voting_procedures/{voter,voting_procedure,voting_procedure_map,voting_procedures}.c`,
`transaction_body/transaction_body.c` and native transaction purpose-index functions
at revision `a6f659d780f17b60ebafa170af919cca8173df09`.

Constructors retain children, typed certificate getters acquire references, and
list/map getters return owned references. Temporary children and partially populated
out-pointers are released on all recoverable paths, with reused pointers reset.
Anchor URL getter sizes include a terminal NUL; that byte is excluded from the
copied Lean buffer. A native-reader preflight rejects embedded NULs and overlong
URLs before native import can silently truncate them. No URL is fetched.

A certificate child reader may allocate before rejecting its array ending, while
the generic certificate wrapper fails to release that child. Preflight calls the
concrete native child reader and always unreferences its output. Collection and
full-transaction paths share that guard. Full-transaction preflight now also invokes
the body-field guards instead of skipping the body. Voting preflight parses through
the native child readers and uses native map identity lookup to reject ambiguous
repeated voter/action pairs before key-based getters can hide a conflicting vote. It rejects per-voter empty maps that the native
parser would discard. All production codecs remain native.

The native certificate writer always emits tag 258 and preserves duplicates/order.
The Lean collection does not imply ledger uniqueness. Pool-registration and MIR
imports retain exact bytes and now expose typed views. Native body serialization can
normalize nested encodings on reconstruction; imported body assembly retains its
cache. Certificate lookup matches native serialized contents and returns the first
match. Voter purpose ordering is delegated to the native ledger-order routine and
explicitly tested against the different CBOR map ordering.

Generated Lean 4.36 C confirms `certificate_index(lean_object*, lean_object*)` and
`vote_index(lean_object*, uint8_t, lean_object*)`: byte arrays are borrowed, the voter
kind is unboxed, the world is erased, and UInt64 results use `lean_box_uint64` in an
owned EIO result. The existing Component ABI remains unchanged. The independent
body-hash vector uses Python `hashlib.blake2b(bytes.fromhex(body), digest_size=32)`.
The new tests remain offline conformance evidence, with constructor privacy and the
voting uniqueness theorem checked separately from native execution.

## Pool and MIR adapter audit

`cbits/cometa_pool.h` is a tracked Lake input, included after reward helpers and
before governance certificate wrappers. Component families 31–38 retain the same
Lean 4.36 ABI: unboxed UInt8 family, borrowed Component/ByteArray, erased world,
and owned EIO result. Generated `Cometa/Internal/Component.c` was checked again.
The positional snapshot helper is shared with the certificate adapter; no native
pointer crosses into Lean.

The pinned source audit covers `pool_params/{pool_params,pool_owners,pool_metadata,
bls_key,relay,relays,single_host_addr_relay,single_host_name_relay,
multi_host_name_relay,ipv4,ipv6}.c`, `common/unit_interval.c`, and
`certs/{pool_registration_cert,mir_cert,mir_to_pot_cert,mir_to_stake_creds_cert}.c`
at revision `a6f659d780f17b60ebafa170af919cca8173df09`. Constructors/setters retain
children; object/list/indexed-map getters acquire references. Scalar port pointers
are borrowed while the relay lives. Copied buffers outlive released native owners,
and reused locals are reset after unref on shared cleanup paths.

Pool metadata URL-size getters exclude the NUL terminator, while relay DNS-size
getters include it. The adapter follows each contract separately. Native-reader
preflights reject embedded NULs before parser truncation and apply the existing
reward-address guard inside parameter groups and pool certificates. Relay wrapper
and collection parsers can hide a child allocated before a malformed ending;
preflight invokes each concrete native relay reader and releases its output on
success or failure. The body/full-transaction certificate guard invokes the pool
group guard before native parent parsing. Field codecs and writers remain native.

Pool parameters are an embedded CBOR sequence, not one array item. The native
reader/writer and complete-input check handle that sequence directly. Explicit
null BLS slots are retained in imported Lean bytes; native reconstruction omits
them. Certificate/body imports retain their outer exact bytes. The native rational
constructor permits zero denominators and values above one; Lean's `UnitInterval`
rejects those and supplies kernel-checked bounds for accepted values.

The original rc.7 MIR indexed getter returned each credential/UInt64 pair without
key-based lookup, so duplicates remained visible until Lean rejected them. The
rc.8 adapter instead reads signed adjustments through owned bigints; see below.
No parallel Lean codec is introduced. BLS fixtures
are synthetic public bytes: length checking is not cryptographic verification.
Tests exercise native malformed/truncated paths independently from pure invariants.

## Proposal and protocol adapter audit

`cometa_protocol.h` and `cometa_proposals.h` use copied Component snapshots; native
getter references are released inside each call. The rc.7 legacy update getter
returns a borrowed map; the adapter explicitly acquires its cleanup reference. The proposal-index FFI borrows
two ByteArrays and returns a boxed UInt64 through EIO. Small rational records,
all sparse update setters, all seven action constructors and proposal envelopes
use the pinned native constructors/writers. The protocol adapter forwards to the
existing cost-model codec rather than duplicating it.

Native parent readers can lose partially populated child references after bad
array endings. Preflight validates those shapes using native readers before
calling parent decoders. It also rejects duplicate sparse keys, invalid nonce
discriminators/widths and malformed nested anchors/reward accounts. Neutral nonce
construction skips the native zero-length buffer write. The tests include every
truncated prefix and malformed nested endings; run them under Valgrind as above.

## Full parameter and fee adapter audit

`cometa_parameters.h` builds native full parameters from immutable copied fields,
reads all getters, and drops every native reference before returning. Pointer
getters acquire references in the pinned implementation; the optional bootstrap
round pointer is borrowed and copied immediately. The signed max-value-size
setter is checked before conversion. Native zero-stride defaults are retained by
leaving that constructor field untouched; nonzero values use the native setter.

`cometa_fees.h` calls all eleven public fee/size functions. Native minimum-ADA
multiplication and redeemer summation are unchecked, so the adapter bounds those
operations before calling them. Fees themselves use native exact rational pricing
and checked overflow. The reference UTxO list retains its objects during native
calls, including the native implementation's acquire/unref/borrow getter pattern.
No native handles escape. Generated Lean C declarations were checked for a borrowed
Component argument and a UInt8 fee-family discriminator returning boxed EIO data.

Kernel checks concern Lean validators and snapshot invariants only. The conformance
suite and Valgrind check native arithmetic, ownership and error paths separately;
no correctness axiom for C is introduced.


## Contextual native audit

The contextual adapter binds all nineteen subtransaction body keys and top-level
keys 23–27 against the same rc.7 source pin. `cometa_context.h` owns map codecs;
`cometa_subtransaction.h` owns body, frame and collection adapters. These reuse
the internal copied `Component` ABI, so no new extern calling convention is added.
Both headers are explicit Lake build inputs and CI formatting targets.

Audited native indexed map getters retain keys and optional object values;
subtransaction body/witness/auxiliary getters and collection lookup likewise return
owned references. Interval scalar getters and reward-account byte buffers are
borrowed and copied before parent release. Native constructors/setters retain
children. Adapter cleanup releases partial results on errors, resetting pointers
after unref when parents still hold references. Full parent parsing is preceded by
native nested-reader checks; reward-map raw keys are validated before normalization.

Run `Tests.Context` through the full suite and Valgrind. Its literals and independent
hash cover the minimal sub-body/frame, all interval forms, optional guard datums,
deposits, combined nested bodies, commitments, duplicate IDs and malformed input.
`Tests/Invariants.lean` checks constructor and record-update privacy for all seven
new wrappers. The public synthetic fee UTxO differs from the existing example only
in its transaction ID; it is not an assertion that either input exists on a network.

The fifteenth consumer example builds an unsigned contextual deposit batch.
Acceptance of native codecs does not establish era activation, current balances,
funding, required-guard satisfaction or complete contextual transaction-building
parity. The legacy fee helpers reject contextual bodies; `Fee.batchQuote` resolves all levels.


## Coin-selector native and callback audit

`cbits/cometa_coin_selection.h` binds all four rc.7 selector factories plus
`cardano_coin_selector_new/select`. Native selector construction adopts the custom
`impl.context` reference without incrementing it. The adapter therefore initializes
one context reference, retains one Lean closure, and lets native destruction release
both; factory failure releases the unadopted context. No context escapes a synchronous
call. Each nested callback uses a distinct context. Native collection getters retain
objects; serialized buffers and all 56 protocol fields are copied before cleanup.
Partial native output lists are released on both native and callback errors.

Generated `Cometa/Internal/CoinSelection.c` declares the extern as UInt8, UInt64,
UInt8 and two borrowed Lean objects, with no world argument. Generated
`CoinSelector.throughNative` stores a boxed closure with two captured arguments and
two runtime arguments: the request snapshot and world token. The C callback uses
`lean_apply_2` with `lean_io_mk_world()`, not the direct-call convention. Structured
native errors follow the generated Error.native layout: tag 1, one String object
and UInt32 at sizeof(void*). Callback EIO errors are transferred unchanged.

Native largest-first uses signed aggregate quantities; random-improve doubles its
optimal target and accumulates quantities/minimum ADA without uniform overflow
checks. The public request preflight limits target/pool/hint sums to Int64, checks
unique references and matching preselection, and bounds minimum-ADA arithmetic by
an overestimate of change size and count. The remaining arithmetic stays in the
native algorithms. Pure result validation uses arbitrary-precision signed values.

Valgrind covers all factories, insufficient-fund failures, unsplittable changes,
stateful custom callbacks, returned errors, nested reentrancy and repeated teardown.
The kernel checks `checkModel_sound`, `checked_conserves`, and the checked result's
stored validity proofs. Privacy tests reject construction and record-update bypasses.
The executable example consumes two public synthetic UTxOs and uses explicit fee,
seed, change-size limit and price; it makes no network or wallet claim.


## Evaluator native and callback audit

`cbits/cometa_evaluation.h` is a tracked Lake input. It binds both native evaluator
factories, the custom evaluator constructor, and the provider adapter. The latter
uses a real evaluation-only `cardano_provider_impl_t`; it does not supply queries or
submission. The audited rc.7 sources are `transaction_builder/evaluation/
{native_tx_evaluator,tx_evaluator,provider_tx_evaluator}.c`, `providers/provider.c`
and `uplc/tx/script_context.c` at the existing immutable native revision.

Evaluator and provider constructors adopt implementation context references.
`from_provider` acquires a provider reference and drops it on factory failure.
The call owns the evaluator/provider until callback completion, then releases both;
contexts retain one Lean closure and release it at native teardown. Callback errors
are transferred unchanged before teardown. Native writer buffers, transaction/UTxO
snapshots and returned redeemers are copied, with partial outputs released on errors.

Generated `Cometa/Internal/Evaluation.c` declares UInt8 and two borrowed object
arguments, with no direct world argument. Generated `TxEvaluator.through` uses a
boxed closure of arity four with two captures, hence the bridge supplies snapshot
and world via `lean_apply_2`. The generated Error.native layout remains tag 1,
one object and UInt32 at sizeof(void*). Each nested call has a separate context;
no asynchronous callback, global registry or escaping handle is introduced.

The native evaluator executes all levels before returning one level's budgets.
It shares a hard 100-billion CPU / 100-million memory budget across the batch.
Absent language models fall back to native built-ins; the public native backend
requires explicit opt-in, otherwise conservatively checking all available Plutus
languages. The caller's aggregate cap checks only the returned level. Slot-to-time
multiplication/addition is unchecked in C; Lean bounds every top/sub validity slot
with natural arithmetic before execution. Input resolution covers every level's
spending/reference inputs; output authenticity remains the caller's responsibility.

`WitnessSet.withRedeemers` translates decoded script-language groups into the
native constructor's flat per-language field lists. It retains non-redeemer
identities and checks returned redeemer payloads. Native field codecs perform all
serialization. Applying budgets rejects signatures anywhere and verifies selected
and enclosing commitments with explicit language views. It can change IDs and
requires subsequent fee/balance/outcome/signature reconsideration.

`Tests.Evaluation` executes V1–V4, checks upstream V4 default/uniform-cost vectors,
failures, missing models, caps, slot overflow, input resolution, callback errors and
reentrancy, top/sub budget updates and whole-batch failure propagation. Program
literals come from pinned native AST constructors; see that test module's provenance.
Valgrind covers repeated success/failure teardown. The kernel checks the pure
`checkBudgets_sound` theorem and constructor/privacy guards separately. The
seventeenth clean-source/archive consumer runs with explicit synthetic V4 models.
All validation remains offline Linux x86_64; no live-network or other-platform
execution is claimed.


## Full provider interface audit

`cbits/cometa_provider.h` is an explicit Lake input and binds `cardano_provider_new`,
name/network-magic getters and all ten core operations. The existing immutable
rc.7 revision is `a6f659d780f17b60ebafa170af919cca8173df09`. Audited sources include
`providers/provider.c`, `assets/asset_id.c`, the shared protocol/UTxO codecs and
the previously audited evaluator callbacks. The installed Linux archive exports
the generic provider constructor only; the upstream Emscripten integration is not
a hosted-service factory available in this archive. External factory adoption and
long-lived builder scopes remain open, with no integer-to-pointer API introduced.

`provider_new` adopts the implementation context. Each operation owns one context
and one Lean closure until native unref; factory failure frees the unadopted
context. Asset policy/name getters acquire references and are unreferenced after
copying. Address/reward/hash/name bytes and network magic are copied before their
parents are released. Native object outputs, including partial error outputs, are
released through one cleanup path. Optional NFT/datum success uses a null native
output; failures are transferred as errors and never guessed to mean absence.

Generated `Cometa/Internal/Provider.c` declares UInt32 plus three borrowed Lean
objects with no direct world argument. Each generated callback closure has two
runtime arguments (snapshot and world), including captures for evaluation context;
the bridge uses `lean_apply_2`. `Error.unsupported` is appended after existing
constructors, and the generated native-error layout remains tag 1, one String and
UInt32 at sizeof(void*). The actual callback errors are transferred unchanged
before native destruction. Reentrant calls allocate independent contexts; no
asynchronous callback, cancellation hook, global registry or escaping native handle
is introduced. UTF-8 names are bounded to the native 255-byte field and reject NUL.

The shared pure `UTxOsValid/checkUTxOs` relation checks reference uniqueness and
address/asset/input association. A stored proof concerns those observations only.
Partial input resolution exposes missing references in request order. Datum lookup
checks the native hash of the exact retained encoding; submission checks reported
body ID after the effect, without retry. Parameters use the existing all-field
native adapter. Rewards preserve UInt64 bounds. Network magic is explicit metadata,
not an address-network assertion. Pagination/deadline behavior belongs to the
backend, and separate calls need not observe an atomic snapshot.

`Tests.Provider` covers every operation directly and through native callbacks,
UInt64 rewards/timeouts and UInt32 network-magic maxima, Unicode/name boundaries,
ADA and native assets (including empty, binary and 32-byte names), absence versus
unsupported/errors, partial/duplicate/extraneous resolution, wrong datum hashes,
wrong submission IDs, provider-driven native evaluation, reentrancy and repeated
teardown. Submission and confirmation are local test doubles only. Valgrind runs
these cases alongside the existing suite. The kernel checks validator soundness and
constructor/record-update privacy independently. `ResolveTransactionContext` is the
eighteenth clean-source and archive consumer. Validation remains offline Linux
x86_64; no live network or other-platform execution is claimed.

## Accounting and signer inspection audit

`cbits/cometa_accounting.h` binds nine native operations for implicit coin,
individual/batch imbalances, the native balance predicate, unique key hashes,
pool-state key hashes and pool owner requirements. Audited rc.7 sources are
`transaction_builder/balancing/{implicit_coin,transaction_balancing}.c`,
`transaction_builder/balancing/internals/unique_signers.c`, `transaction_body/value.c` and
`pool_params/pool_params.c` (including their multiasset and collection helpers).
Generated `Cometa/Internal/Accounting.c` declares UInt8 plus one borrowed object,
no world argument, and the standard `EIO UInt32` result layout. Parsed transactions,
subtransactions, parameters, UTxOs, pool arrays, value snapshots and owned hash
getters are released on every path; returned data is copied into Lean ownership.

Native implicit aggregation checks UInt64 overflow. Native signed value addition
and subtraction do not check overflow. Before any native imbalance operation,
Lean bounds each asset's aggregate absolute terms by INT64_MAX across every
selected level, counting deposits twice to cover the batch credit. This is
conservative and can reject representable cancelling results. Imbalance coin is
copied as signed decimal, unlike the unsigned ordinary-output transport. Native
pool-owner comparison normalizes margins with gcd and compares owners as sets;
BLS-only differences do not require owners at protocol 12. It does not inspect
subtransactions or enumerate script alternatives.

`Tests.Accounting` covers surplus/deficit/zero, mint/burn, cross-level funding,
withdrawals, certificate/proposal deposits, refunds, donations, direct deposits,
within-body and across-batch pool deduplication, missing/duplicate inputs,
collateral exclusion, Int64/UInt64 bounds, all collected credential categories,
protocol gating and owner exemptions, independent owner requirements, and repeated
success/error teardown. Kernel checks and private-constructor guards cover the
pure validators separately. The nineteenth clean-source/archive workflow is
`InspectTransactionBalance`. Validation is offline Linux x86_64; live networks
and other platforms have not been exercised.

## Draft index and deferred redeemer audit

The rc.7 audit covers `transaction/transaction.c`,
`transaction_builder/balancing/{input_to_redeemer_map,deferred_redeemer_list}.c`,
the ledger ordering helpers and redeemer setters. Native lookups borrow children
through retained transaction ownership; acquired hashes/entries are unreferenced.
`cbits/cometa_redeemer_preparation.h` is an explicit Lake dependency. It binds all
nine public draft lookups and the native association-map/deferred-list workflows.
Output matching compares signed coin, so Lean rejects a minimum or any ordinary
output coin above INT64_MAX. No parallel production codec or ordering engine is
introduced. Absence is distinguished from errors at the native error-code boundary.

Generated `Cometa/Internal/RedeemerPreparation.c` confirms UInt8 plus borrowed
Component (lookup), or UInt8 plus two borrowed objects (preparation), with no direct
world argument. The exported failure function constructs `Error.native`; it returns
the standard EIO result. Generated callback closures retain three captures and take
two remaining arguments (snapshot and world), matched by `lean_apply_2`.

The association map retains both keys and redeemers. The updater mutates the
retained redeemer; this bridge parses independent entries and serializes them after
updates. Deferred lists retain redeemers but do not own user contexts. The bridge
allocates a stable context array, retains closures, destroys the list before freeing
contexts, transfers original callback errors and releases partial native outputs.
Detached redeemers prevent partial native mutation from affecting the immutable
caller draft; every callback sees the same transaction. No callback is asynchronous
and no native handle escapes. The upstream callback contract forbids external
side effects and mutable captures; EIO is needed for native data constructors but
does not itself enforce that purity requirement.

`Tests.RedeemerPreparation` covers canonical/ledger ordering and absent fields,
UInt64 input indices, signed output guards, shifted/shared original spend pointers,
all seven deferred purposes, validator rejection, reentrant native calls, callback
errors after earlier updates, and repeated teardown. Kernel soundness/privacy
checks are separate from conformance tests. `PrepareRedeemers` is the twentieth
standalone workflow, tested from clean source and release archives. Checks remain
offline Linux x86_64; other platforms and live networks have not been exercised.

## Native non-Plutus balancing audit

`cbits/cometa_balancing.h` is an explicit Lake input. The rc.7 audit covers
`transaction_builder/balancing/transaction_balancing.c`, collateral/script-need
helpers, the existing implicit accounting, selector, signer and fee implementations,
and `transaction_body/transaction_body.c`. The adapter invokes the actual
`cardano_balance_transaction_with_pool_state` loop with a scoped checked selector.
It supplies no evaluator/deferred hooks or collateral because those fields are
rejected by this workflow's preflight. Byron input/change addresses are rejected;
reference pricing is integrated as documented below.

Imported bodies retain their CBOR cache even after setters mutate fields. The
adapter clears only the private top-level body's cache before iteration. Otherwise
the native fee calculation and final serialization can see the original draft.
Witnesses, auxiliary data and subtransaction caches remain intact. This operation
is restricted to unsigned drafts; the caller's immutable encoding never changes.
The intent checker reconstructs both bodies with only top-level inputs/outputs/fee
erased, then compares native bytes plus unchanged witness/auxiliary/validity snapshots.

The loop calls selection once each iteration; a per-call counter enforces the
caller limit (1–1000). The selector callback uses the existing request/conservation/
minimum-ADA validators and caps encoded change, rejecting callback-added datums or
reference scripts. Context layout begins with the existing owned selector context;
its deallocator releases the closure/error exactly once. Pool arrays, parsed UTxOs,
body, transaction, parameters and addresses are released on success/failure.
Native error context and original structured callback errors are retained.
Generated `Internal/Balancing.c` declares two borrowed objects and no world argument;
the captured selection closure takes snapshot and world as its two remaining arguments.

The resource envelope M is positive and at most 16 MiB; draft bytes, total UTxO
bytes and total change bytes are each capped by M. A conservative bound of 4M+4096
covers the working serialization, and 3M plus at most one million foreign witnesses
bounds discovered/extra key hashes. Linear fee and witness-size products, output
minimum-ADA products, and aggregate absolute asset terms including deposits and
worst-case fee must fit INT64_MAX/64. The margin protects native unchecked signed
intermediates and selector improvement arithmetic. It deliberately rejects some
representable requests and is an audited bound, not a formal refinement of C.
Final observations include the discovered/extra key-witness estimate (101 bytes per
key plus tagged-set framing) in both minimum fee and maxTxSize checks. Witness
completeness remains caller asserted. They also enforce minimum outputs/value sizes,
minimum fee, original outputs, available/disjoint selection and batch conservation.

`Tests.Balancing` covers native largest-first and seeded random-improve strategies,
custom/reentrant adapters and preserved errors, bounded fee iteration, original fee
floors, preselection, mint/burn/change, reference reservation, batch deficits,
withdrawals/donations/direct deposits, pool-state fee exemptions and repeated pool
corrections, invalid observations, insufficient funds, unsafe amounts/fees and
unsupported script paths. Kernel validator/privacy checks remain separate. The
21st clean-source/archive workflow is `BalancePayment`. Validation is offline
Linux x86_64; no live network or other-platform execution is claimed.


## Whole-batch fee and reference-pricing audit

The existing `Internal.Fee` UInt8/borrowed Component ABI now includes family 11;
no new extern convention is introduced. `check_fee_batch` retains the transaction
body, subtransaction set, each frame, witness set and redeemers while traversing
all declared units. It guards aggregate memory and CPU additions both within and
across levels before rc.7's unchecked `get_batch_ex_units` runs. Acquired references
are released on all paths and reset after unref. The priced UTxO list deliberately
retains repeated occurrences across bodies; its script-size sum is checked against
SIZE_MAX. Separate native calls return linear, execution, reference and total fees;
execution uses an empty reference list. Returned observations are copied and checked.

The audit follows `transaction_builder/fee.c` and the balancer's `get_priced_inputs`
and `add_sub_transaction_priced_inputs` at the pinned rc.7 revision. Spending and
reference inputs are deduplicated per body; body lists are concatenated without
global deduplication. Reference scripts on original outputs affect serialized size
and minimum ADA, but are not charged as references merely for being created.

For balancing, all available UTxOs bound any top-level selection, with fixed
subtransaction occurrences added separately. Native script sizes determine the
maximum tier count (capped at 65536). The envelope starts at ceil(initial price),
then uses max(previous, ceil(previous * reduced multiplier)) at every tier.
Each multiplication is checked against UInt64 and total bytes times the maximum
price against INT64_MAX/64. This dominates the native rounded-up fallback for
any smaller byte count, including multipliers below one. Thus that fallback can
succeed if exact arithmetic overflows, and the native minimum successful fallback
cannot exceed the envelope. This avoids assuming monotonicity of the native choice
among exact/coarsened/halved/rounded algorithms. The linear/witness envelope is
added before the existing total-magnitude guard. No C correctness theorem is claimed.

The conformance suite and Valgrind exercise whole-batch overflow cleanup, per-body
multiplicity, exact tiers, extreme fallback intermediates, spent script pricing
and created-script preservation. Pure resolution/component validators and private
constructor guards are checked independently. The 22nd standalone consumer uses
explicit prices and synthetic inputs. All checks remain offline Linux x86_64.


## Integrated whole-batch builder audit

`Cometa.Building` orchestrates existing native operations rather than implementing
another codec, evaluator, coin selector or fee algorithm. The pinned rc.7
`balance_transaction` loop only updates top-level budgets and leaves script-data
commitment completion to the surrounding native builder. It does not evaluate
sub-only Plutus batches itself. A single native pass therefore cannot establish
whole-batch evaluation/commitment convergence.

`cometa_lean_balance_declared` shares the existing native balancing adapter and
adds an owned dedicated collateral UTxO list and scoped native evaluator object.
Its deliberately internal evaluator retains and returns the current top-level
redeemer list without executing scripts. The native loop writes identical budgets;
no redeemer index/data mutation occurs within the pass. `check_fee_batch` protects
aggregate native unit arithmetic. Public `Building.build` never treats this as
execution: it resolves stable purposes and deferred payloads, evaluates every level
on the same immutable snapshot, installs all commitments, and requires exact byte
equality with the balanced draft before returning. If any change remains, the next
pass retains selected inputs and fee but resets original outputs and collateral.

The source audit covers `balancing/transaction_balancing.c`,
`balancing/internals/collateral.c`, `evaluation/tx_evaluator.c`,
`internals/builder_build.c`, `builder_redeemers.c`, `builder_witnesses.c`, native
transaction index helpers and the existing deferred-list/fee adapters. Guard
positions follow the copied native insertion order, as in native `guard_index`.
Subtransactions are projected with native body construction for shared native
index/signer lookups. Their full production serialization remains native.

Generated `Internal/Balancing.c` confirms both externs take two borrowed Lean
objects without a direct world argument. The declared evaluator has no context or
Lean closure; factory destruction safely releases a null context. Its witness
getter and returned redeemer list acquire references; the witness is unreferenced
immediately and the native loop owns/releases the returned list. The outer adapter
owns evaluator, collateral list, selector, transaction, parameters and pools through
cleanup. Original selector errors remain transferred unchanged. The unsigned private
top-body CBOR cache is cleared as before; witnesses/subframes are retained unchanged
inside a declared pass, and native constructors rebuild them outside that pass.

The existing conservative serialization/asset/witness bounds now include collateral
pool bytes/values and the exact declared execution fee. Native collateral percentage
arithmetic is checked upstream; preflight additionally bounds the maximum fee/floor
percentage amount by INT64_MAX/64. A dedicated pool disjoint from all available
spending/reference inputs prevents input reuse; all collateral payment credentials
must be Shelley keys. Bounding candidate count by `maxCollateralInputs` ensures the
native selection cannot exceed that count. Collateral return address, minimum ADA,
maximum value size and full-asset conservation are independently checked afterwards.
The native collateral selector remains its built-in largest-first instance; normal
spending selection and evaluation remain replaceable. Extreme representable cases
can be rejected by the conservative envelope.

All native-script signature alternatives are conservatively collected from witness
and resolved/created-output scripts across the batch. Each level also uses the native signer collector
and explicit application keys. Subtransaction key counts and two extra witness
slots per sub cover separate set framing when charged through the top-level native
foreign-signature count. This is an estimate, not a witness-completeness theorem;
Byron/bootstrap and final signed-size validation remain later work.

Subtransaction intent is compared as an ordered list of independent native body,
witness and auxiliary observations. It is not rebuilt into a set after redeemer
erasure: otherwise valid frames differing only in redeemers could acquire duplicate
normalized IDs. A regression builds two such distinct guarding subtransactions.

The private result stores the existing global preservation/cost relation, a pure
collateral relation with a soundness theorem, and exact bytes after final checked
preparation/evaluation. These prove copied observations only. Native conformance,
backend correctness, callback determinism and ledger acceptance are separate.
The full suite and Valgrind include native V1–V4, mixed/sub-only batches, pointer
shifts, deferred fee payloads, callback failures, bad budgets and iteration caps.
Kernel/private-constructor checks and the 23rd clean-source/archive consumer run
independently. Validation remains offline Linux x86_64.

## Wallet and signer ABI/lifetime audit

The grouped wallet implementation audits the pinned rc.8
`key_handlers/software_secure_key_handler.c`, `secure_key_handler.c`,
`crypto/bip32_private_key.c`, `ed25519_private_key.c`, `bip32_public_key.c`, and the
matching installed headers. The software factory encrypts entropy or raw/extended
Ed25519 bytes through native EMIP-3. Private-key destructors wipe key buffers;
handler operations wipe passphrase and decrypted entropy/key buffers before
releasing them. BIP32 entropy derivation takes an empty or explicit scoped BIP39
passphrase. Path purpose, coin type and account are hardened by native code,
while role/index are not;
Cometa rejects indices at or above 2^31 before any cast and restricts roles to 0–5.

`cbits/cometa_wallet.h` is an explicit Lake input and CI formatting target. All
`Internal.Wallet` declarations were compared with Lean 4.36 generated C:
borrowed objects, UInt8/Bool scalar arguments, boxed Array UInt32 elements, erased
world parameters, object-pair results, and EIO UInt32 native errors. The native
external secret object has no Lean references to visit. Its opaque Lean type has
a concrete nonempty definition, not an added correctness axiom. The external
class is registered under a C11 atomic lock, and each handle has its own lock.

The message adapter uses the same revocable secret handle. Lean 4.36 generates
`cometa_lean_message_sign(lean_object*, uint8_t, lean_object*)` and
`cometa_lean_cip8_sign(lean_object*, uint8_t, lean_object*, uint8_t,
lean_object*)`. Inputs are borrowed during each call. The adapter copies key
bytes under the handle lock, wipes its temporary stack buffer on every exit,
releases native references, and returns only copied public bytes. `Tests.Wallet`
covers normal/extended signing, changed-message verification, hash mismatch,
CIP-8 output, and closed handles.

`Secret.withFile` acquires at most 128 raw bytes with unbuffered stdio, detects
empty/oversized inputs, closes the file and wipes failed acquisitions. Its `finally`
block explicitly wipes/revokes the object. Closing is idempotent and invalidates
all aliases without freeing the handle before Lean releases its final reference.
The external finalizer repeats revocation and frees the object as a fallback.
Operations copy material under the handle lock and wipe fixed-size stack copies
on every exit. Concurrent operations that copied before revocation may finish;
operations that read after it fail. Source-file lifecycle remains application-owned.
No memory locking, operating-system copy erasure, or crash/swap protection is claimed.

The native passphrase callback has no context argument. Each synchronous operation
pushes a thread-local pointer to its stack passphrase scope, restores the previous
pointer on every exit and wipes the scope. No decrypted buffer, callback pointer
or native handler survives an operation. All handler/key/hash/witness/transaction
references are released, including partial acquisitions. Encrypted imports are
bounded to 4096 bytes and must match an exact native deserialize/serialize
roundtrip; importing checks framing/checksum, while later decryption authenticates
the supplied password. Only native encrypted serialization and public data enter
Lean-managed byte arrays.

Signing calls all four actual native transaction/subtransaction × Ed25519/BIP32
handler methods. Subtransaction attachment uses the native apply-vkey function,
retains body caches, preserves key tagging, and compares body, auxiliary payload
and all non-key witness bytes. Lean additionally verifies existing/incoming
signatures, rejects conflicting keys and checks exact merged key membership.
Custom callbacks remain ordinary scoped application dependencies: `Signer.run`
invokes them once, propagates errors, validates exact key coverage and checks
signatures. Routing validates all destinations before invoking a backend. There
is no asynchronous native callback or background native handle to tear down.

`Tests.Wallet` covers native encrypted roundtrips, malformed/trailing/truncated
imports, wrong passwords, raw/extended keys, BIP32 public/private derivation
agreement, multiple paths and routed backends, wrong paths/key hashes, missing/extra
witnesses, body replay rejection, ordinary/nonminimal bodies, auxiliary and script
preservation, top-level/subtransaction signatures and idempotent attachment,
complete signed fee/size checks, explicit normal/exceptional handle revocation,
and parallel successful/failed password scopes. Counter-generated test material
is public synthetic data, created at runtime and removed with temporary files.
The expected normal-key public bytes were independently checked with OpenSSL; no private key fixture is committed. Kernel checks cover
`Hash` boolean equality, exact signer association, and private result boundaries.
The 24th example is exercised by clean-source and release-archive consumers.
Validation remains offline Linux x86_64; no live network or hardware device is used.

## Connected workflow and native provider audit

Heavy local development builds/tests run on the Mac via `docker --context mac`
(OrbStack Linux arm64), with four CPUs and 8 GiB. Copy source using `docker cp` or
build it into an `agent-TASK` image; local bind mounts refer to the Mac and must not
be used. Delete only task-created resources and never run Docker prune. Hosted CI
retains its Linux x86_64 target.

`Internal/ProviderFactory.c` generated by Lean 4.36 declares open as borrowed
path, UInt32 magic, borrowed configuration and borrowed secret; close takes one
borrowed owner and owned-call takes two borrowed objects. No direct world argument
is emitted. Results use standard EIO UInt32 layouts. The external owner contains
no Lean references. Atomic registration/owner locks protect revocation and the
busy flag; native operations run outside the lock. Closure rejects new calls,
while an active operation retains the provider/library until it finishes. Native
objects are destroyed before `dlclose`. Loading is restricted to explicit absolute
paths; trusted plugin code can execute arbitrary native effects.

`provider_dispatch` shares the existing native argument/result ownership path
between callback providers and adopted factories. Callback errors still propagate
unchanged; external-factory diagnostics are reduced to operation/code to avoid
credential disclosure. The factory receives borrowed public configuration and a
bounded stack copy of scoped secret bytes; every exit wipes that copy. The supplied
Blockfrost plugin copies credentials into its context and wipes the whole context
before freeing it. No OS memory-locking or crash/swap-erasure guarantee is claimed.

The optional backend compiles Apache-2.0 example sources from native revision
`a6f659d780f17b60ebafa170af919cca8173df09`, immutable API tarball SHA256
`2e39bed10fa31f095008e57a3e6e3476b0ad4a7cadda7212c89046344517b45b`.
`build-blockfrost.py --archive PATH` supports offline verified source. It preserves
upstream notices and applies reviewed source changes: context destruction,
pagination failures, optional 404 results, current-unspent resolution, monotonic
confirmation, borrowed JSON array entries, native-script JSON envelope/hash checks,
submission JSON cleanup and `coins_per_utxo_size` parameter naming. Production
JSON/CBOR/address/value/script parsing remains native; there is no Lean codec.
The native example's unsafe evaluation encoder/parser are excluded. The replacement
encodes the exact transaction and up to 1024 explicit resolved UTxOs as
`additionalUtxoSet`, including ADA, native assets, datum hashes, inline data and
Plutus V1–V3 reference scripts. It rejects unsupported reference-script languages,
oversized requests and responses, malformed or unmatched redeemer budgets. The
returned budgets preserve redeemer identity. Evaluation consumes the same scoped
HTTP request and response limits as other provider operations.

The replacement transport enforces per-request timeout, total scope request count
and maximum response size, verifies TLS, rejects redirects and removes response
text from diagnostics. JSON envelope checks reject missing/wrongly typed required
fields before native example parsers. Protocol majors outside 9–10 fail rather
than silently omitting newer fields. A loopback fixture tests ten capabilities,
100-item pagination, request/response bounds, HTTP errors, malformed envelopes,
lookup absence, spent outputs, script/datum association, exact submission bytes,
wrong IDs, remote evaluation budget/error envelopes and scope revocation after
success/failure. No live-service claim is made.

```sh
python3 scripts/build-blockfrost.py
lake build hostedTests connectedPayment
python3 scripts/check-hosted.py
python3 scripts/check-hosted.py --valgrind
```

Workflow observations are non-atomic. Preparation refreshes protocol cost models
and all supplied spending/reference/collateral UTxOs before native construction.
The final signed enclosing frame is reevaluated at every level and never mutated
after signing; a larger required budget fails. Preflight compares exact copied
protocol fields and selected output bytes before attempting delivery. Submission
and confirmation uncertainty are distinct, and neither path retries. Pure budget
soundness/private-constructor checks are independent from native conformance.


## Native address, parameter and encoding audit

`Internal.Primitives` uses one UInt8 operation discriminator and one borrowed
`Component`; Lean 4.36 generated C erases the world parameter and returns the
ordinary EIO UInt32 result. `cbits/cometa_primitives.h` is a tracked build input,
included while the shared field/cleanup macros remain defined. No native handle
escapes. Address conversions allocate independent address objects; credentials,
Byron roots, transaction components and list elements acquire references. Every
acquisition is released on success/error, and reused element locals are reset
after unref. Borrowed buffers are copied before releasing their owners.

The audit uses the same pinned rc.7 source: address implementations and
`address/internals/pointer_addr_pack.c`, IPv4/IPv6 codecs,
`uplc/tx/uplc_apply_params.c`, transaction/auxiliary/redeemer codecs and CBOR writer.
The pointer public struct is UInt64 but its internal variable-length codec uses
UInt32. Public construction checks a proved width predicate; direct address
imports compare native serialization with the source to reject truncation or
normalization. Other native parent parsers can normalize before exposing an
address; this change is not a universal repair of that upstream codec.
IPv6's native parser requires eight groups of four hexadecimal digits.

Parameter application owns the native parameter list and output buffer. The
native function owns/frees its temporary arena on all paths and returns a copied
buffer outside that arena. Cometa bounds input/output bytes and parameter count;
this is not a promise about maximum internal arena allocation. The independent
expected byte vectors are from the Apache-2.0 native binding corpus
`lib/tests/vectors/bindings/v1/primitives.json` at the pinned revision, operation
`apply_params`. Tests cover each declared Plutus version without asserting script
execution validity.

Encoding conversion uses the native writer for outer containers and the native
component serializers for payloads. Definite containers must not call native
`write_end_array/map`: those functions emit an indefinite break marker. Body,
witness and auxiliary caches survive transaction reframing. Tagged auxiliary
conversion clears only the private parsed auxiliary cache. Redeemer conversion
copies purpose/index and retains native data/unit encodings. Public operations
reparse and compare observed payloads; auxiliary/redeemer commitment changes
require caller reconstruction before signing. Frame changes require final size
and fee checks even when existing signatures remain valid.

`Tests.Primitives` adds literal address/frame/container/IP vectors, independent
parameter vectors, native bounds and error paths. `Tests.Wallet` verifies signed
frames after conversion. `Tests.Invariants` checks width-validator soundness;
this does not prove C serialization. The 26th clean-source/archive consumer runs
`NativeWorkflow`. Mac OrbStack Linux arm64 validation includes kernel checks,
Valgrind, packaging, optional hosted loopback fixtures and generated documentation;
GitHub CI repeats the supported Linux x86_64 checks. No live submission is tested.


## Scoped recovery and OS file boundary audit

`cbits/cometa_recovery.h` follows the existing wallet header so it can reuse the
native external secret class, copy lock, wipe and revocation helpers. It is an
explicit Lake source dependency and CI formatting target. Lean 4.36 generated C
confirms a UInt8 entropy length, a borrowed path for import, and borrowed secret
and path plus UInt8 Bool for export; all return EIO UInt32 with no world argument.
No native or file handle escapes an operation, and no plaintext is copied into
Lean-managed strings or byte arrays by the production API.

Linux generation uses `getrandom` with flags zero, retries EINTR/short reads and
fails without a weaker fallback. The macOS branch uses `arc4random_buf`; it is not
covered by Linux arm64 validation. Generation publishes the external handle only
after all requested bytes are acquired. Both normal and exceptional callbacks
revoke aliases through the existing `finally` cleanup; finalization is fallback.
A concurrent operation that already copied the buffer can finish after revocation.

The pinned `lib/src/bip39/bip39.c` and installed `cardano/bip39.h` define the English
mnemonic conversion boundary. Export borrows pointers to the static wordlist; it
never frees those pointers. Import may write partial entropy before returning a
checksum error, so the adapter wipes failed storage. Adapter phrase buffers,
secret copies and pointer arrays are wiped on every exit. The rc.7 native converter
left some stack entropy/bitstream/hash copies; rc.8 wipes those temporary arrays.
Process memory, OS swap and crash dumps remain outside the erasure contract.

Mnemonic import opens with close-on-exec and nonblocking flags, verifies a regular
file, and bounds reads to 257 bytes to detect growth beyond the 256-byte contract.
It rejects embedded NUL, non-ASCII/lowercase tokens, overlong words and too many
words before calling the native vocabulary/checksum validator. ASCII whitespace
is tokenization only, not a parallel BIP39 codec. File sizes/contents can race; the
bounded read and native validation determine the observed import.

Export copies a live secret under its lock, validates/converts before creating the
file, then uses O_CREAT|O_EXCL|O_CLOEXEC with 0600 permissions. Existing symlinks and
files fail without modification. Partial writes and EINTR are handled; fsync and
close errors fail the operation. A partial file is deliberately retained on error,
since unlinking a pathname could delete a concurrently replaced object. No secure
deletion, directory fsync, parent-directory trust or crash-durability claim is made.
POSIX feature declarations precede all includes; supported native macOS remains
an availability claim pending platform validation.

`Tests.Recovery` covers all sizes, native public-vector expectations from
`lib/tests/bip39.cpp` at the pinned Apache-2.0 revision, malformed input, regular-file
bounds, existing files/symlinks, permissions, native errors, alias revocation after
success/exception, generation/recovery public-key equality and restored signing.
`EntropySize.valid` proves only the finite size predicate. The 27th consumer runs
from clean source and release archives. All heavy local checks run on Mac OrbStack
Linux arm64, with separate Linux x86_64 GitHub CI; no live wallet or chain is used.

## rc.8 wallet and standalone evaluator audit

The rc.8 source pin is `0170d432c9710555ca0581d4eda9101e314d982f`.
The added wallet adapter audits the installed
`cardano/key_handlers/software_secure_key_handler.h` and
`lib/src/key_handlers/software_secure_key_handler.c`. The new factory borrows
entropy, BIP39 derivation passphrase and storage password. `cbits/cometa_wallet.h`
copies each live scoped handle under its lock, passes those buffers only for the
synchronous factory call, then wipes every stack copy on all exit paths. Version-2
envelopes contain encrypted derived roots and round-trip through the same import
and public-derivation path as version-1 wallets. `Tests.Recovery` compares public
identities across entropy/mnemonic import and rejects a wrong storage password.

The pointer-address adapter now passes all UInt64 coordinates to the repaired
native codec. `Address.create/inspect` checks exact returned fields and bytes;
tests cover each coordinate at varint boundaries through UInt64 maximum and the
independent text roundtrip. The signed MIR adapter calls native
`insert_delta/get_delta_at` with owned bigints, validates Lean's CBOR integer range
and copies decimal observations before releasing native references. Tests cover
negative one, the signed lower bound, duplicate credentials and both out-of-range
values. These checks establish native conformance for the supplied vectors, not
general codec correctness.

The standalone adapter audits `cardano/scripts/script_evaluation.h`,
`script_evaluation_status.h`, `lib/src/scripts/script_evaluation.c` and the
cost-model/Plutus-list ownership APIs at that revision. The generated Lean 4.36 C
declaration passes borrowed `ByteArray` and `Array ByteArray` objects, unboxed
UInt8/UInt64 scalars and returns an owned `EIO UInt32 Component`. The bridge
parses an exact native cost-model map and each data argument, holds one reference
for every list element, then releases the model, list, result and encoded buffer.
It copies status, spent units and optional result bytes before returning; a result
encoding error remains separate from script failure and host failure.

`Tests.StandaloneEvaluation` uses the upstream public unit, error and identity
programs, including an applied data argument, plus protocol/model/budget failure
cases. Valgrind on the Mac Linux arm64 test executable reports zero invalid memory
accesses and no definitely lost bytes. The native evaluator does not construct
script context, enforce the V3/V4 unit-result condition or establish ledger
acceptance. No live-network behavior is claimed.

## rc.9 encrypted message signing audit

The rc.9 pin is `089c543a0d1389ced29549d29db4aa328d822e4d`.
`cardano_secure_key_handler_sign_data` borrows the message and optional path;
it returns owned public-key and signature references and clears partial outputs
on error. The software callback decrypts only for the call and wipes passphrase
and decrypted bytes before releasing private keys. The Lean 4.36 generated C call
takes four borrowed objects with no world argument. The bridge copies the scoped
password, restores its thread-local callback, releases every native reference,
and returns only copied public bytes. An empty Lean message uses a non-null byte
pointer as required by the native API. `Tests.Wallet` covers normal and extended
Ed25519, legacy entropy and passphrase-derived BIP32 roots, path rejection, wrong
password, empty and embedded-zero messages, and exact-message verification.

## Byron balancing input audit

The rc.9 native balancer deduplicates public-key Byron inputs by address root and
adds the encoded bootstrap witness cost to its fee loop. Lean checks each input
with the native address inspector, reserves 512 bytes per selected root for the
maximum signed size, and adds a 135-byte per-root fee lower bound. The native
address representation is limited to 128 bytes. Script/redeem Byron inputs and
Byron change remain unsupported, as are Byron subtransaction inputs. Synthetic
tests cover one root, repeated roots, distinct roots with attributes, and rejected
conflicting encodings, script and subtransaction owners. These checks do
not establish address ownership or construct a valid bootstrap signature. A
synthetic bootstrap witness checks native serialized size and fee against the
balanced result.
