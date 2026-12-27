#!/usr/bin/env python3
"""No plates: what separates two blocks is air.

`dsWidgetSurface` — the elevated widget card: the sheet fill at the widget
radius, lifted off the page by the ambient card shadow — was the app's default
way of saying "these things belong together". It has been taken off one kind of
block at a time, each after its own report:

  •       every row, and the reading cover's own deck
          ("i made a mistake by adding cards to rows i think it makes the app
           look worse")
  •       every account page ("nothing on an account page is boxed but the
          entry well")
  •       the wallet family's Actions and Readings ("they should not have
          cards")
  •       every room head ("again here, we don't want cards that are like this")
  •       the remaining forty-four — every gen-UI module, L2BEAT and Walletbeat
          and their sheets, the settings list, the two wallet cards, the themes
          lede, the wallet's coming-up section, the naming prompt, the address
          book's nudge, the X person card, Cloudflare's runway, a devnet's
          roster ("more cards, these gotta go")
  •       the plates that survived under OTHER spellings (user, of the wallet's
          "Worth a look" tray: "these plates"): `dsInkFill` on every row of
          that tray, `dsWell` around rows, paragraphs, fact tables and stat
          tiles in the thing sheet, the social sheet and a dozen cards, and
          `dsListCardRow` lifting every settings-side List section.

WHY A MECHANICAL CHECK, AND NOT A LINE IN A DOC. Six passes of the same
deletion is six chances for the next session to paste a plate onto the next
block it writes — the modifier is one line, it reads as harmless, and it renders
as a perfectly tidy card in every screenshot, every screen sweep and every
build. One pass pinned one spelling and a later one found three more. The only thing that
can catch it is a grep that runs on every verify.

THE FOUR CHECKS

  1. THE LIFT — `dsWidgetSurface` / `dsCard` / `dsElevatedSurface`. Drawn only
     by `Design/Glass.swift`, the definitions. Nothing else, anywhere.
  2. THE INK FILL — `dsInkFill`, the card colour with the pour and no shadow.
     Allowed only on the floating layer (a landing's flight over the feed).
  3. THE WELL — `dsWell`, the recessed rung. A well holds something you TYPE
     into, a room's lead or a room scope's figure, a monospaced value,
     or a small control face. Every file allowed one is listed below with how
     many it may draw, so a new well in an allowed file fails as surely as a
     well in a new file. The ratchet also fails a STALE allowance: a file that
     draws fewer than it is allowed says so, and the number must come down.

  4. THE LIST PLATE — a set of your own things stands on one plate, its name
     over it (`SectionPanelGroup`, `dsListCard`). What you scroll by date
     (Transactions, Round-ups, the Statement) or search through (a catalog)
     stands on the page. Which one a list is, is a judgement, so every screen
     that draws a plate is named below: a screen that starts drawing one and a
     listed screen that stops both fail, and a list named flat may not draw one.
     Walletbeat's followed wallets stood loose under a small grey word while
     every sibling page had a plate, and nothing noticed.

WHAT THIS DOES NOT CHECK, stated so it is not mistaken for a general
no-backgrounds rule: glass (the floating layer's own material), chips, row
press fills, meters, figure cells, image clips, and `background(…)` fills a
component draws for contrast. A hand-drawn pill behind text is
`ds-template-audit.py`'s check C.

Usage:  scripts/plate-audit.py [--self-test]
Exit 0 = clean.
"""
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TREE = "Casberi"

# The elevated ladder's three spellings — `dsCard` and `dsElevatedSurface` are
# the same lift under other names, and a sweep that pinned only the third would
# be answered by renaming the call.
LIFT = re.compile(r"\.(dsWidgetSurface|dsCard|dsElevatedSurface)\(")
INK = re.compile(r"\.dsInkFill\(")
WELL = re.compile(r"\.dsWell\(")

# file name → why it may still draw the lift. An entry is a RULING, not a snooze.
LIFT_ALLOWED = {
    "Glass.swift": "the definitions themselves",
}

# file name → (ink fills it may draw, why).
INK_ALLOWED = {
    "Glass.swift": (0, "the definition itself"),
    "RootShell.swift": (1, "a landing's flight crossing the feed — the floating layer, not content"),
}

# file name → (wells it may draw, why). Counted, like ds-template-audit's ratchet.
WELL_ALLOWED = {
    # No box draws a well now: the top box keeps its size and place, no fill.
    "Glass.swift": (0, "the definition itself"),
    "VoiceListeningBand.swift": (1, "the live transcript, one band for the composer and the note sheet — the floating layer"),
    "AgentChatView.swift": (1, "the agent room's entry field — the one thing the other-spellings pass "
                               "leaves a well for, and the same shape the composer's "
                               "own draft field takes"),
    "AddressBookViews.swift": (2, "the name entry field and the compact copy button's face; the action tiles lost theirs"),
    "ConnectWalletRow.swift": (1, "the pairing URI, a monospaced value with its copy button"),
    "SubscriptionSheets.swift": (1, "the billing page's address, an entry field"),
    "SafePairTray.swift": (1, "the entry field its two trays share: a pairing link, a pasted signing request"),
    "SafeAskSheet.swift": (1, "the pasted statement, an entry field"),
    "ThingContent.swift": (1, "a monospaced text block"),
    "NoteSheetViews.swift": (1, "a monospaced code block"),
    "DSHomeCard.swift": (1, "Home's six cards, each one button: a control's face, ruled by the user ("
                            "\"we do cards like buttons\"; the lifted ink card lost its bottom edge on the black page)"),
    "FeedScreen+HomeHead.swift": (1, "the phone's Home lead: the start's quiet well only; the head's grey plate "
        "is deleted with the balance's lines on the page"),
    "FeedScreen+DaySections.swift": (1, "the first run's \"Set up your feed\", the pair of the money card over it "
                                        "(the wallet's start on a card and the feed's bare read as two "
                                        "unrelated things)"),
}


LIST_PLATE = re.compile(r"\bSectionPanelGroup\b|\.dsListCard\(")

# file name → the set of your things it holds.
LIST_PLATED = {
    "AccountPage.swift": "what a linked account follows, and its own lines",
    "AddressBookViews.swift": "a contact's own accounts",
    "AddressesScreen.swift": "a contact's own lines",
    "FeedScreen+NotesRoom.swift": "your notes",
    "FeedScreen+Scroll.swift": "Home's sections, and the definition itself",
    "FeedScreen+WalletRoom.swift": "every Wallet page's sections",
    "FeedScreen+WalletSafePools.swift": "your pools",
    "NetworkReachScreen.swift": "who saw what, by section",
    "PlacesHead.swift": "your places",
    "PrivyAppsSheet.swift": "your Privy apps",
    "SafeScreen.swift": "your Safe's keys and apps",
    "SourcesLibrary.swift": "the accounts you linked",
    "WalletConnectionScreen.swift": "your connections",
}

# file name → what makes it a list to scroll or search.
LIST_FLAT = {
    "FeedScreen+Statement.swift": "by month",
    "L2beatDirectoryScreen.swift": "a catalog: every chain",
    "LinkList.swift": "a catalog: every app to link",
    "WalletbeatDirectoryScreen.swift": "a catalog: every wallet",
}


def strip_comments(src: str) -> str:
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    kept = [l for l in src.splitlines() if not l.strip().startswith("//")]
    return "\n".join(re.sub(r"(?<!:)//.*$", "", l) for l in kept)


def scan(root: Path, tree: str = TREE) -> list[tuple[str, int, str]]:
    """Every finding as (relative path or file, line, message). Line 0 is a
    per-file finding (an over-count or a stale allowance)."""
    findings: list[tuple[str, int, str]] = []
    for path in sorted((root / tree).rglob("*.swift")):
        rel = path.relative_to(root).as_posix()
        code = strip_comments(path.read_text())
        lines = code.splitlines()
        # 1. the lift
        if path.name not in LIFT_ALLOWED:
            for i, line in enumerate(lines, start=1):
                if LIFT.search(line):
                    findings.append((rel, i, "the elevated card: " + line.strip()))
        # 2 and 3. counted spellings
        for regex, allowed, name in ((INK, INK_ALLOWED, "dsInkFill"),
                                     (WELL, WELL_ALLOWED, "dsWell")):
            hits = [(i, l.strip()) for i, l in enumerate(lines, start=1)
                    for _ in regex.findall(l)]
            cap = allowed.get(path.name, (0, ""))[0]
            if len(hits) > cap:
                for i, text in hits:
                    findings.append((rel, i, f"{name} ({len(hits)} drawn, {cap} allowed): {text}"))
            elif path.name in allowed and len(hits) < cap:
                findings.append((rel, 0, f"{name}: draws {len(hits)} of its {cap} — "
                                         f"lower the allowance in plate-audit.py"))
        # 4. the list plate
        plate = next((i for i, l in enumerate(lines, start=1) if LIST_PLATE.search(l)), 0)
        if plate and path.name in LIST_FLAT:
            findings.append((rel, plate, f"a plate on a list to scroll or search ({LIST_FLAT[path.name]})"))
        elif plate and path.name not in LIST_PLATED:
            findings.append((rel, plate, "a list plate on a screen not named in LIST_PLATED: "
                                         "name the set of your things it holds, or leave it flat"))
        elif not plate and path.name in LIST_PLATED:
            findings.append((rel, 0, f"its list lost its plate ({LIST_PLATED[path.name]})"))
    return findings


def report(findings: list[tuple[str, int, str]]) -> int:
    if not findings:
        print("plate audit: clean — no lift outside Glass.swift, and every "
              "ink fill, well and list plate is on its list")
        return 0
    print("✗ a plate is back on content:")
    for rel, line, text in findings:
        where = f"{rel}:{line}" if line else rel
        print(f"    {where}  {text}")
    print()
    print("  Six passes deleted plates from every kind of block in the app (")
    print("  rows, account pages, the wallet family's lists, every")
    print("  room head, the remaining forty-four, the other spellings).")
    print("  What separates two blocks is air. A well holds only what you type")
    print("  into, a room's lead, a monospaced value or a small control face. If")
    print("  a NEW surface genuinely needs one, that is a ruling in docs/design-system.md")
    print("  and a row in this audit's allowances, not a modifier on a chain.")
    return 1


def self_test() -> int:
    """A planted tree covering every check in both directions."""
    ok = True
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        src = root / TREE / "Screens"
        src.mkdir(parents=True)
        design = root / TREE / "Design"
        design.mkdir(parents=True)
        shell = root / TREE / "Shell"
        shell.mkdir(parents=True)

        def plant(folder: Path, name: str, body: str) -> None:
            (folder / name).write_text(f"struct X: View {{\n    var body: some View {{ {body} }}\n}}\n")

        plant(src, "CleanCard.swift", 'Text("hi").padding(DS.Space.s4)')
        plant(src, "PlatedCard.swift", 'Text("hi").dsWidgetSurface()')
        plant(src, "RenamedCard.swift", 'Text("hi").dsCard()')
        (src / "TalksAboutIt.swift").write_text(
            "struct TalksAboutIt: View {\n"
            "    /// It used to wear `.dsWidgetSurface()` and `.dsWell()` and no longer does.\n"
            "    var body: some View { Text(\"hi\") }\n}\n")
        (design / "Glass.swift").write_text(
            "extension View {\n"
            "    func dsWidgetSurface() -> some View { dsElevatedSurface() }\n}\n")
        plant(src, "InkedRow.swift", 'Text("hi").dsInkFill()')
        plant(shell, "RootShell.swift", 'Text("flight").dsInkFill()')
        plant(src, "WelledRow.swift", 'Text("hi").dsWell()')
        plant(src, "ThingContent.swift", 'VStack { Text("a").dsWell(); Text("b").dsWell() }')
        plant(src, "NoteSheetViews.swift", 'Text("code")')
        plant(src, "NewList.swift", 'VStack { rows }.dsListCard()')
        plant(src, "SafeScreen.swift", 'VStack { rows }')
        plant(src, "PlacesHead.swift", 'VStack { rows }.dsListCard()')
        plant(src, "LinkList.swift", 'SectionPanelGroup { rows }')

        findings = scan(root)
        flagged = {rel for rel, _, _ in findings}

        def said(rel: str, fragment: str) -> bool:
            return any(r == rel and fragment in m for r, _, m in findings)

        cases = [
            ("a plated card is caught", f"{TREE}/Screens/PlatedCard.swift" in flagged),
            ("the same lift under another name is caught",
             f"{TREE}/Screens/RenamedCard.swift" in flagged),
            ("a clean card passes", f"{TREE}/Screens/CleanCard.swift" not in flagged),
            ("a file that only TALKS about a plate passes",
             f"{TREE}/Screens/TalksAboutIt.swift" not in flagged),
            ("the definitions' own file is not flagged",
             f"{TREE}/Design/Glass.swift" not in flagged),
            ("an ink fill on a row is caught", f"{TREE}/Screens/InkedRow.swift" in flagged),
            ("the flight's ink fill is allowed", f"{TREE}/Shell/RootShell.swift" not in flagged),
            ("a well around a row is caught", f"{TREE}/Screens/WelledRow.swift" in flagged),
            ("a second well in an allowed file is caught",
             said(f"{TREE}/Screens/ThingContent.swift", "2 drawn, 1 allowed")),
            ("a stale allowance is reported",
             said(f"{TREE}/Screens/NoteSheetViews.swift", "draws 0 of its 1")),
            ("a plated list nobody named is caught",
             said(f"{TREE}/Screens/NewList.swift", "not named in LIST_PLATED")),
            ("your things losing their plate is caught",
             said(f"{TREE}/Screens/SafeScreen.swift", "lost its plate")),
            ("a named plate passes", f"{TREE}/Screens/PlacesHead.swift" not in flagged),
            ("a plate on a catalog is caught",
             said(f"{TREE}/Screens/LinkList.swift", "scroll or search")),
        ]
        for what, passed in cases:
            print(f"  {'ok  ' if passed else '✗   '} {what}")
            ok &= passed
    print("plate-audit self-test:", "ok" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        sys.exit(self_test())
    sys.exit(report(scan(ROOT)))
