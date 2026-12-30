#!/usr/bin/env python3
"""What Tacit changed since a date, and where Casberi no longer matches it.

Tacit ships many times a day. Its wallet code is vendored at pinned hashes
(`tools/tacit-engine/upstream.json`), so nothing told us when it closed a
pool, moved a contract or opened a new way in: each was carried here by hand.
This reads Tacit's public repository and says four things:

  1. doors     — what Tacit's own app takes deposits into (`dapp/deposit-pause.js`)
                 against what Casberi offers (`TacitFirstPool.takesDeposits`).
  2. contracts — Starfish's addresses, tokens and pay coins on Tacit's main
                 against the vendored copy: one moved, set or added.
  3. vendored  — the files Casberi carries that Tacit has since changed.
  4. commits   — what landed since the date, by area; the areas Casberi
                 carries are listed, the rest (chat, shop, crowd) are counted.

CONTRACT:
  * WARN-ONLY. Always exits 0: a change upstream is something to read, not a
    broken build. Not a ship gate.
  * A part that could not be read says "not reached", never "unchanged".
  * It edits nothing. Tacit's files are read as text and never run.
  * Keyless, and nothing of the user's is sent: one anonymous clone of a
    public repository, history only.

Usage:
  python3 scripts/tacit-upstream.py                    since two days ago
  python3 scripts/tacit-upstream.py --since 2026-12-29
  python3 scripts/tacit-upstream.py --self-test

Stdlib only.
"""
import datetime
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
ENGINE = ROOT / "tools" / "tacit-engine"
MARKER = ENGINE / "upstream.json"
SWITCH = ROOT / "Casberi" / "Casberi" / "Model" / "TacitSwap.swift"
PAUSE = "dapp/deposit-pause.js"
STARFISH = "dapp/starfish/wallet/starfish-v2.js"

# A commit's subject starts with its area. These are the ones Casberi carries.
CARRIED = {"starfish", "swap", "app", "front", "farm", "tide", "pool", "wallet", "contracts", "relay", "node",
           "leader", "bridge", "tac", "v2", "zap", "move", "gift", "names", "wei"}
# Where a change can move money Casberi sends: named first, whatever its area.
# Carried on purpose after Tacit dropped it (the farm join reads it): not news each night.
KEPT = {"dapp/farm/zap.js"}
URGENT = ("contracts/starfish/src/", "contracts/starfish-swapzap/", "contracts/src/", "contracts/poolv2/", "contracts/deployments/", PAUSE)


class Unreached(Exception):
    """Something the check needs could not be read."""


# ---------------------------------------------------------------- pure parts

def doors(pause_js):
    """What Tacit's app takes, from deposit-pause.js. None where a line is gone."""
    paused = re.search(r"export const DEPOSITS_PAUSED = (true|false);", pause_js)
    first = re.search(r"export const v1DepositsOpen = \(\) => ([^;]+);", pause_js)
    cap = re.search(r"export const DEPOSIT_CAP_WEI = ([^;]+);", pause_js)
    return {
        "paused": None if not paused else paused.group(1) == "true",
        # Shut, it is open only to a test that sets the switch by hand.
        "firstPool": None if not first else "__TACIT_V1_DEPOSITS__" not in first.group(1),
        "cap": cap.group(1).strip() if cap else None,
    }


def ours_takes(swift):
    """`TacitFirstPool.takesDeposits`, or None when the line is gone."""
    m = re.search(r"enum TacitFirstPool \{\s*static let takesDeposits = (true|false)", swift)
    return None if not m else m.group(1) == "true"


def door_lines(theirs, ours, was=None):
    """Lines for each door that differs from Casberi, or from how it stood before."""
    lines = []
    if theirs["firstPool"] is None:
        lines.append("Tacit's switch for its first pool is gone from deposit-pause.js: read how it decides now")
    elif ours is None:
        lines.append("Casberi's switch for Tacit's first pool could not be read")
    elif theirs["firstPool"] != ours:
        lines.append(f"Tacit's first pool: Tacit {'takes' if theirs['firstPool'] else 'takes no'} new money, "
                     f"Casberi {'offers it' if ours else 'does not offer it'}")
    if theirs["paused"] is None:
        lines.append("Tacit's pause switch is gone from deposit-pause.js")
    elif theirs["paused"]:
        lines.append("Tacit has every deposit screen hidden (DEPOSITS_PAUSED)")
    if was:
        if was.get("cap") != theirs["cap"]:
            lines.append(f"the most one ETH deposit may be: {was.get('cap')} → {theirs['cap']}")
        if was.get("paused") is False and theirs["paused"] is False and was.get("firstPool") != theirs["firstPool"] \
                and theirs["firstPool"] == ours:
            lines.append("Tacit's first pool changed since the date, and Casberi already matches")
    return lines


def deployment(starfish_js, name="beta"):
    """The live deployment's addresses by key, and Starfish's tokens and pay coins."""
    table = starfish_js.find("V2_DEPLOYMENTS =")
    block = starfish_js[table:starfish_js.find("export const V2_CONTRACTS", table)] if table >= 0 else ""
    # One deployment: from its name to the brace that closes it, at its own indent.
    m = re.search(r"\n  " + name + r": (?:Object\.freeze\()?\{\n(.*?)\n  \}", block, re.S)
    if not m:
        return None
    body = m.group(1)
    found = re.findall(r"^\s*(\w+): '(0x[0-9a-fA-F]{40}|)'", body, re.M)
    unset = lambda v: not v or not v.strip("0x")  # '' or the zero address: not deployed yet
    listed = lambda const: re.findall(r"symbol: '(\w+)'", (re.search(const + r" = Object\.freeze\(\[(.*?)\]\)", starfish_js, re.S) or [None, ""])[1])
    return {
        "addresses": {k: v.lower() for k, v in found if not unset(v)},
        "unset": sorted(k for k, v in found if unset(v)),
        "assets": listed("V2_ASSETS"),
        "pay": listed("STABLE_PAY"),
    }


def contract_lines(ours, theirs):
    lines = []
    a, b = ours["addresses"], theirs["addresses"]
    for k in sorted(set(a) | set(b)):
        if k not in a:
            lines.append(f"`{k}` is new or newly set: {b[k]}")
        elif k not in b:
            lines.append(f"`{k}` is gone or unset (Casberi has {a[k]})")
        elif a[k] != b[k]:
            lines.append(f"`{k}` moved {a[k]} → {b[k]}")
    for what, key in (("token", "assets"), ("pay coin", "pay")):
        for s in theirs[key]:
            if s not in ours[key]:
                lines.append(f"new Starfish {what}: {s}")
        for s in ours[key]:
            if s not in theirs[key]:
                lines.append(f"Starfish {what} removed: {s}")
    return lines


def blob_id(data):
    """git's own name for a file's bytes, so a vendored file is compared with no download."""
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def stale(files, tree, local):
    """(changed, gone): vendored files Tacit's main no longer has as Casberi carries them.

    files: upstream.json's map. tree: path → blob id on Tacit's main.
    local: vendor path → blob id of the bytes on disk.
    """
    changed, gone = [], []
    for vendor, entry in sorted(files.items()):
        src = entry.get("from")
        if not src:
            continue  # built by Tacit from several files: nothing to compare it with
        if src not in tree:
            if src not in KEPT:
                gone.append(src)
        elif tree[src] != local.get(vendor):
            changed.append(src)
    return changed, gone


def area(subject):
    m = re.match(r"([A-Za-z0-9_-]+):", subject)
    return m.group(1).lower() if m else "other"


def group(commits):
    """Commits by area. commits: [(hash, date, subject, [paths])]. Returns (urgent, carried, counts)."""
    urgent, carried, counts = [], [], {}
    for h, day, subject, paths in commits:
        a = area(subject)
        counts[a] = counts.get(a, 0) + 1
        hit = sorted({u for p in paths for u in URGENT if p.startswith(u)})
        if hit:
            urgent.append(f"{h} {day} {subject} [{', '.join(hit)}]")
        elif a in CARRIED:
            carried.append(f"{h} {day} {subject}")
    return urgent, carried, counts


def parse_log(text):
    """`git log --format=%x01%h%x02%cs%x02%s --name-only` into commits."""
    out = []
    for chunk in text.split("\x01")[1:]:
        head, _, rest = chunk.partition("\n")
        h, day, subject = head.split("\x02", 2)
        out.append((h, day, subject, [p for p in rest.splitlines() if p.strip()]))
    return out


# ------------------------------------------------------------------- network

def git(*args, cwd=None):
    try:
        return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True, timeout=120).stdout
    except Exception as e:  # noqa: BLE001 — any failure to read is one outcome
        raise Unreached(f"git {args[0]}: {str(e)[:160]}") from None


# -------------------------------------------------------------------- report

def run(since):
    marker = json.loads(MARKER.read_text())
    sections = []

    def section(title, fn):
        try:
            lines = fn()
            sections.append((title, "changed" if lines else "unchanged", lines))
        except Unreached as e:
            sections.append((title, "not reached", [str(e)]))

    with tempfile.TemporaryDirectory() as tmp:
        cloned = True
        try:
            git("clone", "-q", "--bare", "--filter=blob:none", "--single-branch", "--branch", "main", marker["repository"], tmp)
            head = git("rev-parse", "main", cwd=tmp).strip()
        except Unreached as e:
            cloned, why, head = False, str(e), "?"

        def need():
            if not cloned:
                raise Unreached(why)

        def check_doors():
            need()
            now = doors(git("show", f"main:{PAUSE}", cwd=tmp))
            before = git("rev-list", "-1", f"--before={since}T00:00:00", "main", cwd=tmp).strip()
            was = doors(git("show", f"{before}:{PAUSE}", cwd=tmp)) if before else None
            return door_lines(now, ours_takes(SWITCH.read_text()), was)

        def check_contracts():
            need()
            ours = deployment((ENGINE / "vendor" / STARFISH).read_text())
            theirs = deployment(git("show", f"main:{STARFISH}", cwd=tmp))
            if ours is None or theirs is None:
                raise Unreached("Starfish's deployment could not be read from starfish-v2.js")
            return contract_lines(ours, theirs)

        def check_vendored():
            need()
            tree = {}
            for line in git("ls-tree", "-r", "main", "--", "dapp", cwd=tmp).splitlines():
                meta, path = line.split("\t", 1)
                tree[path] = meta.split()[2]
            local = {v: blob_id((ENGINE / v).read_bytes()) for v in marker["files"] if (ENGINE / v).exists()}
            changed, gone = stale(marker["files"], tree, local)
            lines = []
            if changed:
                wallet = [c for c in changed if "/starfish/wallet/" in c]
                lines.append(f"{len(changed)} of {len(marker['files'])} vendored files differ from Tacit's main"
                             + (f"; Starfish's wallet: {', '.join(pathlib.PurePath(c).name for c in wallet)}" if wallet else ""))
            lines += [f"`{g}` is no longer in Tacit's tree" for g in gone]
            return lines

        def check_commits():
            need()
            log = parse_log(git("log", f"--since={since}T00:00:00", "--format=%x01%h%x02%cs%x02%s", "--name-only", "main", cwd=tmp))
            urgent, carried, counts = group(log)
            lines = [f"URGENT {u}" for u in urgent] + carried
            rest = {a: n for a, n in counts.items() if a not in CARRIED}
            if rest:
                lines.append("not carried by Casberi: " + ", ".join(f"{a} {n}" for a, n in sorted(rest.items(), key=lambda x: -x[1])))
            return lines

        section("doors (what Tacit takes deposits into, against Casberi)", check_doors)
        section("contracts (Starfish's addresses, tokens and pay coins)", check_contracts)
        section("vendored files", check_vendored)
        section(f"commits since {since}", check_commits)

    print(f"# Tacit upstream — main at {head[:9]}, since {since}\n")
    for title, status, lines in sections:
        print(f"## {title}: {status}")
        for l in lines:
            print(f"- {l}")
        print()
    return 0


# ----------------------------------------------------------------- self-test

def self_test():
    failures = []

    def ok(cond, what):
        print(("  ok   " if cond else "  FAIL ") + what)
        if not cond:
            failures.append(what)

    shut = ("export const DEPOSITS_PAUSED = false;\nexport const DEPOSIT_CAP_WEI = 10n ** 18n;\n"
            "export const v1DepositsOpen = () => globalThis.__TACIT_V1_DEPOSITS__ === 'on';\n")
    opened = shut.replace("globalThis.__TACIT_V1_DEPOSITS__ === 'on'", "true")
    ok(doors(shut) == {"paused": False, "firstPool": False, "cap": "10n ** 18n"}, "a pool open only to a test's switch is shut")
    ok(doors(opened)["firstPool"] is True, "a pool with no switch is open")
    ok(doors("nothing here") == {"paused": None, "firstPool": None, "cap": None}, "a file with no switches reads as unknown, never as shut")
    swift = "enum TacitFirstPool {\n    static let takesDeposits = false\n"
    ok(ours_takes(swift) is False and ours_takes(swift.replace("false", "true")) is True and ours_takes("") is None,
       "Casberi's switch is read, and missing is unknown")
    ok(door_lines(doors(shut), False) == [], "both shut names nothing")
    ok(door_lines(doors(opened), False) == ["Tacit's first pool: Tacit takes new money, Casberi does not offer it"],
       "Tacit opening its first pool is named")
    ok(door_lines(doors(shut), True) == ["Tacit's first pool: Tacit takes no new money, Casberi offers it"],
       "Tacit shutting a pool Casberi still offers is named")
    ok(len(door_lines(doors("nothing here"), False)) == 2, "switches gone from Tacit's file are named, never passed over")
    ok(door_lines(doors(shut), None) == ["Casberi's switch for Tacit's first pool could not be read"], "Casberi's switch gone is named")
    ok(door_lines(doors(shut.replace("= false", "= true")), False) == ["Tacit has every deposit screen hidden (DEPOSITS_PAUSED)"],
       "a pause of every deposit is named")
    ok(door_lines(doors(shut.replace("18n", "17n")), False, doors(shut)) == ["the most one ETH deposit may be: 10n ** 18n → 10n ** 17n"],
       "a changed cap is named")
    ok(door_lines(doors(shut), False, doors(opened)) == ["Tacit's first pool changed since the date, and Casberi already matches"],
       "a door that moved and is already matched says so")

    js = ("export const V2_ASSETS = Object.freeze([\n  { id: 1, symbol: 'ETH' },\n  { id: 2, symbol: 'TAC' },\n]);\n"
          "export const STABLE_PAY = Object.freeze([\n  { key: 'usdc', symbol: 'USDC' },\n]);\n"
          "export const V2_DEPLOYMENTS = Object.freeze({\n  beta: Object.freeze({\n    chain: '0x" + "A" * 40 + "',\n"
          "    // a note naming alpha: Object.freeze({ in passing\n    zap: '0x" + "b" * 40 + "',\n    swapZap: '',\n"
          "    later: '0x" + "0" * 40 + "',\n  }),\n  alpha: Object.freeze({\n    chain: '0x" + "1" * 40 + "',\n    old: '0x" + "2" * 40 + "',\n  }),\n});\n"
          "export const V2_CONTRACTS = V2_DEPLOYMENTS.beta;\n")
    d = deployment(js)
    ok(d == {"addresses": {"chain": "0x" + "a" * 40, "zap": "0x" + "b" * 40}, "unset": ["later", "swapZap"], "assets": ["ETH", "TAC"], "pay": ["USDC"]},
       "the live deployment alone is read, lowercased; an empty or zero address is not set yet")
    ok(deployment(js, "alpha")["addresses"] == {"chain": "0x" + "1" * 40, "old": "0x" + "2" * 40}, "another deployment is read by its name")
    ok(deployment(js.replace("V2_DEPLOYMENTS = Object.freeze({", "V2_DEPLOYMENTS = {").replace("beta: Object.freeze({", "beta: {"))["addresses"] == d["addresses"],
       "a table written without freeze reads the same")
    ok(deployment("no table") is None, "a file with no deployment is unknown, never empty")
    ok(contract_lines(d, d) == [], "the same deployment names nothing")
    moved = deployment(js.replace("'0x" + "b" * 40, "'0x" + "c" * 40).replace("swapZap: ''", "swapZap: '0x" + "d" * 40 + "'")
                       .replace("{ id: 2, symbol: 'TAC' },", "{ id: 2, symbol: 'TAC' },\n  { id: 5, symbol: 'BOLD' },"))
    ok(contract_lines(d, moved) == [f"`swapZap` is new or newly set: 0x{'d' * 40}", f"`zap` moved 0x{'b' * 40} → 0x{'c' * 40}",
                                    "new Starfish token: BOLD"], "a contract moved, one newly set and a new token are each named")
    ok(contract_lines(moved, d)[0].startswith("`swapZap` is gone or unset") and "Starfish token removed: BOLD" in contract_lines(moved, d),
       "a contract and a token taken away are named")

    ok(blob_id(b"hello\n") == "ce013625030ba8dba906f756967f9e9ca394464a", "a file is named as git names it")
    files = {"vendor/a.js": {"from": "dapp/a.js", "sha256": "x"}, "vendor/b.js": {"from": "dapp/b.js", "sha256": "x"},
             "vendor/c.js": {"from": "dapp/c.js", "sha256": "x"}, "vendor/built.js": {"sha256": "x"}}
    tree = {"dapp/a.js": "1", "dapp/b.js": "2"}
    ok(stale(files, tree, {"vendor/a.js": "1", "vendor/b.js": "9", "vendor/c.js": "3"}) == (["dapp/b.js"], ["dapp/c.js"]),
       "a changed file and one Tacit dropped are told apart, and a built one is left out")
    ok(stale({"vendor/dapp/farm/zap.js": {"from": "dapp/farm/zap.js"}}, tree, {}) == ([], []), "a file kept on purpose after Tacit dropped it is not named again")
    ok(stale(files, tree, {})[0] == ["dapp/a.js", "dapp/b.js"], "a vendored file missing from disk counts as changed")

    ok(area("starfish: na .gwei nombre") == "starfish" and area("Swap: x") == "swap" and area("no colon") == "other", "a commit's area is its first word")
    log = parse_log("\x01aaa\x022026-12-30\x02chat: liao\n\ndapp/chat/app.js\n"
                    "\x01bbb\x022026-12-30\x02swap: privado huan\n\ndapp/swap/card.js\n"
                    "\x01ccc\x022026-12-29\x02app: no largo pone\n\ndapp/deposit-pause.js\ndapp/front/main.js\n"
                    "\x01ddd\x022026-12-29\x02shop: x\n\ncontracts/starfish/src/TacitBlocksV2.sol\n")
    ok(len(log) == 4 and log[2][3] == ["dapp/deposit-pause.js", "dapp/front/main.js"], "the log is read commit by commit with its files")
    urgent, carried, counts = group(log)
    ok(urgent == ["ccc 2026-12-29 app: no largo pone [dapp/deposit-pause.js]", "ddd 2026-12-29 shop: x [contracts/starfish/src/]"],
       "a change to a contract or the deposit switches is urgent, whatever its area")
    ok(carried == ["bbb 2026-12-30 swap: privado huan"] and counts == {"chat": 1, "swap": 1, "app": 1, "shop": 1},
       "what Casberi carries is listed, the rest only counted")

    print(f"{'✓' if not failures else '✗'} tacit-upstream self-test: {len(failures)} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        sys.exit(self_test())
    day = sys.argv[sys.argv.index("--since") + 1] if "--since" in sys.argv else \
        (datetime.date.today() - datetime.timedelta(days=2)).isoformat()
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", day):
        sys.exit("tacit-upstream: --since takes a date, YYYY-MM-DD")
    sys.exit(run(day))
