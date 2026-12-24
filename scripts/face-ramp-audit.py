#!/usr/bin/env python3
"""Casberi face-ramp audit — every round identity mark takes a `DS.Face` tier
(prd §355b, 2026-08-11), never a raw number.

WHY THIS IS MECHANICAL AND NOT A NOTE IN A DOC. The ramp exists because these
sizes had drifted to SIXTEEN different literals across FORTY-SEVEN call sites
(14·16·18·20·22·24·26·28·32·36·38·40·50·52·56·60) — two horizontal face
shelves doing the identical job disagreed (52 against 60), and so did two
picker lists (32 against 36). Nobody chose that. It accumulated one screen at
a time, over months, because every call site spelled its own number and
NOTHING ANYWHERE COULD SEE THE SET. That is the exact failure mode this
codebase already answers with a script everywhere else (`catalog-sync.sh`,
the liveness audit, the keychain audit): a rule that lives only in someone's
memory is re-broken by the next screen that needs an avatar, and the drift is
invisible in every build, every screenshot and every review, because ANY of
these values renders perfectly on its own. You can only see it by listing all
47 at once, which is what this does.

WHAT COUNTS AS A FACE. `WalletFace` always (it draws nothing else), plus
`RemoteThumb`/`BridgeIcon` when `circular: true` — a round mark standing in
the same slot a person's avatar would, whether it is a face, a wallet
identicon, or an app icon covering for a missing picture.

DELIBERATELY NOT COVERED, so this can't become a lint that cries wolf: the
source strip's and Sources Tray's chip metrics (`iconSize`), which are sized
by their own grid rather than by adjacent text and are already named
constants; a mark inside a circle pack (`DSCirclePack`'s `mark:` closure,
prd §917), whose diameter IS the figure — the circle's area is its share, so a
tier would draw a wrong number — escaped only when the size is that closure's
own diameter parameter; and any SQUARE `BridgeIcon`, which is a brand mark in a tile, not
a face — that one is not unchecked, it belongs to the OTHER ramp:
`design-ramp-audit.py` holds it to `DS.Mark`. The two ramps agree on their
first three rungs by construction (`DS.Mark.badge`/`.row`/`.list` are the
`DS.Face` values), because in a row a mark and a face stand in the same slot
and must never disagree; they diverge above it, where a brand mark heads a
card or a screen and a face never does. `circular:` is what tells the two
apart, which is why they stay two checks.

Static, self-tested, no build. Exit non-zero on failure.
"""
import re
import sys
import pathlib
import collections

CALL = re.compile(r'\b(WalletFace|RemoteThumb|BridgeIcon)\s*\((.{0,240}?)\)', re.S)
COMMENT = re.compile(r'^[ \t]*///?.*$|(?<![:"\w])//[^\n]*$', re.M)
SIZE = re.compile(r'size:\s*([A-Za-z0-9_.]+)')
TIERS = ("badge", "row", "list", "shelf")

# A named constant is allowed only if it RESOLVES to a tier — checked below by
# reading its own declaration. `iconSize` is the documented chip-metric escape.
CHIP_METRICS = {"iconSize", "Self.iconSize"}


def uncommented(src: str) -> str:
    """The source with comment BODIES blanked, lines and columns preserved.

    A file that DOCUMENTS this rule by naming what it must not do —
    "`WalletFace(size: someFunction())` is exactly how a raw number gets back
    onto a face" — used to fail against its own explanation (2026-08-21). Same
    class as the Obsidian, Cursor, Instagram, journal-room and one-inference
    guards, all of which read a comment-stripped copy for the same reason; this
    audit was the one that grepped raw source. Blanked rather than deleted so
    every reported line number still points where it did.
    """
    return COMMENT.sub(lambda m: " " * len(m.group(0)), src)


def faces(src: str):
    """Yield (kind, size_expr, line) for every face-shaped call in `src`."""
    src = uncommented(src)
    for m in CALL.finditer(src):
        kind, args = m.group(1), m.group(2)
        sz = SIZE.search(args)
        if not sz:
            continue
        if kind != "WalletFace" and "circular: true" not in args:
            continue
        yield kind, sz.group(1), src[: m.start()].count("\n") + 1


IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_.]*')

# `DSCirclePack(items: …, mark: { circle, diameter in` — the closure header whose
# second parameter is the circle's diameter.
PACK_MARK = re.compile(r'DSCirclePack\s*\(.{0,400}?mark:\s*\{\s*\w+\s*,\s*(\w+)\s+in\b', re.S)


def in_pack_mark(src: str, size: str, line: int) -> bool:
    """Is `size` the diameter a `DSCirclePack` hands its `mark:` closure?

    THE PACK ESCAPE (prd §917, 2026-09-25). A circle pack draws each mark AS
    its circle — area ∝ share — so the mark's size is the figure's datum, not
    a slot beside text, and no ramp rung can hold it (the same reason the chip
    metric is escaped: sized by its own geometry, not by adjacent text). It is
    scoped to the closure's OWN parameter: the call must sit inside the
    closure body (within a few lines of its header) and name exactly the
    parameter the header binds. A `diameter` declared anywhere else, or a
    literal inside the closure, is still a finding (DIRTY_PACK_* pin both).
    """
    src = uncommented(src)
    upto = "\n".join(src.split("\n")[:line - 1])
    last = None
    for m in PACK_MARK.finditer(upto):
        last = m
    if not last or last.group(1) != size:
        return False
    return upto[last.end():].count("\n") <= 8


FUNC = re.compile(r'func\s+(\w+)\s*\(([^)]*)\)')


def param_resolves(bare: str, src: str, seen: frozenset) -> bool:
    """Is `bare` a parameter of a function in this file whose EVERY call hands
    it a size that resolves to a tier?

    THE SHARED CIRCLE (2026-12-23). Risks draws the services a risk names in
    one row mark: one whole, or up to three small ones in the same circle's
    room, each `DS.Face.row * 0.53`. The small ones are a fraction of the tier
    the circle holds, which the resolver already accepts one hop away — but
    they reach the face through a helper (`mark(_ name:, _ size:)`), and a
    parameter has no declaration to read, so a correct call site was called
    wrong. A parameter is judged by what its callers hand it, and by ALL of
    them: one caller passing a raw number, or a function nobody calls, is
    still a finding (DIRTY_PARAM_* pin both).
    """
    for f in FUNC.finditer(src):
        params = [q.strip() for q in f.group(2).split(",")]
        at = next((i for i, q in enumerate(params)
                   if re.match(r'(?:\w+\s+)?%s\s*:' % re.escape(bare), q)), None)
        if at is None:
            continue
        calls = [c for c in re.finditer(
                     r'(?<![\w.])%s\(([^()\n]*(?:\([^()\n]*\)[^()\n]*)*)\)'
                     % re.escape(f.group(1)), src)
                 if not src[:c.start()].rstrip().endswith("func")]
        if not calls:
            return False
        for c in calls:
            args = [a.strip() for a in c.group(1).split(",")]
            if at >= len(args):
                return False
            arg = args[at].split(":")[-1].strip()
            if "DS.Face." in arg:
                continue
            idents = [i for i in IDENT.findall(arg) if not i[0].isdigit()]
            if not any(resolves_to_tier(i, src, seen | {bare}) for i in idents):
                return False
        return True
    return False


def resolves_to_tier(name: str, src: str, seen: frozenset = frozenset()) -> bool:
    """Does a named constant's own declaration read a DS.Face tier?

    ONE EXTRA HOP (2026-08-22, prd §444). `AddressFlightOverlay` interpolates a
    travelling face between two ends that ARE ramp tiers — but they arrive as
    parameters, so the local it computes reads `fromSize + (toSize - fromSize)
    * progress` and names no tier itself. The rule is satisfied and the first
    cut of this resolver could not see it: it read one declaration and stopped.

    So an expression naming no tier is followed through the identifiers it
    DOES name, depth-bounded and cycle-guarded. ANY of them resolving is
    enough, which is deliberately permissive — the alternative is demanding
    that every identifier resolve, and `progress` is a bare `let progress:
    CGFloat` parameter with no initialiser at all, so a strict rule would
    reject the one shape this hop exists for. A constant built out of a raw
    number and nothing else still resolves to nothing and is still flagged,
    which is the case the fixtures pin.
    """
    src = uncommented(src)
    bare = name.split(".")[-1]
    if bare in seen or len(seen) > 3:
        return False
    # `\b` AFTER THE NAME, and it is load-bearing (2026-09-06). Without it
    # `let icon` matched `let iconGap: CGFloat = DS.Space.s2` — a DIFFERENT
    # constant, 740 lines earlier in the same file — and the resolver then
    # judged `icon` by that stranger's declaration and reported the real one
    # unresolvable. Same class as the liveness audit's `.thing` matching
    # `.thingID` as a substring. A prefix collision is the normal case in this
    # tree, not a freak one: `icon`/`iconGap`/`iconSize` all live in
    # SourceChips.swift, and the resolver reads the FIRST match in the file.
    decl = re.search(
        r'(?:let|var)\s+%s\b\s*:?[^=\n]*=\s*([^\n]+)' % re.escape(bare), src)
    if not decl:
        decl = re.search(
            r'(?:let|var)\s+%s\b\s*:[^{\n]+\{\s*([^}\n]+)\}' % re.escape(bare), src)
    if not decl:
        return param_resolves(bare, src, seen)
    expr = decl.group(1)
    if "DS.Face." in expr:
        return True
    # THE CHIP METRIC, MAGNIFIED (prd §621, 2026-09-05). The dock's chips are
    # continuous now — a chip draws at `iconSize * m`, where `m` is the
    # magnification under the finger — so the escape written for the BARE
    # metric has to survive one arithmetic hop, the same way a tier does. It
    # stays an escape and not a blanket pass: the metric must actually be
    # REACHED, so `let icon = 46 * m` names nothing on either ramp and is
    # still a finding (DIRTY_CHIP_MAGNIFIED pins exactly that).
    if any(ident.split(".")[-1] in {c.split(".")[-1] for c in CHIP_METRICS}
           for ident in IDENT.findall(expr)):
        return True
    return any(resolves_to_tier(ident, src, seen | {bare})
               for ident in IDENT.findall(expr)
               if ident.split(".")[-1] != bare)


def audit(root: pathlib.Path):
    findings, counts = [], collections.Counter()
    for f in sorted(root.rglob("*.swift")):
        src = f.read_text()
        for kind, size, line in faces(src):
            if size.startswith("DS.Face."):
                counts[size] += 1
                continue
            # A BRAND MARK heading a screen, drawn round. This file's own
            # header states the two ramps "diverge above [the first three
            # rungs], where a brand mark heads a card or a screen and a face
            # never does" — and `DS.Mark.hero` is that rung. `circular:` was
            # taken as proof of face-ness, which is true of a mark standing in
            # a person's slot in a ROW and false of one introducing an app at
            # the top of its own page, so this check called a correct call
            # site wrong. Scoped to `BridgeIcon`: a `WalletFace` or a
            # `RemoteThumb` is never a brand mark, so `DS.Mark.hero` on either
            # of those is still a finding.
            if kind == "BridgeIcon" and size == "DS.Mark.hero":
                counts[size] += 1
                continue
            if size in CHIP_METRICS:
                continue
            if in_pack_mark(src, size, line):
                continue
            if size.isdigit():
                findings.append(
                    f"{f}:{line} {kind}(size: {size}) — a raw number. Use a "
                    f"DS.Face tier ({', '.join(TIERS)}).")
            elif not resolves_to_tier(size, src):
                findings.append(
                    f"{f}:{line} {kind}(size: {size}) — `{size}` does not "
                    f"resolve to a DS.Face tier in this file.")
    return findings, counts


DIRTY_RAW = 'WalletFace(address: a, size: 44, circular: true)'
DIRTY_THUMB = 'RemoteThumb(urlString: u, size: 52,\n  circular: true)'
DIRTY_CONST = ('private let myFace: CGFloat = 60\n'
               'WalletFace(address: a, size: myFace, circular: true)')
CLEAN_TIER = 'WalletFace(address: a, size: DS.Face.shelf, circular: true)'
CLEAN_CONST = ('private let rosterFaceSize: CGFloat = DS.Face.shelf\n'
               'WalletFace(address: a, size: rosterFaceSize, circular: true)')
CLEAN_SQUARE = 'BridgeIcon(name: n, size: 46)'          # square mark, not a face
CLEAN_CHIP = 'BridgeIcon(name: n, size: iconSize, circular: true)'
# The SAME escape one hop away — the dock's magnified chip (prd §621). `m` is
# the magnification under the finger, so the size the chip draws at is the chip
# metric times a factor and names no tier itself.
CLEAN_CHIP_MAGNIFIED = ('let icon = iconSize * m\n'
                        'BridgeIcon(name: n, size: icon, circular: true)')
# The same SHAPE with no chip metric in it — a raw number reaching a face
# through a multiplication. Without this the hop above would be an
# unconditional pass wearing an escape's clothes.
DIRTY_CHIP_MAGNIFIED = ('let icon = 46 * m\n'
                        'BridgeIcon(name: n, size: icon, circular: true)')
# A PREFIX COLLISION — the shape that hid the two above for a whole pass. The
# resolver reads the first declaration in the file that matches the name, and
# `iconGap` starts with `icon`, so without a word boundary the clean call below
# is judged by a constant it has nothing to do with and reported unresolvable.
# The dirty twin keeps the boundary honest: adding `\b` must not make every
# prefix-shadowed name pass, only stop it being read as the wrong constant.
CLEAN_PREFIX_SHADOW = ('private static let iconGap: CGFloat = DS.Space.s2\n'
                       'let icon = iconSize * m\n'
                       'BridgeIcon(name: n, size: icon, circular: true)')
DIRTY_PREFIX_SHADOW = ('private static let iconGap: CGFloat = DS.Face.row\n'
                       'let icon = 46 * m\n'
                       'BridgeIcon(name: n, size: icon, circular: true)')
# A face INTERPOLATED between two ramp tiers — the travelling face of
# `AddressFlightOverlay` (prd §441/§444). The ends are tiers; the local that
# mixes them names neither, so this only passes with the extra hop above.
CLEAN_INTERP = ('var fromSize: CGFloat = DS.Face.list\n'
                'var toSize: CGFloat = DS.Face.shelf\n'
                'let size = fromSize + (toSize - fromSize) * progress\n'
                'WalletFace(address: a, size: size, circular: true)')
# The same shape with neither end on the ramp — still a raw number reaching a
# face through two hops, and still flagged. Without this the hop above would be
# an unconditional pass wearing a resolver's clothes.
DIRTY_INTERP = ('var fromSize: CGFloat = 36\n'
                'var toSize: CGFloat = 56\n'
                'let size = fromSize + (toSize - fromSize) * progress\n'
                'WalletFace(address: a, size: size, circular: true)')
# A file that EXPLAINS the rule by naming what it must not do. Both halves are
# in the fixture on purpose: the comment names a dirty call and the real call
# below it is clean, so a fixture that only carried the comment would pass for
# the wrong reason (2026-08-21 — this audit's own first comment-blind run).
CLEAN_DOCUMENTED = ('// `WalletFace(size: someFunction())` is how a raw number\n'
                    '// gets back onto a face — never do this.\n'
                    '/// Nor `WalletFace(address: a, size: 44, circular: true)`.\n'
                    'WalletFace(address: a, size: DS.Face.list, circular: true)')


# A mark drawn AS a circle-pack circle (prd §917): its size is the circle's
# diameter, bound by the pack's own `mark:` closure.
CLEAN_PACK = ('DSCirclePack(items: packed, mark: { circle, diameter in\n'
              '    BridgeIcon(name: circle.id, size: diameter, circular: true)\n'
              '})')
# A `diameter` that is NOT the pack's parameter — a raw number wearing the
# escape's name. Without this the escape would pass any local called diameter.
DIRTY_PACK_NAME = ('let diameter: CGFloat = 46\n'
                   'DSCirclePack(items: packed, mark: { circle, d in\n'
                   '    BridgeIcon(name: circle.id, size: diameter, circular: true)\n'
                   '})')
# The same name OUTSIDE any pack — a face sized by a free-standing local.
DIRTY_PACK_OUTSIDE = ('let diameter: CGFloat = 46\n'
                      'WalletFace(address: a, size: diameter, circular: true)')


# A ROUND brand mark heading a screen — the product-page header. Legal on the
# Mark ramp, which is where a mark that heads a screen belongs.
CLEAN_MARK_HERO = 'BridgeIcon(name: n, size: DS.Mark.hero, circular: true)'
# The same rung on a WALLET FACE, which is never a brand mark. Without this the
# carve-out above would be a hole any face could climb through — the exact
# "an exemption that defends nothing is a snooze" shape.
DIRTY_MARK_HERO = 'WalletFace(address: a, size: DS.Mark.hero, circular: true)'


# SEVERAL SMALL MARKS IN ONE CIRCLE'S ROOM (Risks, 2026-12-23): the size
# reaches the face through a helper's parameter, and every caller hands it the
# tier or a fraction of it.
CLEAN_PARAM = ('let small = DS.Face.row * 0.53\n'
               'mark(names[0], small)\n'
               'mark(names.first ?? "", DS.Face.row)\n'
               'private func mark(_ name: String, _ size: CGFloat) -> some View {\n'
               '    BridgeIcon(name: name, size: size, circular: true)\n'
               '}')
# One caller hands the same helper a raw number: the parameter is no pass.
DIRTY_PARAM_RAW = CLEAN_PARAM.replace('mark(names[0], small)', 'mark(names[0], 21)')
# ...or a local that is itself a raw number.
DIRTY_PARAM_LOCAL = CLEAN_PARAM.replace('DS.Face.row * 0.53', '21')
# A helper nobody calls proves nothing about the size it will be handed.
DIRTY_PARAM_UNCALLED = ('private func mark(_ name: String, _ size: CGFloat) -> some View {\n'
                        '    BridgeIcon(name: name, size: size, circular: true)\n'
                        '}')


def self_test(tmp: pathlib.Path) -> None:
    """A check that cannot fail proves nothing — prove each shape."""
    cases = [
        ("a raw number", DIRTY_RAW, True),
        ("a raw number on a multi-line circular thumb", DIRTY_THUMB, True),
        ("a constant that resolves to a raw number", DIRTY_CONST, True),
        ("a tier used directly", CLEAN_TIER, False),
        ("a constant that resolves to a tier", CLEAN_CONST, False),
        ("a SQUARE brand mark (not a face)", CLEAN_SQUARE, False),
        ("the documented chip-metric escape", CLEAN_CHIP, False),
        ("…the same escape MAGNIFIED, one hop away", CLEAN_CHIP_MAGNIFIED, False),
        ("…the same shape with a raw number instead", DIRTY_CHIP_MAGNIFIED, True),
        ("a name SHADOWED by a longer one declared earlier", CLEAN_PREFIX_SHADOW, False),
        ("…the same shadowing over a raw number", DIRTY_PREFIX_SHADOW, True),
        ("a face interpolated between two tiers", CLEAN_INTERP, False),
        ("…the same interpolation between two raw numbers", DIRTY_INTERP, True),
        ("a comment that NAMES a dirty call", CLEAN_DOCUMENTED, False),
        ("a mark sized by its circle-pack circle", CLEAN_PACK, False),
        ("…a `diameter` the pack closure does not bind", DIRTY_PACK_NAME, True),
        ("…the same name outside any pack", DIRTY_PACK_OUTSIDE, True),
        ("a round brand mark heading a screen", CLEAN_MARK_HERO, False),
        ("…the same rung on a face, which is never a brand mark", DIRTY_MARK_HERO, True),
        ("small marks sharing one circle, sized through a helper", CLEAN_PARAM, False),
        ("…one caller handing that helper a raw number", DIRTY_PARAM_RAW, True),
        ("…a caller's local that is a raw number", DIRTY_PARAM_LOCAL, True),
        ("…a helper nobody calls", DIRTY_PARAM_UNCALLED, True),
    ]
    for label, body, should_flag in cases:
        d = tmp / "selftest"
        d.mkdir(exist_ok=True)
        (d / "F.swift").write_text(body)
        found, _ = audit(d)
        if bool(found) != should_flag:
            sys.exit(f"✗ self-test FAILED: {label} — "
                     f"{'not flagged' if should_flag else 'wrongly flagged'}")
        print(f"  ✓ self-test: {label}")


def main() -> None:
    here = pathlib.Path(__file__).resolve().parent.parent
    import tempfile
    with tempfile.TemporaryDirectory() as t:
        print("face-ramp-audit: self-test…")
        self_test(pathlib.Path(t))

    findings, counts = audit(here / "Casberi")
    if findings:
        print("\nface-ramp-audit: FAILURES\n")
        for f in findings:
            print("  ✗ " + f)
        print("\n  The ramp is DS.Face.badge/row/list/shelf "
              "(Design/DesignTokens.swift). A face's size is decided by what "
              "it sits beside — see the tier docs before adding a value.")
        sys.exit(1)

    total = sum(counts.values())
    spread = " · ".join(f"{k.split('.')[-1]} {v}" for k, v in sorted(counts.items()))
    print(f"\nface-ramp-audit: OK — {total} face draws, all on the ramp ({spread}).")


if __name__ == "__main__":
    main()
