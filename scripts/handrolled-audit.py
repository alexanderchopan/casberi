#!/usr/bin/env python3
"""Hand-rolled design audit: a ratchet on design drawn outside `Design/`.

WHY THIS EXISTS. The design system's one rule is "build from `Design/`; a
screen never draws its own row, sheet, pill or button style". A written rule
only asks. On 2026-12-05 a count found, outside `Design/`, 11 raw font sizes,
37 literal colours, 45 literal animation curves, 20 literal corner radii, 42
numeric paddings and about 40 hand-built row views, and nothing stopped the
next one. (2026-12-18, after the rule sheet and design system were cut to
their rules: the rules that must hold are checks, not sentences.)

WHAT IT COUNTS, per file under Casberi/Casberi/ (never `Design/`, where the
components are made), with comments stripped:

  font     `.font(.system(size:` · `Font.system(size:` · `UIFont.systemFont(ofSize:` → `.dsText(.rung)`
  colour   `Color(red:/hex:/white:/hue:/.sRGB` · `UIColor(red:/white:/hue:` → a `DS` ink or fill
  curve    `.spring(` `.easeInOut` `.linear(` … in SwiftUI → `DS.Motion.*` (Core Animation lines are left alone)
  radius   `cornerRadius: 12` · `.cornerRadius(12)` (0 is not a radius) → `DS.Radius.*`
  padding  `.padding(16)` · `.padding(.horizontal, 16)` (0 is not a padding) → `DS.Space.*`
  ink      `.foregroundStyle(.white)` · `.foregroundColor(.white)` → `DS.onPickInk` or a `DS` ink (white on a fill that is white in light mode, 2026-12)
  shadow   `.shadow(color:` in any colour but black or a `DS` shadow → `DS.cardShadow` … (no auras)
  row      a `struct …Row…: View` that composes none of the row components → `DSFeedRow`, `DSPushRow`, …

THE RATCHET. `scripts/handrolled-baseline.json` holds the count each file had
when this landed. A file over its count fails, and so does a new file with
any. A file under its count passes with a note: run `--lower` to take the
baseline down, so the room the fix made cannot be spent again. Nothing here
raises the baseline except `--write-baseline`, whose diff a reviewer sees.

What it does not do: judge whether a literal is right. A chart's or a
drawing's numbers are fine where they are, and they are in the baseline.
Converting them is separate work, one file at a time, followed by `--lower`.

  handrolled-audit.py                 check against the baseline
  handrolled-audit.py --lower         take each count down to today's
  handrolled-audit.py --write-baseline   record today's counts (deliberate)
  handrolled-audit.py --self-test     prove each kind is caught, and the ratchet both ways
"""
import json
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASELINE = ROOT / "scripts" / "handrolled-baseline.json"
SRC = "Casberi/Casberi"

PATTERNS = {
    "font": re.compile(
        r"\.font\(\s*\.system\(\s*size:|\bFont\.system\(\s*size:"
        r"|\bUIFont\.(?:systemFont|boldSystemFont|monospacedSystemFont|monospacedDigitSystemFont)\(\s*ofSize:"
    ),
    # A literal only: a colour computed from data (a mark's own hex, a pixel
    # read off a picture) is the data's, not a hand-picked colour.
    "colour": re.compile(
        r"\bColor\(\s*(?:(?:red|hex|white|hue):\s*[\"\d.]|\.sRGB\s*,\s*(?:red|white):\s*[\d.]|#colorLiteral)"
        r"|\bUIColor\(\s*(?:red|white|hue|hex):\s*[\"\d.]"
    ),
    # With arguments it is always a curve; bare (`.easeInOut`, `.spring`) only on a
    # line that animates, since `.linear` is also the Linear bridge's case.
    "curve": re.compile(
        r"(?<![\w.])(?:Animation)?\.(?:spring|interpolatingSpring|easeInOut|easeIn|easeOut|linear|bouncy|snappy|smooth|timingCurve)\("
        r"|(?<![\w.])(?:Animation)?\.(?:spring|easeInOut|easeIn|easeOut|linear|bouncy|snappy|smooth)\b(?![\w(])(?=.*?)"
    ),
    "radius": re.compile(r"cornerRadius:\s*(?!0\b)\d|\.cornerRadius\(\s*(?!0\b)\d"),
    "padding": re.compile(
        r"\.padding\(\s*(?:\[[^\]]*\]|\.[A-Za-z]+)?\s*,?\s*(?!0\b)\d+(?:\.\d+)?\s*\)"
    ),
    # White words drawn by hand read white-on-white wherever the fill under
    # them is white in light mode (three nightly findings, 2026-12).
    "ink": re.compile(r"\.foreground(?:Style|Color)\(\s*(?:Color)?\.white\b"),
    # A coloured shadow is an aura (design system: no glows, halos).
    "shadow": re.compile(r"\.shadow\(\s*color:(?!\s*(?:\.black\b|Color\.black\b|DS\.|[\w.]+\s*\?\s*DS\.))"),
}
# A curve on these lines is Core Animation, which the design system asks for
# during a refresh; it is not a SwiftUI curve drawn by hand.
ANIMATES = re.compile(r"[aA]nimation|SpringKeyframe|LinearKeyframe|repeatForever|timingCurve")
CA_LINE = re.compile(r"CAMediaTiming|kCAMediaTiming|CASpringAnimation|CABasicAnimation|UIView\.animate|UIViewPropertyAnimator")

ROW_DECL = re.compile(r"^[ \t]*(?:(?:private|fileprivate|internal|public)\s+)?struct\s+(\w*(?:Row|Rows|RowLabel))\b[^{\n]*:\s*[^{\n]*\bView\b[^{\n]*\{", re.M)
TOP_DECL = re.compile(r"^(?:(?:private|fileprivate|internal|public|final)\s+)*(?:struct|class|enum|extension|protocol|actor)\s", re.M)
ROW_COMPONENTS = (
    "DSFeedRow", "DSPushRow", "DSPushRowLabel", "DSDoorRow", "DSCopyRow", "DSToggleRow",
    "DSMoreRow", "walletListRow", "walletStackRow", "walletRowPitch", "TokenRowLabel",
    "DSSpecRow", "DSSpecTable", "DSStepRow", "DSLineOrStack", "AccountLine",
    "MoveReceiptRow", "DSReplyDoors", "DSReplyActs", "DSFactRow", "DSCheckRow",
    "DSNoteField", ".noteBubble()",
    # Screen-side wrappers that are themselves a Design row inside.
    "SubscriptionRow", "MoveDeckFacts", "DSSlabButton",
)
# Whole files that are not the app's design: each with its reason.
EXEMPT_FILES = {
    "Shell/ProbeHooks.swift": "DEBUG launch-arg probes; draws test fixtures, never a screen",
    "Shell/PrivateStepsPreview.swift": "a DEBUG-only preview stage, never shipped",
}
# Rows kept by a ruling, each with its reason; a new one needs the owner.
EXEMPT_ROWS = {
    "TravelRow": "draws nothing: it wraps a row and marks where the card leaves from (CardTravel)",
    "MoveChoiceRowLabel": "Move is settled (owner, 2026-12-18: leave Move alone)",
    "MoveFactRow": "Move is settled (owner, 2026-12-18)",
    "MoveDeckRowLabel": "Move is settled (owner, 2026-12-18)",
    "PrivateWarmingRow": "Move is settled (owner, 2026-12-18)",
    "DockSpringRow": "the dock is the app's signature, bespoke by ruling (design-system.md)",
    "DockFolderRow": "the dock is the app's signature, bespoke by ruling (design-system.md)",
}
# One kind in one file kept by a ruling.
EXEMPT_KINDS = {
    ("Screens/MoveSlip.swift", "curve"): "Move is settled; its SpringKeyframe takes a Spring, not an Animation",
}
USE = {
    "font": "`.dsText(.rung)` (a glyph: `.dsGlyph`)",
    "colour": "a `DS` ink or fill",
    "curve": "`DS.Motion.*`",
    "radius": "`DS.Radius.*`",
    "padding": "`DS.Space.*`",
    "ink": "`DS.onPickInk` or a `DS` ink",
    "shadow": "black or a `DS` shadow token",
    "row": "a row from `Design/` (`DSFeedRow`, `DSPushRow`, `walletListRow`, …)",
}


def strip_comments(text: str) -> str:
    """Blank out comments, keeping line numbers and string contents."""
    out, i, n = [], 0, len(text)
    in_str = None  # '"' or '"""'
    while i < n:
        if in_str:
            if text.startswith(in_str, i):
                out.append(in_str); i += len(in_str); in_str = None; continue
            if text[i] == "\\" and i + 1 < n:
                out.append(text[i:i + 2]); i += 2; continue
            out.append(text[i]); i += 1; continue
        if text.startswith('"""', i):
            in_str = '"""'; out.append('"""'); i += 3; continue
        if text[i] == '"':
            in_str = '"'; out.append('"'); i += 1; continue
        if text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            i = j; continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append("\n" * text.count("\n", i, j)); i = j; continue
        out.append(text[i]); i += 1
    return "".join(out)


def findings(text: str):
    """(kind, line number, line) for every hand-rolled use in one file."""
    code = strip_comments(text)
    lines = code.split("\n")
    found = []
    for kind, pat in PATTERNS.items():
        for no, line in enumerate(lines, 1):
            if kind == "curve" and CA_LINE.search(line):
                continue
            for m in pat.finditer(line):
                if kind == "curve" and not m.group(0).endswith("(") and not ANIMATES.search(line):
                    continue
                found.append((kind, no, line.strip()))
    for m in ROW_DECL.finditer(code):
        start = m.end()
        nxt = TOP_DECL.search(code, start)
        body = code[start: nxt.start() if nxt else len(code)]
        if m.group(1) not in EXEMPT_ROWS and not any(c in body for c in ROW_COMPONENTS):
            no = code.count("\n", 0, m.start()) + 1
            found.append(("row", no, f"struct {m.group(1)}"))
    return found


def scan(root: Path):
    """{kind: {relative path: [(line, text), …]}} for the tree under root."""
    base = root / SRC
    result = {k: {} for k in USE}
    for p in sorted(base.rglob("*.swift")):
        rel = p.relative_to(base).as_posix()
        if rel.startswith("Design/") or rel in EXEMPT_FILES:
            continue
        for kind, no, line in findings(p.read_text(encoding="utf-8", errors="replace")):
            if (rel, kind) in EXEMPT_KINDS:
                continue
            result[kind].setdefault(rel, []).append((no, line))
    return result


def counts(scanned):
    return {k: {f: len(v) for f, v in files.items()} for k, files in scanned.items()}


def compare(scanned, baseline):
    """(failures, notes) of the scan against the baseline."""
    fails, notes = [], []
    for kind in USE:
        have = {f: len(v) for f, v in scanned[kind].items()}
        allowed = baseline.get(kind, {})
        for f, n in sorted(have.items()):
            cap = allowed.get(f, 0)
            if n > cap:
                where = "; ".join(f"{f}:{no} {line[:70]}" for no, line in scanned[kind][f])
                fails.append(f"{kind}: {f} has {n}, baseline {cap} — use {USE[kind]}. {where}")
        for f, cap in sorted(allowed.items()):
            n = have.get(f, 0)
            if n < cap:
                notes.append(f"{kind}: {f} is down to {n} from {cap} — run --lower")
    return fails, notes


def lowered(scanned, baseline):
    c = counts(scanned)
    out = {}
    for kind in USE:
        out[kind] = {
            f: min(cap, c[kind].get(f, 0))
            for f, cap in sorted(baseline.get(kind, {}).items())
            if min(cap, c[kind].get(f, 0)) > 0
        }
    return out


def write(path: Path, data):
    path.write_text(json.dumps(data, indent=1, sort_keys=True) + "\n")


def main(argv):
    if "--self-test" in argv:
        return self_test()
    scanned = scan(ROOT)
    if "--write-baseline" in argv:
        write(BASELINE, {k: dict(sorted(v.items())) for k, v in counts(scanned).items()})
        total = sum(sum(v.values()) for v in counts(scanned).values())
        print(f"handrolled-audit: baseline written, {total} uses recorded")
        return 0
    if not BASELINE.exists():
        print("handrolled-audit: no baseline — run with --write-baseline once")
        return 1
    baseline = json.loads(BASELINE.read_text())
    if "--lower" in argv:
        write(BASELINE, lowered(scanned, baseline))
        print("handrolled-audit: baseline lowered to today's counts")
        return 0
    fails, notes = compare(scanned, baseline)
    for n in notes:
        print(f"  note {n}")
    if fails:
        print("handrolled-audit: design drawn by hand outside Design/ grew:")
        for f in fails:
            print(f"  FAIL {f}")
        return 1
    total = sum(sum(v.values()) for v in baseline.values())
    print(f"handrolled-audit: ok, none grew ({total} in the baseline)")
    return 0


def self_test():
    ok = True

    def check(name, cond):
        nonlocal ok
        ok = ok and cond
        print(f"  {'ok  ' if cond else 'FAIL'} {name}")

    def kinds(src):
        return sorted(k for k, _, _ in findings(src))

    # Each kind is caught, and the look-alikes are not.
    check("font caught", kinds('Text("a").font(.system(size: 14))') == ["font"])
    check("UIFont caught", kinds("let f = UIFont.systemFont(ofSize: 12)") == ["font"])
    check("dsText passes", kinds('Text("a").dsText(.body20)') == [])
    check("colour caught", kinds("Color(red: 0.1, green: 0.2, blue: 0.3)") == ["colour"])
    check("hex colour caught", kinds('Color(hex: "#121214")') == ["colour"])
    check("DS ink passes", kinds("Text(x).foregroundStyle(DS.textPrimary)") == [])
    check("a colour from data passes", kinds("Color(hex: act.hex)") == [])
    check("a computed UIColor passes", kinds("UIColor(red: r * 0.5, green: g, blue: b, alpha: 1)") == [])
    check("curve caught", kinds("withAnimation(.easeInOut(duration: 0.3)) { }") == ["curve"])
    check("bare spring caught", kinds("withAnimation(.spring) { }") == ["curve"])
    check("DS.Motion passes", kinds("withAnimation(DS.Motion.standard) { }") == [])
    check("the Linear bridge's case is not a curve", kinds("case .linear: \"linear\"") == [])
    check("a bare curve that animates is caught", kinds(".animation(.easeInOut, value: x)") == ["curve"])
    check("a helper named for rows is not a row", kinds("struct RowPeek: View { var body: some View { Text(a) } }") == [])
    check("Core Animation passes",
          kinds("a.timingFunction = CAMediaTimingFunction(name: .linear)") == [])
    check("radius caught", kinds("RoundedRectangle(cornerRadius: 12)") == ["radius"])
    check("zero radius passes", kinds("RoundedRectangle(cornerRadius: 0)") == [])
    check("token radius passes", kinds("RoundedRectangle(cornerRadius: DS.Radius.card)") == [])
    check("padding caught", kinds("x.padding(16)") == ["padding"])
    check("edge padding caught", kinds("x.padding(.horizontal, 16)") == ["padding"])
    check("token padding passes", kinds("x.padding(.horizontal, DS.Space.s4)") == [])
    check("zero padding passes", kinds("x.padding(.top, 0)") == [])
    check("a comment is not code", kinds("// .font(.system(size: 14))\n/* .padding(16) */") == [])
    check("a string is not a comment",
          kinds('let s = "http://x"; x.padding(16)') == ["padding"])
    check("white words caught", kinds("Text(a).foregroundStyle(.white)") == ["ink"])
    check("Color.white words caught", kinds("Text(a).foregroundColor(Color.white)") == ["ink"])
    check("a DS ink passes", kinds("Text(a).foregroundStyle(DS.onPickInk)") == [])
    check("a white fill is not words", kinds("Circle().fill(.white)") == [])
    check("coloured shadow caught", kinds(".shadow(color: DSX.pink.opacity(0.4), radius: 12)") == ["shadow"])
    check("black shadow passes", kinds(".shadow(color: .black.opacity(0.2), radius: 4)") == [])
    check("DS shadow passes", kinds(".shadow(color: DS.cardShadow, radius: 8)") == [])
    check("an exempt row passes",
          kinds("struct MoveFactRow: View {\n  var body: some View { HStack { Text(t) } }\n}\n") == [])
    hand = "struct BadRow: View {\n  var body: some View { HStack { Text(t) } }\n}\n"
    composed = "struct GoodRow: View {\n  var body: some View { DSFeedRow(thing) }\n}\n"
    check("hand-built row caught", kinds(hand) == ["row"])
    check("composed row passes", kinds(composed) == [])
    check("a row's components are read to the next type, not past it",
          kinds(hand + composed) == ["row"])

    # The ratchet, both ways, over a fake tree.
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        src = root / SRC
        (src / "Screens").mkdir(parents=True)
        (src / "Design").mkdir()
        a = src / "Screens" / "A.swift"
        a.write_text("x.padding(16)\nx.padding(8)\n")
        (src / "Design" / "Tokens.swift").write_text("x.padding(16)\nColor(red: 1, green: 1, blue: 1)\n")
        base = counts(scan(root))
        check("Design/ is not scanned", "Tokens.swift" not in str(base))
        check("within the baseline passes", compare(scan(root), base) == ([], []))
        a.write_text("x.padding(16)\nx.padding(8)\nx.padding(4)\n")
        fails, _ = compare(scan(root), base)
        check("over the baseline fails", len(fails) == 1 and "Screens/A.swift:3" in fails[0])
        a.write_text("x.padding(16)\n")
        fails, notes = compare(scan(root), base)
        check("under the baseline passes with a note", not fails and len(notes) == 1)
        low = lowered(scan(root), base)
        check("--lower takes it down", low["padding"] == {"Screens/A.swift": 1})
        a.write_text("x.padding(16)\nx.padding(8)\nx.padding(4)\n")
        check("--lower never raises", lowered(scan(root), low)["padding"] == {"Screens/A.swift": 1})
        (src / "Screens" / "New.swift").write_text("Text(a).font(.system(size: 9))\n")
        fails, _ = compare(scan(root), base)
        check("a new file with any fails", any("New.swift" in f for f in fails))

    print("handrolled-audit self-test:", "ok" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
