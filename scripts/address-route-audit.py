#!/usr/bin/env python3
"""Every Wallet service goes through Tor, or is a written exception
(best-wallet spec, section 4, check 3: "an address never meets your IP").

The Wallet's services are declared in `Model/NetworkReach.swift`. Each one
is `throughTor: true`, or stands in EXCEPTIONS below with the reason it
may meet your IP: it carries nothing that names you, or it is reached only
by your own tap and says so. A new Wallet service that is neither fails
here, and so does an exception nothing uses any more.

This reads the declaration, not the call sites: `network-reach-audit.sh`
holds call sites to their declared host, and `tor-route-selftest.sh` holds
a `throughTor` service to the Tor session.

    python3 scripts/address-route-audit.py [--self-test]
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REACH = ROOT / "Casberi/Casberi/Model/NetworkReach.swift"

# service -> why it may be reached outside Tor.
EXCEPTIONS = {
    # Not `throughTor`: its hosts are the SDK's, reached by the SDK, not by
    # the funnel. The relay's socket rides Tor on the phone itself
    # (`WalletConnectSocket`); the wallet list and verify reads carry the
    # project id only; the identity lookup that would send the address is
    # answered on the phone (`WalletConnectIdentityOff`, spec 2026-12-10 item 10).
    "Connect a wallet": "on your tap or a paired app's; the relay rides Tor on the phone and sees the project id, this install's relay client id and an encrypted handshake; the wallet list and verify reads carry the project id, never an address; the address lookup is answered on the phone",
    "Aztec proving parameters": "public files; the request names no one",
    "Privacy Pools circuits": "public files, checked against a pinned hash; the request names no one",
    "Token prices": "a token's public price; carries the token, never an account",
    "Exchange rates": "a currency pair; carries no account",
    "Your own node": "the address you gave, yours",
}


def services(src: str) -> list[tuple[str, bool]]:
    """Each Wallet service and whether it is declared through Tor."""
    out = []
    for part in src.split("Endpoint(service: ")[1:]:
        name = re.match(r'"([^"]+)"', part)
        if not name:
            continue
        head = part.split("purpose:")[0]
        if 'bridge: "Wallet"' not in head:
            continue
        out.append((name.group(1), "throughTor: true" in part))
    return out


def audit(src: str, exceptions: dict[str, str] = EXCEPTIONS) -> list[str]:
    found = services(src)
    problems = []
    if len(found) < 20:
        problems.append(f"only {len(found)} Wallet services parsed: the declaration's shape changed")
    for name, tor in found:
        if not tor and name not in exceptions:
            problems.append(f'"{name}" is a Wallet service outside Tor with no written exception')
        if tor and name in exceptions:
            problems.append(f'"{name}" goes through Tor now: remove its exception')
    names = {n for n, _ in found}
    for name in exceptions:
        if name not in names:
            problems.append(f'exception "{name}" names no Wallet service')
    return problems


def self_test(src: str) -> bool:
    ok = True

    def expect(label, cond):
        nonlocal ok
        print(("  ✓ " if cond else "  ✗ ") + label)
        ok = ok and cond

    expect("the tree as it stands is clean", audit(src) == [])
    tor = next(n for n, t in services(src) if t)
    i = src.index(f'Endpoint(service: "{tor}"')
    j = src.index("throughTor: true", i)
    mutated = src[:j] + "throughTor: false" + src[j + len("throughTor: true"):]
    expect(f'taking "{tor}" off Tor is caught', any(tor in p for p in audit(mutated)))
    # Any exception will do; a named one went stale the day it was routed
    # (Human Passport, 2026-12-08).
    one = sorted(EXCEPTIONS)[0]
    fewer = {k: v for k, v in EXCEPTIONS.items() if k != one}
    expect("dropping an exception is caught", any(one in p for p in audit(src, fewer)))
    more = dict(EXCEPTIONS, **{"No such service": "x"})
    expect("a stale exception is caught", any("No such service" in p for p in audit(src, more)))
    extra = dict(EXCEPTIONS, **{tor: "x"})
    expect("an exception for a service already on Tor is caught", any("remove its exception" in p for p in audit(src, extra)))
    expect("a declaration that no longer parses is caught", audit("") != [])
    return ok


def main() -> int:
    src = REACH.read_text()
    if "--self-test" in sys.argv:
        print("address-route-audit self-test")
        return 0 if self_test(src) else 1
    problems = audit(src)
    for p in problems:
        print("✗ " + p)
    if problems:
        return 1
    found = services(src)
    print(f"address-route-audit: OK ({sum(t for _, t in found)} of {len(found)} Wallet services through Tor, {len(EXCEPTIONS)} written exceptions)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
