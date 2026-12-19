#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi link-words and ask-filters self-test — the SHIPPED pure logic behind
# (the file keeps the name it had while X had a room here; the room, the person
# room and the importers left with money-only, 2026-12-19):
#
#   OEmbed.blockquoteText / handle — the words and author out of an embed
#   Retriever.sourceFilter / facetFilter, DateQuery — the ask's filters
#   ScreenshotTopics — which words the topic reader may read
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
# own: a perfect `blockquoteText` is worthless if `parse` stops calling it, and
# a perfect `snowflakeDate` is worthless if likes stop being dated by it.
grep -q '"https://publish.x.com/oembed' "$OEMBED" \
  || { echo "✗ OEmbed no longer carries the X endpoint"; exit 1; }
grep -q '"x.com", "twitter.com"' "$OEMBED" \
  || { echo "✗ OEmbed's X row no longer covers both hosts"; exit 1; }
grep -q 'text("title") ?? blockquoteText' "$OEMBED" \
  || { echo "✗ parse no longer falls back to the embed's blockquote"; exit 1; }
RETRIEVER="Casberi/Casberi/Model/Retriever.swift"
COMPOSERS="Casberi/Casberi/Model/KeptAskComposers.swift"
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
grep -q 'Corpus.bulkImportSources.contains(source)' "$COMPOSERS" \
  || { echo "✗ contextRecap no longer routes an imported room past the week window"; exit 1; }
grep -q 'scoped.predicate = #Predicate { \$0.source == source }' Casberi/Casberi/Shell/RootShell.swift \
  || { echo "✗ an ask naming a source is no longer fetched scoped to it"; exit 1; }
# The room's own registries. X was in NONE of these until 2026-08-05, so the
# room led with nothing at all — and `healTopics(source: "X")` had been called
# by the import screen the whole time against a switch that answered nil.
TOPICS="Casberi/Casberi/Model/ScreenshotTopics.swift"
grep -q 'topics.restamp.\\(source).\\(Int(termsEpoch.timeIntervalSince1970))' "$TOPICS" \
  || { echo "✗ the restamp flag no longer carries the epoch — a rules change can never re-arm the repair"; exit 1; }
grep -q 'topicsAt ?? Date.distantPast) < termsEpoch' "$TOPICS" \
  || { echo "✗ restamp no longer selects rows read under the old rules"; exit 1; }
# The noun read itself, at its call site: `subjects` is what makes a writing
# room's map non-empty (proper nouns alone yielded a term for 2 rows in 12),
# and it must stay OFF for a screenshot corpus, where the domain is the answer.
grep -q 'if !includeDomains {' "$TOPICS" \
  || { echo "✗ the noun read is no longer forked on the writing/pixels split"; exit 1; }
# THE GRID IS GONE AND MUST STAY GONE (prd §817, user: "i don't ever want to
# see this. it should just show most recent notification"). This guard is the
# inverse of the one it replaces: "Your X year" was a WHEN card over a room
# that is mostly the live notifications door, so one column of recent weeks lit
# a year of black. A label here is all it takes to bring it back — the registry
# can never decline the slot the way the derived heads do — and what it would
# cover is the newest notice. The room's On This Day rode inside that card and
# went with it, deliberately.
[ -e Casberi/Casberi/Model/FeedHeatmap.swift ] \
  && { echo "✗ the year-heatmap registry is back (prd §817, §832) — the room leads with a year grid instead of the newest notification"; exit 1; }
grep -q 'includeDomains: spec.includeDomains' "$TOPICS" \
  || { echo "✗ the sweep no longer passes the writing/pixels fork — every room reads domains again"; exit 1; }
grep -q 'private static func restamp' "$TOPICS" \
  || { echo "✗ no re-read for rows stamped under the old term rules — an existing room keeps its old map forever"; exit 1; }
# Removal is scoped to imports, never a live bridge.
grep -q 'Corpus.bulkImportSources.contains(source) else { return 0 }' Casberi/Casberi/Model/ImportRemoval.swift \
  || { echo "✗ per-source removal is no longer scoped to imports — a live bridge's rows are not a decision to undo"; exit 1; }

TMP=$(mktemp -d /tmp/x-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

# --- extract the shipped functions -----------------------------------------
python3 - "$OEMBED" "$SUPPORT" "$TMP/extracted.swift" "$TOPICS" <<'PY'
import re, sys
oembed, support, out, topics = sys.argv[1:5]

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

def grabbracket(path, signature):
    """A multi-line `static let X: Set<String> = [ … ]`. Neither `grabvar` (it
    brace-matches from the next `{`, which for a bracket literal is the
    following FUNCTION's body) nor `grabline` (which stops at the first
    newline and hands the compiler an unterminated array) can read one."""
    src = open(path).read()
    i = src.find(signature)
    if i < 0:
        sys.exit(f"✗ extraction failed: {signature!r} not found in {path}")
    start = src.rfind("\n", 0, i) + 1
    j = src.index("[", i)
    depth, k = 0, j
    while k < len(src):
        if src[k] == "[": depth += 1
        elif src[k] == "]":
            depth -= 1
            if depth == 0: break
        k += 1
    return src[start:k+1].replace("private ", "")

def wholefile(path):
    """A file that is Foundation-only by construction, compiled AS SHIPPED
    rather than by extraction — the strongest form this harness has."""
    src = open(path).read()
    return "\n".join(l for l in src.splitlines() if not l.startswith("import "))

pieces = [
    "import Foundation",
    # `subjects(in:)` reads part of speech, so the topics half of this harness
    # links NaturalLanguage now. Everything else here stays Foundation-only.
    "import NaturalLanguage\n",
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
    # The treemap's reading surface for a room of WRITING (2026-08-06). Both
    # are Foundation-only — `terms(in:)` itself needs NLTagger and a model
    # whose output is nobody's contract, so what is asserted here is the part
    # that has a right answer: which spans reach the tagger at all. That is
    # exactly where the `t.co` cell came from.
    "enum ScreenshotTopics {",
    grabline(topics, "static let domainPattern"),
    grab(topics, "static func hashtags"),
    grab(topics, "static func prose"),
    # `subjects(in:)` DOES need NLTagger, unlike everything above it, and it is
    # extracted anyway (2026-08-06) because it is now what the writing map is
    # made of. What is asserted about it is only ever a contract of OUR code —
    # a generic noun never survives, a returned label is always a trim of a
    # word the person really typed — never a claim about which words Apple's
    # tagger happens to pick, which is nobody's contract and would rot.
    grab(topics, "static func terms"),
    grab(topics, "static func domains"),
    grab(topics, "static func subjects"),
    grab(topics, "static func normalize"),
    grabbracket(topics, "static let stop:"),
    grabbracket(topics, "static let genericNouns:"),
    "}\n",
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

print("the reply lead — §303's clamp ruling as a test")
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

print("prose / hashtags — what the topic map is allowed to read (2026-08-06)")
// THE BUG, as a test. A post with a picture keeps the picture's own shortlink,
// and `t.co` cleared every guard the term reader had: four characters, three
// letters, no stoplist entry, and it recurs across thousands of rows.
let withMedia = "shipping the new room today https://t.co/aB3xY9"
check("a media shortlink never reaches the tagger",
      !ScreenshotTopics.prose(of: withMedia).lowercased().contains("t.co"))
check("…and the sentence around it survives",
      ScreenshotTopics.prose(of: withMedia).contains("shipping the new room today"))
// A quote-tweet's expansion is a real URL and just as wrong a topic: nobody
// posts ABOUT twitter.com.
check("a quote-tweet expansion is stripped",
      !ScreenshotTopics.prose(of: "this is exactly right https://twitter.com/a/status/1")
          .contains("twitter"))
// A bare host with no scheme — what an expanded link often looks like after
// `clean`, and what the `\S*` tail on `domainPattern` exists for.
let bareHost = ScreenshotTopics.prose(of: "read this github.com/apple/swift/pull/1 tonight")
check("a bare host goes, and its path goes with it",
      !bareHost.contains("github") && !bareHost.contains("apple"))
check("…and the words on either side stay",
      bareHost.contains("read this") && bareHost.contains("tonight"))
// The reply prefix. `full_text` opens with the handles a reply answers, and
// NLTagger reads those as PEOPLE — which turned a room of replies into a map
// of the people replied TO, filed under "What you post about".
let reply = "@jack @dhh the tradeoff is latency, not throughput"
check("a reply's addressing prefix never reaches the tagger",
      !ScreenshotTopics.prose(of: reply).contains("jack")
          && !ScreenshotTopics.prose(of: reply).contains("dhh"))
check("…and its actual argument does",
      ScreenshotTopics.prose(of: reply).contains("latency"))
// A post that is nothing but a link has nothing to say. Empty, not a hostname.
check("a link-only post reads as no words at all",
      ScreenshotTopics.prose(of: "https://t.co/aB3xY9").isEmpty)
check("an ordinary sentence is untouched",
      ScreenshotTopics.prose(of: "Portland in October is underrated")
          == "Portland in October is underrated")

// Hashtags — the one place somebody states their own topic outright, and the
// signal that replaces the domains this room no longer counts.
check("a hashtag is a topic", ScreenshotTopics.hashtags(in: "counting down to #WWDC") == ["WWDC"])
check("the mark is dropped so it merges with a plain mention",
      ScreenshotTopics.hashtags(in: "#Swift and Swift are one subject") == ["Swift"])
check("two spellings are one topic",
      ScreenshotTopics.hashtags(in: "#swift then #Swift").count == 1)
// Three letters, matching `normalize` — else "#AI" and "#UK" become cells that
// say nothing and outrank real ones by sheer frequency.
check("a two-letter tag is not a topic", ScreenshotTopics.hashtags(in: "shipping #ai today").isEmpty)
// A URL fragment is not a hashtag, which is why the match refuses a word
// character before the mark.
check("a URL fragment is not a hashtag",
      ScreenshotTopics.hashtags(in: "see example.com/guide#installing").isEmpty)

print("subjects — the words a writing room is actually about (2026-08-06)")
// WHY THIS EXISTS. Stripping domains fixed the `t.co` cell and left the
// tagger reading for PROPER nouns alone, which over ordinary sentences names
// almost nothing: a sample of tech posts yielded a term for 2 rows in 12, and
// `FeedInsight.topicMap` needs six carrying rows before it draws at all. A
// wrong map became no map. This is the read that makes the room say something.
let ordinary = "the retrieval layer rewrite paid off, search is instant now"
check("an ordinary sentence with no proper noun still has subjects",
      !ScreenshotTopics.subjects(in: ordinary).isEmpty)
check("…and the whole term reader returns them for a writing corpus",
      !ScreenshotTopics.terms(in: ordinary, includeDomains: false).isEmpty)
// The pixels fork must be BYTE-IDENTICAL to what it was — Photos and Files
// are not broken and this change must not reach them.
check("a screenshot's read is unchanged: domains, and no nouns",
      ScreenshotTopics.terms(in: "Order confirmed amazon.com delivery", includeDomains: true)
          == ["amazon.com"])
// THE HONESTY RULE, as a test, and the one assertion that is a contract of our
// code rather than of Apple's tagger: every label is a trim of a word the
// person really typed. The lemma is taken only when it is a PREFIX of the
// surface form, so "systems" may become "system" and "people" can never
// become "person".
// "analyses" is deliberate: its lemma is "analysis", which is NOT a prefix of
// it, so this sentence is the one that can tell a guarded fold from an
// unguarded one. A regular plural passes either way and proves nothing.
let sentence = "the analyses of design systems were mostly wrong"
let words = sentence.lowercased().split { !$0.isLetter }.map(String.init)
check("every subject is a prefix of a word that was actually written",
      ScreenshotTopics.subjects(in: sentence).allSatisfy { term in
          words.contains { $0.hasPrefix(term.lowercased()) } })
// Generic nouns are the whole reason a noun read is safe: a term wins a cell
// by RECURRING, and "thing" recurs in everything. Unfiltered, a map of
// somebody's writing is a map of English.
check("the nouns English builds sentences out of are not subjects",
      ScreenshotTopics.subjects(in: "the thing about the way people take time").isEmpty)
check("…and they are gone from the full reader too",
      ScreenshotTopics.terms(in: "someone said something about that thing",
                             includeDomains: false).isEmpty)
// A cell needs to RECUR, so a plural and its singular have to land together or
// each looks too small to draw.
// In a SENTENCE, not bare: a lone word carries no part of speech for the
// tagger to read, so `subjects(in: "dashboards")` is legitimately empty and an
// assertion built that way tests the tagger's context window, not our fold.
let folded = ScreenshotTopics.subjects(in: "the dashboards are slow")
check("an inflected noun folds to the form its singular shares",
      folded == ["dashboard"])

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
