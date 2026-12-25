#!/usr/bin/env python3
"""Token source audit: a grey or a corner is defined once, in the tokens.

`handrolled-audit.py` keeps raw colours and radii out of the screens, but a
file in `Design/` may define them, and that is how the dark theme came to
draw eleven greys where the design system named three: each new card brought
its own, a step from one that already stood. Every design review found the
screens clean and the definitions drifting.

Two checks, over every Swift file of the app and `Shared/`, `Design/` included:

  1. GREYS. A dark, near-neutral hex (`"#1c1c1e"`) is written only in
     `DSGrey` (`Design/Color+Hex.swift`). Brand colours, status hues and the
     light theme's values are not greys of the dark ladder and are left alone.

  2. CORNERS. A corner is a number only in `DS.Radius`
     (`Design/DesignTokens.swift`): no `static let corner… = 18`, no
     `cornerRadius: 10`. Zero is not a corner.

What stood before the check is listed in STOOD, by file and value, so the
list can only shrink: a new grey or corner fails, wherever it is written.

  token-source-audit.py              audit the tree
  token-source-audit.py --self-test  show the check catches what it claims
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = [ROOT / "Casberi/Casberi", ROOT / "Casberi/Shared"]
GREY_HOME = "Color+Hex.swift"
RADIUS_HOME = "DesignTokens.swift"

# What stood before the check, by file name. Take a line out when its value
# moves into the tokens; never add one for new work.
STOOD_GREYS = {
    # Older named surfaces and the grey ramp, each a token of its own.
    "DesignTokens.swift": {"08080a", "080809", "1a1a1c", "3a3a3c", "48484a", "5a5a5e", "3c3c43"},
    # An app's own icon ground, drawn as that app draws it.
    "AppIconTile.swift": {"1d1d1f", "0b0b0b", "292929", "232320", "0b0e11"},
    "WalletFace.swift": {"383036"},
    # Still to move onto the ladder.
    "DataInk.swift": {"555555"},
    "TokenChartView.swift": {"3c3c43"},
}
STOOD_CORNERS = {
    "HomePlaceBand.swift": {"18"},  # a brand card inside the money card's turn
    "HomeSlip.swift": {"28"},       # the money card's own corner
    "HomePanel.swift": {"30"},      # the panel that rises over Home
    # Still to move onto DS.Radius.
    "DSBubble.swift": {"22", "12"},
    "DSOpening.swift": {"8"},
    "Glass.swift": {"23"},
    "MovePad.swift": {"14", "6"},
    "MoveReceiptPaper.swift": {"10"},
    "FeedScreen+DaySections.swift": {"30"},
    "MoveDeck.swift": {"12", "10"},
}

HEX = re.compile(r'"#([0-9a-fA-F]{6})"')
CORNER_LET = re.compile(r'\b(?:let|var)\s+\w*(?:[cC]orner|[rR]adius)\w*\s*(?::\s*CGFloat)?\s*=\s*([0-9]+(?:\.[0-9]+)?)\b')
CORNER_ARG = re.compile(r'\b(?:cornerRadius|topLeadingRadius|topTrailingRadius|bottomLeadingRadius|bottomTrailingRadius)\s*:\s*([0-9]+(?:\.[0-9]+)?)\b')


def is_dark_grey(hex6: str) -> bool:
    r, g, b = (int(hex6[i:i + 2], 16) for i in (0, 2, 4))
    top = max(r, g, b)
    return 0 < top < 0x60 and top - min(r, g, b) <= 8


def strip_comment(line: str) -> str:
    cut = line.find("//")
    return line if cut < 0 else line[:cut]


def findings(name: str, text: str):
    """(line number, kind, value) for each grey or corner written in `text`."""
    out = []
    in_radius = False
    depth = 0
    for n, raw in enumerate(text.split("\n"), 1):
        line = strip_comment(raw)
        if name == RADIUS_HOME:
            if re.search(r'\benum Radius\b', line):
                in_radius, depth = True, 0
            if in_radius:
                depth += line.count("{") - line.count("}")
                if depth <= 0 and "}" in line:
                    in_radius = False
                continue
        if name != GREY_HOME:
            for m in HEX.finditer(line):
                value = m.group(1).lower()
                if is_dark_grey(value) and value not in STOOD_GREYS.get(name, ()):
                    out.append((n, "grey", "#" + value))
        for rx in (CORNER_LET, CORNER_ARG):
            for m in rx.finditer(line):
                value = m.group(1)
                if float(value) == 0 or value in STOOD_CORNERS.get(name, ()):
                    continue
                out.append((n, "corner", value))
    return out


def audit() -> int:
    bad = []
    for base in SOURCES:
        for path in sorted(base.rglob("*.swift")):
            for n, kind, value in findings(path.name, path.read_text(errors="replace")):
                bad.append(f"  {path.relative_to(ROOT)}:{n}: a {kind} of its own, {value}")
    if bad:
        print("\n".join(bad))
        print(f"\ntoken-source-audit: {len(bad)} written outside the tokens. A grey is a step of "
              f"DSGrey (Design/Color+Hex.swift) and a corner is DS.Radius (Design/DesignTokens.swift); "
              f"use one that stands, or add the step there with its reason in docs/design-system.md.")
        return 1
    print("token-source-audit: ok, every dark grey is a step of DSGrey and every corner is DS.Radius")
    return 0


def self_test() -> int:
    ok = True

    def check(what: str, passed: bool):
        nonlocal ok
        print(f"  {'✓' if passed else '✗'} {what}")
        ok = ok and passed

    kinds = lambda name, text: [k for _, k, _ in findings(name, text)]
    check("a new grey in a Design file is caught",
          kinds("NewCard.swift", 'static let front = Color.adaptive(dark: "#1e1e21", light: "#ffffff")') == ["grey"])
    check("a grey in a screen is caught",
          kinds("Screen.swift", 'Color(hex: "#141416")') == ["grey"])
    check("a step of DSGrey passes",
          kinds("NewCard.swift", 'Color.adaptive(dark: DSGrey.card, light: "#ffffff")') == [])
    check("the ladder's own file passes",
          kinds(GREY_HOME, 'static let card = "#1c1c1e"') == [])
    check("a brand colour passes", kinds("Brand.swift", 'Color(hex: "#f7931a")') == [])
    check("a light value and black pass",
          kinds("Tone.swift", 'Color.adaptive(dark: "#000000", light: "#e3e3e8")') == [])
    check("a grey in a comment passes", kinds("Note.swift", '// it was "#1e1e21" once') == [])
    check("what stood passes only in its own file",
          kinds("DesignTokens.swift", '"#1a1a1c"') == [] and kinds("Other.swift", '"#1a1a1c"') == ["grey"])
    check("a corner constant is caught",
          kinds("NewCard.swift", "static let corner: CGFloat = 18") == ["corner"])
    check("a literal cornerRadius is caught",
          kinds("NewCard.swift", "RoundedRectangle(cornerRadius: 10, style: .continuous)") == ["corner"])
    check("an uneven corner is caught",
          kinds("NewCard.swift", "UnevenRoundedRectangle(topLeadingRadius: 14)") == ["corner"])
    check("a token corner passes",
          kinds("NewCard.swift", "RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)") == [])
    check("a corner made from a token passes",
          kinds("NewCard.swift", "static let corner: CGFloat = DS.Radius.card") == [])
    check("a square corner passes", kinds("NewCard.swift", "RoundedRectangle(cornerRadius: 0)") == [])
    check("DS.Radius itself passes",
          kinds(RADIUS_HOME, "    enum Radius {\n        static let card: CGFloat = 22\n    }") == [])
    check("a corner after DS.Radius closes is caught",
          kinds(RADIUS_HOME, "    enum Radius {\n        static let card: CGFloat = 22\n    }\n    static let radius: CGFloat = 9")
          == ["corner"])
    print("token-source-audit self-test: " + ("OK" if ok else "FAILED"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(self_test() if "--self-test" in sys.argv else audit())
