#!/usr/bin/env python3
"""A wallet's pictures and WalletConnect's socket go through Tor (spec
2026-12-10, items 9 and 10).

The set of token icons a phone fetches is its portfolio, and an avatar names
the person it belongs to; both were fetched with `URLSession.shared` or
`AsyncImage`, outside Tor, while every read naming the same wallets rode it.
WalletConnect's relay socket saw the phone's IP, and AppKit sent a connected
address to rpc.walletconnect.com outside Tor.

Checks, on the source with comments stripped:

  A. `RemoteImageLoader.fetch` asks `TorRoute.way`, takes the host's Tor
     circuit, and returns nil (never a direct fetch) when there is none;
     `load` fetches through it; `URLSession.shared` appears in
     `ShapedRows.swift` nowhere else.
  B. `WalletFace` draws a published face through `AvatarImage`, which loads
     `viaTor: true`.
  C. No file that draws a wallet's face or a token's icon (discovered: it
     names `WalletFace`, `WalletStore.shared.avatarURL`,
     `AddressNames.shared.avatar`, `TokenIconBook` or `AssetMark(`) calls
     `AsyncImage(` or `URLSession.shared`, unless ALLOW says why; an ALLOW
     entry nothing needs any more fails.
  D. `WalletConnectSocket` sets the Tor proxy before it opens, and
     `WalletConnectBridge` registers `WalletConnectIdentityOff`.

    python3 scripts/image-route-audit.py [--self-test]
"""
from __future__ import annotations
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = "Casberi/Casberi"

# file (relative to the app folder) -> why it may still load a face or an
# icon outside Tor. A ratchet: an entry is removed the day its file is fixed.
ALLOW: dict[str, str] = {}

FACE_MARKERS = ("WalletFace", "WalletStore.shared.avatarURL", "AddressNames.shared.avatar",
                "TokenIconBook", "AssetMark(")
UNROUTED = re.compile(r"AsyncImage\(|URLSession\.shared")


def strip_comments(src: str) -> str:
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    return "\n".join(re.sub(r"//.*$", "", line) for line in src.splitlines())


def function_body(src: str, signature: str) -> str | None:
    i = src.find(signature)
    if i < 0:
        return None
    j = src.find("{", i)
    depth = 0
    for k in range(j, len(src)):
        if src[k] == "{":
            depth += 1
        elif src[k] == "}":
            depth -= 1
            if depth == 0:
                return src[j:k + 1]
    return None


def audit(files: dict[str, str], allow: dict[str, str] = ALLOW) -> list[str]:
    """`files`: path relative to the app folder -> source."""
    problems = []
    code = {p: strip_comments(s) for p, s in files.items()}

    # A. The loader.
    rows = code.get("Screens/ShapedRows.swift", "")
    fetch = function_body(rows, "static func fetch(_ url: URL, viaTor: Bool)")
    if fetch is None:
        problems.append("RemoteImageLoader.fetch(_:viaTor:) is gone: pictures no longer have one routed door")
    else:
        if "TorRoute.way(" not in fetch:
            problems.append("RemoteImageLoader.fetch no longer asks TorRoute which way a picture goes")
        if not re.search(r"guard let session = await TorClient\.shared\.session\(isolation: host\) else \{ return nil \}", fetch):
            problems.append("RemoteImageLoader.fetch no longer takes the host's circuit, or falls back around Tor when there is none")
        if fetch.find("URLSession.shared") < fetch.find("TorClient.shared.session"):
            problems.append("RemoteImageLoader.fetch reaches URLSession.shared before it asks for Tor")
    outside = rows.replace(fetch or "", "")
    if "URLSession.shared" in outside:
        problems.append("ShapedRows.swift reaches URLSession.shared outside RemoteImageLoader.fetch")
    if "await fetch(url, viaTor: viaTor)" not in rows:
        problems.append("RemoteImageLoader.load no longer fetches through fetch(_:viaTor:)")

    # B. The face.
    face = code.get("Design/WalletFace.swift", "")
    avatar = function_body(face, "struct AvatarImage: View")
    if "AvatarImage(url: avatarURL" not in face or avatar is None or "viaTor: true" not in avatar:
        problems.append("WalletFace no longer draws its published face through AvatarImage(viaTor: true)")

    # C. Every file that draws a wallet's face or a token's icon.
    flagged = set()
    for path, src in sorted(code.items()):
        if path == "Screens/ShapedRows.swift":
            continue  # checked by A: its one URLSession.shared is the routed door
        if not any(m in src for m in FACE_MARKERS):
            continue
        if UNROUTED.search(src):
            flagged.add(path)
            if path not in allow:
                problems.append(f"{path} draws a wallet's face or a token's icon and loads a picture outside Tor "
                                "(AsyncImage or URLSession.shared): use AvatarImage or RemoteImageLoader")
    for path in allow:
        if path not in flagged:
            problems.append(f'ALLOW "{path}" excuses nothing any more: remove it')

    # D. WalletConnect.
    socket = code.get("Model/WalletConnectSocket.swift", "")
    if "TorClient.shared.proxyConfiguration(isolation: Self.circuit)" not in socket \
            or "config.proxyConfigurations = [proxy]" not in socket:
        problems.append("WalletConnect's relay socket no longer rides Tor")
    if re.search(r"guard let proxy else \{[^}]*open\(", socket):
        problems.append("WalletConnect's relay socket opens directly when Tor has no circuit")
    bridge = code.get("Model/WalletConnectBridge.swift", "")
    if "URLProtocol.registerClass(WalletConnectIdentityOff.self)" not in bridge:
        problems.append("AppKit's identity lookup is no longer answered on the phone: the address goes to rpc.walletconnect.com")
    return problems


def load_tree() -> dict[str, str]:
    base = ROOT / APP
    return {str(p.relative_to(base)): p.read_text() for p in base.rglob("*.swift")}


def self_test(files: dict[str, str]) -> bool:
    ok = True

    def expect(label, cond):
        nonlocal ok
        print(("  ✓ " if cond else "  ✗ ") + label)
        ok = ok and cond

    def mutated(path, old, new):
        src = files[path]
        assert old in src, f"self-test anchor gone from {path}: {old!r}"
        return dict(files, **{path: src.replace(old, new, 1)})

    expect("the tree as it stands is clean", audit(files) == [])
    m = mutated("Screens/ShapedRows.swift",
                "guard let session = await TorClient.shared.session(isolation: host) else { return nil }",
                "guard let session = await TorClient.shared.session(isolation: host) else { return try? await URLSession.shared.data(from: url).0 }")
    expect("a picture fetched directly when Tor has no circuit is caught", audit(m) != [])
    m = mutated("Screens/ShapedRows.swift", "let data = await fetch(url, viaTor: viaTor)",
                "let (data, _) = try? await URLSession.shared.data(from: url)")
    expect("the loader going back to URLSession.shared is caught", audit(m) != [])
    m = mutated("Screens/ShapedRows.swift", "TorRoute.way(", "TorRoute.wayNot(")
    expect("the loader no longer asking TorRoute is caught", audit(m) != [])
    m = mutated("Design/WalletFace.swift", "AvatarImage(url: avatarURL, side: size)",
                "AsyncImage(url: avatarURL)")
    expect("a face drawn by AsyncImage again is caught",
           any("WalletFace" in p for p in audit(m)))
    m = mutated("Design/WalletFace.swift", "viaTor: true", "viaTor: false")
    expect("an avatar loaded off Tor is caught", audit(m) != [])
    m = dict(files, **{"Screens/NewFaces.swift": "struct X { var v: some View { WalletFace(address: a); AsyncImage(url: u) } }"})
    expect("a new file drawing faces with AsyncImage is caught",
           any("NewFaces" in p for p in audit(m)))
    m = dict(files, **{"Screens/NewIcons.swift": "func f() { _ = TokenIconBook.url(for: s); URLSession.shared.data(from: u) }"})
    expect("a new file loading token icons with URLSession.shared is caught",
           any("NewIcons" in p for p in audit(m)))
    m = dict(files, **{"Screens/Commented.swift": "// WalletFace AsyncImage(url:) in a comment\nlet x = 1"})
    expect("a comment naming both is not a load", audit(m) == [])
    expect("a stale ALLOW entry is caught",
           any("Nowhere.swift" in p for p in audit(files, dict(ALLOW, **{"Nowhere.swift": "x"}))))
    if ALLOW:
        one = sorted(ALLOW)[0]
        expect("dropping an ALLOW entry is caught",
               any(one in p for p in audit(files, {k: v for k, v in ALLOW.items() if k != one})))
    m = mutated("Model/WalletConnectSocket.swift", "config.proxyConfigurations = [proxy]", "_ = proxy")
    expect("WalletConnect's socket off Tor is caught", audit(m) != [])
    m = mutated("Model/WalletConnectSocket.swift",
                "guard let proxy else { self.onDisconnect?(TorUnavailable()); return }",
                "guard let proxy else { self.open(proxy: nil, generation: generation); return }")
    expect("WalletConnect's socket opening directly without Tor is caught", audit(m) != [])
    m = mutated("Model/WalletConnectBridge.swift", "URLProtocol.registerClass(WalletConnectIdentityOff.self)", "")
    expect("AppKit's identity lookup let out again is caught", audit(m) != [])
    return ok


def main() -> int:
    files = load_tree()
    if "--self-test" in sys.argv:
        print("image-route-audit self-test")
        return 0 if self_test(files) else 1
    problems = audit(files)
    for p in problems:
        print("✗ " + p)
    if problems:
        return 1
    print(f"image-route-audit: OK (faces and token icons through Tor, WalletConnect's socket on Tor, "
          f"{len(ALLOW)} written allowance)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
