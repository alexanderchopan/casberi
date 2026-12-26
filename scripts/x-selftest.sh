#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi link-words and ask-filters self-test — the SHIPPED pure logic behind
# (the file keeps the name it had while X had a room here; the room, the person
# room and the importers left with money-only, 2026-12-19):
#
#   OEmbed.blockquoteText / handle — the words and author out of an embed
#   Retriever.sourceFilter / facetFilter, DateQuery — the ask's filters
#
# The files are far too entangled to compile as shipped (SwiftData models, a
# ModelContext, SpotlightIndex), so the pure functions are EXTRACTED from the
# shipped source by name — never copied into this file — so the harness cannot
# pass against logic the app doesn't run. The only transformation is stripping
# `private `. If an extraction stops matching, the compile fails loudly rather
# than asserting nothing.
#
# Pure, local, deterministic — no network, no simulator. Exit non-zero on
# failure.
set -euo pipefail
cd "$(dirname "$0")/.."

OEMBED="Casberi/Casberi/Model/OEmbed.swift"
SUPPORT="Casberi/Casberi/Model/IngestSupport.swift"
for f in "$OEMBED" "$SUPPORT"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

# --- drift guards -----------------------------------------------------------
# Each of these is a wiring fact the extracted functions can't prove on their
# own: a perfect `blockquoteText` is worthless if `parse` stops calling it.
grep -q '"https://publish.x.com/oembed' "$OEMBED" \
  || { echo "✗ OEmbed no longer carries the X endpoint"; exit 1; }
grep -q '"x.com", "twitter.com"' "$OEMBED" \
  || { echo "✗ OEmbed's X row no longer covers both hosts"; exit 1; }
grep -q 'text("title") ?? blockquoteText' "$OEMBED" \
  || { echo "✗ parse no longer falls back to the embed's blockquote"; exit 1; }
RETRIEVER="Casberi/Casberi/Model/Retriever.swift"
grep -q 'Self.sourceFilter(in: query)' "$RETRIEVER" \
  || { echo "✗ rank no longer resolves a source from the query"; exit 1; }
grep -q 'thing.source != sourceMatch.source' "$RETRIEVER" \
  || { echo "✗ the resolved source is no longer used as a filter"; exit 1; }
grep -q 'sources: \[String\] = BridgeCatalog.offers.map(\\.name)' "$RETRIEVER" \
  || { echo "✗ the source vocabulary is no longer the catalog (a corpus-derived one can't name an archive outside the fetch window)"; exit 1; }
grep -q 'sourceMatch != nil || facetMatch != nil' "$RETRIEVER" \
  || { echo "✗ a BARE source or facet ask no longer lists that set"; exit 1; }
grep -q '!thing.tags.contains(facetMatch.tag)' "$RETRIEVER" \
  || { echo "✗ a named facet is no longer used as a filter"; exit 1; }

TMP=$(mktemp -d /tmp/x-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

# --- extract the shipped functions -----------------------------------------
python3 - "$OEMBED" "$SUPPORT" "$TMP/extracted.swift" <<'PY'
import re, sys
oembed, support, out = sys.argv[1:4]

def grab(path, signature):
    """The whole function whose declaration line contains `signature`,
    brace-matched from the shipped source. Never a copy."""
    src = open(path).read()
    i = src.find(signature)
    if i < 0:
        sys.exit(f"✗ extraction failed: {signature!r} not found in {path}")
    start = src.rfind("\n", 0, i) + 1
    j = src.index("{", i)
    depth, k = 0, j
    while k < len(src):
        if src[k] == "{": depth += 1
        elif src[k] == "}":
            depth -= 1
            if depth == 0: break
        k += 1
    return src[start:k+1].replace("private ", "")

def grabvar(path, signature):
    """A computed/lazy `static let` initialised with a closure."""
    src = open(path).read()
    i = src.find(signature)
    if i < 0:
        sys.exit(f"✗ extraction failed: {signature!r} not found in {path}")
    start = src.rfind("\n", 0, i) + 1
    j = src.index("{", i)
    depth, k = 0, j
    while k < len(src):
        if src[k] == "{": depth += 1
        elif src[k] == "}":
            depth -= 1
            if depth == 0: break
        k += 1
    end = src.index("\n", k)
    return src[start:end].replace("private ", "")

retriever = "Casberi/Casberi/Model/Retriever.swift"

def grabline(path, signature):
    """A one-line `static let X = <literal>`. NOT `grabvar`, which brace-matches
    from the next `{` it sees — for a declaration with no closure that is the
    next FUNCTION's body, and it swallows it whole (which shows up as an
    invalid-redeclaration error, not as a missing constant)."""
    src = open(path).read()
    i = src.find(signature)
    if i < 0:
        sys.exit(f"✗ extraction failed: {signature!r} not found in {path}")
    start = src.rfind("\n", 0, i) + 1
    return src[start:src.index("\n", i)].replace("private ", "")

def wholefile(path):
    """A file that is Foundation-only by construction, compiled AS SHIPPED
    rather than by extraction — the strongest form this harness has."""
    src = open(path).read()
    return "\n".join(l for l in src.splitlines() if not l.startswith("import "))

pieces = [
    "import Foundation\n",
    "enum IngestSupport {",
    grab(support, "static func decodeHTMLEntities"),
    grab(support, "static func titleLine"),
    "}\n",
    "enum OEmbed {",
    grab(oembed, "static func blockquoteText"),
    grab(oembed, "static func handle(inAuthorURL"),
    "}\n",
    # `sourceFilter`'s default argument names the catalog, which drags in the
    # whole app. Stubbed to an empty list — every assertion below passes its
    # sources explicitly, and a drift guard above asserts the real default is
    # still `BridgeCatalog.offers`, which is the part a stub can't prove.
    "enum BridgeCatalog { struct Offer { let name: String }",
    "  static let offers: [Offer] = [] }\n",
    "enum Retriever {",
    grab(retriever, "static func sourceFilter"),
    # `facetFilter`'s vocabulary moved out of its body on 2026-08-14 so the
    # themes treemap could DERIVE its exclusion from it rather than keep a
    # second copy (`HomeComposition.mechanicalTags`). The table has to come
    # across with the function or nothing here compiles — and `facetTags` comes
    # with it, since it is the half the map actually reads.
    grabvar(retriever, "static let facetTable"),
    grabline(retriever, "static let facetTags"),
    grab(retriever, "static func facetFilter"),
    "}\n",
    # DateQuery is Foundation-only, so it compiles exactly as it ships.
    wholefile("Casberi/Casberi/Model/DateQuery.swift"),
]
open(out, "w").write("\n".join(pieces))
PY

# --- the driver -------------------------------------------------------------
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool) {
    if ok { print("  ✓ \(label)") } else { print("  ✗ \(label)"); failures += 1 }
}
func iso(_ d: Date?) -> String {
    guard let d else { return "nil" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(secondsFromGMT: 0)
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: d)
}

print("blockquoteText — the words out of an X embed")
// The exact payload publish.x.com returned for x.com/jack/status/20 (measured
// 2026-08-02), reproduced byte for byte.
let jack = "<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">just setting up my twttr</p>&mdash; jack (@jack) <a href=\"https://x.com/jack/status/20?ref_src=twsrc%5Etfw\">March 21, 2006</a></blockquote>\n\n"
check("lifts the post's own words", OEmbed.blockquoteText(jack) == "just setting up my twttr")

// The @XDevelopers payload — <br><br> paragraphing and a trailing t.co anchor.
let devs = "<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">API Posting will increase to $0.015 per post from $0.01.<br><br>More details: <a href=\"https://t.co/vdqTnQxJil\">https://t.co/vdqTnQxJil</a></p>&mdash; Developers (@XDevelopers) <a href=\"https://x.com/XDevelopers/status/2044919377544261979\">April 16, 2026</a></blockquote>"
let devText = OEmbed.blockquoteText(devs)
check("<br> becomes a space, not a join",
      devText == "API Posting will increase to $0.015 per post from $0.01. More details: https://t.co/vdqTnQxJil")
check("the attribution line is left out",
      !(devText ?? "").contains("XDevelopers") && !(devText ?? "").contains("April 16"))

// ORDER: entities are decoded AFTER tags are stripped. If that flips, an
// escaped tag somebody actually typed becomes a real tag and gets eaten.
let escaped = "<blockquote><p>use &lt;b&gt;bold&lt;/b&gt; sparingly &amp; well</p></blockquote>"
check("an escaped tag survives as text",
      OEmbed.blockquoteText(escaped) == "use <b>bold</b> sparingly & well")

check("no <p> at all (an iframe embed) → nil", OEmbed.blockquoteText("<iframe src=\"x\"></iframe>") == nil)
check("an empty <p> → nil", OEmbed.blockquoteText("<blockquote><p></p></blockquote>") == nil)
check("nil in → nil out", OEmbed.blockquoteText(nil) == nil)
check("a page-sized payload is refused",
      OEmbed.blockquoteText("<p>" + String(repeating: "a", count: 70_000) + "</p>") == nil)

// --- 2026-08-05: the searchability pass ------------------------------------

print("sourceFilter — a source name is a filter, not a search term")
let vocab = ["X", "Instagram", "Apple Wallet", "Apple Journal", "Files", "Day One"]
func named(_ q: String) -> String? { Retriever.sourceFilter(in: q, sources: vocab)?.source }
// The reported failure, exactly as typed.
check("\"can you search my X stuff\" names X", named("can you search my X stuff") == "X")
check("a lone source name resolves", named("X") == "X")
check("case doesn't matter", named("what's in my instagram?") == "Instagram")
check("a source with real terms still resolves",
      named("what did I post about burnout on X") == "X")
// Word boundaries: the whole reason this isn't `contains`.
check("a substring is NOT a match", named("my profiles page") == nil)
check("a word ending in the name is NOT a match", named("send me the taxfiles") == nil)
check("punctuation is a boundary", named("what's new in X?") == "X")
// Longest-first: two catalog names share a word.
check("the two-word name wins over its own first word",
      named("how's my Apple Wallet looking") == "Apple Wallet")
check("its sibling is not confused for it",
      named("what's in Apple Journal") == "Apple Journal")
check("an unnamed query resolves nothing", named("what did I save about climate") == nil)
check("the matched WORDS are returned so the caller can strip them",
      Retriever.sourceFilter(in: "my apple wallet", sources: vocab)?.words == ["apple", "wallet"])

print("handle(inAuthorURL:) — the author X names only in a link")
func handle(_ u: String?) -> String? { OEmbed.handle(inAuthorURL: u) }
check("X's own shape yields the handle", handle("https://twitter.com/Interior") == "Interior")
check("the x.com spelling too", handle("https://x.com/paulg") == "paulg")
check("a leading @ is dropped", handle("https://www.youtube.com/@veritasium") == "veritasium")
check("SoundCloud's shape works", handle("https://soundcloud.com/artist") == "artist")
// Two components is the refusal that matters: a channel id is not a handle,
// and printing one beside a face would be a confident wrong answer.
check("a YouTube channel id is refused", handle("https://www.youtube.com/channel/UCabc123") == nil)
check("a /user/ path is refused", handle("https://www.youtube.com/user/Name") == nil)
check("a bare host names nobody", handle("https://x.com") == nil)
check("nil in, nil out", handle(nil) == nil)
// The value reaches the room's own chrome, so a hostile answer must not.
check("a hostile handle is refused",
      handle("https://x.com/" + String(repeating: "a", count: 40)) == nil)
check("markup in a handle is refused", handle("https://x.com/%3Cscript%3E") == nil)

print("the reply lead — the clamp ruling as a test")
// The bug: `titleLine` cuts at 80 characters, so a TRAILING recipient is what
// the cut eats. A reply of ordinary length lost the one word that made it
// findable, and the room showed no recipient on most of its replies.
let longReply = "I think the thing people keep missing about this is that it was never really about the money at all"
let leads = IngestSupport.titleLine("To @someone · \(longReply)")
let trails = IngestSupport.titleLine("\(longReply) — to @someone")
check("the recipient SURVIVES when it leads", leads.contains("@someone"))
check("the recipient is EATEN when it trails", !trails.contains("@someone"))
check("a plain post is untouched",
      IngestSupport.titleLine("just shipped it") == "just shipped it")

print("DateQuery — a year is a filter (an archive spans fifteen of them)")
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(secondsFromGMT: 0)!
let now2026 = cal.date(from: DateComponents(year: 2026, month: 8, day: 5))!
func range(_ q: String) -> ClosedRange<Date>? {
    DateQuery.match(in: q, now: now2026, calendar: cal)?.range
}
func inRange(_ q: String, _ y: Int, _ m: Int, _ d: Int) -> Bool {
    guard let r = range(q), let date = cal.date(from: DateComponents(year: y, month: m, day: d))
    else { return false }
    return r.contains(date)
}
check("a bare year scopes to that year", inRange("2019", 2019, 6, 1))
check("…and excludes its neighbours", !inRange("2019", 2020, 1, 1) && !inRange("2019", 2018, 12, 31))
check("\"in 2019\" reads the same", inRange("what did I post in 2019", 2019, 3, 3))
check("\"before 2020\" excludes 2020", inRange("before 2020", 2019, 12, 31) && !inRange("before 2020", 2020, 1, 1))
check("\"since 2021\" INCLUDES 2021", inRange("since 2021", 2021, 1, 1))
check("\"after 2015\" EXCLUDES 2015", !inRange("after 2015", 2015, 6, 1) && inRange("after 2015", 2016, 1, 1))
check("a span is inclusive at both ends",
      inRange("between 2015 and 2018", 2015, 1, 1) && inRange("between 2015 and 2018", 2018, 12, 31))
check("…and excludes outside it", !inRange("between 2015 and 2018", 2019, 1, 1))
// The guard that keeps an ordinary number from emptying an answer.
check("a number that isn't a plausible year is not a date", range("top 3000 things") == nil)
check("a three-digit number is not a year", range("all 999 of them") == nil)
check("a digit run inside an id is not a year", range("order 1234567890") == nil)
// Relative phrases still win — they're more specific and came first.
check("\"today\" still beats a stray year", range("what landed today")! .contains(now2026))
check("the year's WORDS are returned for stripping",
      DateQuery.match(in: "in 2019", now: now2026, calendar: cal)?.words.contains("2019") == true)

print("facetFilter — a half of a room, not a subject in it")
check("\"my replies\" names the Reply tag", Retriever.facetFilter(in: "my replies")?.tag == "Reply")
check("singular too", Retriever.facetFilter(in: "every reply I sent")?.tag == "Reply")
check("\"what I liked\" names Liked", Retriever.facetFilter(in: "what i liked on x")?.tag == "Liked")
check("\"my own posts\" names Post", Retriever.facetFilter(in: "just my own posts")?.tag == "Post")
check("\"gone\" is a facet — the read X can't answer",
      Retriever.facetFilter(in: "what's gone")?.tag == "Gone")
check("threads are a facet", Retriever.facetFilter(in: "my threads")?.tag == "Thread")
check("an ordinary subject names no facet",
      Retriever.facetFilter(in: "what did I say about climate") == nil)
check("a word CONTAINING a facet is not one",
      Retriever.facetFilter(in: "postal codes") == nil)

print("")
if failures > 0 { print("x-selftest: ✗ \(failures) assertion(s) failed"); exit(1) }
print("x-selftest: OK — every assertion passed against the shipped source.")
SWIFT

# `-Onone`, not `-O`: 97% of a pure-logic harness's wall time is the optimizer,
# and it buys nothing an assertion can see. NOT a blanket rule — `-O` can change
# a harness's OBSERVABLE behaviour (a trapping one prints NOTHING under `-O`) —
# so this file was proven equivalent run-for-run by
# `scripts/support/harness-opt-probe.sh` before the swap (2026-09-05, 3.6x faster).
# Re-probe before trusting it again after adding mutations.
if ! swiftc -Onone -o "$TMP/x-selftest" "$TMP/extracted.swift" "Casberi/Casberi/Model/TitleSeam.swift" "$TMP/main.swift" 2>"$TMP/build.log"; then
  echo "✗ harness failed to compile against the shipped source"
  grep -E 'error:' "$TMP/build.log" | head -20
  exit 1
fi
"$TMP/x-selftest"
