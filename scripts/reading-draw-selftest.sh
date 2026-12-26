#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi reading-draw self-test — the ONE condition pass 1 changed
# (2026-09-08): the sheet draws the words the app already holds.
#
#   Casberi/Casberi/Screens/ThingContent.swift  — kindSwitch's `.link` arm,
#                                                 resolved by `linkShape`
#   Casberi/Casberi/Screens/ArticleBody.swift   — the body it mounts
#
# THE RULE, in one line: a row that has a body draws it, whatever app it is
# from. `ThingContent.hasBody` reads nothing but `enrichedText`: the app scrapes
# a readable lede off every pasted link (`LinkTitle.enrich`), and once drew it
# for two sources only, because the branch asked about the source instead.
#
# A reversion renders as a perfectly ordinary sheet: put a source test back in
# front of the condition and the words are still in the store, no crash, no
# empty frame. So it is pinned here.
#
# THE GUARDS READ A COMMENT-STRIPPED COPY, so prose naming the rule cannot
# satisfy or trip them.
#
# WHAT THIS CANNOT PROVE, stated rather than implied. `ThingContent` is a
# SwiftUI view and cannot be compiled Foundation-only, so nothing here runs the
# branch — these are drift guards over source text, not assertions over
# behaviour. Whether the drawn lede reads as an article or as a nav scrap is a
# question about `LinkTitle`'s extractor on real pages, which is pass 5's
# measurement and needs the network.
#
# Pure, local, deterministic — no network, no simulator. Exit non-zero on
# failure.
set -euo pipefail
cd "$(dirname "$0")/.."

CONTENT="Casberi/Casberi/Screens/ThingContent.swift"
BODY="Casberi/Casberi/Screens/ArticleBody.swift"
for f in "$CONTENT" "$BODY"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done

TMP=$(mktemp -d /tmp/reading-draw-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

strip_comments() {
  python3 - "$1" <<'PY'
import re, sys
src = open(sys.argv[1]).read()
src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
print("\n".join(l for l in src.splitlines() if not l.strip().startswith("//")))
PY
}

# The `.link` arm's article branch, isolated from the rest of a 2,500-line
# view file. Everything below reads THIS, never the whole file: the sheet has
# other branches that legitimately name a source (`thing.source == "GitHub"`
# twice, immediately above), and a whole-file grep would either miss the
# reversion or fire on those.
#
# Sliced by the condition's own opening rather than by line number, so the
# guard survives an edit anywhere else in the file — and if the slice is not
# found at all, that is a failure, not a silent pass over zero bytes. That is
# the `dead-mutations-print-a-passing-line` shape, and it is why the mutation
# at the end restores the OLD condition rather than deleting the new one: a
# mutation that moves the anchor tests nothing.
branch() {
  python3 - "$1" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().splitlines()
start = indent = None
for i, line in enumerate(lines):
    if re.match(r"^ *\} else if .*hasBody\(", line):
        start, indent = i, len(line) - len(line.lstrip())
        break
if start is None:
    sys.stderr.write("SLICE-MISSING\n"); sys.exit(3)
end = None
for j in range(start + 1, len(lines)):
    if re.match(r"^ {%d}\}" % indent, lines[j]):
        end = j
        break
if end is None:
    sys.stderr.write("SLICE-UNCLOSED\n"); sys.exit(3)
print("\n".join(lines[start:end]))
PY
}

# The `.article` case of the `.link` switch, sliced from its own
# `case .article(` to the next `case` at the same indent.
article_arm() {
  python3 - "$1" <<'PY'
import re, sys
lines = open(sys.argv[1]).read().splitlines()
start = indent = None
for i, line in enumerate(lines):
    if re.match(r"^ *case \.article\(", line):
        start, indent = i, len(line) - len(line.lstrip())
        break
if start is None:
    sys.stderr.write("ARM-MISSING\n"); sys.exit(3)
end = None
for j in range(start + 1, len(lines)):
    if re.match(r"^ {%d}(case |\})" % indent, lines[j]):
        end = j
        break
if end is None:
    sys.stderr.write("ARM-UNCLOSED\n"); sys.exit(3)
print("\n".join(lines[start:end]))
PY
}

strip_comments "$CONTENT" > "$TMP/content.nocomment"
strip_comments "$BODY"    > "$TMP/body.nocomment"

check_tree() {
  local content_nc="$1" body_nc="$2" label="$3"
  local slice
  slice=$(branch "$content_nc") || {
    echo "✗ ${label}: the article branch is gone from ThingContent's .link arm —"
    echo "  no row draws a stored body at all any more"; return 1; }

  # ── 1. THE DRAW IS SOURCE-INDEPENDENT ────────────────────────────────────
  # `thing.source` in this branch can only be a source test.
  if print -r -- "$slice" | grep -q 'thing.source'; then
    echo "✗ ${label}: the article branch tests thing.source — a source list"
    echo "  spelled inline is the same gate wearing different words"
    return 1
  fi

  # ── 2. …AND THE DRAW IS STILL ASKED ──────────────────────────────────────
  # Deleting `hasBody` would satisfy check 1 perfectly and draw nothing.
  if ! print -r -- "$slice" | grep -q 'hasBody(thing)'; then
    echo "✗ ${label}: the article branch no longer asks hasBody — a row that"
    echo "  already holds its words draws a preview card instead"
    return 1
  fi

  # ── 4. THE PICTURE, THE WORDS, THEN THE DOOR (2026-09-12) ──────
  # The reading rooms pass kept the preview card above the body — art, headline, host, one
  # button. A later pass split it: the art stays above the body as a picture only
  # (`artOnly: true`), the headline the sheet has already set is not drawn
  # again, and the door out to the site is ONE ROW AFTER the body. The arm is
  # the `.article` case of the `.link` switch, sliced by its own opening.
  local arm art_at body_at door_at
  arm=$(article_arm "$content_nc") || {
    echo "✗ ${label}: the .link arm's .article case is gone"; return 1; }
  art_at=$(print -r -- "$arm" | grep -n 'LinkPreviewCard(.*artOnly: true' | head -1 | cut -d: -f1)
  body_at=$(print -r -- "$arm" | grep -n 'ArticleBody(thing: thing)' | head -1 | cut -d: -f1)
  door_at=$(print -r -- "$arm" | grep -n 'ArticleDoor(' | head -1 | cut -d: -f1)
  if [[ -z "$art_at" || -z "$body_at" || -z "$door_at" ]]; then
    echo "✗ ${label}: the article arm lost its art, its body or its door"
    return 1
  fi
  if (( art_at >= body_at )); then
    echo "✗ ${label}: the body is drawn ABOVE the art — the article's own"
    echo "  picture is not replaced by its text"
    return 1
  fi
  if (( door_at <= body_at )); then
    echo "✗ ${label}: the door out to the site is drawn ABOVE the body — the"
    echo "  exit comes after the reading, not before it"
    return 1
  fi
  if print -r -- "$arm" | grep 'LinkPreviewCard(' | grep -qv 'artOnly: true'; then
    echo "✗ ${label}: the article arm draws the preview CARD — headline and"
    echo "  host under the art, one row below the sheet's own title"
    return 1
  fi

  # ── 4b. THE LEDE IS DRAWN ONCE ───────────────────────────────────────────
  # A fetched body leads with the page's description, so the sheet's
  # `summaryBlock` under an article was the same paragraph twice. The gate is
  # `readsAsArticle`; the stand-in is `ArticleBody`'s own summary, drawn only
  # when there is no body to draw.
  if ! grep -q 'if !readsAsArticle { summaryBlock }' "$content_nc"; then
    echo "✗ ${label}: summaryBlock is no longer gated on readsAsArticle — an"
    echo "  article draws its lede twice, once inside the body and once under it"
    return 1
  fi
  if grep -qE '^\s*summaryBlock\s*$' "$content_nc"; then
    echo "✗ ${label}: summaryBlock is drawn unconditionally somewhere"
    return 1
  fi
  if ! grep -q 'ThingSummaryText(text: summary)' "$body_nc"; then
    echo "✗ ${label}: ArticleBody dropped the lede's stand-in — a story whose"
    echo "  fetch missed now draws nothing where its summary used to be"
    return 1
  fi

  # ── 5. THE DUPLICATE TEST ────────────────────────────────────────────────
  # Only reachable once the two sets overlap, which is what this pass did. A
  # publisher whose <description> WAS the article, and an OEmbed link whose
  # only retrieval text is its own title, otherwise draw the same paragraph
  # twice, one row apart, at two different sizes.
  if ! grep -q 'body == (thing.summary ?? "").trimmingCharacters' "$body_nc"; then
    echo "✗ ${label}: ArticleBody no longer tests the body against summary —"
    echo "  a row whose publisher summary WAS the scrape shows it twice"
    return 1
  fi
  if ! grep -q 'body == thing.title.trimmingCharacters' "$body_nc"; then
    echo "✗ ${label}: ArticleBody no longer tests the body against the title —"
    echo "  an OEmbed link whose whole enrichedText is its own title draws the"
    echo "  headline again as a paragraph"
    return 1
  fi
  return 0
}

echo "drift guards — the draw condition"
check_tree "$TMP/content.nocomment" "$TMP/body.nocomment" "the shipped tree" \
  || exit 1
echo "  ✓ the draw asks hasBody and names no source list"
echo "  ✓ the art is drawn above the body, the door after it, and never the card"
echo "  ✓ the lede is drawn once — summaryBlock gated, ArticleBody's stand-in kept"
echo "  ✓ the body is tested against summary and title before it is drawn"

# --- mutations --------------------------------------------------------------
# A guard that cannot fire proves nothing, and a guard whose ANCHOR has drifted
# fires on nothing while printing a pass (`dead-mutations-print-a-passing-line`).
# So each mutation asserts it APPLIED before asserting the guard caught it.
echo
echo "mutations (each must be caught)"

WORK="$TMP/work"; mkdir -p "$WORK"
mutate() {
  local name="$1" file="$2" from="$3" to="$4"
  rm -rf "$WORK"; mkdir -p "$WORK"
  cp "$CONTENT" "$WORK/ThingContent.swift"
  cp "$BODY"    "$WORK/ArticleBody.swift"
  local target="$WORK/$file"
  MUT_FROM="$from" MUT_TO="$to" python3 - "$target" <<'PY'
import os, sys
path = sys.argv[1]
src = open(path).read()
frm, to = os.environ["MUT_FROM"], os.environ["MUT_TO"]
if frm not in src:
    sys.stderr.write("ANCHOR-MISSING\n"); sys.exit(2)
open(path, "w").write(src.replace(frm, to, 1))
PY
  if [[ $? -ne 0 ]] || ! grep -qF -- "$to" "$target"; then
    echo "  ✗ $name — the mutation did not apply (the shipped source moved,"
    echo "    so this guard has been testing nothing)"; exit 1
  fi
  strip_comments "$WORK/ThingContent.swift" > "$WORK/content.nocomment"
  strip_comments "$WORK/ArticleBody.swift"  > "$WORK/body.nocomment"
  if check_tree "$WORK/content.nocomment" "$WORK/body.nocomment" "MUTANT" >/dev/null 2>&1; then
    echo "  ✗ $name — the guards still passed, so nothing was testing this"; exit 1
  fi
  echo "  ✓ $name"
}

# 1. THE REVERSION ITSELF: a source test in front of the draw.
mutate "a source test restored in front of the draw" ThingContent.swift \
  '} else if hasBody(thing) {' \
  '} else if thing.source == "Reading", hasBody(thing) {'

# 2. The draw question deleted: passes check 1 and draws no body at all.
mutate "the draw question dropped" ThingContent.swift \
  '} else if hasBody(thing) {' \
  '} else if false {'

# 5. The body hoisted above the art. (The art also stands down when the
# sheet's box already drew the picture — the redundancy sweep, 2026-10-16.)
mutate "the body drawn above the art" ThingContent.swift \
  '                if articleArt, !boxDrawn.picture, let door {
                    LinkPreviewCard(url: door, storedImageURL: thing.previewImageURL, artOnly: true)
                }
                ArticleBody(thing: thing)' \
  '                ArticleBody(thing: thing)
                if articleArt, !boxDrawn.picture, let door {
                    LinkPreviewCard(url: door, storedImageURL: thing.previewImageURL, artOnly: true)
                }'

# 5b. The door hoisted above the body — the exit before the reading.
mutate "the door drawn above the body" ThingContent.swift \
  '                ArticleBody(thing: thing)
                if let door {
                    ArticleDoor(url: door)
                }' \
  '                if let door {
                    ArticleDoor(url: door)
                }
                ArticleBody(thing: thing)'

# 5c. The card back in the article arm — the headline drawn twice again.
mutate "the card's headline back above the article" ThingContent.swift \
  'LinkPreviewCard(url: door, storedImageURL: thing.previewImageURL, artOnly: true)' \
  'LinkPreviewCard(url: door, storedImageURL: thing.previewImageURL)'

# 5d. The summary gate removed — the lede under the piece again.
mutate "the summary drawn under the article again" ThingContent.swift \
  'if !readsAsArticle { summaryBlock }' \
  'summaryBlock'

# 5e. The stand-in dropped — a missed fetch draws nothing where the lede was.
mutate "the lede's stand-in dropped" ArticleBody.swift \
  'ThingSummaryText(text: summary)' \
  'EmptyView()'

# 6. The duplicate test against `summary` removed — the one thing the old
#    condition made unnecessary and this pass made load-bearing.
mutate "the summary duplicate test removed" ArticleBody.swift \
  'let dupe = body == (thing.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)' \
  'let dupe = false || body == (thing.summary2 ?? "").trimmingCharacters(in: .whitespacesAndNewlines)'

# 7. …and against the title.
mutate "the title duplicate test removed" ArticleBody.swift \
  '|| body == thing.title.trimmingCharacters(in: .whitespacesAndNewlines)' \
  '|| body == thing.titleX.trimmingCharacters(in: .whitespacesAndNewlines)'

# 9. Listen stands only over something to listen to: the row sits
#    behind the forty-word test, on the line before it. Any body, however
#    short, used to draw it (a payment request's two lines offered to be read).
awk '/if ArticleSpeech.worthListening\(body\) \{/{g=NR} /ArticleListenButton\(id: thing.id.uuidString, text: body\)/{b=NR} END{exit !(g && b && b==g+1)}' "$BODY" \
  && grep -q 'static let leastWords = 40' "$BODY" && grep -q 'return words >= leastWords' "$BODY" \
  || { echo "✗ Listen is drawn over any body again, however short"; exit 1; }

echo
echo "✓ reading-draw self-test: guards and mutations all passed"
