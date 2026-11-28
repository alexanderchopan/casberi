#!/usr/bin/env python3
"""aztec-drift.py — is Casberi still in step with Aztec? (prd §2012)

Keyless. Asks two things and compares them with what Casberi pins:

  1. Aztec's mainnet node (node_getNodeInfo): its rollupVersion against the pin
     in tools/aztec-engine/src/private-fees.js, and every L1 and protocol
     contract address against scripts/aztec-drift.json. A difference means the
     NETWORK moved under the engine (v5 → v6 was one): sends, Shield and
     staking stop until the engine is rebuilt for it. That is a `network:` line.
  2. npm's `latest` for each @aztec-labs package the engine pins in
     tools/aztec-engine/package.json. A newer release is an `sdk:` line; a new
     MAJOR is an `upgrade:` line, because Aztec ships a major with the network
     upgrade it belongs to, so it is the warning before the network moves.

Exit 0: in step. 1: drift (each line names what moved and what to change).
2: Aztec's node or npm did not answer, so nothing was checked.

    python3 scripts/aztec-drift.py            # the check (nightly, in live-integrations.sh)
    python3 scripts/aztec-drift.py --self-test
"""
import json, re, sys, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NODE = "https://aztec-mainnet.drpc.org"
NPM = "https://registry.npmjs.org/"
PINS = ROOT / "tools/aztec-engine/package.json"
FEES = ROOT / "tools/aztec-engine/src/private-fees.js"
BASE = ROOT / "scripts/aztec-drift.json"


def pinned_rollup(src):
    m = re.search(r"rollupVersion:\s*(\d+)n", src)
    return int(m.group(1)) if m else None


def pinned_packages(pkg):
    deps = {**pkg.get("dependencies", {}), **pkg.get("devDependencies", {})}
    return {k: v.lstrip("^~") for k, v in deps.items() if k.startswith("@aztec-labs/")}


def ver(s):
    m = re.match(r"(\d+)\.(\d+)\.(\d+)$", s or "")
    return tuple(map(int, m.groups())) if m else None


def compare(info, rollup, base, pins, latest):
    """Pure: the drift lines for one reading. `latest` maps package → npm latest."""
    out = []
    if rollup is None:
        out.append("network: no rollupVersion is pinned in private-fees.js (the line this reads moved)")
    elif info.get("rollupVersion") != rollup:
        out.append(f"network: the node is on rollup {info.get('rollupVersion')} (node {info.get('nodeVersion')}), "
                   f"the engine pins {rollup} — Aztec upgraded; bump @aztec-labs, re-pin rollupVersion and re-baseline aztec-drift.json")
    if info.get("l1ChainId") != base.get("l1ChainId"):
        out.append(f"network: the node settles on L1 chain {info.get('l1ChainId')}, not {base.get('l1ChainId')}")
    for group in ("l1ContractAddresses", "protocolContractAddresses"):
        now = {k: str(v).lower() for k, v in (info.get(group) or {}).items()}
        was = base.get(group, {})
        for k in sorted(set(now) | set(was)):
            if now.get(k) != was.get(k):
                out.append(f"network: {k} is {now.get(k, 'gone')}, aztec-drift.json has {was.get(k, 'none')}")
    for name, have in sorted(pins.items()):
        new = latest.get(name)
        h, n = ver(have), ver(new)
        if not n:
            out.append(f"sdk: npm names no release for {name}")
        elif h and n > h:
            kind = "upgrade" if n[0] > h[0] else "sdk"
            out.append(f"{kind}: {name} {new} is out, the engine pins {have}")
    return out


def get(url, body=None):
    req = urllib.request.Request(url, data=json.dumps(body).encode() if body else None,
                                 headers={"content-type": "application/json", "user-agent": "casberi-checks"})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)


def check():
    pins = pinned_packages(json.loads(PINS.read_text()))
    rollup = pinned_rollup(FEES.read_text())
    base = json.loads(BASE.read_text())
    try:
        info = get(NODE, {"jsonrpc": "2.0", "id": 1, "method": "node_getNodeInfo", "params": []})["result"]
        latest = {n: get(NPM + n.replace("/", "%2f"))["dist-tags"].get("latest") for n in pins}
    except Exception as e:
        print(f"aztec-drift: Aztec's node or npm did not answer ({e})")
        return 2
    lines = compare(info, rollup, base, pins, latest)
    for l in lines:
        print(l)
    print(f"aztec-drift: node {info.get('nodeVersion')}, rollup {info.get('rollupVersion')} — "
          + ("in step" if not lines else f"{len(lines)} drift line(s)"))
    return 1 if lines else 0


def self_test():
    base = {"l1ChainId": 1, "l1ContractAddresses": {"rollupAddress": "0xaa"}, "protocolContractAddresses": {"feeJuice": "0x05"}}
    info = {"rollupVersion": 7, "nodeVersion": "6.0.0", "l1ChainId": 1,
            "l1ContractAddresses": {"rollupAddress": "0xAA"}, "protocolContractAddresses": {"feeJuice": "0x05"}}
    pins = {"@aztec-labs/aztec.js": "6.0.0"}
    cases = [
        ("in step", compare(info, 7, base, pins, {"@aztec-labs/aztec.js": "6.0.0"}), []),
        ("address case is not drift", compare(info, 7, base, pins, {"@aztec-labs/aztec.js": "6.0.0"}), []),
        ("rollup moved", compare({**info, "rollupVersion": 8}, 7, base, pins, {"@aztec-labs/aztec.js": "6.0.0"}), ["network"]),
        ("no rollup pin", compare(info, None, base, pins, {"@aztec-labs/aztec.js": "6.0.0"}), ["network"]),
        ("rollup contract moved", compare({**info, "l1ContractAddresses": {"rollupAddress": "0xbb"}}, 7, base, pins,
                                          {"@aztec-labs/aztec.js": "6.0.0"}), ["network"]),
        ("contract gone", compare({**info, "protocolContractAddresses": {}}, 7, base, pins, {"@aztec-labs/aztec.js": "6.0.0"}), ["network"]),
        ("other L1", compare({**info, "l1ChainId": 11155111}, 7, base, pins, {"@aztec-labs/aztec.js": "6.0.0"}), ["network"]),
        ("minor out", compare(info, 7, base, pins, {"@aztec-labs/aztec.js": "6.1.0"}), ["sdk"]),
        ("major out", compare(info, 7, base, pins, {"@aztec-labs/aztec.js": "7.0.0"}), ["upgrade"]),
        ("older latest is fine", compare(info, 7, base, pins, {"@aztec-labs/aztec.js": "5.9.0"}), []),
        ("no release named", compare(info, 7, base, pins, {}), ["sdk"]),
    ]
    bad = []
    for name, got, want in cases:
        kinds = [l.split(":")[0] for l in got]
        if kinds != want:
            bad.append(f"{name}: got {got}, want kinds {want}")
    # The real pins must still be readable, or the check is checking nothing.
    if pinned_rollup(FEES.read_text()) is None:
        bad.append("private-fees.js: no rollupVersion pin found")
    if not pinned_packages(json.loads(PINS.read_text())):
        bad.append("package.json: no @aztec-labs pins found")
    b = json.loads(BASE.read_text())
    if not b.get("l1ContractAddresses", {}).get("rollupAddress"):
        bad.append("aztec-drift.json: no rollupAddress in the baseline")
    for l in bad:
        print("  ✗ " + l)
    print("aztec-drift self-test: " + ("OK" if not bad else f"{len(bad)} failure(s)"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(self_test() if "--self-test" in sys.argv else check())
