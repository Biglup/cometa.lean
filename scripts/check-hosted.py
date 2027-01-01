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

"""Exercise the optional plugin with synthetic loopback HTTP, never a public API."""
import argparse
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import subprocess
import tempfile
import threading
import time
from urllib.parse import urlparse, parse_qs

ROOT = Path(__file__).resolve().parents[1]
ADDRESS = "addr_test1vz2fxv2umyhttkxyxp8x0dlpdt3k6cwng5pxj3jhsydzerspjrlsz"
ASSET = "01" * 28 + "41"
TOKEN = "SyntheticLocalFixtureOnly123"
MODES = ["params", "badparams", "badmodels", "address", "pagination", "pageerror", "budget", "size",
         "timeout", "http", "badjson", "missing", "datum", "baddatum", "absentdatum",
         "rewards", "resolve", "spent", "confirm", "pending", "submit", "wrongid",
         "asset", "nft", "absentnft", "script", "badscript", "exception"]
MODES += ["eval", "evalasset", "evalref", "evalhash", "evalnative", "evalmissing",
          "evalextra", "evalpointer", "evalnegative", "evalfailure", "evalover", "evalbadjson", "evalhttp"]


def parameters() -> dict:
    """Synthetic protocol-10 response, including all governance thresholds."""
    result = dict(min_fee_a=44, min_fee_b=155381, max_block_size=90112, max_tx_size=16384,
                  max_block_header_size=1100, key_deposit="2000000", pool_deposit="500000000",
                  e_max=18, n_opt=500, a0=0.3, rho=0.003, tau=0.2, protocol_major_ver=10,
                  protocol_minor_ver=0, coins_per_utxo_size="4310", min_pool_cost="170000000",
                  cost_models_raw={}, price_mem=0.0577, price_step=0.0000721,
                  max_tx_ex_mem="14000000", max_tx_ex_steps="10000000000",
                  max_block_ex_mem="62000000", max_block_ex_steps="20000000000",
                  max_val_size="5000", collateral_percent=150, max_collateral_inputs=3,
                  committee_min_size=0, committee_max_term_length=146, gov_action_lifetime=6,
                  gov_action_deposit="100000000000", drep_deposit="500000000", drep_activity=20,
                  min_fee_ref_script_cost_per_byte=15)
    for name in ["pvt_motion_no_confidence", "pvt_committee_normal", "pvt_committee_no_confidence",
                 "pvt_hard_fork_initiation", "pvt_p_p_security_group", "dvt_motion_no_confidence",
                 "dvt_committee_normal", "dvt_committee_no_confidence", "dvt_update_to_constitution",
                 "dvt_hard_fork_initiation", "dvt_p_p_network_group", "dvt_p_p_economic_group",
                 "dvt_p_p_technical_group", "dvt_p_p_gov_group", "dvt_treasury_withdrawal"]:
        result[name] = 0.5
    return result


def output(index: int = 0, asset: bool = False, script: bool = False) -> dict:
    """One synthetic output; script CBOR/hash are independent native-script vectors."""
    result = dict(address=ADDRESS, tx_hash="00" * 32, output_index=index,
                  amount=[dict(unit="lovelace", quantity="5000000")])
    if asset:
        result["amount"].append(dict(unit=ASSET, quantity="1"))
    if script:
        encoded = bytes.fromhex("008200581c" + "01" * 28)
        result["reference_script_hash"] = hashlib.blake2b(encoded, digest_size=28).hexdigest()
    return result


class Handler(BaseHTTPRequestHandler):
    """Deterministic API fixture; no credential or response body is logged."""
    mode = ""
    requests: list[str] = []
    failures: list[str] = []

    def log_message(self, format: str, *args: object) -> None:
        pass

    def respond(self, code: int, body: object) -> None:
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        try:
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self) -> None:
        self.requests.append(self.path)
        if self.headers.get("project_id") != TOKEN:
            self.failures.append("project_id transport mismatch")
            self.respond(403, {})
            return
        path = urlparse(self.path).path
        mode = self.mode
        if mode == "timeout":
            time.sleep(0.15)
        if mode == "http":
            self.respond(429, {"message": TOKEN})
        elif mode == "badjson":
            self.respond(200, "wrong top-level shape")
        elif path == "/epochs/latest/parameters":
            self.respond(200, {**parameters(), "cost_models_raw": "invalid"} if mode == "badmodels" else
                         parameters() if mode == "params" else {"protocol_major_ver": 10})
        elif path.startswith("/scripts/datum/"):
            self.respond(404 if mode == "absentdatum" else 200,
                         {"cbor": "182b" if mode == "baddatum" else "182a"})
        elif path.startswith("/scripts/"):
            if path.endswith("/json"):
                self.respond(200, {"json": {"type": "sig", "keyHash": ("02" if mode == "badscript" else "01") * 28}})
            else:
                self.respond(200, {"type": "timelock"})
        elif path.startswith("/accounts/"):
            self.respond(200, {"withdrawable_amount": "1234"})
        elif path.startswith("/assets/"):
            self.respond(404 if mode == "absentnft" else 200, [{"address": ADDRESS, "quantity": "1"}])
        elif path.startswith("/txs/"):
            if path.endswith("/utxos"):
                self.respond(200, {"outputs": [output()]})
            else:
                self.respond(404 if mode == "pending" else 200, {})
        elif path.startswith("/addresses/"):
            page = int(parse_qs(urlparse(self.path).query).get("page", ["1"])[0])
            if mode in {"pagination", "budget", "pageerror"}:
                self.respond(500 if mode == "pageerror" and page > 1 else 200,
                             [output(index) for index in range(100)] if page == 1 else [])
            elif mode == "missing":
                self.respond(200, [{"address": ADDRESS}])
            else:
                self.respond(200, [] if mode == "spent" else
                             [output(asset=mode in {"asset", "nft"}, script=mode in {"script", "badscript"})])
        else:
            self.failures.append("unexpected endpoint: " + path)
            self.respond(500, {})

    def do_POST(self) -> None:
        self.requests.append(self.path)
        data = self.rfile.read(int(self.headers.get("Content-Length", "0")))
        if self.path == "/utils/txs/evaluate/utxos":
            if self.headers.get("project_id") != TOKEN or self.headers.get("Content-Type") != "application/json":
                self.failures.append("evaluation headers mismatch")
            try:
                request = json.loads(data)
                inputs = request["additionalUtxoSet"]
                if set(request) != {"cbor", "additionalUtxoSet"} or len(bytes.fromhex(request["cbor"])) == 0:
                    self.failures.append("evaluation transaction encoding mismatch")
                if len(inputs) != 1 or inputs[0][0] != {"id": "00" * 32, "index": 0}:
                    self.failures.append("evaluation UTxO reference mismatch")
                output_value = inputs[0][1]
                if output_value["value"]["ada"]["lovelace"] != 5000000:
                    self.failures.append("evaluation UTxO output mismatch")
                if self.mode == "evalhash":
                    if len(output_value["datumHash"]) != 64 or "datum" in output_value:
                        self.failures.append("evaluation datum hash mismatch")
                elif output_value["datum"] != "182a":
                    self.failures.append("evaluation inline datum mismatch")
                if self.mode == "evalasset" and output_value["value"]["01" * 28]["41"] != 2:
                    self.failures.append("evaluation asset mismatch")
                if self.mode == "evalref" and output_value["script"]["language"] != "plutus:v3":
                    self.failures.append("evaluation reference script mismatch")
            except (KeyError, IndexError, TypeError, ValueError) as error:
                self.failures.append("malformed evaluation request: " + type(error).__name__)
            if self.mode == "evalnative":
                self.failures.append("unsupported native script reached HTTP")
            if self.mode == "evalhttp":
                self.respond(429, {"message": TOKEN})
            elif self.mode == "evalbadjson":
                self.respond(200, {"result": []})
            elif self.mode == "evalfailure":
                self.respond(200, {"result": {"EvaluationFailure": {}}})
            else:
                budgets = {"spend:0": {"memory": 17, "steps": 23}}
                if self.mode == "evalmissing":
                    budgets = {}
                elif self.mode == "evalextra":
                    budgets["mint:0"] = {"memory": 1, "steps": 1}
                elif self.mode == "evalpointer":
                    budgets = {"spend:+0": budgets["spend:0"]}
                elif self.mode == "evalnegative":
                    budgets["spend:0"]["memory"] = -1
                elif self.mode == "evalover":
                    budgets["spend:0"]["memory"] = 1001
                self.respond(200, {"result": {"EvaluationResult": budgets}})
            return
        # Native empty body {0: [], 1: [], 2: 0}, outer [body, {}, true, null].
        expected = bytes.fromhex("84a300d901028001800200a0f5f6")
        if self.path != "/tx/submit" or self.headers.get("project_id") != TOKEN or data != expected:
            self.failures.append("submission bytes/headers mismatch: " + data.hex())
        if self.headers.get("Content-Type") != "application/cbor":
            self.failures.append("submission content type mismatch")
        digest = hashlib.blake2b(bytes.fromhex("a300d901028001800200"), digest_size=32).hexdigest()
        self.respond(200, "00" * 32 if self.mode == "wrongid" else digest)


def main() -> None:
    """Run each isolated scope and enforce bounded HTTP traffic and redaction."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--valgrind", action="store_true")
    parser.add_argument("--mode", choices=MODES)
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        with tempfile.TemporaryDirectory(prefix="cometa-hosted-") as directory:
            token = Path(directory) / "synthetic-token"
            token.write_text(TOKEN)
            for mode in [args.mode] if args.mode else MODES:
                Handler.mode, Handler.requests, Handler.failures = mode, [], []
                command = [str(ROOT / ".lake/build/bin/hostedTests"),
                           str(ROOT / ".lake/providers/libcometa_blockfrost.so"),
                           f"http://127.0.0.1:{server.server_port}/", mode, str(token)]
                if args.valgrind:
                    command = ["valgrind", "--error-exitcode=99", "--leak-check=full",
                               "--errors-for-leak-kinds=definite", "--show-leak-kinds=definite", *command]
                result = subprocess.run(["lake", "env", *command], cwd=ROOT, text=True, capture_output=True, timeout=120)
                if TOKEN in result.stdout + result.stderr:
                    raise RuntimeError("credential appeared in diagnostics")
                print(result.stdout, end="", flush=True)
                if result.returncode or Handler.failures:
                    raise RuntimeError(result.stderr + str(Handler.failures))
                if mode == "budget" and len(Handler.requests) != 1:
                    raise RuntimeError("request budget was not enforced")
                if mode == "pagination" and len(Handler.requests) != 2:
                    raise RuntimeError("pagination did not fetch its terminating page")
    finally:
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    main()
