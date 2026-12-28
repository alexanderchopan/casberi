#!/usr/bin/env python3
"""What the wallet shows is as true as it can be (best-wallet spec, 2026-12-08).

Five things the code read of 2026-12-08 found wrong, each fixed, each held
here, because none of them fails a build or a screen sweep:

1. Home draws a last reading's age. Its stamp was tested for a prefix the
   line it read never has, so an old balance stood as a live one.
2. Swap keeps its figure while it is asked again. The held figure was kept
   and never drawn, so the line blanked on every key.
3. Your own move moves the balance: a landed send, swap or sweep reads your
   holdings again (30 s, 150 s) instead of waiting for the next pass.
4. A move you leave keeps going, and says it landed. Nothing asked iOS for
   time in the background, so the notice for a public send, swap or
   crossing could never be sent.
7. Past the ten-minute window, Home's holdings stand on their last
   reading, dated, while the live read runs behind and re-totals Home
   (2026-12-10); older than three days, Home waits.
6. WalletConnect's SDK sends no telemetry: both of its senders default on.
5. Nothing that names you leaves outside Tor unsaid: Railgun's screening
   node and Nymis go through Tor; Bitrefill refuses every exit, so it is
   declared so and Move's receipt says "not through Tor".

    python3 scripts/wallet-honesty-audit.py [--self-test]

The self-test mutates the real files in memory, one rule at a time, and
fails unless each mutation is caught.
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT / "Casberi/Casberi"
HOME = "Screens/FeedScreen+HomeHead.swift"
MOVE = "Screens/MoveSentence.swift"
RUN = "Model/MoveRun.swift"
INGEST = "Model/WalletIngest.swift"
REACH = "Model/NetworkReach.swift"
KEEPS = "Model/MoveKeepsGoing.swift"
RAIL = "Model/RailgunEngine.swift"
WC = "Model/WalletConnectBridge.swift"

# (file, what must be there, what must not, why)
RULES = [
    (HOME, ["if let asOf = shown.asOf {", 'Text("as of \\(AccountPageShape.ago(asOf))")'],
     ['stamp.hasPrefix("as of")'],
     "Home no longer draws a last reading's age (an old balance stands as a live one)"),
    (MOVE, ["private var shownBack: (units: String, held: Bool)?", "if verb == .swap, let buy, let shown = shownBack {",
            "guard let buy, let back = shownBack?.units else { return nil }",
            "figureInk: shown.held ? DS.textTertiary : DS.confirmInk"],
     ["staleBack = (buy.id, Self.short("],
     "Swap's held figure is no longer drawn while it is asked again (the line blanks on every key)"),
    (INGEST, ["static let standsFor: TimeInterval = 3 * 86_400",
              "if let e = entry(key), e.at.timeIntervalSinceNow > -Self.standsFor {",
              "await MainActor.run { WalletStore.shared.holdingsRevision &+= 1 }\n                        }",
              "return (e.tokens, e.at)\n            }\n            if let running"],
     [],
     "a stored holdings reading past the window no longer stands dated with a read behind it, or the read no longer re-totals Home (cold-holdings spec, 2026-12-10)"),
    (RUN, ["WalletIngest.readAgainAfterOwnMove(account: account, tx: tx)"], [],
     "a landed move of your own no longer reads your holdings again"),
    (INGEST, ["static func readAgainAfterOwnMove(account: String, tx: String? = nil) {\n        landOwnMove(account: account, tx: tx)",
              "let added = await refresh(context: context, ownMove: account)",
              "if ownMove != nil {\n            let landed = reachedAny ? added : nil"], [],
     "a landed move of your own waits for the next whole pass to reach Transactions"),
    (MOVE, ["if shared { await takeCarried() }",
            "if let held, id == network.chainId {\n                    matchCarried()",
            "olderReadingAt = at\n        olderNetworks.insert(net.chainId)\n        carry(mine)"], [],
     "a token opened on Home waits for every network's read to reach From, or stands there undated"),
    (INGEST, ["static let afterOwnMove: [Duration] = [.seconds(30), .seconds(150)]",
              "_ = await HoldingsCache.shared.invalidate(addresses: [account])"], [],
     "reading again after your own move lost its two reads or no longer tells Home"),
    (MOVE, ['let keeps = MoveKeepsGoing("Move")', 'let keeps = MoveKeepsGoing("Across")',
            'Notifications.outcome(.moveArrived, id: "across:" + c.id'], [],
     "a public move or crossing you leave no longer keeps going, or no longer says it landed"),
    (RUN, ["let kind: NotifyKind = verb == .swap ? .moveSwappedPublic : .moveSentPublic"], [],
     "a public move you leave no longer says it landed"),
    (KEEPS, ["UIApplication.shared.beginBackgroundTask(withName: name)", "UIApplication.shared.endBackgroundTask(id)"], [],
     "MoveKeepsGoing no longer asks iOS for time, or never gives it back"),
    (RAIL, ["IngestSupport.sendRequest(request, service: RailgunEngine.service(for: request))",
            "return screening.contains(host) ? screeningService : service"],
     ["IngestSupport.sendRequest(request, service: RailgunEngine.service)"],
     "the Railgun engine sends the screening node's requests as its own direct service, outside Tor"),
    (MOVE, ['value: TorRoute.available ? String(localized: "Bitrefill, not through Tor") : "Bitrefill"'], [],
     "Move's receipt no longer says Bitrefill is reached outside Tor"),
    (REACH, ['refusesTor: ["api.bitrefill.com"]'], [],
     "Bitrefill is no longer declared as refusing Tor, so nothing says it goes direct"),
    (WC, ['UserDefaults.standard.set(false, forKey: "com.walletconnect.sdk.telemetryEnabled")'], [],
     "WalletConnect's telemetry is no longer switched off before it is configured"),
]


def reach_findings(src: str) -> list[str]:
    """Railgun's screening node belongs to a routed service, never the engine's."""
    out = []
    parts = re.split(r'\n\s+Endpoint\(service: ', src)
    owner = {}
    for p in parts[1:]:
        m = re.match(r'"([^"]+)"', p)
        if not m:
            continue
        body = p.split("\n        Endpoint(")[0]
        hosts = re.search(r"hosts: \[(.*?)\]", body, re.S)
        for h in re.findall(r'"([^"]+)"', hosts.group(1) if hosts else ""):
            owner.setdefault(h, []).append((m.group(1), "throughTor: true" in body))
    for host, what in ADDRESS_HOSTS.items():
        seen = owner.get(host, [])
        if not seen:
            out.append(f"{host} is not declared")
        elif not all(tor for _, tor in seen):
            names = ", ".join(n for n, tor in seen if not tor)
            out.append(f"{host} is declared under a service read outside Tor ({names}); it is sent {what}")
    return out


# Hosts a request of yours names you to (the spec's "Where an address meets
# your IP"): each must sit under a routed service. One that refuses every
# exit is still routed, with `refusesTor`, so the act can say it goes direct.
ADDRESS_HOSTS = {
    "ppoi.fdi.network": "your own notes' commitments",
    "nymis.io": "your own address, once, unasked",
    "api.bitrefill.com": "your account's address at its sign-in",
}


def findings(files: dict) -> list[str]:
    out = []
    for path, must, must_not, why in RULES:
        src = files[path]
        missing = [m for m in must if m not in src]
        banned = [b for b in must_not if b in src]
        if missing or banned:
            out.append(f"{path}: {why} ({(missing or banned)[0]!r})")
    out += [f"{REACH}: {f}" for f in reach_findings(files[REACH])]
    return out


def load() -> dict:
    return {p: (APP / p).read_text() for p in {HOME, MOVE, RUN, INGEST, REACH, KEEPS, WC, RAIL}}


def self_test() -> int:
    files = load()
    base = findings(files)
    if base:
        print("✗ the tree itself fails, so mutations prove nothing:")
        for b in base:
            print("  " + b)
        return 1
    cases = []
    for path, must, must_not, why in RULES:
        for m in must:
            cases.append((f"{path}: drop {m[:50]!r}", path, m, ""))
        for b in must_not:
            cases.append((f"{path}: bring back {b[:40]!r}", path, must[0], b))
    # Railgun's screening node read outside Tor (the engine's own entry is
    # routed too since 2026-12-09, so moving the host there proves nothing).
    cases.append(("Railgun's screening node read outside Tor", REACH, ("untor", "ppoi.fdi.network"), None))
    for host in ("nymis.io", "api.bitrefill.com"):
        cases.append((f"{host} read outside Tor", REACH, ("untor", host), None))
    bad = 0
    for name, path, old, new in cases:
        mutated = dict(files)
        if isinstance(old, tuple):
            src = files[REACH]
            i = src.index(f'hosts: ["{old[1]}"]')
            j = src.index("throughTor: true", i)
            mutated[REACH] = src[:j] + "throughTor: false" + src[j + len("throughTor: true"):]
            changed = mutated[REACH] != src
        elif old is None:
            src = files[REACH]
            src2 = src.replace('"ppoi.fdi.network", ', "", 1).replace('"ppoi.fdi.network"', '"ppoi.example"', 1)
            # Into a service read directly (Peer's): the engine's own entry
            # is routed through Tor since 2026-12-09.
            src2 = src2.replace('hosts: ["mainnet.base.org"', 'hosts: ["ppoi.fdi.network", "mainnet.base.org"', 1)
            mutated[REACH] = src2
            changed = src2 != src
        else:
            mutated[path] = files[path].replace(old, new, 1)
            changed = mutated[path] != files[path]
        caught = changed and bool(findings(mutated))
        bad += 0 if caught else 1
        print(f"  {'ok  ' if caught else 'FAIL'} {name}{'' if changed else ' (did not apply)'}")
    if bad:
        print(f"✗ wallet-honesty audit self-test: {bad} mutation(s) not caught")
        return 1
    print(f"✓ wallet-honesty audit self-test: {len(cases)} mutations caught")
    return 0


def main() -> int:
    if "--self-test" in sys.argv:
        return self_test()
    f = findings(load())
    if f:
        for line in f:
            print("✗ " + line)
        return 1
    print("✓ wallet-honesty audit: the age drawn, the swap figure held, your move read again, a move left keeps going, "
          "your notes asked through Tor")
    return 0


if __name__ == "__main__":
    sys.exit(main())
