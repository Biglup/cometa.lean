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

"""Build the optional pinned Blockfrost plugin; core bindings do not require curl."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
REVISION = "a6f659d780f17b60ebafa170af919cca8173df09"
SHA256 = "2e39bed10fa31f095008e57a3e6e3476b0ad4a7cadda7212c89046344517b45b"


def replace_once(text: str, before: str, after: str) -> str:
    """Refuse patches when the audited upstream context changes."""
    if text.count(before) != 1:
        raise ValueError("Pinned provider patch context changed")
    return text.replace(before, after)


def replace_function(text: str, name: str, source: str) -> str:
    """Replace a complete audited C function body, keeping upstream notices."""
    start = text.index("static cardano_error_t\n" + name + "(")
    brace = text.index("{", start)
    depth = 1
    end = brace + 1
    while depth:
        if text[end] == "{":
            depth += 1
        elif text[end] == "}":
            depth -= 1
        end += 1
    return text[:start] + source + text[end:]


def patch_source(root: Path) -> list[Path]:
    """Apply documented lifetime/absence/pagination fixes to the pinned examples."""
    examples = root / "examples/src"
    providers = examples / "providers"
    header = providers / "blockfrost/common/blockfrost_common.h"
    text = header.read_text().replace("    size_t                  project_id_size;", """    size_t                  project_id_size;
    uint64_t request_timeout_ms;
    uint64_t requests_left;
    uint64_t response_limit;
    uint64_t deadline_ms;
    char endpoint[512];""")
    if "requests_left" not in text:
        raise ValueError("Pinned context layout changed")
    header.write_text(text)
    factory = providers / "blockfrost/blockfrost_provider.c"
    text = factory.read_text()
    text = replace_once(text, "data->base.deallocator   = free;", "data->base.deallocator   = cometa_blockfrost_destroy;")
    text = replace_once(text, "  return data;", "  cometa_blockfrost_initialize(data);\n  return data;")
    text = replace_once(text, "  return cardano_provider_new(impl, provider);", """  cardano_error_t code = cardano_provider_new(impl, provider);
  if (code != CARDANO_SUCCESS) cometa_blockfrost_destroy(context);
  return code;""")
    text = replace_function(text, "resolve_unspent_outputs", (ROOT / "providers/blockfrost_resolve.inc").read_text())
    text = replace_function(text, "await_transaction_confirmation", (ROOT / "providers/blockfrost_confirm.inc").read_text())
    text = text.replace("      return cardano_utxo_list_new(utxo_list);", """      if (*utxo_list != NULL) return CARDANO_ERROR_INVALID_HTTP_REQUEST;
      return cardano_utxo_list_new(utxo_list);""")
    text = text.replace("      cardano_utxo_list_unref(utxo_list);\n    }\n\n    last_results", """      cardano_utxo_list_unref(utxo_list);
      cardano_utxo_list_unref(&current_list);
      return result;
    }

    last_results""")
    text = text.replace("      cardano_utxo_list_unref(&current_list);\n    }\n\n    ++page;", """      cardano_utxo_list_unref(&current_list);
      if (*utxo_list == NULL) return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    }

    ++page;""")
    for name, output in [("resolve_datum", "datum"), ("get_unspent_output_by_nft", "utxo")]:
        start = text.index("static cardano_error_t\n" + name + "(")
        pos = text.index("  if ((response_code != 200U)", start)
        text = text[:pos] + f"""  if (result == CARDANO_SUCCESS && response_code == 404U)
  {{ cardano_buffer_unref(&response_buffer); *{output} = NULL; return CARDANO_SUCCESS; }}

""" + text[pos:]
    text = text.replace("    return CARDANO_ERROR_ELEMENT_NOT_FOUND;", "    *utxo = NULL; return CARDANO_SUCCESS;")
    text = replace_function(text, "evaluate_transaction", """static cardano_error_t
    evaluate_transaction(cardano_provider_impl_t* impl, cardano_transaction_t* tx,
      cardano_utxo_list_t* inputs, cardano_redeemer_list_t** result)
    { (void)impl; (void)tx; (void)inputs; (void)result; return CARDANO_ERROR_NOT_IMPLEMENTED; }
    """)
    text = text.replace('    cardano_utils_set_error_message(provider_impl, "Invalid JSON response");',
                        '    cardano_json_object_unref(&parsed_json);\n    cardano_utils_set_error_message(provider_impl, "Invalid JSON response");')
    text = text.replace("cardano_json_object_array_get(parsed_json, 0)", "cardano_json_object_array_get_ex(parsed_json, 0)")
    factory.write_text(text)
    parameters = providers / "blockfrost/parsers/blockfrost_pparam_parser.c"
    parameters.write_text(parameters.read_text().replace('"coins_per_utxo_word"', '"coins_per_utxo_size"'))
    script_parser = providers / "blockfrost/parsers/blockfrost_script_parser.c"
    text = script_parser.read_text()
    text = replace_once(text,
        "  cardano_error_t result = cardano_native_script_from_json(json, size, &native_script);",
        """  cardano_json_object_t* envelope = cardano_json_object_parse(json, size);
  cardano_json_object_t* value = NULL;
  if (envelope == NULL || !cardano_json_object_get_ex(envelope, "json", 4, &value))
  { cardano_json_object_unref(&envelope); return CARDANO_ERROR_INVALID_JSON; }
  size_t length = 0;
  const char* encoded = cardano_json_object_to_json_string(value, CARDANO_JSON_FORMAT_COMPACT, &length);
  cardano_error_t result = cardano_native_script_from_json(encoded, length > 0 ? length - 1 : 0, &native_script);
  cardano_json_object_unref(&envelope);""")
    text = replace_once(text, "  if (result != CARDANO_SUCCESS)\n  {\n    cardano_script_unref(script);",
        """  if (result == CARDANO_SUCCESS)
  {
    cardano_blake2b_hash_t* expected = NULL;
    cardano_blake2b_hash_t* actual = cardano_script_get_hash(*script);
    result = cardano_blake2b_hash_from_hex(script_hash, script_hash_len, &expected);
    if (result == CARDANO_SUCCESS && !cardano_blake2b_hash_equals(expected, actual))
      result = CARDANO_ERROR_INVALID_ARGUMENT;
    cardano_blake2b_hash_unref(&actual);
    cardano_blake2b_hash_unref(&expected);
  }
  if (result != CARDANO_SUCCESS)
  {
    cardano_script_unref(script);""")
    script_parser.write_text(text)
    utxos = providers / "blockfrost/parsers/blockfrost_utxos_parser.c"
    utxos.write_text(utxos.read_text().replace("cardano_json_object_array_get(parsed_json, i)",
                                             "cardano_json_object_array_get_ex(parsed_json, i)"))
    # Retain only the six utility declarations used by provider code. Logging and
    # example CLI/key helpers are not compiled into the provider plugin.
    shutil.copyfile(ROOT / "providers/utils.h", examples / "utils/utils.h")
    return [factory, providers / "blockfrost/common/blockfrost_url_builders.c",
            *[path for path in sorted((providers / "blockfrost/parsers").glob("*.c"))
              if path.name != "blockfrost_tx_eval_parser.c"]]


def main() -> None:
    """Verify immutable upstream source, compile privately, then replace the plugin."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    subprocess.run([sys.executable, str(ROOT / "scripts/setup-native.py"), "--ensure"], check=True)
    output = args.output or ROOT / ".lake/providers" / ("libcometa_blockfrost.dylib" if sys.platform == "darwin" else "libcometa_blockfrost.so")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="cometa-blockfrost-", dir=output.parent) as directory:
        temporary = Path(directory)
        archive = temporary / "source.tar.gz"
        if args.archive:
            shutil.copyfile(args.archive, archive)
        else:
            with urllib.request.urlopen(f"https://api.github.com/repos/Biglup/cardano-c/tarball/{REVISION}", timeout=120) as response, archive.open("wb") as dest:
                shutil.copyfileobj(response, dest)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
            raise ValueError("Pinned Blockfrost source archive SHA256 mismatch")
        with tarfile.open(archive) as source:
            source.extractall(temporary, filter="data")
        upstream = next(temporary.glob("Biglup-cardano-c-*"))
        sources = patch_source(upstream)
        native = ROOT / ".lake/native"
        flags = subprocess.check_output(["pkg-config", "--cflags", "--libs", "libcurl"], text=True).split()
        command = [os.environ.get("CC", "cc"), "-std=c11", "-fPIC", "-shared", "-O2", "-pthread",
                   "-I" + str(native / "include"), "-I" + str(ROOT / "cbits"),
                   "-I" + str(upstream / "examples/src/providers"), "-I" + str(upstream / "examples/src/utils"),
                   *map(str, sources), str(ROOT / "providers/blockfrost_transport.c"),
                   "-L" + str(native / "lib"), "-Wl,-rpath," + str(native / "lib"), "-lcardano-c", *flags,
                   "-o", str(temporary / output.name)]
        subprocess.run(command, check=True)
        (temporary / output.name).replace(output)
    print(f"Built pinned native Blockfrost plugin: {output}")


if __name__ == "__main__":
    main()
