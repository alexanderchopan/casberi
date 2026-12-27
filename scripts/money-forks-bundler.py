#!/usr/bin/env python3
"""money-forks-bundler.py — an ERC-4337 bundler for the private copies of
Ethereum and Base that `money-forks.sh` runs, and for nothing else.

It answers the five calls the app makes (price, estimate, send, receipt and
the entry points it serves), and puts an operation on the chain by calling the
real EntryPoint v0.7 from one of anvil's own accounts. It only ever speaks to
127.0.0.1. What a public bundler also checks (storage rules, its own gas
floors) it does not, so passing here does not prove Pimlico takes it.

  money-forks-bundler.py <port> <chainId>=<anvil port> [...]
"""
import json, subprocess, sys, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

EP = "0x0000000071727De22E5E9d8BAf0edAc6f37da032"
FROM = "0x70997970C51812dc3A010C7d01b50e0d17dc79C8"   # anvil's second account, unlocked
TAKES = "0x00000000000000000000000000000000Ca5be219"  # the fees, to nobody
OP = "(address,uint256,bytes,bytes,bytes32,uint256,bytes32,bytes,bytes)"
EVENT = "0x49628fd1471006c1482da88028e9ce4dbb080b815c9b0344d39e5a8e6ec1419f"  # UserOperationEvent
chains, sent = {}, {}


class Refused(Exception):
    pass


def rpc(chain, method, params):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode()
    req = urllib.request.Request(f"http://127.0.0.1:{chains[chain]}", body, {"Content-Type": "application/json"})
    out = json.load(urllib.request.urlopen(req, timeout=90))
    if "error" in out:
        raise Refused(out["error"].get("message", "") + " " + json.dumps(out["error"].get("data", "")))
    return out["result"]


def cast(*args):
    p = subprocess.run(["cast", *args], capture_output=True, text=True)
    if p.returncode:
        raise Refused(p.stderr.strip()[:300])
    return p.stdout.strip()


def n(op, key):
    return int(op.get(key) or "0x0", 16)


def pair(hi, lo):
    return "0x" + f"{hi:032x}{lo:032x}"


def packed(op):
    init = (op["factory"] + op.get("factoryData", "0x")[2:]) if op.get("factory") else "0x"
    pays = "0x"
    if op.get("paymaster"):
        pays = (op["paymaster"] + pair(n(op, "paymasterVerificationGasLimit"), n(op, "paymasterPostOpGasLimit"))[2:]
                + op.get("paymasterData", "0x")[2:])
    return (f'({op["sender"]},{n(op, "nonce")},{init},{op["callData"]},'
            f'{pair(n(op, "verificationGasLimit"), n(op, "callGasLimit"))},{n(op, "preVerificationGas")},'
            f'{pair(n(op, "maxPriorityFeePerGas"), n(op, "maxFeePerGas"))},{pays},{op["signature"]})')


def words(error):
    """The AA code inside FailedOp's bytes, as a bundler words it."""
    import re
    for run in re.findall(r"0x([0-9a-f]{64,})", error):
        text = bytes.fromhex(run[: len(run) // 2 * 2]).decode("latin1")
        code = re.search(r"AA\d\d[ -~]*", text)
        if code:
            return "UserOperation reverted during simulation with reason: " + code.group(0)
    return error[:300]


def answer(chain, method, params):
    if method == "eth_supportedEntryPoints":
        return [EP]
    if method == "eth_chainId":
        return hex(chain)
    if method == "pimlico_getUserOperationGasPrice":
        # The block's own base fee, doubled: anvil's eth_gasPrice adds a
        # 1 gwei tip, a hundred times what Base costs.
        base = int(rpc(chain, "eth_getBlockByNumber", ["latest", False])["baseFeePerGas"], 16)
        tip = max(base // 10, 1)
        tier = {"maxFeePerGas": hex(base * 2 + tip), "maxPriorityFeePerGas": hex(tip)}
        return {"slow": tier, "standard": tier, "fast": tier}
    if method == "eth_estimateUserOperationGas":
        op = params[0]
        # An account not made yet can't be estimated. A Privacy Pools deposit is the
        # dearest first move, and takes more as its pool grows.
        call = 4_000_000
        if not op.get("factory"):
            call = int(rpc(chain, "eth_estimateGas", [{"from": EP, "to": op["sender"], "data": op["callData"]}]), 16) * 13 // 10
        out = {"preVerificationGas": hex(80_000), "verificationGasLimit": hex(2_500_000 if op.get("factory") else 900_000),
               "callGasLimit": hex(call)}
        if op.get("paymaster"):
            out |= {"paymasterVerificationGasLimit": hex(250_000), "paymasterPostOpGasLimit": hex(120_000)}
        return out
    if method == "eth_sendUserOperation":
        op = params[0]
        tuple_ = packed(op)
        opid = rpc(chain, "eth_call", [{"to": EP, "data": cast("calldata", f"getUserOpHash({OP})", tuple_)}, "latest"])
        tx = {"from": FROM, "to": EP, "gas": hex(12_000_000), "data": cast("calldata", f"handleOps({OP}[],address)", f"[{tuple_}]", TAKES)}
        try:
            rpc(chain, "eth_call", [tx, "latest"])
        except Refused as e:
            raise Refused(words(str(e)))
        sent[opid.lower()] = (chain, rpc(chain, "eth_sendTransaction", [tx]))
        print("sent", chain, opid, flush=True)
        return opid
    if method == "eth_getUserOperationReceipt":
        known = sent.get(params[0].lower())
        receipt = known and rpc(chain, "eth_getTransactionReceipt", [known[1]])
        if not receipt:
            return None
        for log in receipt["logs"]:
            if log["topics"][0] == EVENT and log["topics"][1].lower() == params[0].lower():
                ok = int(log["data"][2 + 64:2 + 128], 16) == 1
                print("landed" if ok else "reverted", chain, params[0], flush=True)
                return {"userOpHash": params[0], "success": ok, "receipt": receipt}
        return {"userOpHash": params[0], "success": False, "receipt": receipt}
    raise Refused(f"the method {method} does not exist")


class Door(BaseHTTPRequestHandler):
    def do_POST(self):
        ask = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        out = {"jsonrpc": "2.0", "id": ask.get("id")}
        try:
            out["result"] = answer(int(self.path.strip("/")), ask["method"], ask.get("params", []))
        except Exception as e:  # said to the app, as a bundler says a refusal
            out["error"] = {"code": -32500, "message": str(e)}
            print("refused", self.path, ask["method"], str(e)[:300], flush=True)
        body = json.dumps(out).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    for pairing in sys.argv[2:]:
        c, p = pairing.split("=")
        chains[int(c)] = int(p)
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Door).serve_forever()
