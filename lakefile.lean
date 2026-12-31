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

import Lake

open System Lake DSL

-- PACKAGE --------------------------------------------------------------------

package cometa where
  version := v!"0.1.0"
  description := "Native Cardano transaction construction and inspection for Lean"
  license := "Apache-2.0"
  moreLeanArgs := #["-DwarningAsError=true", "-Dlinter.missingDocs=true"]

-- NATIVE LIBRARY --------------------------------------------------------------

input_file nativeSetup where
  path := "scripts" / "setup-native.py"
  text := true

/-- Prepare the pinned native dependency on demand, including downstream builds. -/
target nativeLibraryFile pkg : FilePath := do
  let setup ← nativeSetup.fetch
  setup.mapM fun setupFile => do
    proc { cmd := "python3", args := #[setupFile.toString, "--ensure"] }
    let directory := pkg.dir / ".lake" / "native"
    let library := directory / "lib" / nameToSharedLib "cardano-c"
    addTrace (← computeTrace library)
    addTrace (← computeTrace (TextFilePath.mk (directory / "install.json")))
    return library

input_file bridgeSource where
  path := "cbits" / "cometa_lean.c"
  text := true

input_file recoverySource where
  path := "cbits" / "cometa_recovery.h"
  text := true

input_file primitivesSource where
  path := "cbits" / "cometa_primitives.h"
  text := true

input_file providerFactorySource where
  path := "cbits" / "cometa_provider_factory.h"
  text := true

input_file providerPluginSource where
  path := "cbits" / "cometa_provider_plugin.h"
  text := true

input_file walletSource where
  path := "cbits" / "cometa_wallet.h"
  text := true

input_file messageSigningSource where
  path := "cbits" / "cometa_message_signing.h"
  text := true

input_file standaloneEvaluationSource where
  path := "cbits" / "cometa_standalone_evaluation.h"
  text := true

input_file componentSource where
  path := "cbits" / "cometa_components.h"
  text := true

input_file transactionBuildSource where
  path := "cbits" / "cometa_transaction_build.h"
  text := true

input_file withdrawalsSource where
  path := "cbits" / "cometa_withdrawals.h"
  text := true

input_file auxiliarySource where
  path := "cbits" / "cometa_auxiliary.h"
  text := true

input_file keyWitnessSource where
  path := "cbits" / "cometa_key_witnesses.h"
  text := true

input_file scriptWitnessSource where
  path := "cbits" / "cometa_script_witnesses.h"
  text := true

input_file feesSource where
  path := "cbits" / "cometa_fees.h"

input_file subtransactionSource where
  path := "cbits" / "cometa_subtransaction.h"

input_file balancingSource where
  path := "cbits" / "cometa_balancing.h"

input_file preparationSource where
  path := "cbits" / "cometa_redeemer_preparation.h"

input_file accountingSource where
  path := "cbits" / "cometa_accounting.h"

input_file providerSource where
  path := "cbits" / "cometa_provider.h"

input_file evaluationSource where
  path := "cbits" / "cometa_evaluation.h"

input_file selectionSource where
  path := "cbits" / "cometa_coin_selection.h"

input_file contextSource where
  path := "cbits" / "cometa_context.h"

input_file parametersSource where
  path := "cbits" / "cometa_parameters.h"

input_file proposalsSource where
  path := "cbits" / "cometa_proposals.h"

input_file protocolSource where
  path := "cbits" / "cometa_protocol.h"

input_file poolSource where
  path := "cbits" / "cometa_pool.h"

input_file governanceSource where
  path := "cbits" / "cometa_governance.h"

input_file witnessAssemblySource where
  path := "cbits" / "cometa_witness_assembly.h"
  text := true

target nativeLibrary _pkg : Dynlib := do
  let file ← nativeLibraryFile.fetch
  file.mapM fun path => do
    return { name := "cardano-c", path := path }

target bridgeObject pkg : FilePath := do
  let source ← bridgeSource.fetch
  let recovery ← recoverySource.fetch
  let primitives ← primitivesSource.fetch
  let factory ← providerFactorySource.fetch
  let plugin ← providerPluginSource.fetch
  let wallet ← walletSource.fetch
  let messageSigning ← messageSigningSource.fetch
  let standaloneEvaluation ← standaloneEvaluationSource.fetch
  let components ← componentSource.fetch
  let fees ← feesSource.fetch
  let subtransaction ← subtransactionSource.fetch
  let balancing ← balancingSource.fetch
  let preparation ← preparationSource.fetch
  let accounting ← accountingSource.fetch
  let provider ← providerSource.fetch
  let evaluation ← evaluationSource.fetch
  let selection ← selectionSource.fetch
  let context ← contextSource.fetch
  let parameters ← parametersSource.fetch
  let proposals ← proposalsSource.fetch
  let protocol ← protocolSource.fetch
  let pool ← poolSource.fetch
  let governance ← governanceSource.fetch
  let witnessAssembly ← witnessAssemblySource.fetch
  let scriptWitness ← scriptWitnessSource.fetch
  let keyWitness ← keyWitnessSource.fetch
  let auxiliary ← auxiliarySource.fetch
  let withdrawals ← withdrawalsSource.fetch
  let transactionBuild ← transactionBuildSource.fetch
  let native ← nativeLibraryFile.fetch
  let flags := #["-I", (← getLeanIncludeDir).toString,
    "-I", (pkg.dir / ".lake" / "native" / "include").toString]
  buildO (pkg.buildDir / "c" / "cometa_lean.o") source flags
    #["-fPIC", "-std=c11", "-Wall", "-Wextra", "-Werror"] "cc" do
      let _ ← recovery.await
      addTrace recovery.getTrace
      let _ ← primitives.await
      addTrace primitives.getTrace
      let _ ← factory.await
      addTrace factory.getTrace
      let _ ← plugin.await
      addTrace plugin.getTrace
      let _ ← wallet.await
      addTrace wallet.getTrace
      let _ ← messageSigning.await
      addTrace messageSigning.getTrace
      let _ ← standaloneEvaluation.await
      addTrace standaloneEvaluation.getTrace
      let _ ← components.await
      addTrace components.getTrace
      let _ ← fees.await
      addTrace fees.getTrace
      let _ ← subtransaction.await
      addTrace subtransaction.getTrace
      let _ ← balancing.await
      addTrace balancing.getTrace
      let _ ← preparation.await
      addTrace preparation.getTrace
      let _ ← accounting.await
      addTrace accounting.getTrace
      let _ ← provider.await
      addTrace provider.getTrace
      let _ ← evaluation.await
      addTrace evaluation.getTrace
      let _ ← selection.await
      addTrace selection.getTrace
      let _ ← context.await
      addTrace context.getTrace
      let _ ← parameters.await
      addTrace parameters.getTrace
      let _ ← proposals.await
      addTrace proposals.getTrace
      let _ ← protocol.await
      addTrace protocol.getTrace
      let _ ← pool.await
      addTrace pool.getTrace
      let _ ← governance.await
      addTrace governance.getTrace
      let _ ← witnessAssembly.await
      addTrace witnessAssembly.getTrace
      let _ ← scriptWitness.await
      addTrace scriptWitness.getTrace
      let _ ← keyWitness.await
      addTrace keyWitness.getTrace
      let _ ← auxiliary.await
      addTrace auxiliary.getTrace
      let _ ← withdrawals.await
      addTrace withdrawals.getTrace
      let _ ← transactionBuild.await
      addTrace transactionBuild.getTrace
      addTrace (← getLeanTrace)
      let _ ← native.await
      addTrace native.getTrace
      return (← getTrace)

target bridgeLibrary pkg : Dynlib := do
  let object ← bridgeObject.fetch
  let native ← nativeLibrary.fetch
  let nativeDir := (← IO.FS.realPath pkg.dir) / ".lake" / "native" / "lib"
  let library ← buildLeanSharedLib "cometa_lean" (pkg.sharedLibDir / nameToSharedLib "cometa_lean")
    #[object] #[native] #[] #["-ldl", s!"-Wl,-rpath,{nativeDir}"]
    (linkDeps := true)
  -- The bridge links cardano-c itself. Consumers need that library at runtime,
  -- not as a direct link input against Lean's older Linux glibc sysroot.
  library.mapM fun result =>
    pure { result with deps := #[], runtimeOnlyDeps := result.deps }

-- LEAN TARGETS ---------------------------------------------------------------

@[default_target]
lean_lib Cometa where
  moreLinkLibs := #[bridgeLibrary]
  precompileModules := true

lean_lib TestSupport where
  roots := #[`Tests.Transaction, `Tests.TransactionFixtures, `Tests.Output, `Tests.OutputFixtures,
    `Tests.Decoding, `Tests.Assembly, `Tests.Withdrawals, `Tests.Governance, `Tests.Pools, `Tests.Proposals, `Tests.RedeemerPreparation, `Tests.Building, `Tests.Wallet, `Tests.Workflow, `Tests.Primitives, `Tests.Recovery, `Tests.Balancing, `Tests.Accounting, `Tests.Provider, `Tests.Evaluation, `Tests.StandaloneEvaluation, `Tests.CoinSelection, `Tests.Context, `Tests.BatchFee, `Tests.Fees, `Tests.Auxiliary, `Tests.WitnessAssembly, `Tests.ScriptWitnesses, `Tests.KeyWitnesses, `Tests.WitnessFixtures]

@[test_driver]
lean_exe cometaTests where
  root := `Tests.Main

lean_exe inspectAddress where
  root := `Examples.InspectAddress

lean_exe inspectTransaction where
  root := `Examples.InspectTransaction

lean_exe buildOutput where
  root := `Examples.BuildOutput

lean_exe buildTransaction where
  root := `Examples.BuildTransaction

lean_exe withdrawRewards where
  root := `Examples.WithdrawRewards

lean_exe buildMetadataTransaction where
  root := `Examples.BuildMetadataTransaction

lean_exe attachKeyWitnesses where
  root := `Examples.AttachKeyWitnesses

lean_exe attachScriptWitnesses where
  root := `Examples.AttachScriptWitnesses

lean_exe buildPlutusTransaction where
  root := `Examples.BuildPlutusTransaction

lean_exe attachBootstrapWitnesses where
  root := `Examples.AttachBootstrapWitnesses

lean_exe buildGovernanceTransaction where
  root := `Examples.BuildGovernanceTransaction

lean_exe buildPoolRegistration where
  root := `Examples.BuildPoolRegistration

lean_exe buildProposalTransaction where
  root := `Examples.BuildProposalTransaction

lean_exe inspectTransactionCosts where
  root := `Examples.InspectTransactionCosts

lean_exe buildContextualTransaction where
  root := `Examples.BuildContextualTransaction

lean_exe selectTransactionInputs where
  root := `Examples.SelectTransactionInputs

lean_exe evaluateTransaction where
  root := `Examples.EvaluateTransaction

lean_exe resolveTransactionContext where
  root := `Examples.ResolveTransactionContext

lean_exe inspectTransactionBalance where
  root := `Examples.InspectTransactionBalance

lean_exe prepareRedeemers where
  root := `Examples.PrepareRedeemers

lean_exe balancePayment where
  root := `Examples.BalancePayment

lean_exe inspectBatchCosts where
  root := `Examples.InspectBatchCosts

lean_exe buildScriptPayment where
  root := `Examples.BuildScriptPayment

lean_exe signTransaction where
  root := `Examples.SignTransaction

lean_exe hostedTests where
  root := `Tests.Hosted

lean_exe connectedPayment where
  root := `Examples.ConnectedPayment

lean_exe nativeWorkflow where
  root := `Examples.NativeWorkflow

lean_exe recoverWallet where
  root := `Examples.RecoverWallet
