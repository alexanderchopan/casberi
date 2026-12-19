#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# A source's row looks like its app (prd §1645), compiled AS SHIPPED.
#
# `Model/FeedLook.swift` is Foundation-only, so this compiles it whole — no
# stubs, no copied logic — and asks it what each source's row wears. Every
# failure it catches renders as an ordinary-looking Feed:
#
#   • a Stripe payment whose figure moved into its title behind a verdict
#   • a status word said twice, in the title and at the edge
#   • a build drawn as a review
#   • an ENS name counting down after it lapsed
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/FeedLook.swift"
SEAM="Casberi/Casberi/Model/TitleSeam.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cat > "$work/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { print("  ✗ \(what)"); failures += 1 }
}
typealias F = FeedLook.Facts

// Work verdicts, and money keeps its column.
let alarm = FeedLook.Status(word: "Firing", tone: .failed)
check(FeedLook.of(F(source: "Polar", title: "prod-api-5xx", workOutcome: alarm))
      == .status(title: "prod-api-5xx", alarm), "a row says it is firing")
let resolved = FeedLook.Status(word: "Resolved", tone: .landed)
check(FeedLook.of(F(source: "Polar",
                    title: "Resolved after 22 minutes · quillmark-sync · Queue depth", workOutcome: resolved))
      == .status(title: "quillmark-sync · Queue depth", resolved), "the status word is not said twice")
check(FeedLook.of(F(source: "Polar", title: "Resolved", workOutcome: resolved))
      == .status(title: "Resolved", resolved), "a title that is only its status keeps it")
check(FeedLook.of(F(source: "Polar", title: "Resolvedness · 1.0", workOutcome: resolved))
      == .status(title: "Resolvedness · 1.0", resolved), "a word that only starts with it stays")
check(FeedLook.of(F(source: "Stripe", title: "Ada Lovelace · $49.00",
                    workOutcome: .init(word: "Paid", tone: .landed), hasPrice: true)) == .plain,
      "a payment keeps its money column")

// Reviews: the stars the title carries, out of five.
check(FeedLook.of(F(source: "App Store Connect", title: "Keeps up — ★★★★☆ · Quillmark",
                    tags: ["Review"], authorHandle: "mara_k"))
      == .review(title: "Keeps up", by: "mara_k", stars: 4), "a review is its stars")
check(FeedLook.of(F(source: "App Store Connect", title: "Build 286 — Ready to test", tags: ["Build"]))
      == .plain, "a build is no review")

// Figures at the edge.
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
check(FeedLook.of(F(source: "ENS", title: "quill.eth expires Dec 3", tags: ["Expiring"],
                    authorHandle: "quill.eth", dueAt: t0 + 23 * 86_400 + 60, now: t0))
      == .figure(title: "quill.eth", figure: "23 days", style: .attention), "an expiring name counts down")
check(FeedLook.of(F(source: "ENS", title: "quill.eth expired", authorHandle: "quill.eth",
                    dueAt: t0 - 60, now: t0)) == .plain, "a lapsed name keeps the title that says so")

if failures > 0 { print("feed-look-selftest: \(failures) failed"); exit(1) }
print("feed-look-selftest: OK")
SWIFT

swiftc -O -o "$work/run" "$SRC" "$SEAM" "$work/main.swift" 2>"$work/err" || { cat "$work/err"; exit 1; }
"$work/run"

# A guard must be able to fail: move the money and the run must catch it.
sed 's/if !f.hasPrice, let outcome/if let outcome/' "$SRC" > "$work/mut.swift"
if grep -q 'if !f.hasPrice' "$work/mut.swift"; then print "✗ mutation did not apply"; exit 1; fi
swiftc -O -o "$work/mut" "$work/mut.swift" "$SEAM" "$work/main.swift" 2>/dev/null || { print "✗ mutant did not compile"; exit 1; }
if "$work/mut" >/dev/null; then print "✗ mutation survived: a payment's money column lost"; exit 1; fi
print "  ✓ mutation caught: a payment's figure moved behind a verdict"

# And a lapsed name that still counts down.
sed 's/let due = f.dueAt, due > f.now,/let due = f.dueAt,/' "$SRC" > "$work/mut2.swift"
if grep -q 'due > f.now' "$work/mut2.swift"; then print "✗ mutation 2 did not apply"; exit 1; fi
swiftc -O -o "$work/mut2" "$work/mut2.swift" "$SEAM" "$work/main.swift" 2>/dev/null || { print "✗ mutant 2 did not compile"; exit 1; }
if "$work/mut2" >/dev/null; then print "✗ mutation survived: a lapsed name counting down"; exit 1; fi
print "  ✓ mutation caught: a lapsed name counting down"
