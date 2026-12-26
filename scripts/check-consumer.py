# Copyright 2026 Biglup Labs
# SPDX-License-Identifier: Apache-2.0
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     https://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Build and run a downstream application from clean source, with no native setup."""

# IMPORTS ---------------------------------------------------------------------

import argparse
import hashlib
import json
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path

# DEFINITIONS -----------------------------------------------------------------


def unpack(archive: Path, destination: Path) -> Path:
    """Extract one source-package root using Python's safe data filter."""
    with tarfile.open(archive) as source:
        source.extractall(destination, filter="data")
    roots = list(destination.iterdir())
    if len(roots) != 1 or not (roots[0] / "Cometa.lean").is_file():
        raise ValueError("Expected one Cometa source package")
    return roots[0]


def verify(source: Path, consumer: Path) -> None:
    """Let Lake prepare native dependencies without extra downstream linker flags."""
    if (source / ".lake").exists():
        raise ValueError("Consumer verification requires clean source without a Lake cache")
    consumer.mkdir()
    shutil.copyfile(source / "lean-toolchain", consumer / "lean-toolchain")
    shutil.copyfile(source / "Examples/InspectAddress.lean", consumer / "Main.lean")
    shutil.copyfile(source / "Examples/InspectTransaction.lean", consumer / "TransactionMain.lean")
    shutil.copyfile(source / "Examples/BuildOutput.lean", consumer / "OutputMain.lean")
    shutil.copyfile(source / "Examples/BuildTransaction.lean", consumer / "BuildTransactionMain.lean")
    shutil.copyfile(source / "Examples/WithdrawRewards.lean", consumer / "WithdrawRewardsMain.lean")
    shutil.copyfile(source / "Examples/BuildMetadataTransaction.lean", consumer / "MetadataMain.lean")
    shutil.copyfile(source / "Examples/AttachKeyWitnesses.lean", consumer / "WitnessMain.lean")
    shutil.copyfile(source / "Examples/AttachScriptWitnesses.lean", consumer / "ScriptWitnessMain.lean")
    shutil.copyfile(source / "Examples/BuildPlutusTransaction.lean", consumer / "PlutusMain.lean")
    shutil.copyfile(source / "Examples/AttachBootstrapWitnesses.lean", consumer / "BootstrapMain.lean")
    shutil.copyfile(source / "Examples/BuildGovernanceTransaction.lean", consumer / "GovernanceMain.lean")
    shutil.copyfile(source / "Examples/BuildPoolRegistration.lean", consumer / "PoolMain.lean")
    shutil.copyfile(source / "Examples/BuildProposalTransaction.lean", consumer / "ProposalMain.lean")
    shutil.copyfile(source / "Examples/InspectTransactionCosts.lean", consumer / "CostsMain.lean")
    shutil.copyfile(source / "Examples/BuildContextualTransaction.lean", consumer / "ContextMain.lean")
    shutil.copyfile(source / "Examples/SelectTransactionInputs.lean", consumer / "SelectionMain.lean")
    shutil.copyfile(source / "Examples/EvaluateTransaction.lean", consumer / "EvaluationMain.lean")
    shutil.copyfile(source / "Examples/ResolveTransactionContext.lean", consumer / "ProviderMain.lean")
    shutil.copyfile(source / "Examples/InspectTransactionBalance.lean", consumer / "AccountingMain.lean")
    shutil.copyfile(source / "Examples/PrepareRedeemers.lean", consumer / "PreparationMain.lean")
    shutil.copyfile(source / "Examples/BalancePayment.lean", consumer / "BalancingMain.lean")
    shutil.copyfile(source / "Examples/InspectBatchCosts.lean", consumer / "BatchCostsMain.lean")
    shutil.copyfile(source / "Examples/BuildScriptPayment.lean", consumer / "BuildingMain.lean")
    shutil.copyfile(source / "Examples/SignTransaction.lean", consumer / "SigningMain.lean")
    shutil.copyfile(source / "Examples/ConnectedPayment.lean", consumer / "ConnectedMain.lean")
    shutil.copyfile(source / "Examples/NativeWorkflow.lean", consumer / "NativeMain.lean")
    shutil.copyfile(source / "Examples/RecoverWallet.lean", consumer / "RecoveryMain.lean")
    (consumer / "lakefile.lean").write_text(
        "import Lake\nopen Lake DSL\npackage consumer\n"
        f"require cometa from {json.dumps(str(source))}\n"
        "lean_exe inspect where\n  root := `Main\n"
        "lean_exe inspectTransaction where\n  root := `TransactionMain\n"
        "lean_exe buildOutput where\n  root := `OutputMain\n"
        "lean_exe buildTransaction where\n  root := `BuildTransactionMain\n"
        "lean_exe withdrawRewards where\n  root := `WithdrawRewardsMain\n"
        "lean_exe buildMetadataTransaction where\n  root := `MetadataMain\n"
        "lean_exe attachKeyWitnesses where\n  root := `WitnessMain\n"
        "lean_exe attachScriptWitnesses where\n  root := `ScriptWitnessMain\n"
        "lean_exe buildPlutusTransaction where\n  root := `PlutusMain\n"
        "lean_exe attachBootstrapWitnesses where\n  root := `BootstrapMain\n"
        "lean_exe buildGovernanceTransaction where\n  root := `GovernanceMain\n"
        "lean_exe buildPoolRegistration where\n  root := `PoolMain\n"
        "lean_exe buildProposalTransaction where\n  root := `ProposalMain\n"
        "lean_exe buildContextualTransaction where\n  root := `ContextMain\n"
        "lean_exe resolveTransactionContext where\n  root := `ProviderMain\n"
        "lean_exe evaluateTransaction where\n  root := `EvaluationMain\n"
        "lean_exe selectTransactionInputs where\n  root := `SelectionMain\n"
        "lean_exe inspectTransactionBalance where\n  root := `AccountingMain\n"
        "lean_exe prepareRedeemers where\n  root := `PreparationMain\n"
        "lean_exe balancePayment where\n  root := `BalancingMain\n"
        "lean_exe inspectBatchCosts where\n  root := `BatchCostsMain\n"
        "lean_exe buildScriptPayment where\n  root := `BuildingMain\n"
        "lean_exe signTransaction where\n  root := `SigningMain\n"
        "lean_exe connectedPayment where\n  root := `ConnectedMain\n"
        "lean_exe nativeWorkflow where\n  root := `NativeMain\n"
        "lean_exe recoverWallet where\n  root := `RecoveryMain\n"
        "lean_exe inspectTransactionCosts where\n  root := `CostsMain\n", encoding="utf-8")
    address = "addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz"
    subprocess.run(["lake", "exe", "inspect", address, "2000000"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "inspectTransaction",
                    str(source / "Examples/transaction.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildOutput", address, "11" * 28, "616263", "1", "2000000"],
                   cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildTransaction", str(source / "Examples/utxo.cbor.hex"),
                    address, "2000000", "170000", "100000000"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "connectedPayment"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "nativeWorkflow"], cwd=consumer, check=True)
    reward = "stake_test1uqehkck0lajq8gr28t9uxnuvgcqrc6070x3k9r8048z8y5gssrtvn"
    subprocess.run(["lake", "exe", "withdrawRewards", str(source / "Examples/utxo.cbor.hex"),
                    reward, "2000000", "170000", "100000000"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildMetadataTransaction", str(source / "Examples/utxo.cbor.hex"),
                    "674", "Hello from Lean", "170000", "100000000"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "attachKeyWitnesses", str(source / "Examples/transaction.cbor.hex"),
                    str(source / "Examples/key-witnesses.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "attachScriptWitnesses", str(source / "Examples/transaction.cbor.hex"),
                    str(source / "Examples/script-native.cbor.hex"),
                    str(source / "Examples/script-plutus-v3.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildPlutusTransaction", str(source / "Examples/utxo.cbor.hex"),
                    str(source / "Examples/script-plutus-v3.cbor.hex"), str(source / "Examples/datum.cbor.hex"),
                    str(source / "Examples/redeemer-data.cbor.hex"), str(source / "Examples/cost-models.cbor.hex"),
                    address, "170000", "10", "20"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "attachBootstrapWitnesses", str(source / "Examples/transaction.cbor.hex"),
                    str(source / "Examples/bootstrap-witnesses.cbor.hex"),
                    str(source / "Examples/empty-cost-models.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildGovernanceTransaction", str(source / "Examples/utxo.cbor.hex"),
                    "11" * 28, "22" * 32, "0", "2000000", "170000"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildPoolRegistration", str(source / "Examples/utxo.cbor.hex"),
                    "11" * 28, "22" * 32, reward, "11" * 28, "relay.example", "1000000",
                    "340000000", "1", "20", "2000000", "170000"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildPoolRegistration", str(source / "Examples/utxo.cbor.hex"),
                    "11" * 28, "22" * 32, reward, "11" * 28, "relay.example", "1000000",
                    "340000000", "1", "20", "2000000", "170000",
                    str(source / "Examples/pool-bls.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildProposalTransaction", str(source / "Examples/utxo.cbor.hex"),
                    reward, "https://example.com/proposal", "22" * 32, "16384", "2000000", "170000"],
                   cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "inspectTransactionCosts", str(source / "Examples/transaction.cbor.hex"),
                    "44", "155381", "4310", "577/10000", "721/10000000", "15/1"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildContextualTransaction",
                    str(source / "Examples/contextual-fee-utxo.cbor.hex"), str(source / "Examples/utxo.cbor.hex"),
                    reward, "1000000", "170000", "0"], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "selectTransactionInputs", address, address,
                    "2000000", "170000", "4310", "5000", "42",
                    str(source / "Examples/utxo.cbor.hex"), str(source / "Examples/contextual-fee-utxo.cbor.hex")],
                   cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "evaluateTransaction",
                    str(source / "Examples/evaluation-transaction.cbor.hex"),
                    str(source / "Examples/evaluation-cost-models.cbor.hex"),
                    "12", "0", "0", "1000", "1000000", "1000000000",
                    str(source / "Examples/evaluation-utxo.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "resolveTransactionContext", "2",
                    str(source / "Examples/evaluation-transaction.cbor.hex"),
                    str(source / "Examples/evaluation-utxo.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "inspectTransactionBalance",
                    str(source / "Examples/transaction.cbor.hex"), "2000000", "500000000",
                    str(source / "Examples/utxo.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "prepareRedeemers",
                    str(source / "Examples/evaluation-transaction.cbor.hex"),
                    str(source / "Examples/evaluation-cost-models.cbor.hex"),
                    str(source / "Examples/evaluation-utxo.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "balancePayment", address, address, "2000000",
                    "44", "155381", "4310", "5000", "16384", "0",
                    str(source / "Examples/utxo.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "inspectBatchCosts",
                    str(source / "Examples/evaluation-transaction.cbor.hex"),
                    "44", "155381", "25600", "6/5", "577/10000", "721/10000000", "15/1",
                    str(source / "Examples/evaluation-utxo.cbor.hex")], cwd=consumer, check=True)
    subprocess.run(["lake", "exe", "buildScriptPayment",
                    str(source / "Examples/evaluation-transaction.cbor.hex"),
                    str(source / "Examples/evaluation-cost-models.cbor.hex"),
                    str(source / "Examples/evaluation-utxo.cbor.hex"),
                    str(source / "Examples/contextual-fee-utxo.cbor.hex"), address, "2000000"],
                   cwd=consumer, check=True)
    # Deliberately insecure synthetic counter inputs for offline conformance.
    key_file = consumer / "synthetic-key.bin"
    password_file = consumer / "synthetic-password.bin"
    mnemonic_file = consumer / "synthetic-mnemonic.txt"
    try:
        key_file.write_bytes(bytes(range(32)))
        password_file.write_bytes(bytes(range(24)))
        mnemonic_file.write_text(" ".join(["abandon"] * 11 + ["about"]) + "\n")
        subprocess.run(["lake", "exe", "recoverWallet", str(mnemonic_file),
                        str(password_file)], cwd=consumer, check=True)
        public_key = bytes.fromhex("03a107bff3ce10be1d70dd18e74bc09967e4d6309ba50d5f1ddc8664125531b8")
        key_hash = hashlib.blake2b(public_key, digest_size=28).hexdigest()
        subprocess.run(["lake", "exe", "signTransaction",
                        str(source / "Examples/transaction.cbor.hex"), str(key_file),
                        str(password_file), key_hash], cwd=consumer, check=True)
    finally:
        key_file.unlink(missing_ok=True)
        password_file.unlink(missing_ok=True)
        mnemonic_file.unlink(missing_ok=True)
    print("Clean-source downstream consumer passed (automatic native setup)")


def main() -> None:
    """Verify a release archive, or a clean copy of the current working source."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="cometa-lean-consumer-") as directory:
        temporary = Path(directory)
        if args.archive:
            source = unpack(args.archive, temporary / "source")
        else:
            source = temporary / "source"
            shutil.copytree(root, source, ignore=shutil.ignore_patterns(
                ".git", ".lake", "__pycache__", ".release"))
        verify(source, temporary / "consumer")


if __name__ == "__main__":
    main()
