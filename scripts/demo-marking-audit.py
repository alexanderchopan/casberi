#!/usr/bin/env python3
"""Demo marking audit.

WHY THIS EXISTS. Reported by the user: *"i had a user land on demo and not
realize"* — after the capsule had been restyled four times (blue with a
pulse, amber glass, a flat dot, new words). The next answer was
a second marking at the head of the All feed (`DemoLead`) and a capsule that
stood down under it; a later change made the capsule a big blue pill carrying the same
fact and the same Exit, and the next one deleted the lead as the demo said twice
(user: "we also have this, so why not just use this"). The first-launch cover
says it in words now.

That shape has four ways to quietly stop being true, and none of them breaks
a build, moves a pixel on the screen a screenshot sweep opens, or shows up in
a demo census. This file is those four.

ONE · **THE WAY OUT IS ONE IMPLEMENTATION.** `DemoMode.exit` is reached from
exactly one place outside `DemoMode` itself, `DemoLeave.run`. The leave is not
one call: it waits for the fade, deletes in one transaction, resets the source
and tag and lands on Accounts. A second copy written at a new door
would look right and drop one of those.

TWO · **ONE MARKING, AND IT NEVER STANDS DOWN.** The honesty rule's price for the demo is a
marking that is CONTINUOUS. While the lead existed the pill hid under it, and
the flag that hid it had to come from the viewport — `onAppear` in a `List`
tracks cell recycling, so the first cut left the demo with NO marking for most
of a screen. With the lead deleted there is nothing for the pill to yield to,
so its `.opacity(` may read only its own entrance (`settled`), and neither
`DemoLead` nor its flag (`demoLeadVisible`) may come back into the model
(a feature deleted from the surface is deleted from the model).

THREE · **THE COVER BEGINS NO DEMO AND PROMISES NONE (amending
the words on the cover).** The cover said "Here's a demo." and began one for every new person;
a tester found that demo "too crowded" and could not say what the app was
for. The cover now lifts into the person's own empty Feed. A cover that calls
`DemoMode.begin(`, or draws a sentence with the word in it, fails this: the
first puts a person in a demo they never asked for, the second promises one
that does not follow. (A demo already running still pours under the cover,
so `pourIfNeeded` is allowed.)

FOUR · **THE MARKING ANSWERS ONE DOOR, THROUGH ONE DEFINITION.** A DEBUG build
leaves the marking off unless `-showDemoBanner YES` asks for it: only a DEBUG
argument begins the demo, so whoever is in one there asked for it. A shipped
build always draws it, for an install still in a demo begun before that.
`DemoCapture.hidesMarking` is the one definition; the shell reads it to mount the pill, and nothing else reads the raw key — two spellings of one
DEBUG door drift apart, and the half that drifts is the half nobody
screenshots.

WHAT THIS DELIBERATELY DOES NOT CHECK, so it stays honest about its reach:

  · That the pill is DRAWN. `RootShell` mounts it behind a `DemoMode`
    gate the demo census walks; a text check asserting the call site would
    be asserting the diff, which is what `guards-assert-what-you-built` says
    not to spend a harness on.
  · The letters' timing against `autoLift`. Both are constants in one file
    and the fall is CoreAnimation — nothing here can measure a frame, and
    `measure-motion-by-recording-frames` is the rule for that question.
  · Whether the capsule's own words are right. That is a ruling of its own, and the
    strings live in the catalog where `setup-copy-audit.py` reads them.
"""

import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BANNER = "Casberi/Casberi/Screens/DemoBanner.swift"
COVER = "Casberi/Casberi/Screens/IntroCover.swift"
MODE = "Casberi/Casberi/Model/DemoMode.swift"
# The mark is a layer of `RootShell` now (an overlay beside the
# seat, so a pushed screen carries it); it was `MainSurface`'s top inset.
SURFACE = "Casberi/Casberi/Shell/RootShell.swift"
FEED = "Casberi/Casberi/Screens/FeedScreen.swift"
SOURCE_DIRS = ["Casberi/Casberi", "Casberi/Shared", "Casberi/CasberiWidgets"]

# The deleted lead and its flag — neither may come back.
GONE = ("demoLeadVisible", "struct DemoLead")


def strip_comments(text: str) -> str:
    """Comments out, string literals kept, line numbers preserved.

    This repo documents its rules by NAMING the symbols they govern — the
    lesson `sharelink-style-audit.py` and `dead-closure-audit.py` each record
    paying for, and which this file would pay on its first run: the prose
    above spells `DemoMode.exit` and `demoLeadVisible` several times each.
    """
    out, line = [], []
    in_block = in_string = False
    i, n = 0, len(text)
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if in_block:
            if ch == "*" and nxt == "/":
                in_block = False
                i += 2
                continue
            if ch == "\n":
                out.append("".join(line))
                line = []
            i += 1
            continue
        if in_string:
            if ch == "\\":
                line.append("  ")
                i += 2
                continue
            if ch == '"':
                in_string = False
            line.append(ch)
            i += 1
            continue
        if ch == "/" and nxt == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            in_block = True
            i += 2
            continue
        if ch == '"':
            in_string = True
            line.append(ch)
            i += 1
            continue
        if ch == "\n":
            out.append("".join(line))
            line = []
            i += 1
            continue
        line.append(ch)
        i += 1
    out.append("".join(line))
    return "\n".join(out)


def swift_files(root: Path):
    for rel in SOURCE_DIRS:
        base = root / rel
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.swift")):
            yield path


def audit(root: Path):
    findings = []

    def read(rel: str) -> str:
        path = root / rel
        return strip_comments(path.read_text()) if path.is_file() else ""

    # ONE — the way out is one implementation.
    callers = []
    for path in swift_files(root):
        rel = path.relative_to(root).as_posix()
        if rel == MODE:
            continue
        body = strip_comments(path.read_text())
        for lineno, line in enumerate(body.splitlines(), 1):
            if "DemoMode.exit(" in line:
                callers.append((rel, lineno))
    if len(callers) != 1 or callers[0][0] != BANNER:
        where = ", ".join(f"{r}:{n}" for r, n in callers) or "nowhere"
        findings.append(
            "the demo's exit is not one implementation — `DemoMode.exit(` is "
            f"called from {where}, and it belongs to `DemoLeave.run` in "
            f"{BANNER} alone. A second copy drops a step of the leave "
            "(the fade, the one-transaction delete, the filter reset, landing "
            "on Accounts)."
        )

    banner = read(BANNER)

    # TWO — one marking, and it never stands down.
    for m in re.finditer(r"\.opacity\(([^\n]*)\)", banner):
        if m.group(1).strip() != "settled ? 1 : 0":
            findings.append(
                f"the pill's opacity reads more than its entrance "
                f"(`.opacity({m.group(1).strip()})` in {BANNER}). There is no "
                "second marking for it to yield to now, so anything it "
                "stands down for is a screen of the demo with NO marking — "
                "the continuous marking the honesty rule charges the demo for."
            )
    if re.search(r"\.allowsHitTesting\(|\.accessibilityHidden\(\s*(?!true)", banner):
        findings.append(
            f"the pill can stop answering a tap or VoiceOver ({BANNER}) — "
            "the marking carries the only way out."
        )
    for path in swift_files(root):
        body = strip_comments(path.read_text())
        for gone in GONE:
            if gone in body:
                findings.append(
                    f"`{gone}` is back in {path.relative_to(root).as_posix()}. "
                    "The All feed's lead was deleted as the demo said twice "
                    "; a second marking needs a ruling, not a revert."
                )

    # FOUR — the marking answers the capture door, through one definition.
    capture = "DemoCapture.hidesMarking"
    declared = re.search(r"enum\s+DemoCapture\b[^\n]*\{", banner) and "hidesMarking" in banner
    if not declared:
        findings.append(
            f"`{capture}` is not declared where the markings can share it "
            f"({BANNER}). Two spellings of one DEBUG door drift apart, and "
            "the half that drifts is the half nobody screenshots."
        )
    # A shipped build always draws it: the hidden half is DEBUG's alone.
    door = re.search(r"static var hidesMarking: Bool \{(.*?)\n    \}", banner, re.S)
    if door and not re.search(r"#if DEBUG\b.*#else\s*return false\s*#endif", door.group(1), re.S):
        findings.append(
            f"`{capture}` can hide the pill in a shipped build ({BANNER}). "
            "An install still in the demo would show made-up money with no "
            "mark and no way out."
        )
    # The raw key may be read ONLY through that one door.
    for rel in (SURFACE, FEED):
        body = read(rel)
        if rel == FEED:
            # FeedScreen is split across files: read the room as ONE text.
            body += "".join(read(p.relative_to(root).as_posix())
                            for p in sorted((root / FEED).parent.glob("FeedScreen+*.swift")))
        if rel == SURFACE and capture not in body:
            findings.append(
                f"{rel} does not read `{capture}`, so a "
                "DEBUG build draws the pill over every title it stands beside."
            )
        if '"showDemoBanner"' in body:
            findings.append(
                f"{rel} reads the `showDemoBanner` key directly instead of "
                f"through `{capture}`. One door, one definition — a second "
                "copy drifts, and the half that drifts is the half nobody "
                "screenshots."
            )

    # THREE — the cover begins no demo and promises none (amending
    # the cover lifts into the person's own empty Feed).
    cover = strip_comments(read(COVER))
    if "DemoMode.begin(" in cover:
        findings.append(
            f"{COVER} calls `DemoMode.begin(` — the first-launch cover begins "
            "no demo now (a tester found the demo after it \"too "
            "crowded\" and could not say what the app was for). A person who "
            "never asked for a demo must not land in one."
        )
    if re.search(r'Text\(\s*(?:verbatim:\s*)?"[^"\n]*\bdemo\b[^"\n]*"', cover, re.I):
        findings.append(
            f"{COVER} draws a `Text(\"…demo…\")` sentence — the cover would "
            "promise a demo that no longer follows it."
        )

    return findings


# --------------------------------------------------------------------------
# Self-test


FIXTURE_BANNER = '''
import SwiftUI

struct DemoBanner: View {
    var body: some View {
        Button { leave() } label: { Text("Demo") }
        .opacity(settled ? 1 : 0)
    }
    private func leave() {
        DemoLeave.run(context: modelContext, store: store, route: route,
                      filter: filter, chrome: chrome)
    }
}

@MainActor
enum DemoCapture {
    static var hidesMarking: Bool {
        #if DEBUG
        return !flag
        #else
        return false
        #endif
    }
}

@MainActor
enum DemoLeave {
    static func run(context: ModelContext, store: BridgeStore, route: HomeRoute,
                    filter: FeedFilter, chrome: ShellChrome) {
        Task { @MainActor in
            DemoMode.exit(context: context, store: store)
        }
    }
}
'''

FIXTURE_COVER = '''
import SwiftUI

struct IntroCover: View {
    var body: some View { Text("Kept private.", comment: "Second line.") }
    func lift() async { await DemoMode.pourIfNeeded(context: modelContext) }
}
'''

FIXTURE_SURFACE = '''
struct RootShell: View {
    var body: some View {
        if demoActive && !DemoCapture.hidesMarking { DemoBanner() }
    }
}
'''

FIXTURE_FEED = '''
struct FeedScreen: View {
    var body: some View {
        List { roomHead }
    }
}
'''

FIXTURE_MODE = '''
enum DemoMode {
    static func exit(context: ModelContext, store: BridgeStore) {}
}
'''

FIXTURE_OTHER = '''
struct SomeScreen: View {
    var body: some View { Text("hi") }
}
'''


def self_test() -> int:
    failures = []
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for rel, text in (
            (BANNER, FIXTURE_BANNER),
            (COVER, FIXTURE_COVER),
            (MODE, FIXTURE_MODE),
            (SURFACE, FIXTURE_SURFACE),
            (FEED, FIXTURE_FEED),
            ("Casberi/Casberi/Screens/SomeScreen.swift", FIXTURE_OTHER),
        ):
            path = root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)

        if audit(root):
            failures.append(
                "the healthy tree was reported: " + "; ".join(audit(root))
            )

        def mutate(rel, old, new, why):
            path = root / rel
            kept = path.read_text()
            assert old in kept, f"stale mutation anchor: {why}"
            path.write_text(kept.replace(old, new, 1))
            caught = bool(audit(root))
            path.write_text(kept)
            if not caught:
                failures.append(why)

        # 1 · a second door calls the exit directly, skipping the leave.
        mutate(
            "Casberi/Casberi/Screens/SomeScreen.swift",
            'Text("hi")',
            "Text(DemoMode.exit(context: c, store: s))",
            "a second caller of DemoMode.exit was not reported",
        )
        # 2 · the pill learns to stand down again.
        mutate(
            BANNER,
            ".opacity(settled ? 1 : 0)",
            ".opacity(settled && !yields ? 1 : 0)",
            "a pill that stands down was not reported",
        )
        # 3 · the lead comes back.
        mutate(
            FEED,
            "List { roomHead }",
            "List { DemoLead(); roomHead }\n}\nstruct DemoLead: View {",
            "a revived DemoLead was not reported",
        )
        # 4 · its flag comes back into the model.
        mutate(
            "Casberi/Casberi/Screens/SomeScreen.swift",
            'Text("hi")',
            'Text("hi").onDisappear { chrome.demoLeadVisible = false }',
            "a revived demoLeadVisible was not reported",
        )
        # 5 · the pill stops answering a tap.
        mutate(
            BANNER,
            ".opacity(settled ? 1 : 0)",
            ".opacity(settled ? 1 : 0)\n        .allowsHitTesting(ready)",
            "a pill that can refuse its tap was not reported",
        )
        # 6 · the shell grows its own copy of the door instead of sharing one.
        mutate(
            SURFACE,
            "DemoCapture.hidesMarking",
            'UserDefaults.standard.string(forKey: "showDemoBanner") != nil',
            "a second definition of the capture door was not reported",
        )
        # 6b · a shipped build hides the pill too.
        mutate(
            BANNER,
            "        #else\n        return false\n        #endif",
            "        #else\n        return true\n        #endif",
            "a shipped build that hides the pill was not reported",
        )
        # 7 · the cover begins the demo again.
        mutate(
            COVER,
            "await DemoMode.pourIfNeeded(context: modelContext)",
            "DemoMode.begin(store: store); await DemoMode.pourIfNeeded(context: modelContext)",
            "a cover that begins the demo was not reported",
        )
        # 8 · the cover promises a demo in its sentence.
        mutate(
            COVER,
            'Text("Kept private.", comment: "Second line.")',
            'Text("Here\'s a demo.", comment: "Second line.")',
            "a cover sentence promising a demo was not reported",
        )
        # 9 · the promise skips the catalog and is still a promise.
        mutate(
            COVER,
            'Text("Kept private.", comment: "Second line.")',
            'Text(verbatim: "Here\'s a demo.")',
            "a verbatim cover sentence promising a demo was not reported",
        )

    if failures:
        for f in failures:
            print(f"self-test FAILED: {f}", file=sys.stderr)
        return 1
    print("demo marking audit self-test: ok (9 mutations)")
    return 0


def main() -> int:
    if "--self-test" in sys.argv[1:]:
        return self_test()
    findings = audit(ROOT)
    if not findings:
        print("demo marking audit: ok (4 checks)")
        return 0
    print("The demo's marking has drifted:\n")
    for f in findings:
        print(f"  · {f}\n")
    return 1


if __name__ == "__main__":
    sys.exit(main())
