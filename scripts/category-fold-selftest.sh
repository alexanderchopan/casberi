#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi category-fold self-test — the ordering and resolution rules behind
# EVERY folded chip in the source strip (prd §351, 2026-08-11), superseding
# markets-fold-selftest.sh, which tested the same mechanism when it lived
# solely in `MarketsRoom` and applied only to the Markets category above a
# floor of 2 present seats. **The Markets category itself is DELETED (prd
# §638, 2026-09-06)** and `MarketsRoom.swift` with it: this harness used to
# hard-fail on a catalog without Markets and fixture that category for the
# two-group fold; it now fixtures Wallet (which spans the `Wallet` and `NFTs`
# groups — the same property) and Work (which has no landing anchor — the
# property the reopen-where-you-left-off tests need), and asserts the ruling
# itself against the real catalog below.
#
#   Casberi/Casberi/Model/CategoryFold.swift
#     — members/isMember/isCategory  (derived from the catalog's own categories)
#     — fold / foldAll  (which chip a category's seats collapse into, and WHERE
#                         — now UNCONDITIONAL: no floor, one present member folds)
#     — chipLabel        (which chip lights while you stand in a folded seat)
#     — scopes           (a switcher's display order)
#     — landing/remember (where a folded chip reopens, per category)
#
# WHY A HARNESS. Every failure here is a SILENT WRONG ANSWER that renders as a
# perfectly good strip — the class this project keeps paying for:
#
#   • a fold landing at the TAIL instead of in the best-ranked member's slot,
#     so a strip you use constantly quietly reorders itself and the one chip
#     whose position you had learned is now somewhere else (the strip's own
#     "position is half the identity of an icon-only chip" ruling, 2026-07-30);
#   • a category label leaking into `FeedFilter.source`, which is the ONE
#     invariant this whole feature rests on — nothing downstream of the strip
#     may ever see a category name;
#   • `chipLabel` returning the raw source, so standing in a folded seat lights
#     no chip at all and the room reads as unfiltered;
#   • `foldAll` folding only the FIRST category it sees and stopping, which
#     would look identical to a healthy strip for anyone with one category
#     connected (nearly everyone, on day one) and wrong for everyone else;
#   • a stray floor creeping back into `fold` itself, silently un-doing the
#     ruling this whole file exists to enforce ("i want the category chips
#     always" — not "fold when crowded");
#   • `scopes` following the caller's set order instead of the catalog's, so a
#     switcher reshuffles between opens over identical data.
#
# None of these can be caught by `xcodebuild`, by the static audits, or by a
# screen sweep: the strip draws beautifully in every one of them.
#
# `CategoryFold.swift` is compiled WHOLE AND UNMODIFIED against a STUB
# `BridgeCatalog` — it is Foundation-only by design, its only dependency being
# `BridgeCatalog`, and the stub mirrors that file's real signatures
# (`categories`, `offers`, `allOffers`, `category(of:)`, `category(forSource:)`,
# `offer(forSource:)`) exactly rather than a partial subset, since
# `CategoryFold.chipLabel`/`remember` reach `category(forSource:)`, which
# `MarketsRoom`'s old mechanism never called. So every ordering this file
# asserts is the shipped code's own, not a copy that can drift from it. The
# stub spans TWO categories on purpose (Wallet, Work) — the old harness only
# ever needed one, and the property that makes `foldAll` safe (disjoint
# membership composes) has no way to fail with only one category to fold.
#
# Pure, local, deterministic — no network, no simulator. Exit non-zero on
# failure.
set -euo pipefail
cd "$(dirname "$0")/.."

FOLD="Casberi/Casberi/Model/CategoryFold.swift"
# `MarketsRoom.swift` was the ROOM here until prd §638 deleted it with the
# category. The guard below that it must stay gone reads the shell's own file.
MAIN="Casberi/Casberi/Shell/MainSurface.swift"
CHIPS="Casberi/Casberi/Shell/SourceChips.swift"
# FeedScreen is split across files (prd §718). Every check reads the room as ONE
# text, so a guard can neither fail nor pass because its code moved next door.
FEED_DIR="$(mktemp -d -t feedscreen)"
FEED="$FEED_DIR/FeedScreen.swift"
cat Casberi/Casberi/Screens/FeedScreen.swift Casberi/Casberi/Screens/FeedScreen+*.swift > "$FEED"
# `CategoryVenueSwitcher.swift` is DELETED (2026-09-05): a folder opens IN
# PLACE now — the category chip itself grows to hold its venues
# (`SourceChips.categoryTile` / `folderVenue`) — so every guard below that
# named the switcher's file now reads the strip, and the properties it pinned
# (attention resolved through the catalog, a VoiceOver name per venue, a
# full-bleed mark in a DS.Hit.min seat) are asserted where the venue lives.
ROOT="Casberi/Casberi/Shell/RootShell.swift"
APP="Casberi/Casberi/CasberiApp.swift"
CATALOG="Casberi/Casberi/Model/BridgeCatalog.swift"
# `Corpus.retiredSources` lives here — the seven seats §638 retired, which the
# real-catalog check below proves are offered nowhere.
CORPUS="Casberi/Shared/Thing.swift"
RAIL="Casberi/Casberi/Shell/FaceScopeRail.swift"
CHROME="Casberi/Casberi/Shell/ShellChrome.swift"
# `SourcesOverlay` was DELETED in the §591 amendment along with the tray it
# raised — the octopus opens a strip in the band now (`DoorsStrip`), not a
# panel over the shell. Nothing below reads `$TMP/overlay.nc` any more; the
# two guards that did (the tray must be fed the UNFOLDED order, and must never
# be fed the folded one) went with the grid they defended — see the block
# further down that records why.
TILES="Casberi/Casberi/Screens/WalletFeedTiles.swift"
for f in "$FOLD" "$MAIN" "$CHIPS" "$FEED" "$CATALOG" "$CORPUS" "$ROOT" "$APP" "$RAIL" "$CHROME" "$TILES"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d /tmp/category-fold-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

# Negative guards read a COMMENT-STRIPPED copy (the Obsidian/Cursor lesson,
# earned repeatedly in this tree): this feature's source DOCUMENTS the things
# it must never do ("keeps a category name out of `filter.source`"), so a
# guard grepping raw source fires against the prose explaining the rule it
# protects.
strip_comments() {
  python3 - "$1" <<'PY'
import re, sys
src = open(sys.argv[1]).read()
src = re.sub(r'/\*.*?\*/', '', src, flags=re.S)
src = re.sub(r'^\s*//.*$', '', src, flags=re.M)
src = re.sub(r'(?<!:)//.*$', '', src, flags=re.M)
print(src)
PY
}
strip_comments "$MAIN"     > "$TMP/main.nc"
strip_comments "$ROOT"     > "$TMP/root.nc"
strip_comments "$APP"      > "$TMP/app.nc"
strip_comments "$CHIPS"    > "$TMP/chips.nc"
# The springing folder's row (2026-09-05): the venue guards below read this.
strip_comments "Casberi/Casberi/Shell/DockFolderRow.swift" > "$TMP/folder.nc"
strip_comments "$FEED"     > "$TMP/feed.nc"
strip_comments "$RAIL"     > "$TMP/rail.nc"
strip_comments "$CHROME"   > "$TMP/chrome.nc"
strip_comments "$TILES"    > "$TMP/tiles.nc"

# --- drift guards -----------------------------------------------------------
# Wiring the compiled functions cannot prove on their own. A perfect `fold` is
# worthless if nothing calls it, and a perfect `chipLabel` is worthless if the
# strip still passes the raw source as its active chip.

grep -q 'CategoryFold.foldAll(' "$TMP/main.nc" \
  || { echo "✗ MainSurface no longer folds every category — chips would stay unfolded per-source"; exit 1; }
grep -qE 'active: (activeChip|chips\.active)' "$TMP/main.nc" \
  || { echo "✗ the strip is passed a raw source again — standing in a folded seat would light NO chip"; exit 1; }
grep -q 'CategoryFold.chipLabel(for: filter.source' "$TMP/main.nc" \
  || { echo "✗ the active chip is no longer resolved through CategoryFold.chipLabel —"; \
       echo "  whatever the strip is handed as 'active' is a raw seat, not a folded label."; exit 1; }

# THE CENTRAL INVARIANT, and the reason this harness earns its slot in
# verify.sh. A category name is a chip LABEL; `FeedFilter.source` must always
# hold a real seat. `go(to:)` is the one place a label becomes a source, and it
# must write the RESOLVED value. Writing `filter.source = label` instead would
# put a literal category name into every `@Query` predicate, every `Corpus`
# check and every deep link — a room that renders empty forever with no error
# anywhere.
grep -q 'filter.source = target' "$TMP/main.nc" \
  || { echo "✗ go(to:) no longer writes the RESOLVED seat — a category label can reach FeedFilter.source"; exit 1; }
grep -q 'CategoryFold.landing(category: label' "$TMP/main.nc" \
  || { echo "✗ a folded chip no longer resolves to a venue — tapping it would route nowhere"; exit 1; }
grep -q 'CategoryFold.isCategory(label)' "$TMP/main.nc" \
  || { echo "✗ go(to:) no longer recognizes a category label — every fold would resolve as a raw (missing) source"; exit 1; }

# THE TWO LEAK SITES, and they are here because both shipped broken in the
# Markets fold's own first cut, one layer down from this generalization.
# `chrome.chipOrder` carries FOLDED labels, and two surfaces consumed it and
# wrote them straight into `FeedFilter.source`:
#
#   • the sources tray (`RootShell`), which is the one screen whose own doc says
#     it "claims to show every source" — fed the folded list it would drop
#     every member AND grow a category cell whose tap opens a room matching
#     nothing, forever, with the folded chip lit as if it had worked;
#   • Mac's ⌘1–⌘9 (`CasberiApp`), same write, same dead room.
#
# Both are invisible to a build and to every static audit, and the second is
# invisible on iOS entirely.
# **THE TRAY'S TWO FEED CHECKS ARE GONE, AND SO IS THE TRAY (§591,
# 2026-09-03).** They asserted that `SourcesTray` was handed
# `chrome.sourceOrder` (the UNFOLDED list) and never `chrome.chipOrder` (the
# folded one), because that grid was the screen claiming to show EVERY source:
# fed the folded list it dropped every member of every category AND grew a
# category cell whose tap wrote a non-source into `FeedFilter.source`.
#
# The grid no longer exists. The strip moved to the bottom edge and the panel
# behind the agent bar became the four doors that are NOT a feed
# (`DoorsPanel`), so there is no second surface enumerating sources and no
# second consumer of the unfolded order — `ShellChrome.sourceOrder` was deleted
# with it rather than left as write-only state.
#
# DELETED rather than rewritten to name the new panel, and the distinction
# matters: these guards defended a claim ("this screen shows every source")
# that nothing in the app makes any more. A guard kept alive past the claim it
# protects is the `roomFigure` lesson wearing the other face — not a guard that
# cannot pass, but one that passes while proving nothing.
#
# What SURVIVES is the half that was never about the tray. Until prd §1402
# Mac's ⌘1–⌘9 addressed the chip strip and had to resolve a folded label
# before writing a source; the strip is gone and the keys are ⌘1–⌘3, the
# three places, taken through the one door every tab press takes
# (`PlaceTab.open`). A key that wrote `filter.source` by hand would land
# Library — a place, not a source — in the same dead room.
grep -q 'PlaceTab.open(tab, chrome: chrome, route: scene.route)' "$TMP/app.nc" \
  || { echo "✗ ⌘1–⌘3 no longer take PlaceTab.open — a key must take the door its tile takes (prd §1402)"; \
       echo "  into FeedFilter.source and open a permanently empty room."; exit 1; }

# The catch-bob and coin-flip key on the chip that is actually SHOWING. Keyed
# on the raw source instead, every arrival celebration for a folded cluster
# fires against a chip that isn't in the strip, and nothing moves — invisible.
grep -q 'chrome.chipCaught(CategoryFold.chipLabel(' "$TMP/main.nc" \
  || { echo "✗ arrivals no longer bob a folded chip — every celebration behind a fold would be silent"; exit 1; }

# Every real source-bearing chip is now a WORD, not a mark (the strip's own
# reversal of its 2026-07-09/07-10 icon-only ruling, scoped to category
# chips). A category chip rendered through the generic icon path would render
# as a missing brand icon — there is no catalog entry named "Work".
grep -qE 'CategoryFold\.isCategory\(label\)' "$TMP/chips.nc" \
  || { echo "✗ SourceChips no longer branches on CategoryFold.isCategory — a folded chip"; \
       echo "  would render through the generic BridgeIcon path and show a missing brand icon."; exit 1; }
grep -q 'categoryTile(label' "$TMP/chips.nc" \
  || { echo "✗ a category chip no longer renders as a tile (prd §662) — back inside \"All\"'s fixed"; \
       echo "  circle, every word shrinks independently to fit and one strip draws four type sizes."; exit 1; }

# THE TILE (prd §662, 2026-09-09): a glyph over its word at a FIXED width, so
# the strip's pitch is no longer set by its longest name. Three things make it
# a tile rather than a capsule with a picture in it, and each was chosen:
#   · the glyph comes from `CategoryFold.glyph(for:)` — the user's own picks —
#     never from a brand (§351's rule survives: a category has no brand);
#   · the word wears `dockCaption10`, the one rung sized by this tile, so the
#     strip draws ONE caption size at the default text setting;
#   · the width is `tileWidth`, a constant, on the phone.
python3 - "$TMP/chips.nc" "$FOLD" "Casberi/Casberi/Model/BridgeCatalog.swift" <<'PY4'
import re, sys
chips, fold, catalog = (open(a).read() for a in sys.argv[1:4])
i = chips.find("private func categoryTile(")
j = chips.find("private func chip(_ label:")
if i < 0 or j < 0 or j < i:
    sys.exit("✗ categoryTile(_:) not found ahead of chip(_:) in SourceChips — this guard is testing nothing")
tile = chips[i:j]
if "CategoryFold.glyph(for: label)" not in tile:
    sys.exit("✗ the category tile no longer takes its glyph from CategoryFold.glyph(for:) — the\n"
             "  user's own symbol choices (prd §662) are not what would draw.")
if ".dsText(.dockCaption10)" not in tile:
    sys.exit("✗ the tile's word is off dockCaption10 — at label12 \"Shopping\" is 56pt, the whole\n"
             "  tile, and the strip is back to shrinking words independently (prd §351).")
if "Self.tileWidth" not in tile:
    sys.exit("✗ the tile's width is no longer the fixed tileWidth — the strip's pitch is set by\n"
             "  its longest name again, which is the scroll §662 exists to shorten.")
# EVERY category has a glyph. The fallback in glyph(for:) renders, so a
# category added without a row here would ship a generic grid and nothing
# else in the pass would say so.
m = re.search(r"private static let glyphs: \[String: String\] = \[(.*?)\n    \]", fold, re.S)
if not m:
    sys.exit("✗ CategoryFold.glyphs not found — this guard is testing nothing")
have = set(re.findall(r'"([^"]+)":\s*"', m.group(1)))
cm = re.search(r"static let categories: \[\(name: String, exemplar: String, groups: Set<String>\)\] = \[(.*?)\n    \]", catalog, re.S)
if not cm:
    sys.exit("✗ BridgeCatalog.categories not found — this guard is testing nothing")
names = re.findall(r'^\s*\("([^"]+)",', cm.group(1), re.M)
if not names:
    sys.exit("✗ BridgeCatalog.categories parsed to zero names — this guard is testing nothing")
missing = [n for n in names if n not in have]
if missing:
    sys.exit("✗ no dock glyph for %s — add a row to CategoryFold.glyphs (prd §662)." % ", ".join(missing))
PY4

# THE NOTES ROOM'S SENTINEL IS NOT A CATEGORY, AND NOT A SOURCE (2026-09-28,
# user: "the notes button doesn't activate when tapping it in the tray").
# `Pinboard.room` is what `FeedFilter.source` takes when the Notes room is
# showing. §969 spelled it "Notes", and "Notes" is a catalog CATEGORY and —
# through the vendor-prefix alias — the SOURCE that resolves to Apple Notes.
# So `go(to:)` read the door's tap as a folded chip and resolved it to the
# category's venues (none present → nothing happened), and `foldAll` folded
# the room's own page into the category's chip. Held here against the REAL
# catalog: the sentinel must equal no category name, no offer name, no
# offer's short alias (the word after the vendor prefix) and no seatless
# source, so no fold or landing can ever claim it.
python3 - "Casberi/Casberi/Model/Pinboard.swift" "Casberi/Casberi/Model/BridgeCatalog.swift" <<'PY4B'
import re, sys
pin, catalog = (open(a).read() for a in sys.argv[1:3])
m = re.search(r'static let room = "([^"]+)"', pin)
assert m, "Pinboard.room literal not found"
room = m.group(1)
cats = set(re.findall(r'^\s*\("([^"]+)",\s*"[^"]+",\s*\[', catalog, re.M))
# The six categories (2026-12-05): Notes is no category again, and the
# Feed's Notes SECTION is still the word "Notes", so the room's sentinel must
# stay clear of every name here and of that one. All six must parse.
assert {"Wallet", "Build", "Agents", "Social", "Media", "Life"} == cats, \
    f"category table not parsed, or not the six (2026-12-05): {sorted(cats)}"
cats |= {"Notes", "Day"}
offers = set(re.findall(r'Offer\(name:\s*"([^"]+)"', catalog))
assert len(offers) > 50, f"offer table not parsed: {len(offers)}"
aliases = {n.split(" ", 1)[1] for n in offers if " " in n}
seatless = set(re.findall(r'^\s*"([^"]+)":\s*"[^"]+",\s*$', catalog[catalog.find("categoryBySeatlessSource"):], re.M))
bad = []
if room in cats: bad.append("a catalog category")
if room in offers: bad.append("an offer's name")
if room in aliases: bad.append("an offer's vendor-prefix alias (resolves to a seat)")
if room in seatless: bad.append("a seatless source")
if bad:
    print(f"✗ Pinboard.room {room!r} is {', '.join(bad)} — the tray's Notes door would resolve as a folded chip and the pager would fold the room's page away")
    sys.exit(1)
print(f"  ✓ Pinboard.room {room!r} is clear of every category, offer, alias and seatless source")
PY4B

# A CATEGORY ROW NEEDS A CONNECTED SEAT (prd §977, user: "it shouldn't be a
# category unless someone connects their notes apps"). Build 688 drew a Notes
# row with no marks: §975's collision folded the room into a category chip
# whose venues were empty. The tray's `categories` must gate on
# `categoryVenues`, so any label that folds without a seat draws no row.
python3 - "Casberi/Casberi/Shell/LibrarySearch.swift" <<'PY4C'
import re, sys
src = open(sys.argv[1]).read()
m = re.search(r'private var categories: \[String\] \{(.*?)\n    \}', src, re.S)
assert m, "LibrarySearch.categories not found"
body = m.group(1)
if "categoryVenues" not in body or ".isEmpty" not in body:
    print("✗ LibrarySearch.categories draws a category with no connected seat — gate it on chrome.categoryVenues (prd §977)")
    sys.exit(1)
print("  ✓ the tray draws a category row only while it holds a connected seat")
# The six categories (2026-12-05): Day and Notes are the Feed's sections of
# Life, no categories, so the tray lists the six in the Feed's order and no
# gathered row (§1347's Day and Notes rows went with the categories).
if "CategoryOrder.rank" not in body:
    print("✗ LibrarySearch.categories no longer sorts in the Feed's order — the tray and the Feed disagree (prd §1451)")
    sys.exit(1)
if "RoomAccounts.dayRoom" in body or "HomeScope.notesSection" in body:
    print("✗ LibrarySearch.categories lists Day or Notes again — they are no categories since 2026-12-05")
    sys.exit(1)
print("  ✓ the tray lists the six categories in the Feed's order")
PY4C

# THE CHIP IS ITS OWN SHAPE, whatever that shape is (design pass 2026-08-11).
# Both of these read as decoration and are not: a `Circle()` in a capsule's
# frame draws a ring through the MIDDLE of a wide chip and makes only its
# middle pressable — the 2026-07-26 "press it several times" bug wearing a new
# shape, and invisible to every other check here because a circular capsule in
# a SQUARE frame is exactly a circle, so every circle chip looks untouched
# either way.
#
# SCOPED TO THE CHIP'S OWN BODY, and that is not fussiness — the catalogue door
# beside it is a fixed 46pt square and its `contentShape(Circle())` is correct,
# so a file-wide grep fires on the one shape that is right (caught on this
# guard's first run). "All" keeps its `clipShape(Circle())` inside the chip for
# the same reason, which is why the negatives name the two uses that are wrong
# rather than banning the word.
python3 - "$TMP/chips.nc" <<'PY3'
import re, sys
src = open(sys.argv[1]).read()

def between(a, b, what):
    try:
        return src[src.index(a):src.index(b)]
    except ValueError:
        sys.exit("✗ %s not found in SourceChips — this guard is testing nothing" % what)

# PER FUNCTION, not per file — both of the traps below were live on this
# guard's first mutation run and each is the same shape: a check satisfied by
# a DIFFERENT, correct copy of the words elsewhere in the file.
chip = between("private func chip(_ label:", "fileprivate static func chipAccessibilityLabel", "chip(_:)")
# The capsule AT REST: up to the `if open {` that unfolds its venues (2026-09-05
# — a folder opens IN PLACE, and the marks inside an OPEN chip are the venues
# themselves, which is the whole design; the ruling below is about the closed
# chip). `folderVenue` is its own function past `chip(_:)`'s end and is not in
# either range.
capsule = between("private func categoryTile(", "private func chip(_ label:", "categoryTile(_:)")

if "contentShape(Circle())" in chip:
    sys.exit("✗ a chip's hit region is a Circle again — the ends of every category\n"
             "  capsule would look pressable and not be.")
# `\s*` spans the newline ON PURPOSE: reverting the ring to `Circle()` leaves
# `.strokeBorder` on its own line, so the single-line spelling of this check
# passed the very mutation it exists to catch.
if re.search(r"Circle\(\)\s*\.strokeBorder", chip):
    sys.exit("✗ the chip ring is a Circle again — it would draw through the middle of a\n"
             "  capsule, and the sliding active ring would have to swap shape mid-flight.")
# `chipShape(tile: isCategory, …)` since prd §662: ONE shape type for every
# chip — a rounded rectangle at half the height IS a circle, at `tileRadius`
# it is the tile — so the hit region is whatever the chip is, drawn by the
# same call as its rings. A `Capsule` here would be a stadium 61 wide and 56
# tall under a tile whose corners are 21: pressable past its own corners.
# `isWord` since prd §767: "All" is a tile too, and `isWord` is exactly the
# categories plus "All".
if "contentShape(chipShape(tile: isWord, outer: true))" not in chip:
    sys.exit("✗ the chip's hit region is no longer chipShape(tile: isWord) — the shape every\n"
             "  ring is drawn from — so a tile and its pressable region can disagree.")
if "Capsule(" in chip:
    sys.exit("✗ a Capsule is back in chip(_:) — every chip outline goes through chipShape (prd §662).")

# A CATEGORY CHIP IS A WORD — no brand mark inside the capsule (user ruling
# 2026-08-11, "honestly i think it just looks confusing for those logos to be in
# the category chips"). The landing mark shipped hours earlier the same day and
# is DELETED, not deprecated: it drew only where it said something (≥2 present
# members, phone only), so it appeared on some chips and not others and cost the
# strip the one grammar that makes the fold legible. Scoped to the capsule's own
# body — `chip(_:)` beside it draws `BridgeIcon` correctly for the uncategorized
# fallback, and the two fixed doors are marks by design, so a file-wide grep
# would fire on the uses that are right.
if "BridgeIcon" in capsule:
    sys.exit("✗ a brand mark is back inside a category capsule — the row would read as words\n"
             "  for some categories and word-plus-logo for others, which is the treatment\n"
             "  2026-08-11 removed. Wallet-as-an-exception was offered and declined too.")
if "markSize" in capsule:
    sys.exit("✗ the landing mark's metric is back in the capsule — see above.")

# "opens on X" must be suppressed when X IS the chip's own word (prd §354).
# Wallet's category name and its anchor member are the same string, so without
# this VoiceOver says "Wallet, opens on Wallet: Wallet, Peer, …" — a sentence
# that reads as a bug to the one person who cannot see the strip to check, and
# the only surface where this feature's landing is spoken at all. Scoped to
# the function that speaks it.
speech = between("fileprivate static func chipAccessibilityLabel", "\n}", "chipAccessibilityLabel(...)")
if "opens on" not in speech:
    sys.exit("✗ the chip no longer speaks where it opens — the fold's landing would be\n"
             "  invisible AND unspoken, which for a folded category is no way to know at all.")
if not re.search(r"opens\s*!=\s*label", speech):
    sys.exit("✗ the 'opens on' phrase is no longer suppressed when the landing is the\n"
             "  category's own name — VoiceOver would say \"Wallet, opens on Wallet\" (prd §354).")
PY3

# The mark's INPUT is gone from the call site too, or the next pass re-adds the
# view and finds the wiring still there waiting for it.
grep -q 'activeSource' "$TMP/main.nc" \
  && { echo "✗ MainSurface still hands the strip a live source for the landing mark, which no"; \
       echo "  longer exists — SourceChips.activeSource was deleted with it (2026-08-11)."; exit 1; }
grep -q 'activeSource' "$TMP/chips.nc" \
  && { echo "✗ SourceChips still carries activeSource — its only reader was the landing mark."; exit 1; }

# The switcher is where the folded chip's dashed ring RESOLVES to a seat. Without
# this the ring says "something in here needs you" and the tap it invites arrives
# at a row of identical capsules (prd §351's own promise, unkept until 2026-08-11).
awk '/func folderVenue/,/^    }$/' "$TMP/folder.nc" | grep -q 'DS.attention' \
  || { echo "✗ an open folder's venue no longer marks a broken seat — the folded chip's dashed"; \
       echo "  ring would name nothing, and only VoiceOver could say which seat it meant."; exit 1; }
# Either catalog route counts (2026-09-05): `seatName(forSource:)` is
# `offer(forSource:)`'s exact-then-suffix resolution returning just the name,
# added so the chip strip stops deep-copying a nine-field `Offer` per chip per
# graph update — the frame build 522's process-exit watchdog was sampled in.
# What this guard is about is that the switcher resolves THROUGH THE CATALOG
# rather than against a raw label, and both spellings do.
# AMENDED for prd §668 (2026-09-10): the resolution moved UP a level. §668 made
# the row resolve its broken seats ONCE per body and hand `folderVenue` a
# `broken: Bool`, so looking for the catalog call inside the venue view now
# fails on working code. What must stay true is unchanged — the set is built
# THROUGH THE CATALOG and not against raw labels — so the guard reads the
# whole file and pins the one call that builds it.
grep -qE 'BridgeCatalog\.(offer|seatName)\(forSource: \$0\)' "$TMP/folder.nc" \
  || { echo "✗ the open folder resolves attention by raw name — the alias family (Privacy Pools"; \
       echo "  against 0xBow Privacy Pools) would silently never light, which is the whole"; \
       echo "  reason the strip and the tray both resolve through the catalog."; exit 1; }
# The mount moved from FeedScreen to MainSurface on 2026-08-11 (prd §357):
# FeedScreen carries `.id(filter.source)` under a move transition, so a
# switcher mounted THERE is destroyed by the very tap it exists to serve — its
# matched-geometry selection fill could never once travel, because a venue pick
# is the only event that changes `active` and the pick killed the namespace.
# IN PLACE since 2026-09-05: the way out of a folded seat is the venue row
# inside the open chip, drawn by the strip itself. Guarded on the strip, and
# the old mount must be GONE from MainSurface — a second row above the dock
# beside the in-place one would be the §482 stack back.
grep -q 'folderVenue(' "$TMP/folder.nc" \
  || { echo "✗ DockFolderRow no longer draws an open folder's venues — a folded category seat has no way out"; exit 1; }
grep -q 'CategoryVenueSwitcher(' "$MAIN" \
  && { echo "✗ MainSurface mounts a venue switcher above the dock again — the folder opens IN PLACE"; \
       echo "  (2026-09-05), and a row above the dock beside it is two rows for one folder."; exit 1; }

# §356's DISPLAY-LABEL rule, kept through §358's icon-only switcher. The visible
# half of it is gone — the switcher draws marks now, so there is no `Text` to
# check (user ruling: "for the rooms why not just use ONLY the icon") — but the
# half that could BREAK something is untouched and still guarded below: the seat
# is what `FeedFilter.source` takes, so passing a display label to `onPick` would
# write "Wallets" into the filter, which matches no landed Thing, no Shape case
# and no deep link, and empties the room it just opened.
#
# The switcher must still NAME each venue for anyone who can't read the mark —
# with the word gone this is the only naming left, so it is a harder requirement
# than it was, not a softer one.
awk '/func folderVenue/,/^    }$/' "$TMP/folder.nc" | grep -q 'accessibilityLabel' \
  || { echo "✗ the icon-only venue row no longer names its venues to VoiceOver — with the"; \
       echo "  words gone (§358) this is the ONLY thing naming a seat in this control."; exit 1; }
grep -qE 'onPick\((venueLabel|CategoryFold\.venueLabel)' "$TMP/folder.nc" \
  && { echo "✗ the venue row hands a DISPLAY LABEL to the shell — \"Wallets\" would land in"; \
       echo "  FeedFilter.source, which no Thing, Shape or deep link answers to (§356)."; exit 1; }

# THE TWO ROWS OF CIRCLES ARE ONE SIZE, AND THE SLOT IS THE TOUCH FLOOR (prd
# §541, 2026-09-01). Both halves are guarded because both fail INVISIBLY and
# neither is reachable by `xcodebuild` or a screen sweep.
#
# §483 pinned this chip's SEAT to `DS.Face.list` and left the MARK at `row`, so
# a 26pt mark drew above the rail's full-bleed 36pt silhouettes — matching
# frames, mismatched ink, which is what "the icons look smaller than the
# silhouette rail" turned out to be. The mark is sized off the FACE ramp (never
# `DS.Mark`) because `face-ramp-audit.py` holds circular marks to it, and it must
# be the SAME rung `FaceScopeRail` draws or the two rows disagree again.
#
# The seat is separately load-bearing: it is this chip's whole tap target, it was
# 36 for its entire life, and it is the only way out of a folded category seat.
# `accessibility-audit.py` check 3 covers it now (§541 widened it past
# `Image(systemName:)`), so this guard is belt to that check's braces — worth
# keeping BOTH, since that audit reads a literal or a named token and a future
# refactor that hands the size in as a parameter goes silent there while this
# still names the file.
# (The two rows swapped places in §649 — the faces are above the folder now, not
# below it. The rule is unchanged and so is its reason: they are ADJACENT rows of
# circles either way, and two adjacent rows of circles at two sizes is what was
# reported. Only the word "above" would have gone stale.)
grep -q 'BridgeIcon(name: venue, size: markSize, circular: true)' "$TMP/folder.nc" \
  || { echo "✗ the venue row's mark is no longer the full-bleed markSize —"; \
       echo "  it draws directly beside FaceScopeRail's faces, so a mark inset inside"; \
       echo "  its seat reads as two rows of circles at two sizes (§541/§483)."; exit 1; }
# The venue mark lives INSIDE the chip now, so it folds with the chip's own
# mark (a fixed step under `iconSize`, which follows `DSDock`'s fold form)
# rather than on the face rails' two rungs — the row it used to sit above is
# gone, and the thing it must not step apart from is the chip around it.
grep -qE 'markSize: CGFloat \{ compact \? DS\.Face\.row : DS\.Face\.list \}' "$TMP/folder.nc" \
  || { echo "✗ the venue row's mark no longer folds on FaceScopeRail.faceSize's own two"; \
       echo "  rungs — the rail folds 36→26 and a mark row that did not would step apart"; \
       echo "  from it on every scroll (§483/§541)."; exit 1; }
# The FOLD SIGNAL is cross-file, so it is guarded where it is passed. Two
# controls stacked on one screen folding on two different expressions is the
# drift this whole guard block exists for, one level up from the sizes.
# ANCHORED TO THE CALL, never to the file. Both face rails already pass this
# exact expression, so a bare file-wide grep is satisfied by THEIR copies and
# would stay green with the switcher's own argument deleted — a guard proving
# the words appear rather than that the condition holds, which is the defect
# `cursor-selftest.sh` records against its own first cut.
# THE DOORS ROW IS GONE (prd §697, 2026-09-11) — the octopus's folder held
# Settings and Accounts and a deprecated ask, and those two doors are drawn in
# the dock's leading seat now (`DockDoors`). §541's rule is unchanged and still
# has rows to govern: what must not drift apart is the CATEGORY folder and the
# face rails, which is the guard below. A row that reappears here must take the
# same expression.
grep -q 'DoorsStrip(' "$TMP/main.nc" \
  && { echo "✗ the doors row is back — the ask is deprecated (prd §697b) and its two"; \
       echo "  surviving doors stand in the dock, not in a folder above it."; exit 1; }
# ...and the SEAT must NOT fold with it. The slot is the tap target, so a fold
# that shrank it would buy back space by dropping the control under the touch
# floor — `dsTapTarget`'s ruling run backwards, and the defect §541 just fixed.
# The SEAT must not fold with the mark, and its size is spelled LITERALLY at the
# frame. Both halves matter: a folding slot drops the chip under the touch floor
# on every scroll, and hoisting the floor into a computed property blinds
# `accessibility-audit.py` check 3 to this very chip — which is what happened
# while §541 was being written, minutes after that check was widened to catch it.
awk '/func folderVenue/,/^    }$/' "$TMP/folder.nc" | grep -q 'frame(width: DS.Hit.min, height: DS.Hit.min)' \
  || { echo "✗ the venue row's seat no longer claims a literal DS.Hit.min footprint —"; \
       echo "  its whole slot IS the tap target (under the floor from §351 to §541), and a"; \
       echo "  size lifted into a property also goes invisible to accessibility check 3."; exit 1; }
# And the annulus that selection lives in cannot be closed by 'tidying' the
# seat down onto the mark: a full-bleed mark covers a fill drawn behind it, so
# a seat equal to the mark silently deletes the active state while the control
# still looks and behaves correctly in every still frame. §541 refused a
# selection RING for this control (attention is already a ring, and the two
# would collide on an active-and-broken seat), so the fill is the only cue
# there is.
# The selection cue INSIDE an open folder is the strip's own travelling ring
# (2026-09-05) — the one blue object the chips share, handed from the chip's
# fill to the lit venue when the folder opens. §541's reason for a fill (a
# ring collides with attention) is answered the way the chips answer it: the
# lit venue is never the broken one's ring, since `lit` takes the overlay.
awk '/func folderVenue/,/^    }$/' "$TMP/folder.nc" | grep -q 'let lit = venue == standing' \
  || { echo "✗ the venue row no longer lights the venue you are STANDING in — with the"; \
       echo "  chip's fill down while the folder is open, nothing would say where you are."; exit 1; }
# ITS OWN GROUP (§621 amendment, 2026-09-05): the chip's fill stays lit while
# the folder is open, so the venue ring cannot share the fill's matched id —
# two sources for one id is undefined — and travels between VENUES instead.
# THE LENS, NOT A RING (prd §637 amendment, 2026-09-06): the lit venue is a
# glass lens on the mark's own content, and it travels by `glassEffectID`
# inside the row's `DSGlassContainer` — the morph the dock's doors use. The
# ruling is the same one: one object, moving, never two states blinking.
# Three parts, each load-bearing: `folderVenue` hands `lit` and `selectionNS`
# to `VenueGlass`; `VenueGlass` carries the id; the row is inside a container
# (an id with no container is inert — `Glass.swift`'s own note).
awk '/func folderVenue/,/^    }$/' "$TMP/folder.nc" | grep -q 'VenueGlass(on: lit' \
  || { echo "✗ the lit venue no longer takes the lens — with the chip's fill down while"; \
       echo "  the folder is open, nothing would say where you are (§637)."; exit 1; }
awk '/struct VenueGlass/,/^}$/' "$TMP/folder.nc" | grep -q 'glassID: reduceMotion ? nil : "venueSelection"' \
  || { echo "✗ the venue lens lost its glassEffectID — it would blink between venues"; \
       echo "  instead of travelling (§412b, §637)."; exit 1; }
grep -q 'DSGlassContainer(spacing: 2)' "$TMP/folder.nc" \
  || { echo "✗ the venue row is not inside a DSGlassContainer — a glassEffectID with no"; \
       echo "  container is inert, so the lens would swap rather than morph."; exit 1; }
# The scope must live on the shell, or it dies with the room. `MainSurface`
# gives FeedScreen `.id(filter.source)`, so `@State` here is destroyed on every
# room change — which is the bug §356 exists to fix.
grep -q 'var walletScope' "Casberi/Casberi/Shell/ShellChrome.swift" \
  || { echo "✗ ShellChrome.walletScope is gone — the wallet scope would return to @State on a"; \
       echo "  screen carrying .id(filter.source), so it dies on every room change (§356)."; exit 1; }
grep -qE '@State private var selectedWallet' "$FEED" \
  && { echo "✗ selectedWallet is @State on FeedScreen again — .id(filter.source) destroys it on"; \
       echo "  every room change, so the scope silently evaporates when you leave the room."; exit 1; }
# The scope filter must be gated on the ROOM, or a scope set in the balance
# room reaches Social and Work, where every walletAddress is nil — so those
# rooms render EMPTY with nothing on screen able to explain why.
grep -q 'guard roomTakesWalletScope' "$FEED" \
  || { echo "✗ walletScopeTest no longer gates on the room — a live wallet scope would empty"; \
       echo "  every non-wallet room, since their rows carry no walletAddress (§356)."; exit 1; }
# PINNED, not a List section — `walletSwitcherBar`'s 2026-07-20 ruling, kept
# through the §357 move: the switcher and the wallet rail now ride
# `MainSurface.bandInset` (itself the shell's one top `safeAreaInset`), via
# `roomControls`. As a section either would scroll away with the room it
# scopes, and its glass would blur nothing.
# **`walletScopeRail` IS `socialScopeRail` SINCE §483** (2026-08-27). The rail
# stopped being Wallet's alone when the room became seven scopes and a devnet
# took the same chassis, so it was renamed for what it is. The RULING is
# untouched — both room controls still live in `roomControls`, which is the
# whole of what §357 asked — and this guard was naming the identifier rather
# than the rule. Following a rename, not loosening a check.
# **AMENDED FOR §483 (prd §495).** This demanded BOTH room controls in
# `roomControls`, which was §357's ruling and is no longer the arrangement:
# §483 moved the wallet rail and its switcher OUT, into the room's own content
# under the crown ("we need to have those toggles be below the sparkline", "we
# cannot have four rows of chips"), and `wallet-section-selftest` now DENIES
# their presence in `roomControls` — so the two harnesses were asserting
# opposite things and this one had been red for several commits.
#
# What survives from §357 is the part that was never about the wallet: the
# CATEGORY switcher is shell chrome, it scopes which room you are in rather
# than what a room shows, and it must stay pinned. The social rail sits beside
# it for the same reason.
# AMENDED 2026-09-05: the category switcher is no longer a room control at all
# — the folder opens inside the strip — so `roomControls` carries the social
# rail alone, and that one must stay pinned here for §357's reason.
# AMENDED 2026-10-18 (prd §1407): the social faces are a MENU on the room's
# title (`FeedScreen.peopleTitleMenu`), which reads `chrome.personScope` —
# shell state — so a venue change rebuilding the room loses nothing, which
# is the whole of §357's reason. No rail rides the band any more.
grep -q 'var peopleTitleMenu: some View' Casberi/Casberi/Screens/FeedScreen+RoomTitle.swift \
  && grep -q 'chrome.personScope = account.key' Casberi/Casberi/Screens/FeedScreen+RoomTitle.swift \
  || { echo "✗ the people menu on the title is gone or no longer writes the shell's personScope"; \
       echo "  (§1407, §357): a pick held in the room is destroyed by every venue change."; exit 1; }
grep -qE '^\s*socialScopeRail$' "$MAIN" \
  && { echo "✗ the social rail is back in the band (§1407 moved the people to the title's menu)"; exit 1; }
# …AND IN THIS ORDER: THE FOLDER TOUCHES THE DOCK, THE FACES SIT ABOVE IT
# (prd §649, 2026-09-08, user: "on socials we can't have the avatars in between
# rows! the rows of sources need to be by the doc and the faces can be above
# the row not the other way around").
#
# Not a taste question, because ONE OF THESE ROWS POINTS. `DockSpringRow` draws
# a tail — a rounded diamond at its `.bottomLeading`, offset to the tapped
# chip's x — and its transition springs from `UnitPoint(y: 1.15)`, i.e. out of
# a point BELOW itself. Emitted first, it had the face rail underneath it, so
# the diamond aimed at a row of avatars and the folder appeared to spring out
# of them rather than out of the chip it was opened from. A `VStack` builds top
# to bottom, so the faces must come first in this file and the spring rows last.
#
# **AMENDED FOR §753 (2026-09-15, user: "lets go with B").** The faces no
# longer stack as their own strip above the folder: they ride the folder's own
# capsule, after the venues. §649's reason survives inside the row — the venues
# lead, so the tail still lands on a venue over its chip — and the check follows
# the rule rather than the old line order: the faces are handed to the row
# built inside `DockSpringRow`, and `roomControls` emits no face rail as a
# sibling strip.
#
# Line order in the COMMENT-STRIPPED copy, because the source documents this
# rule by naming both symbols in the prose above them.
# `|| true`: under errexit + pipefail a grep with no match would end the script
# silently here, and a guard that fails without saying why costs a hunt.
_springLine=$(grep -n 'DockSpringRow(anchorX:' "$TMP/main.nc" | head -1 | cut -d: -f1 || true)
_facesLine=$(grep -n 'faces: { roomFaces }' "$TMP/main.nc" | head -1 | cut -d: -f1 || true)
[ -n "$_springLine" ] && [ -n "$_facesLine" ] && [ "$_facesLine" -gt "$_springLine" ] \
  && [ $(( _facesLine - _springLine )) -lt 20 ] \
  || { echo "✗ the room's faces no longer ride the dock folder's capsule (§753) — a face"; \
       echo "  rail as its own strip is the third pill of circles the user replaced with one"; \
       echo "  row, and one under the folder points its tail at avatars (§649)."; exit 1; }
_controls=$(awk '/private var roomControls: some View/{f=1;print;next} f&&(/^    private var /||/^    @ViewBuilder/){exit} f{print}' "$TMP/main.nc")
[[ -n "$_controls" ]] \
  || { echo "✗ could not read MainSurface.roomControls — the §753 check below would pass"; \
       echo "  on nothing."; exit 1; }
[[ "$_controls" == *"socialScopeRail"* || "$_controls" == *"accountRail"* ]] \
  && { echo "✗ roomControls emits a face rail as its own strip again (§753) — the faces"; \
       echo "  ride the folder capsule, after the venues."; exit 1; }
_inFolder=$(grep -c 'inFolder: true' "$TMP/main.nc" || true)
# No rail in the band since the people joined the accounts on the title
# (prd §1407; one since §1405, two since §1060): a face rail back in the
# band is the floating strip those rulings deleted.
[[ "$_inFolder" -eq 0 ]] \
  || { echo "✗ the shell passes inFolder: true $_inFolder times, not 0 (§753, §1407) — a rail drawn"; \
       echo "  in the capsule without it brings its own glass, scroll view and captions."; exit 1; }
# --- the capsule always says WHERE YOU ARE (prd §754) ------------------------
# The closed capsule carried the faces ALONE for a day (user: "this isn't how we
# designed the dock, how a user know they're on forecastor"). Nothing else on
# the screen could answer that: the lit dock tile says `Social`, which is the
# CATEGORY, and a category tile may carry no brand mark (2026-08-11, "honestly i
# think it just looks confusing for those logos to be in the category chips") —
# so Farcaster, Bluesky and Nostr were one word and the room had no name.
#
# This fails INVISIBLY, which is why it is here: a capsule of avatars over a lit
# category tile is a handsome band in every screenshot and every sweep. The
# sweep's own shots are what shipped it.
_hstack=$(awk '/HStack\(spacing: 2\)/{f=1} f{print} f&&/^        }$/{exit}' "$TMP/folder.nc")
[[ "$_hstack" == *"leadSeat(lead)"* ]] \
  || { echo "✗ the dock capsule no longer leads with the room you are standing in (§754) —"; \
       echo "  with the folder shut it draws faces over a tile that names the CATEGORY, so"; \
       echo "  nothing on the screen says Farcaster rather than Bluesky."; exit 1; }
# Split on the bare symbol: zsh reads `(` in a glob as grouping, so a pattern
# carrying `leadSeat(lead)` would match the literal string `leadSeatlead`.
_leadPos=${_hstack%%leadSeat*}
[[ "$_leadPos" != *"venueSeats("* && "$_leadPos" != *"faces()"* ]] \
  || { echo "✗ the standing seat is drawn after the venues or the faces (§754/§753) — WHERE"; \
       echo "  YOU ARE leads this capsule, and the tail lands on the seat over its chip."; exit 1; }
_lead=$(awk '/private func leadSeat\(/{f=1} f{print} f&&/^    }$/{exit}' "$TMP/folder.nc")
[[ "$_lead" == *"BridgeIcon("* && "$_lead" != *"dsText("* ]] \
  || { echo "✗ the standing seat is not a bare mark (§754, user picked \"mark only, no word\")"; \
       echo "  — the row is marks-only by the venue switcher's own ruling, and a word here is"; \
       echo "  the one caption in a capsule whose faces have none (§753)."; exit 1; }
[[ "$_lead" == *"VenueGlass(on: true"* ]] \
  || { echo "✗ the standing seat no longer wears the venue lens (§754/§637) — it is the same"; \
       echo "  selection as the lit venue, so it wears the same glass and morphs into its"; \
       echo "  seat when the folder springs."; exit 1; }
[[ "$_lead" == *"accessibilityLabel"* ]] \
  || { echo "✗ the standing seat names nothing to VoiceOver (§358) — with no word drawn this"; \
       echo "  is the only naming the control has."; exit 1; }
# A DEAD control is the other way to fail this (§83): `folderVenue` returns
# early on the lit venue, so the lead seat needs an act of its own.
[[ "$_lead" == *"onOpenFolder()"* ]] \
  || { echo "✗ the standing seat does nothing when tapped (§83) — the lit venue's own button"; \
       echo "  returns early, so a lead seat wired to it is a control that cannot be pressed."; exit 1; }
# The two halves are mutually exclusive: with the folder OPEN the venues carry
# the standing seat lit among its siblings, and a lead beside them would draw
# that seat twice.
grep -q 'lead: venues.isEmpty ? standingVenue : nil' "$TMP/main.nc" \
  || { echo "✗ the shell no longer nils the lead seat while the folder is open (§754) — the"; \
       echo "  standing room would draw twice, once alone and once among its venues."; exit 1; }
# THE MOUNT IS UNCHANGED, and that is the whole of 2026-09-06's objection: a
# venues row on every folded room was "80-odd rooms each carrying a second row".
# §754 adds a seat to a row that is already there; it may never add the row.
_controlsGate=$(awk '/private var roomControls: some View/{f=1;print;next} f&&(/^    private var /||/^    @ViewBuilder/){exit} f{print}' "$TMP/main.nc")
[[ "$_controlsGate" == *"if !venues.isEmpty || facesShow {"* ]] \
  || { echo "✗ roomControls no longer mounts on venues-or-faces alone (§754) — a lead seat"; \
       echo "  that mounts the capsule by itself gives every folded room the permanent second"; \
       echo "  row 2026-09-06 deleted."; exit 1; }
# A SOCIAL ROOM'S CAPSULE CARRIES ITS OWN SEAT ALONE (prd §956): its faces are
# one network's people, and a sibling network lit between the room's seat and
# its faces reads as if they were that network's. On the phone the siblings are
# a swipe or the tray, open folder or not, and a face pick may not open the
# folder. §823's resting venues stand for every other room with faces.
grep -q 'let socialRoom = FeedScreen.isSocialRoom(filter.source)' "$TMP/main.nc" \
  && grep -q 'let openVenues = socialRoom && !showsRail ? \[\] : folderVenues' "$TMP/main.nc" \
  && grep -q 'openVenues.isEmpty && facesShow && !socialRoom ? restingVenues : openVenues' "$TMP/main.nc" \
  || { echo "✗ a social room's capsule carries its sibling rooms again (§956) — X lit between"; \
       echo "  Farcaster's seat and Farcaster's faces reads as if they were X's."; exit 1; }
_scopeOpen=$(awk '/onChange\(of: chrome.personScope\)/{f=1} f{print} f&&/^        }$/{exit}' "$TMP/main.nc")
[[ "$_scopeOpen" == *"!FeedScreen.isSocialRoom(filter.source)"* ]] \
  || { echo "✗ a face pick in a social room opens the category's folder again (§956) — the"; \
       echo "  folder lays X beside Farcaster's people with no swipe and no tray."; exit 1; }
# The anchor is the STRIP's geometry, so the strip serves the request — and it
# must set the anchor BEFORE the folder opens, or the row's first frame springs
# from wherever the last tap left it (the chip's own rule, `anchorX(for:)`).
grep -q 'chrome.folderRequest = category' "$TMP/main.nc" \
  || { echo "✗ the lead seat opens the folder without the strip (§754) — MainSurface cannot"; \
       echo "  know where the category's chip is, so the tail would point at a stale anchor."; exit 1; }
_serve=$(awk '/onChange\(of: chrome.folderRequest\)/{f=1} f{print} f&&/^        }$/{exit}' "$TMP/chips.nc")
[[ "$_serve" == *"folderAnchorX"* && "$_serve" == *"openFolder = .category"* ]] \
  || { echo "✗ the strip no longer answers a folder request (§754) — the capsule's lead seat"; \
       echo "  would be a control wired to nothing."; exit 1; }
_anchorPos=${_serve%%openFolder = .category*}
[[ "$_anchorPos" == *"folderAnchorX"* ]] \
  || { echo "✗ the strip opens the requested folder BEFORE publishing its anchor (§754) — the"; \
       echo "  row's first frame grows out of the last chip anybody tapped."; exit 1; }
[[ "$_serve" == *"chrome.folderRequest = nil"* ]] \
  || { echo "✗ the folder request is never cleared (§754) — it would re-fire on every strip"; \
       echo "  that mounts afterwards."; exit 1; }

# THE SCALE TRANSITION'S UNITPOINT IS A FRACTION OF THE BAND, NEVER OF THE
# CONTENT (prd §806, 2026-09-17). `anchorShare` divides the chip's offset by
# `rowWidth` — the venue capsule's own width, ~920pt for Work — and is right
# for the tail's offset and the content closure, which are both inside the
# content's space. The `.transition` sits on the `ScrollView`, whose frame is
# the BAND's ~386pt, and a UnitPoint resolves against the view it is applied
# to. Shipping the content's fraction there walked the same quarter down a
# street a third as long: measured off a recording of Work closing, the row
# gathered at x 285px while its chip sat at x 754px, 143pt adrift over empty
# dock, so the close read as the row shrinking away instead of going back into
# the chip. It looked fine for a year because a category whose venues FIT the
# band has rowWidth == bandWidth, which makes the two fractions equal —
# correct on the narrow folders, wrong on exactly the wide ones.
_trans=$(awk '/\.transition\(reduceMotion/{f=1} f{print} f&&/combined\(with: \.opacity\)\)/{exit}' "$TMP/folder.nc")
[[ -n "$_trans" ]] \
  || { echo "✗ DockSpringRow no longer carries its scale transition (§621) — the folder would"; \
       echo "  appear above the chip instead of coming out of it."; exit 1; }
[[ "$_trans" == *"UnitPoint(x: bandShare"* ]] \
  || { echo "✗ the folder's scale transition does not take bandShare (§806) — a UnitPoint on"; \
       echo "  the scroll view resolves against the BAND's width, so the content-relative"; \
       echo "  anchorShare gathers the row ~143pt from the chip that was tapped."; exit 1; }
[[ "$_trans" != *"anchorShare"* ]] \
  || { echo "✗ anchorShare is back in the folder's transition (§806) — it is the chip's"; \
       echo "  fraction of the CONTENT, and this modifier measures in the BAND."; exit 1; }
# And the two must stay two: one definition serving both spaces is the same
# bug with the argument moved.
grep -q 'private var bandShare: CGFloat' "$TMP/folder.nc" \
  || { echo "✗ bandShare is gone from DockSpringRow (§806) — the band's fraction and the"; \
       echo "  content's are different numbers and each has one caller."; exit 1; }
_band=$(awk '/private var bandShare: CGFloat/{f=1} f{print} f&&/^    }$/{exit}' "$TMP/folder.nc")
[[ "$_band" == *"bandWidth"* && "$_band" != *"rowWidth"* ]] \
  || { echo "✗ bandShare divides by something other than bandWidth (§806) — dividing the"; \
       echo "  chip's offset by the content's width is the shipped defect itself."; exit 1; }
_anch=$(awk '/private var anchorShare: CGFloat/{f=1} f{print} f&&/^    }$/{exit}' "$TMP/folder.nc")
[[ "$_anch" == *"rowWidth"* ]] \
  || { echo "✗ anchorShare no longer divides by rowWidth (§806) — the tail's offset is"; \
       echo "  multiplied by rowWidth, so its fraction must be of the content."; exit 1; }

# A face with no picture carries its own characters, and an address's are bare
# (user: "just xxxx with no elipsis"). Read into a variable, never `awk | grep -q`
# (the pipefail race recorded further down).
_tail=$(awk '/static func tail\(/{f=1} f{print} f&&/^    }$/{exit}' "$TMP/rail.nc")
[[ "$_tail" == *"suffix(4)"* ]] \
  || { echo "✗ FaceScopeRail.tail no longer takes an address's last four characters (§753)."; exit 1; }
[[ "$_tail" == *"…"* ]] \
  && { echo "✗ FaceScopeRail.tail grew an ellipsis (§753) — four characters in a circle are"; \
       echo "  visibly a fragment, and the mark spends a fifth of the circle saying so."; exit 1; }

# …and NOT on FeedScreen, which is the regression §357 exists to prevent: any
# top inset there is inside the `.id(filter.source)` subtree, so it travels
# with the room and dies on every move it commands. (`walletSwitcherBar` and
# `categorySwitcher` were both exactly this until 2026-08-11.)
# Comment-stripped, because the file DOCUMENTS the move by naming the very
# modifier it must no longer carry — a guard grepping raw source fires on the
# prose explaining it (the Obsidian/Cursor lesson, earned again here).
# WIDENED to both edges in §591: the band moved to the bottom, and §357's
# argument was never about which edge — chrome mounted inside the
# .id(filter.source) subtree is destroyed by the move it commands whichever
# side of the screen it is drawn on. A guard naming only `.top` would have gone
# quiet the moment the mistake it prevents moved with the band.
grep -qE 'safeAreaInset\(edge: \.(top|bottom)' "$TMP/feed.nc" \
  && { echo "✗ FeedScreen grew a top/bottom safeAreaInset again — chrome pinned inside the"; \
       echo "  .id(filter.source) subtree is destroyed and re-slid on every room change,"; \
       echo "  which is the §357 bug (a switcher torn down by the tap it serves)."; exit 1; }

# --- the Mac half of both room controls (prd §360, 2026-08-11) --------------
# These four are POINTER and KEYBOARD rules. None of them can fail on a phone,
# none shows up in a screenshot taken on one, and the app is shipped to Mac
# TestFlight from the same tree — which is exactly how the wallet rail landed
# (2026-08-11) as the one shell control with no hover state and no tooltip
# while every sibling had carried both since 2026-08-01.

# A control a cursor can rest on must answer. `dsHover` is folded into
# `dsListRow` for lists; anything that isn't a List row has to say it,
# which is why this is a per-control check and not a global one.
grep -q 'dsHover()' "$TMP/rail.nc" \
  || { echo "✗ the wallet rail has no hover state — on Mac a cursor crossing five faces and"; \
       echo "  a + gets no response from any of them, which reads as a dead app (the same"; \
       echo "  argument dsListRow's own note makes for every List row)."; exit 1; }
# The wallet rail draws NO caption at all since §450, so on Mac the tooltip is
# the only thing a slot says before you click it — and on the social rail, where
# the caption survives, it is still the only place a full address or bio fits.
grep -q 'dsTooltip' "$TMP/rail.nc" \
  || { echo "✗ the face rail names nothing on hover — the wallet rail captions nothing at"; \
       echo "  all (§450) and the social caption is lineLimit(1) in a 66pt slot, so the"; \
       echo "  tooltip is the only thing that can tell two faces apart without clicking one."; exit 1; }

# --- §450: the wallet rail's names moved into the room ----------------------
# Four halves of one ruling, in four files. Every failure below renders as a
# perfectly ordinary screen — a rail of unlabelled circles with no name anywhere,
# or a name that no longer follows the face you picked — which is why none of it
# can be caught by a build, a sweep or a screenshot.

# The flag is the ruling. It must be ON for wallets and OFF for people: a social
# roster runs to dozens of faces, has no crown card under it to name a pick, and
# unlabelled avatars there are §362's identicon problem at scale.
# Windowed between the two properties rather than by a line count: strip_comments
# BLANKS a comment line rather than deleting it, so an `-A<n>` window is really a
# count of the prose above the thing being checked (this guard failed on its own
# first run for exactly that reason).
# **§450 WAS OVERTURNED BY USE (prd §495).** It ruled the wallet rail must NOT
# caption its faces — a 66pt slot at label12 fits about nine characters, so
# `accountless.eth` read `accountle…` while the crown card below had room for
# the whole name. §483 gave the rail captions anyway, and the user has since
# refined their FORMAT rather than questioning their existence ("if it is an
# address then only has last four digits no ellipsis"), which settles it: the
# captions stay.
#
# So the check is no longer "must not caption". It is that the decision is
# EXPLICIT — `namesInRoom` is passed at the call site rather than defaulted —
# because the parameter's default is `false` and a rail that captions by
# omission is a rail nobody decided about. §450's real concern, truncation,
# is carried by the caption itself being short (an address is four characters
# now) and by `FaceScopeRail`'s own line limit.
# **READ INTO A VARIABLE, NEVER `sed | grep -q`.** Under `pipefail` that is a
# race this repo has already paid for once: `grep -q` exits 0 the instant it
# matches and closes the pipe, `sed` takes SIGPIPE and exits 141, and pipefail
# makes 141 the PIPELINE's status — so a SUCCESSFUL match fails the check. It
# reproduced here immediately and deterministically, because the match is on
# the first few lines of a long range.
#
# **THE RANGE FOLLOWED ITS SUBJECT** (prd §547, 2026-09-01). Both endpoints
# moved when the rail and the switcher fused: `walletScopeRailSection` is a
# FUNCTION now (it took the switcher's `active` argument), and
# `walletSectionSwitcherSection` — the old closing anchor — no longer exists at
# all. A range whose end never matches runs to end of file, which would have
# left this guard passing on almost any tree; a range whose START never matches
# yields nothing, which is what it actually did. `walletCompositionSection` is
# the next declaration after the slab and is the honest new terminator.
# **THE RAIL IS DELETED; THE DECISION MOVED WITH IT** (prd §747). The wallet
# room draws no `FaceScopeRail` now — its accounts are `DSAccountDeck` cards
# built by `walletAccountSlots` — so no rail is left to caption by omission.
# What §450 → §495 enforced survives in the slots: every account is NAMED on
# purpose, by an explicit `name:`, and never by a default.
slotBlock=$(sed -nE '/var walletAccountSlots: \[DSAccountSlot\]/,/^    }$/p' "$TMP/feed.nc")
[[ "$slotBlock" == *"DSAccountSlot("* && "$slotBlock" == *"name:"* ]] \
  || { echo "✗ the wallet's account cards no longer name each account explicitly (§450 →"; \
       echo "  §495 → §747). A card that names its account by omission is a card nobody"; \
       echo "  decided about."; exit 1; }
socialBlock=$(sed -n '/private var socialScopeRail/,/private var socialAccounts/p' "$TMP/main.nc")
[[ "$socialBlock" == *"namesInRoom"* ]] \
  && { echo "✗ the SOCIAL rail has taken §450's flag. It has no crown card to name a pick"; \
       echo "  in and its roster runs to dozens, so this turns a Farcaster room into forty"; \
       echo "  unlabelled avatars — §362's identicon problem, at scale."; exit 1; }

# Undrawn is not unspoken. With no caption a slot's only content is an identicon,
# and `dsTooltip` is Mac-only by its own ruling — so without this VoiceOver reads
# five unlabelled buttons.
grep -q 'accessibilityLabel(Text(item.caption))' "$TMP/rail.nc" \
  || { echo "✗ a face-rail slot no longer speaks its caption. With §450 the wallet rail"; \
       echo "  draws no words at all and dsTooltip is Mac-only (on touch it becomes a HINT),"; \
       echo "  so every watched wallet becomes an unlabelled button to VoiceOver."; exit 1; }

# The ring carries selection ONLY where `ringed` has nothing else to say. Gated
# on the adapter's flag, never per-item: a rail that meant both at once would be
# a mark with two senses and no way to tell them apart.
grep -qE 'item\.ringed \|\| \(namesInRoom && isOn\)' "$TMP/rail.nc" \
  || { echo "✗ FaceScopeRail's ring is no longer the §450 pair. Dropping the caption took"; \
       echo "  selection's semibold with it, leaving restOpacity's gentle 0.7 to carry the"; \
       echo "  pick alone — and ungated, a social 'posted since you looked' ring and a"; \
       echo "  'this is the one you picked' ring become one mark meaning two things."; exit 1; }

# The other half: the crown card must actually NAME the scope, through the rail's
# own function. Two derivations of "what is this wallet called" is how the ringed
# face and the name a centimetre below it end up disagreeing.
grep -q 'WalletScopeRail.caption(for:' "$TMP/feed.nc" \
  && grep -q 'captionAddress: selectedWallet' "$TMP/feed.nc" \
  || { echo "✗ the wallet crown no longer names the scoped wallet (§450) — so the rail"; \
       echo "  captions nothing, the card says 'Balance', and the app has no place at all"; \
       echo "  that says which wallet you are looking at."; exit 1; }
grep -q 'if let captionAddress' "$TMP/tiles.nc" \
  || { echo "✗ WalletBalanceHeadline no longer draws the scoped wallet's face beside its"; \
       echo "  name (§450) — the badge is what ties the ringed face in the rail above to"; \
       echo "  the name below it, so without it the ring reads as a coincidence."; exit 1; }

# An unnamed wallet gets `shortAddress` and NOTHING fuller, though the card has
# the room. `AddressSafety.displayForm` keys on that function on purpose — the
# display form IS the address-poisoning surface — so a second, longer truncation
# would be the one display in the app the lookalike check cannot see.
sed -n '/static func caption(for address/,/^}/p' "$TMP/rail.nc" | grep -qE 'prefix\(' \
  && { echo "✗ the scoped caption has grown a head-and-tail address form (§450). That"; \
       echo "  spelling was retired 2026-08-12 for naming nobody, and AddressSafety"; \
       echo "  .displayForm keys on shortAddress deliberately — a second truncation here is"; \
       echo "  one the poisoning lookalike check cannot see, on the screen holding money."; exit 1; }
sed -n '/static func caption(for address/,/^}/p' "$TMP/rail.nc" | grep -q 'isAutoName' \
  || { echo "✗ the scoped caption no longer tests isAutoName — add/addBulk file a bare"; \
       echo "  address under its own short form as a display fallback, so the card would"; \
       echo "  read '…4f4f · …4f4f' for every wallet nobody has named."; exit 1; }

# THE COHESION ITSELF, made mechanical (prd §362, 2026-08-11). The wallet rail
# and the social rail spent months as two controls that looked alike and behaved
# differently — 36pt vs 56pt, an "All" slot on one, one pinned as chrome and one
# scrolling away with the room — because each was built for its own room and
# nothing held them to each other. The user's ruling is that sameness IS the
# simplification ("the app has a lot of superpowers… the best way to [make it
# simple] is things being the same"), so the guarantee is structural: ONE view
# type, and the per-room parts are pure adapters with no view code to drift.
#
# None of this can be caught by a build or a screen sweep — two rails that have
# diverged again render perfectly, and the cost is only ever paid by somebody
# learning the app twice.
grep -q 'struct FaceScopeRail: View' "$TMP/rail.nc" \
  || { echo "✗ the shared face rail is gone — wallets and people are drawing their own"; \
       echo "  rows of faces again, which is the exact drift §362 collapsed (36pt vs 56pt,"; \
       echo "  an All slot on one, one pinned and one scrolling)."; exit 1; }
for a in WalletScopeRail SocialScopeRail; do
  grep -qE "enum $a" "$TMP/rail.nc" \
    || { echo "✗ $a is no longer a pure adapter on the shared rail — if it has grown view"; \
         echo "  code of its own the two rails can diverge again silently."; exit 1; }
done
# An UNSCOPED rail may not dim anything (2026-08-13, user: "the avatars on
# socials that aren't selected but followed are very dim. same for wallet").
# Both slot builders take their rest weight from `restOpacity`, and that has to
# be gated on `scope == nil` — the rail's resting state is "All", where nothing
# is `isOn`, so a flat `isOn ? 1 : <dim>` recedes the ENTIRE roster in the state
# the control spends nearly all its life in, saying "excluded" over faces that
# are all included. Checked in both directions: the gate must exist, and no slot
# may carry a literal opacity ternary of its own again.
#
# Invisible to every other check here — it builds, it sweeps, it screenshots,
# and each still frame looks like a deliberate style.
grep -qE 'var restOpacity: Double \{ scope == nil \? 1 :' "$TMP/rail.nc" \
  || { echo "✗ FaceScopeRail.restOpacity is gone or no longer gated on \`scope == nil\` — an"; \
       echo "  unscoped rail is the DEFAULT state (All), so an ungated dim greys every"; \
       echo "  followed face and every watched wallet the moment the room opens."; exit 1; }
grep -cE '\.opacity\(isOn \? 1 : restOpacity\)' "$TMP/rail.nc" | grep -q '^2$' \
  || { echo "✗ the All slot and the face slot no longer BOTH take their rest weight from"; \
       echo "  restOpacity — one of them has a literal back, so the two halves of one rail"; \
       echo "  can fade to different depths."; exit 1; }
grep -qE '\.opacity\(isOn \? 1 : 0\.[0-9]' "$TMP/rail.nc" \
  && { echo "✗ a face-rail slot dims to a literal again. 0.4 was the shipped value and 40%"; \
       echo "  of an avatar is a portrait behind frosting — the same 'a mark someone"; \
       echo "  recognizes stays opaque' rule that keeps glass off these faces. Recession is"; \
       echo "  0.7, which is what scrollTransition already fades an edge slot to (one"; \
       echo "  recessed weight, and the two can no longer compound to 0.28)."; exit 1; }
# Both rails must be MOUNTED — but no longer in the same place, and that split
# is §483's ruling rather than drift (prd §495).
#
# §357 put both in `roomControls` on the principle that a filter you are
# standing in must not scroll away. §483 moved the WALLET rail into the room's
# own content, under the crown, because pinning it made a fourth row of chips
# and pushed the crown to about 45% down the screen — a real cost against a
# real one, and the user ruled. The SOCIAL rail stays pinned: it has no crown
# above it to compete with.
#
# So each is checked where its own ruling put it. The scroll-away cost §357
# named is real and is now carried by §495's return-to-head on a scope change,
# with pinning left as its own open ruling rather than assumed here.
# AMENDED 2026-10-18 (prd §1407): the person filter is a menu on the room's
# title, and the title row is the room's first row — the pick it shows reads
# `chrome.personScope`, shell state, so a venue change loses nothing, and the
# way out (Everyone) is one tap on the same menu. The rail no longer rides
# the band; see the §1407 guard above.
socialRail=$(grep -c 'peopleTitleMenu' Casberi/Casberi/Screens/FeedScreen+RoomTitle.swift || true)
# Since §747 the wallet's scope control is the account deck in
# `walletScopeChromeSection`, in the room's content where §483 put the rail.
walletRail=$(grep -c 'walletScopeChromeSection(' "$TMP/feed.nc" || true)
[[ "$socialRail" -gt 0 ]] \
  || { echo "✗ the people menu is gone from the room's title (§1407, §357/§362): a person"; \
       echo "  filter you are standing in with no visible way out."; exit 1; }
[[ "$walletRail" -gt 0 ]] \
  || { echo "✗ the wallet's account deck is gone from the room's content — §483 moved the"; \
       echo "  scope control OUT of roomControls deliberately, and since §747 its home is"; \
       echo "  walletScopeChromeSection, not the shell."; exit 1; }
# The social scope must die with the room. A handle belongs to ONE network, so a
# Farcaster handle carried into Bluesky matches no row and paints an empty feed
# with nothing on screen able to explain why.
grep -q 'chrome.personScope = nil' "$TMP/main.nc" \
  || { echo "✗ the person scope is no longer cleared on a source change — carried into"; \
       echo "  another network's room it matches nothing and the feed renders empty (§362)."; exit 1; }
# `SourceChips.folds` is `minimized && axis == .horizontal`, i.e. the strip
# refuses to fold wherever it is a rail. The wallet rail sits directly under it
# and must decline on the same surface, or it is the single piece of shell
# chrome that resizes on scroll on Mac — one control twitching, not a system
# compressing.
grep -qE 'compact: chrome\.minimized && !showsRail' "$TMP/main.nc" \
  || { echo "✗ the wallet rail's compression is no longer gated on !showsRail — it would"; \
       echo "  compress on Mac and iPad, where SourceChips.folds explicitly declines"; \
       echo "  (folds = minimized && axis == .horizontal). Chrome that resizes alone reads"; \
       echo "  as a glitch; the surface wide enough to wear a rail is not short of height."; exit 1; }
# A key equivalent that outlives the control it drives is a dead control nobody
# can even see to distrust — `roomControls` is mounted INSIDE the
# NavigationStack precisely so a pushed room covers it (§357).
# Checked as its DEFINITION, not as the string appearing somewhere: a first cut
# grepped the file for `shellChromeClear` and passed happily against a renamed
# property, because `canWalk`'s own use of it still matched. What has to hold is
# that all THREE flags are still in the expression — dropping `walkInPushedRoom`
# alone compiles, reads fine, and silently hands the shortcuts back to a pushed
# room, which is the exact hole §357 closed.
# `grep … >/dev/null` and not `grep -q` as the TAIL of a pipeline: under this
# script's `set -o pipefail`, `-q` exits at the first match and the upstream
# grep dies of SIGPIPE (141), which pipefail reports as a failed check even
# though the pattern was FOUND. Timing-dependent on whether the upstream has
# finished writing, so it presents as an intermittent failure in correct code
# — this file flaked twice inside full verify runs while passing standalone.
grep -A2 'var shellChromeClear' "$TMP/chrome.nc" \
  | grep '!walkModalOpen && !walkSheetOpen && !walkInPushedRoom' >/dev/null \
  || { echo "✗ ShellChrome.shellChromeClear no longer tests all three flags — the room-control"; \
       echo "  shortcuts would keep driving a switcher and a rail that a pushed room, a raised"; \
       echo "  agent or an open sheet has covered (§357/§360). It is also canWalk's gate, so"; \
       echo "  a flag dropped here takes ↑/↓/Return with it."; exit 1; }
grep -c 'shellChromeClear' "$TMP/app.nc" | grep -qE '^[2-9]|^[0-9]{2}' \
  || { echo "✗ fewer than two menu commands gate on shellChromeClear — both the venue pair"; \
       echo "  (⌘⇧[ / ⌘⇧]) and the wallet run (⌥1–⌥7) must, or one of them drives a control"; \
       echo "  that is not on screen (§360)."; exit 1; }

# --- glassEffectID may never decorate a shape with no glass (prd §360) -------
# `glassEffectID` is a NO-OP on a view carrying no `glassEffect` — it does not
# warn, it does not draw differently in a still frame, it simply removes the
# travel of whatever it replaced. This tree has now paid for that twice in one
# day: `WordChipFill` swapped it in for `matchedGeometryEffect`, lost the travel,
# and reverted after frame-stepping at 60fps ("swapping it in silently deleted
# the travel it replaced" — 0c93a6c); `CategoryVenueSwitcher` was left on the
# losing side of that same finding, so its selection fill teleported on iOS 26
# while its own pre-26 fallback animated correctly. A rule that costs a session
# an afternoon twice is a rule that belongs in a script.
#
# Checked per FILE rather than per call — pairing a `glassEffectID` with the
# shape it decorates means parsing Swift, and a file that reaches for the id
# without ever applying `glassEffect`/`dsGlassBlob` is the finding either way.
for gf in "$TMP"/*.nc; do
  grep -q 'glassEffectID' "$gf" || continue
  grep -qE 'glassEffect\(|dsGlassBlob\(' "$gf" \
    || { echo "✗ $(basename "$gf" .nc) uses glassEffectID with no glassEffect anywhere in the file."; \
         echo "  That decoration is INERT on a shape with no glass — it draws identically in"; \
         echo "  every still frame and silently deletes the travel it replaced (§360). Use"; \
         echo "  matchedGeometryEffect, which is what beat it on a frame-stepped 60fps"; \
         echo "  recording, or give the shape real glass."; exit 1; }
done

# --- the rail's column must be reserved for everything (prd §361/§371) ------
# §361 gave `bandInset` its OWN `.padding(.leading, railWidth)` on the premise
# that "the stack's CONTENT respects the leading safe area; a top inset view
# does not". **The first half of that was wrong, and it was measured wrong on
# 2026-08-12**: the feed's `safeAreaInsets.leading` reads 0 at every window
# width, so NOTHING respected the rail — the band was simply the one thing
# paying for it by hand. What hid it is that the feed is capped at
# `readingMaxWidth` and centred, which clears an 88pt rail only while the space
# being centred in exceeds 876pt; the detail pane takes 400–560pt off that, so
# at the shipped default 1120pt Mac window every row title was drawn under the
# chips with its first characters cut ("Calendar" → "alendar").
#
# The reservation moved to the stack's content (`dsRailColumn`), which covers
# the band, the feed and every pushed room at once. So the guard inverts: the
# band must NOT pad itself any more (that would inset it twice, putting it
# 88pt right of the cards it sits above), and the pager and the pushed rooms
# must both reserve. User ruling 2026-08-12: "the rail should be preserved and
# content not go behind it."
#
# Scoped to `bandInset`'s own body (up to `bandContent`, the property it was
# split into) rather than the whole file — `dsAdaptiveContentWidth()` is the
# app's general column cap and appears on plenty of screens, so a file-wide grep
# would pass while this band had lost it. A fixed `-A<n>` window does NOT work
# here: `strip_comments` blanks comment lines rather than deleting them, so the
# doc block above the construction still counts toward the window.
# Renamed `topInset` -> `bandInset` in §591 when the band moved to the bottom
# edge. The awk range MUST track the rename: a range that matches nothing
# produces an empty file, every `grep -q ... && fail` below then finds nothing,
# and all three checks pass VACUOUSLY — a silent green over a deleted guard,
# which is the failure mode this repo's whole audit style exists to avoid.
awk '/private var bandInset/,/private var bandContent/' "$TMP/main.nc" > "$TMP/topinset.nc"
# Proves the range above actually matched something, so the three checks that
# read this file can never pass by reading nothing.
[ -s "$TMP/topinset.nc" ] \
  || { echo "✗ the bandInset..bandContent awk range matched NOTHING — the property was"; \
       echo "  renamed or removed, and the three rail checks below would all pass"; \
       echo "  vacuously against an empty file."; fail=1; }
grep -qE 'padding\(\.leading, showsRail \? PadLayout\.railWidth' "$TMP/topinset.nc" \
  && { echo "✗ MainSurface.bandInset reserves the rail AGAIN, on top of the pager's own"; \
       echo "  dsRailColumn — the band would be inset twice and sit 88pt right of every"; \
       echo "  card beneath it. One reservation, at the stack's content (§371)."; exit 1; }
# Both halves of that one reservation: the pager (so the feed, the band and the
# pane all sit beside the rail) and the pushed rooms (Apps, Settings and every
# bridge form are drawn under the rail too — it lives outside the stack
# precisely so it survives a push).
(( $(grep -c 'dsRailColumn(showsRail)' "$TMP/main.nc") >= 2 )) \
  || { echo "✗ MainSurface no longer reserves the rail's column for both the pager and its"; \
       echo "  pushed rooms — content draws under the chips wherever the window is under"; \
       echo "  ~876pt of feed column, which on Mac is every size a pane fits in (§371)."; exit 1; }
# A PADDING, never a safe-area inset — that distinction IS the finding. The
# rail is already drawn by `.safeAreaInset(edge: .leading)` on the stack and
# that inset reaches nothing inside it; reserving the column the same way
# would compile, read as correct, and change no pixel.
awk '/func dsRailColumn/,/^}/' "Casberi/Casberi/Design/PadLayout.swift" | grep 'padding(.leading' >/dev/null \
  || { echo "✗ dsRailColumn no longer reserves with a padding — a safeAreaInset applied to"; \
       echo "  the stack does not reach its content (measured: leading reads 0 at every"; \
       echo "  width), so the column would silently stop being reserved (§371)."; exit 1; }
# PADDING, never a spacer view. `Color.clear.frame(width:)` leaves the height
# unbounded, so the spacer grows to the whole window and the top inset swallows
# the surface — the feed renders NOTHING and the banner floats in the middle of
# an empty canvas. That cut built cleanly and passed every static check; only the
# Mac renderer showed it (§361).
grep -q 'Color.clear.frame(width:' "$TMP/topinset.nc" \
  && { echo "✗ MainSurface.bandInset reserves the rail with a spacer view again — Color fills"; \
       echo "  what it is offered, and constraining only its width leaves it full-height, so"; \
       echo "  the inset takes the whole window and the feed disappears (§361)."; exit 1; }
# The other half of the same bug: without the cap the band runs PAST the feed
# column it sits above (the banner's "Exit" hung ~100pt beyond the card below
# it). It must be the feed's OWN modifier, not a hand-rolled width, or the two
# can agree today and drift apart the next time the column changes.
grep -q 'PadLayout.readingMaxWidth' "$TMP/topinset.nc" \
  || { echo "✗ MainSurface.bandInset no longer wears the reading cap — the band runs wider than"; \
       echo "  the column it sits above, so the demo banner and the room controls overhang"; \
       echo "  every card beneath them on Mac and iPad (§361)."; exit 1; }
# EVERY category, not Markets alone — the whole point of this follow-up
# (user: "each category should have a switcher"). A gate re-narrowed to one
# category's membership would silently take the switcher away from every other
# category while this exact grep still finds the folder row.
#
# **The expression MOVED in the §591 amendment and this guard moved with it**
# (the `roomFigure` lesson). It used to read
# `BridgeCatalog.category(forSource: filter.source)` inside `categorySwitcher`,
# because "which folder is open" and "which room am I in" were one question. A
# folder tap no longer switches rooms, so they are two: the switcher draws the
# OPEN folder's category, and the open folder is set from
# `BridgeCatalog.category(forSource:)` on arrival. Both halves are asserted, so
# neither can be narrowed to one hardcoded category.
grep -qE 'if case \.category\(let category\) = chrome\.openFolder' "$MAIN" \
  || { echo "✗ the folder row no longer draws the OPEN folder's category — either it is back"; \
       echo "  to following the room (so a folder you are not standing in cannot be opened)"; \
       echo "  or it is gated to one hardcoded category."; exit 1; }
# REVERSED 2026-09-06 (§621 second amendment): arriving in a room must NOT
# open its folder — the dock's stack springs up on a tap and closes on a
# pick, and an auto-open put a venues row over every folded room.
grep -qE 'chrome\.openFolder = BridgeCatalog\.category\(forSource: source\)' "$TMP/main.nc" \
  && { echo "✗ arriving in a room opens its folder again — every folded room would wear its"; \
       echo "  venues row permanently, and the social rooms a third row (the faces rail)."; exit 1; }
# `MarketsRoom` is DELETED (prd §638). Its `isMember`/`switcherFloor`/`room`
# were the one place a category was spelled as a type rather than read from the
# catalog; a shell that reaches for it again has re-grown the exception every
# folder now runs without. (The guard that `PredictionRoomBook`'s own switcher
# stood down under the Markets fold went with the fold, and the book itself
# went with its venues on 2026-09-06.)
[[ -f "Casberi/Casberi/Model/MarketsRoom.swift" ]] \
  && { echo "✗ MarketsRoom.swift is back — the Markets category was deleted (prd §638)"; exit 1; }
grep -q 'MarketsRoom' "$TMP/main.nc" \
  && { echo "✗ MainSurface reaches for MarketsRoom again — the type was deleted with the category (prd §638)."; exit 1; }

# THE PREDICTION BROWSE SECTION IS DELETED (2026-09-06, §638's third
# amendment), and eight guards over its twin-price read went with it. They are
# not replaced: the file, the book, both venues and the disagreement read are
# all gone, so there is no behaviour left to pin. What IS pinned is that they
# stay gone — `predictionVenues` must be empty, below, or a landless seat
# inherits a book nothing can draw.
[[ -f "Casberi/Casberi/Screens/PredictionBrowseSection.swift" ]] \
  && { echo "✗ PredictionBrowseSection.swift is back — the prediction venues were deleted (prd §638)"; exit 1; }
grep -qE 'static let predictionVenues: Set<String> = \[\]' "Casberi/Casberi/Model/LiveRoomSources.swift" \
  || { echo "✗ LiveRoomSources.predictionVenues is non-empty again — Kalshi and Polymarket"; \
       echo "  were deleted, so any member here draws a book whose code does not exist."; exit 1; }

# THE REAL CATALOG still answers, and every category in it still names at
# least one real offer — a stub proves the DERIVATION; only this proves the
# derivation still finds anything against the file that actually ships. A
# renamed/emptied category folds nothing and breaks nothing loudly.
python3 - "$CATALOG" "$CORPUS" <<'PY'
import re, sys
src = open(sys.argv[1]).read()
cat_block = re.search(r'static let categories:.*?=\s*\[(.*?)\n    \]', src, re.S)
if not cat_block:
    sys.exit("✗ BridgeCatalog.categories not found at all")
entries = re.findall(r'\("([^"]+)",\s*"[^"]+",\s*\[([^\]]*)\]\)', cat_block.group(1))
if not entries:
    sys.exit("✗ BridgeCatalog.categories parsed to zero entries")
failures = []
for name, groups_raw in entries:
    groups = re.findall(r'"([^"]+)"', groups_raw)
    if not groups:
        failures.append(f"{name} names no groups")
        continue
    n = sum(len(re.findall(r'group:\s*"%s"' % re.escape(g), src)) for g in groups)
    if n < 1:
        failures.append(f"{name} (groups {groups}) has NO offers — it can never fold, and every one"
                         " of its members (if the group is later reused) folds into a chip nobody sees")
if failures:
    sys.exit("✗ " + "\n✗ ".join(failures))
# THE RULING ITSELF (prd §638, 2026-09-06): no Markets band, and Wallet is the
# band that took its survivors. A "Markets" row creeping back is the reversal
# the user made in one sentence.
#
# `NFTs` is the amendment, and it cuts the OPPOSITE way to the check that stood
# here for a day. §638 gave Wallet a second group so the OpenSea seat still
# folded somewhere; the user then retired that seat outright ("opensea should
# not have its own category or exist"), and the group went with it. Wallet
# spanning `NFTs` again means either the seat is back or the group is empty —
# and an empty group is what the loop above already refuses for every other
# category, so it is checked here by name rather than left to creep back as
# the one exception.
# MARKETS IS DELETED AGAIN (prd §1529, reversing §1050's return): no
# category may name it.
if any(n == "Markets" for n, g in entries):
    sys.exit('✗ the Markets category came back (prd §1529)')
wallet_groups = next((re.findall(r'"([^"]+)"', g) for n, g in entries if n == "Wallet"), None)
if wallet_groups is None:
    sys.exit("✗ BridgeCatalog.categories has no Wallet category")
if "NFTs" in wallet_groups:
    sys.exit('✗ Wallet spans the "NFTs" group again — it left with the OpenSea seat (prd §638, second amendment)')
# L2BEAT and Walletbeat read as Reading (prd §1051a): incidents, reviews and
# ratings you read, not money you hold. Matched on ONE line each — the old
# check spanned lines (`re.S`) and so could pass on the next offer's group.
for name in ("ETHBEAT", "Walletbeat"):
    if not re.search(r'Offer\(name:\s*"%s",[^\n]*group:\s*"Reading"' % name, src):
        sys.exit(f'✗ "{name}" is no longer a Reading-group offer (prd §1051a)')
# The seven retired seats are RETIRED: named in `Corpus.retiredSources` and
# offered nowhere. A name in both is a seat you can connect and never open —
# the one state `earnsRoom` and the catalog must never disagree about.
corpus = open(sys.argv[2]).read()
retired_block = re.search(r'static let retiredSources: Set<String> = \[(.*?)\n    \]', corpus, re.S)
if not retired_block:
    sys.exit("✗ Corpus.retiredSources not found in Thing.swift — the retired seats have no gate")
retired = re.findall(r'"([^"]+)"', retired_block.group(1))
if not retired:
    sys.exit("✗ Corpus.retiredSources parsed to zero entries")
offered = set(re.findall(r'Offer\(name:\s*"([^"]+)"', src))
back = sorted(set(retired) & offered)
if back:
    sys.exit(f"✗ retired source(s) offered in the catalog again: {back} — a seat you can connect and never open (prd §638)")
# Eight: the six that went with the category (Stocktwits came back under Wallet
# the same day, §638's amendment) plus OpenSea, which went the other way — it
# survived §638 by a day and left with its second amendment — and Stocktwits
# after all, 2026-09-29, when its watched stocks moved into Markets.
for name in ("Kalshi", "Polymarket", "GeckoTerminal", "Circle x402", "1Claw", "Open Food Facts", "OpenSea", "Stocktwits"):
    if name not in retired:
        sys.exit(f'✗ "{name}" is no longer in Corpus.retiredSources — its rows would earn a chip and a room for a seat the catalog does not offer')
# The five seats deleted 2026-10-01 (prd §1038), and the two devnets' earlier
# names. Their rows are DROPPED at every launch by `SourceRename.sweepRetiredSeats`;
# `retiredSources` is what keeps a row that syncs in mid-session from earning a
# chip before then, so every name the sweep drops must be retired too — a name
# in one list and not the other is a row that either lingers or flashes a room.
# Deals, Shopify and Cursor went the same way the same day (prd §1049), and
# Nostr and Farcaster on 2026-10-05 (prd §1109, §1110), Hegotá Frames and its
# earlier name on 2026-10-08 (prd §1206), Gnosis Pay on 2026-10-15 (prd §1318),
# Lightning on 2026-11-09.
for name in ("Altana", "Base Vibenet", "Hegotá UTXO", "Hegotá Privacy", "Reddit",
             "Deals", "Shopify", "Cursor", "Nostr", "Farcaster",
             "Hegotá Frames", "Frames Devnet", "Gnosis Pay", "Lightning"):
    if name not in retired:
        sys.exit(f'✗ "{name}" is no longer in Corpus.retiredSources — a deleted seat\'s row would earn a chip and a room (prd §1038)')
sweep_src = open("Casberi/Casberi/Model/SourceRename.swift").read()
dropped_block = re.search(r'static let droppedSources: Set<String> = \[(.*?)\n    \]', sweep_src, re.S)
if not dropped_block:
    sys.exit("✗ SourceRename.droppedSources not found — the deleted seats' rows are never swept (prd §1038)")
dropped = set(re.findall(r'"([^"]+)"', dropped_block.group(1)))
if dropped != set(retired) & dropped or not dropped:
    sys.exit(f"✗ SourceRename.droppedSources names {sorted(dropped - set(retired))} that Corpus.retiredSources does not — a row that syncs in mid-session earns a room (prd §1038)")
for name in ("Altana", "Base Vibenet", "Hegotá UTXO", "Hegotá Privacy", "Reddit",
             "Deals", "Shopify", "Cursor", "Nostr", "Farcaster",
             "Hegotá Frames", "Frames Devnet", "Gnosis Pay", "Lightning"):
    if name not in dropped:
        sys.exit(f'✗ "{name}" left SourceRename.droppedSources — its rows outlive the seat (prd §1038)')
shell_src = open("Casberi/Casberi/Shell/RootShell.swift").read()
if "SourceRename.sweepRetiredSeats(" not in shell_src:
    sys.exit("✗ RootShell never calls SourceRename.sweepRetiredSeats — the deleted seats' rows, keys and defaults stay (prd §1038)")
print(f"  ✓ real catalog: {len(entries)} categories, every one names ≥1 real offer; no Markets; {len(retired)} retired seats offered nowhere")

# "Voice" is filed NOWHERE (prd §972). It was the one seatless source, kept in
# the Notes fold by a `categoryBySeatlessSource` table (user ruling 2026-08-11);
# a voice note is a note of yours now, under `You`, and the table went with its
# only entry. A table back with no seat behind it would file a room for a
# source nothing writes — which is how a "Voice" room reached the tray.
if re.search(r'categoryBySeatlessSource', src):
    sys.exit("✗ BridgeCatalog.categoryBySeatlessSource is back — a source with no seat"
             " has no category (prd §972)")
if re.search(r'name:\s*"Voice"', src):
    sys.exit('✗ "Voice" is a catalog offer — a voice note is a note of yours (prd §972)')
print("  ✓ no seatless source is filed; Voice is not a seat (prd §972)")
PY

# --- the fixture catalog -----------------------------------------------------
# TWO categories on purpose (the old Markets-only harness only ever needed
# one) — `foldAll`'s disjointness-composability property cannot fail with a
# single category to fold, since there is nothing for a second pass to
# interfere with. "Wallet" also covers the identity-fold edge case: its own
# category name equals its sole always-present member's name, which must fold
# to a no-op rather than something surprising — and it spans TWO groups
# (`Wallet`, `NFTs`), which is what the real Wallet does since prd §638 and
# what the "members reads only the first group" mutation needs a fixture for.
# "Work" is the category with NO landing anchor, so the reopen-where-you-
# left-off tests run against it (they ran against Markets until §638).
cat > "$TMP/stub.swift" <<'SWIFT'
import Foundation

enum BridgeCatalog {
    struct Offer { let name: String; let group: String }
    static let categories: [(name: String, exemplar: String, groups: Set<String>)] = [
        ("Wallet",  "Wallet", ["Wallet", "NFTs"]),
        ("Work",    "GitHub", ["Work"]),
    ]
    static let allOffers: [Offer] = [
        Offer(name: "Wallet",     group: "Wallet"),
        Offer(name: "Peer",       group: "Wallet"),
        // The 0xBow-shaped alias, on purpose: the real catalog names this
        // offer "0xBow Privacy Pools" while every landed thing carries
        // `source: "Privacy Pools"` — a real mismatch `fold`/`foldAll`
        // silently failed to bridge on their first cut (found LIVE,
        // 2026-08-11, reading the strip's own `chipLabels:` NSLog — this
        // stub had no aliased member and so could not have caught it).
        Offer(name: "0xBow Vault", group: "Wallet"),
        Offer(name: "Walletbeat",  group: "Wallet"),
        Offer(name: "CardPointers", group: "Wallet"),
        Offer(name: "Tokens",     group: "Wallet"),
        Offer(name: "OpenSea",    group: "NFTs"),
        Offer(name: "GitHub",     group: "Work"),
        Offer(name: "Linear",     group: "Work"),
        Offer(name: "Notion",     group: "Work"),
        Offer(name: "Photos",     group: "Photos"),
    ]
    static var offers: [Offer] { allOffers }

    static func category(of offer: Offer) -> String {
        categories.first { $0.groups.contains(offer.group) }?.name ?? "Life"
    }
    static func category(forSource source: String) -> String? {
        offer(forSource: source).map(category(of:))
    }
    static func offer(forSource source: String) -> Offer? {
        if let exact = allOffers.first(where: { $0.name == source }) { return exact }
        return allOffers.first(where: { $0.name.hasSuffix(" " + source) })
    }
    /// Deliberately the LINEAR reference, not the app's indexed map — this stub
    /// is the ORACLE for `CategoryFold`, so it must state the semantics the
    /// real `seatName(forSource:)` is required to match rather than re-import
    /// its optimisation. (The app indexed both in 2026-09-05 to stop the chip
    /// strip deep-copying an `Offer` per chip per graph update; equivalence
    /// over the whole catalog is proven separately.)
    static func seatName(forSource source: String) -> String {
        offer(forSource: source)?.name ?? source
    }
}
SWIFT

# --- the driver ---------------------------------------------------------
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool) {
    if ok { print("  ✓ \(label)") }
    else { print("  ✗ \(label)"); failures += 1 }
}

let wallet = CategoryFold.memberSet(of: "Wallet")
let work = CategoryFold.memberSet(of: "Work")

// --- members / isCategory: the derivation -----------------------------------
// The STUB's Wallet spans TWO groups on purpose, so multi-group folding has an
// oracle. The shipped Wallet is single-group again since §638's second
// amendment retired OpenSea, but `Life` still spans six, so the property this
// fixture proves is very much live — it is fixtured on Wallet only because
// that is where it was first written. Members come back in CATALOG order.
check("Wallet spans both category groups",
      CategoryFold.members(of: "Wallet")
        == ["Wallet", "Peer", "0xBow Vault", "Walletbeat", "CardPointers", "Tokens", "OpenSea"])
check("Work has its own members",
      CategoryFold.members(of: "Work") == ["GitHub", "Linear", "Notion"])
check("a non-member is not a member", !CategoryFold.isMember("Photos", of: "Wallet"))
// isMember resolves through the catalog alias, exactly like fold — the
// second place the shipped bug lived (found live, 2026-08-11: this function
// feeds `MainSurface`'s `categoryVenues[category]`, so a false-negative here
// meant "Privacy Pools" was invisible to the switcher even though the fold
// itself had already been fixed).
check("isMember resolves an aliased source (short name vs. catalog display name)",
      CategoryFold.isMember("Vault", of: "Wallet"))
check("isMember rejects a source aliased into a DIFFERENT category",
      !CategoryFold.isMember("Vault", of: "Work"))
check("a category name is recognized", CategoryFold.isCategory("Work"))
check("a category name is recognized (Wallet)", CategoryFold.isCategory("Wallet"))
check("a plain source is not a category", !CategoryFold.isCategory("GitHub"))
check("the deleted category is not a category (prd §638)", !CategoryFold.isCategory("Markets"))

// CARDPOINTERS FOLDS (user ruling 2026-08-24, overturning the 2026-08-20/prd §423
// exemption after four days). It sits in the Wallet GROUP in the catalog — "it is cards
// people follow" — and the strip's fixed head has no room to spare for a standing
// exception, so it folds exactly like every other Wallet member now. Both halves are
// asserted for the same reason Walletbeat's are: it must vanish from the strip behind
// the Wallet chip AND appear inside that chip's switcher, or it is reachable never
// rather than twice.
check("CardPointers folds into Wallet",
      !CategoryFold.fold(["CardPointers", "Peer"], category: "Wallet",
                         members: CategoryFold.memberSet(of: "Wallet")).contains("CardPointers"))
check("CardPointers's chip reads as its category",
      CategoryFold.chipLabel(for: "CardPointers", folded: ["Wallet"]) == "Wallet")
check("CardPointers IS a Wallet switcher venue",
      CategoryFold.scopes(category: "Wallet", present: ["CardPointers", "Peer"]).contains("CardPointers"))
check("a fellow Wallet member is still a venue",
      CategoryFold.scopes(category: "Wallet", present: ["CardPointers", "Peer"]).contains("Peer"))

// WALLETBEAT FOLDS, and both halves are asserted for the same reason the exemption's
// were: it is a source room in the Wallet band, so it must vanish from the strip behind
// the Wallet chip AND appear inside that chip's switcher. Exempt-and-in-the-switcher is
// reachable twice; folded-and-absent is reachable never, which is what the day-long
// exemption was written to fix and is the failure to keep an eye on.
check("Walletbeat folds into Wallet",
      !CategoryFold.fold(["Walletbeat", "Peer"], category: "Wallet",
                         members: CategoryFold.memberSet(of: "Wallet")).contains("Walletbeat"))
check("Walletbeat's chip reads as its category",
      CategoryFold.chipLabel(for: "Walletbeat", folded: ["Wallet"]) == "Wallet")
check("Walletbeat IS a Wallet switcher venue",
      CategoryFold.scopes(category: "Wallet", present: ["Walletbeat", "Peer"]).contains("Walletbeat"))
// A member of the SECOND group folds exactly like one of the first (the stub's
// OpenSea, in the `NFTs` group, against its Tokens) — the shape `Life` relies
// on in the shipped catalog, where six groups fold into one band.
check("OpenSea (the NFTs group) folds into Wallet",
      CategoryFold.fold(["All", "OpenSea", "Photos"], category: "Wallet", members: wallet)
        == ["All", "Wallet", "Photos"])
check("Tokens folds into Wallet",
      CategoryFold.chipLabel(for: "Tokens", folded: ["Wallet"]) == "Wallet")
check("Tokens and OpenSea are Wallet switcher venues, in catalog order",
      CategoryFold.scopes(category: "Wallet", present: ["OpenSea", "Tokens", "Peer"])
        == ["Peer", "Tokens", "OpenSea"])
check("an unknown label is not a category", !CategoryFold.isCategory("Nonsense"))

// --- fold: UNCONDITIONAL now — the whole point of §351 ----------------------
check("no fold with zero members present",
      CategoryFold.fold(["All", "Photos", "Wallet"], category: "Work", members: work)
        == ["All", "Photos", "Wallet"])
// THE KEY BEHAVIOR CHANGE FROM MarketsRoom: a SINGLE present member now
// folds too — the old harness pinned the opposite ("no fold with one member")
// because MarketsRoom.foldFloor was 2. Pinning this the other way is the
// whole reason this file replaces that one.
check("ONE present member still folds (no floor)",
      CategoryFold.fold(["All", "GitHub", "Photos"], category: "Work", members: work)
        == ["All", "Work", "Photos"])
check("folds into the first member's slot",
      CategoryFold.fold(["All", "Photos", "GitHub", "Linear"], category: "Work", members: work)
        == ["All", "Photos", "Work"])
check("the category is inserted exactly ONCE for three members",
      CategoryFold.fold(["All", "GitHub", "Linear", "Notion"], category: "Work", members: work)
        == ["All", "Work"])
check("every member is removed",
      CategoryFold.fold(["All", "GitHub", "Photos", "Notion"], category: "Work", members: work)
        .allSatisfy { !work.contains($0) })
check("folding is idempotent",
      CategoryFold.fold(CategoryFold.fold(["All", "GitHub", "Linear"], category: "Work", members: work),
                         category: "Work", members: work)
        == ["All", "Work"])
// The identity edge case: Wallet's own category name equals its sole
// always-present member's name — folding must be a no-op, not double up or
// vanish the chip.
check("a category name equal to its own member folds to a no-op",
      CategoryFold.fold(["All", "Wallet", "Photos"], category: "Wallet", members: wallet)
        == ["All", "Wallet", "Photos"])

// --- fold: THE ALIAS BUG, found live 2026-08-11 ------------------------------
// "Vault" here is what a landed THING'S OWN `source` would say (the
// `Thing.source` string) — never the catalog's display name "0xBow Vault",
// which only `BridgeCatalog.offer(forSource:)`'s suffix match can bridge. A
// `fold` that tested `members.contains(label)` directly (the shipped bug)
// would see "Vault" ∉ {"Wallet","Peer","0xBow Vault"} and never fold it —
// exactly what happened to the real "Privacy Pools" source against the real
// "0xBow Privacy Pools" catalog offer, caught only by reading the strip's own
// live NSLog output, not by this file's own self-test (before this pair of
// assertions, the stub had no aliased member to expose it).
check("an ALIASED source (short name vs. the catalog's longer display name) still folds",
      CategoryFold.fold(["All", "Vault", "Photos"], category: "Wallet", members: wallet)
        == ["All", "Wallet", "Photos"])
check("foldAll resolves the same alias",
      CategoryFold.foldAll(["All", "Vault", "GitHub"]) == ["All", "Wallet", "Work"])

// --- foldAll: disjoint composability across every category ------------------
// The property a single-category harness cannot test: category A's fold
// leaves category B's members untouched, and both fold in one pass.
check("foldAll folds two independent categories in one pass",
      CategoryFold.foldAll(["All", "Peer", "GitHub", "Photos"]) == ["All", "Wallet", "Work", "Photos"])
check("foldAll folds a lone member from EITHER category",
      CategoryFold.foldAll(["All", "Linear", "Photos"]) == ["All", "Work", "Photos"])
check("foldAll leaves a corpus with no category members untouched",
      CategoryFold.foldAll(["All", "Photos"]) == ["All", "Photos"])
check("foldAll is order-independent for the categories it walks",
      CategoryFold.foldAll(["All", "GitHub", "Peer", "OpenSea"])
        == CategoryFold.foldAll(["All", "GitHub", "Peer", "OpenSea"]))

// --- chipLabel: which chip lights -------------------------------------------
let folded = CategoryFold.foldAll(["All", "Tokens", "GitHub", "Photos"])
check("a folded member lights its category chip",
      CategoryFold.chipLabel(for: "GitHub", folded: folded) == "Work")
check("a non-catalog source lights itself",
      CategoryFold.chipLabel(for: "Photos", folded: folded) == "Photos")
// UNFOLDED, a member must light ITSELF — returning the category label here
// would point at a chip that isn't in the strip, which reads as no filter.
check("an unfolded member lights itself",
      CategoryFold.chipLabel(for: "GitHub", folded: ["All", "GitHub", "Photos"]) == "GitHub")
check("a category name passed as a 'source' is inert (never a real source)",
      CategoryFold.chipLabel(for: "Work", folded: folded) == "Work")

// --- scopes: a switcher's own display order ---------------------------------
check("scopes follow catalog order, not the caller's",
      CategoryFold.scopes(category: "Work", present: ["Notion", "GitHub", "Linear"])
        == ["GitHub", "Linear", "Notion"])
check("scopes exclude absent members",
      !CategoryFold.scopes(category: "Work", present: ["GitHub", "Linear"]).contains("Notion"))
check("scopes exclude non-members",
      CategoryFold.scopes(category: "Work", present: ["GitHub", "Photos"]) == ["GitHub"])
// The third place the alias bug lived (found live, 2026-08-11): scopes used
// to filter catalog NAMES by whether the caller's present SET (source
// strings) contained them — so "Vault" (present) could never match "0xBow
// Vault" (the catalog name `members(of:)` returns), and the aliased seat
// silently vanished from the switcher's own scope list, not merely
// mis-ordered within it.
check("scopes resolves an aliased present source rather than dropping it",
      CategoryFold.scopes(category: "Wallet", present: ["Vault", "Peer"]).contains("Vault"))
check("scopes places an aliased source at its OWN catalog offer's position",
      CategoryFold.scopes(category: "Wallet", present: ["Vault", "Peer", "Wallet"])
        == ["Wallet", "Peer", "Vault"])

// --- landing / remember: per-category isolation -----------------------------
let wkKey = "categoryFold.lastVenue.Work"
let wKey = "categoryFold.lastVenue.Wallet"
let lifeKey = "categoryFold.lastVenue.Life"
// This is a REAL UserDefaults.standard, keyed by this compiled binary's own
// identity, not a sandboxed fixture — a leftover value from a PRIOR run of
// this very script (or an earlier draft of it) persists on disk across runs.
// Clear every key this test can possibly touch before asserting any of them.
// (`categoryFold.lastVenue.Markets` is cleared too: a run from before §638
// may have left it, and a stale key on disk is exactly the kind of state a
// later assertion could pass by accident against.)
[wkKey, wKey, lifeKey, "categoryFold.lastVenue.Markets"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
check("with no memory, lands on the first present venue",
      CategoryFold.landing(category: "Work", present: ["Linear", "GitHub"]) == "Linear")
check("with nothing present, lands nowhere",
      CategoryFold.landing(category: "Work", present: []) == nil)
CategoryFold.remember("Notion")
check("remembers a member under ITS OWN category's key",
      UserDefaults.standard.string(forKey: wkKey) == "Notion")
check("reopens where you left off",
      CategoryFold.landing(category: "Work", present: ["GitHub", "Notion"]) == "Notion")
// A remembered venue that has since disappeared (disconnected, last row
// deleted) must NOT be handed back — that is a room with no door.
check("a remembered venue that vanished falls back",
      CategoryFold.landing(category: "Work", present: ["GitHub", "Linear"]) == "GitHub")
// The other category's memory must be UNTOUCHED by any of the above — the
// whole reason the key is namespaced per category rather than the single
// `markets.lastVenue` MarketsRoom used to own.
check("remembering a Work venue never touches Wallet's own memory",
      UserDefaults.standard.string(forKey: wKey) == nil)
CategoryFold.remember("Peer")
check("Wallet's own memory is independent",
      UserDefaults.standard.string(forKey: wKey) == "Peer"
        && UserDefaults.standard.string(forKey: wkKey) == "Notion")
// "Photos" is NOT a fit test here: it IS a real stub offer whose group maps
// to no category, so `category(of:)`'s own `?? "Life"` fallback resolves it
// to "Life" rather than nil — a source the catalog has genuinely never heard
// of ("All", "Pinned", or anything absent from `allOffers`) is the only input
// that makes `category(forSource:)` return nil, which is what `remember`'s
// guard actually depends on.
CategoryFold.remember("TotallyUnknownThing")
check("refuses to remember a source the catalog has never heard of",
      UserDefaults.standard.string(forKey: wkKey) == "Notion"
        && UserDefaults.standard.string(forKey: wKey) == "Peer"
        && UserDefaults.standard.string(forKey: lifeKey) == nil)

// --- the Wallet anchor (prd §354): the chip always lands home ---------------
// wKey still holds "Peer" from above — the anchor must BEAT a real, present
// memory, or it does nothing for the exact person it exists for (one who
// actually visits the riders).
check("Wallet lands on the balance room despite a remembered rider",
      CategoryFold.landing(category: "Wallet", present: ["Peer", "Wallet", "Vault"]) == "Wallet")
// The anchor answers only when its member is PRESENT — otherwise it would be
// a room with no door, the same rule as a vanished remembered venue.
check("an absent anchor falls back to the memory",
      CategoryFold.landing(category: "Wallet", present: ["Peer", "Vault"]) == "Peer")
// Work has no anchor: reopening where you left off is the point there —
// no venue is home, so §354's ruling is Wallet's alone.
check("Work still reopens where you left off (no anchor)",
      CategoryFold.landing(category: "Work", present: ["GitHub", "Notion"]) == "Notion")
[wkKey, wKey, lifeKey].forEach { UserDefaults.standard.removeObject(forKey: $0) }

print(failures == 0 ? "category-fold-selftest: OK" : "category-fold-selftest: \(failures) FAILURE(S)")
exit(failures == 0 ? 0 : 1)
SWIFT

echo "category-fold-selftest: compiling CategoryFold.swift as shipped…"
# `-Onone`, not `-O`: 97% of a pure-logic harness's wall time is the optimizer,
# and it buys nothing an assertion can see. NOT a blanket rule — `-O` can change
# a harness's OBSERVABLE behaviour (a trapping one prints NOTHING under `-O`) —
# so this file was proven equivalent run-for-run by
# `scripts/support/harness-opt-probe.sh` before the swap (2026-09-05, 2.7x faster).
# Re-probe before trusting it again after adding mutations.
swiftc -Onone -o "$TMP/run" "$FOLD" "$TMP/stub.swift" "$TMP/main.swift" 2>&1 | grep -v '^ *$' || true
[[ -x "$TMP/run" ]] || { echo "✗ compile failed — CategoryFold.swift no longer builds Foundation-only"; exit 1; }
"$TMP/run" || exit 1

# --- mutation pass ------------------------------------------------------
# Each mutation is a plausible edit that must be CAUGHT. A check that cannot
# fail proves nothing (the `--self-test` doctrine used by every audit here).
mutate() {
  local label="$1" expr="$2"
  python3 - "$FOLD" "$TMP/mutated.swift" "$expr" <<'PY' || { echo "  ✗ STALE MUTATION: the applier exited non-zero (anchor not found — nothing was tested)"; exit 1; }
import sys
src = open(sys.argv[1]).read()
old, new = sys.argv[3].split("|||")
if old not in src:
    sys.exit(f"✗ mutation anchor not found: {old!r} — this harness is testing stale code")
open(sys.argv[2], "w").write(src.replace(old, new, 1))
PY
  if swiftc -Onone -o "$TMP/mrun" "$TMP/mutated.swift" "$TMP/stub.swift" "$TMP/main.swift" 2>/dev/null \
     && "$TMP/mrun" >/dev/null 2>&1; then
    echo "  ✗ mutation SURVIVED: $label"
    return 1
  fi
  echo "  ✓ mutation caught: $label"
}

echo "category-fold-selftest: mutation pass…"
mfail=0
mutate "fold appends to the tail instead of the member's slot" \
  'if !placed { folded.append(category); placed = true }|||continue' || mfail=1
mutate "fold inserts the category once per member instead of once" \
  'if !placed { folded.append(category); placed = true }|||folded.append(category)' || mfail=1
mutate "a floor creeps back into fold — the ruling this file exists to enforce" \
  'guard !members.isEmpty else { return ordered }|||let present = ordered.filter { members.contains($0) }; guard present.count >= 2 else { return ordered }' || mfail=1
mutate "fold tests the raw member set instead of resolving each label's own category (THE SHIPPED BUG)" \
  'guard BridgeCatalog.category(forSource: label) == category
            else { folded.append(label); continue }|||guard members.contains(label) else { folded.append(label); continue }' || mfail=1
mutate "foldAll stops after the first category instead of walking all of them" \
  'for category in BridgeCatalog.categories {
            chips = fold(chips, category: category.name, members: memberSetCache[category.name] ?? [])
        }
        return chips|||if let first = BridgeCatalog.categories.first {
            chips = fold(chips, category: first.name, members: memberSetCache[first.name] ?? [])
        }
        return chips' || mfail=1
mutate "chipLabel returns the raw source while folded" \
  'else { return source }
        return category|||else { return source }
        return source' || mfail=1
mutate "members reads only the first group instead of every group the category names" \
  '.filter { category.groups.contains($0.group) }|||.filter { $0.group == category.name }' || mfail=1
# Deterministically wrong, NOT `Array(filtered)` (amended 2026-08-28).
# `present` is a Set, so `Array` of it is in hash order — which matched the
# fixture's expected order often enough that this mutation SURVIVED at random
# and reddened a Mac run (the cache-free loop) while iOS held a cached green.
# Reverse-alphabetical is a real order and never the catalog's. Third instance
# of this trap in one day — see wallet-permissions.
mutate "scopes follows the caller's order instead of catalog order" \
  'return filtered.sorted {
            let ra = rank($0), rb = rank($1)
            return ra != rb ? ra < rb : $0 < $1
        }|||return filtered.sorted(by: >)' || mfail=1
mutate "scopes tests the raw member set instead of resolving each present source's own category (THE SHIPPED BUG, a third place)" \
  'BridgeCatalog.category(forSource: $0) == category|||order.contains($0)' || mfail=1
mutate "landing ignores whether the remembered venue is still present" \
  'present.contains(last) { return last }|||!last.isEmpty { return last }' || mfail=1
mutate "the Wallet anchor is gone — the chip reopens on whichever rider you last visited (prd §354)" \
  'if let anchor = anchors[category], present.contains(anchor) { return anchor }
        if let last|||if let last' || mfail=1
mutate "the anchor ignores whether its member is present — a room with no door" \
  'anchors[category], present.contains(anchor) { return anchor }|||anchors[category] { return anchor }' || mfail=1
mutate "remember accepts a source that belongs to no category" \
  'guard let category = BridgeCatalog.category(forSource: source) else { return }|||let category = BridgeCatalog.category(forSource: source) ?? "Life"' || mfail=1

[[ $mfail -eq 0 ]] || { echo "category-fold-selftest: a mutation SURVIVED — a check above proves nothing"; exit 1; }
echo "category-fold-selftest: OK — fold order, resolution, composability and switcher order all pinned."
