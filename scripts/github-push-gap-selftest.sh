#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi GitHub push-gap self-test (2026-12-08) — the pushes GitHub's events
# feed has not listed yet, read off your own repos' commits:
#
#   Casberi/Casberi/Model/GitHubPushGap.swift (compiled WHOLE, with
#   GitHubEventShape.swift for its one body ceiling)
#
# Measured: the feed ran 14 hours behind on pushes while listing a pull
# request two minutes old, out of time order. Every failure here renders as a
# quiet room: a gap never read, a push landed twice (once as its commits, once
# when the feed catches up), or a read that walks back past what the feed
# vouches for and doubles rows already stored.
#
# WHAT IT DOES NOT PROVE: it never reaches GitHub, so nothing about the live
# shape, and it draws nothing.
#
# Pure, local, deterministic. Exit non-zero on failure.
set -euo pipefail
cd "$(dirname "$0")/.."

GAP="Casberi/Casberi/Model/GitHubPushGap.swift"
SHAPE="Casberi/Casberi/Model/GitHubEventShape.swift"
# GitHubEventShape names TitleSeam (its title's one seam), so it compiles with it,
# as github-event-selftest.sh compiles them.
SEAM="Casberi/Casberi/Model/TitleSeam.swift"
FEEDS="Casberi/Casberi/Model/GitHubFeeds.swift"
for f in "$GAP" "$SHAPE" "$FEEDS"; do
  [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }
done
code() { local t; t=$(grep -vE '^[[:space:]]*(//|///)' "$1"); printf '%s\n' "$t"; }

# Drift guards: the feed builder reads the plan, skips a push already landed,
# and remembers what it landed.
code "$FEEDS" | grep -q 'things += await pushGap(events: events, token: token)' \
  || { echo "✗ contributions no longer reads the push gap"; exit 1; }
code "$FEEDS" | grep -q 'gapHeads.contains(push.sha)' \
  || { echo "✗ a push already landed as its commits lands again"; exit 1; }
code "$FEEDS" | grep -q 'DefaultsWrite.set(data, forKey: gapHeadsKey)' \
  || { echo "✗ the landed commits are not remembered"; exit 1; }
echo "github-push-gap-selftest: drift guards ✓"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("  ✓ \(what)") } else { print("  ✗ \(what)"); failures += 1 }
}
let now = GitHubPushGap.date("2026-12-08T05:00:00Z")!
func ev(_ type: String, _ repo: String, _ at: String, head: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [:]
    if let head { payload["head"] = head }
    return ["type": type, "repo": ["name": repo], "created_at": at, "payload": payload]
}
func repo(_ name: String, pushed: String) -> [String: Any] { ["full_name": name, "pushed_at": pushed] }
func commit(_ sha: String, _ message: String, _ at: String) -> [String: Any] {
    ["sha": sha, "html_url": "https://github.com/a/b/commit/\(sha)",
     "commit": ["message": message, "committer": ["date": at], "author": ["date": at]]]
}

// ── The plan ─────────────────────────────────────────────────────────────
// The measured shape: out of order, a fresh PR, the newest push 14h old.
let events = [
    ev("PullRequestEvent", "a/b", "2026-12-08T04:50:17Z"),
    ev("PushEvent", "a/b", "2026-12-05T05:33:26Z", head: "old"),
    ev("PushEvent", "a/b", "2026-12-07T14:58:40Z", head: "h1"),
    ev("PushEvent", "a/b", "2026-12-07T14:49:54Z", head: "h0"),
]
let plan = GitHubPushGap.plan(events: events, repos: [repo("a/b", pushed: "2026-12-08T04:28:04Z")], now: now)
check(plan.count == 1 && plan.first?.repo == "a/b", "a repo pushed since its newest listed push is read")
check(plan.first?.since == GitHubPushGap.date("2026-12-07T14:58:40Z"), "from the newest push, found by date, not order")
check(GitHubPushGap.plan(events: events, repos: [repo("a/b", pushed: "2026-12-07T14:58:39Z")], now: now).isEmpty,
      "a repo the feed is current on costs nothing")
check(GitHubPushGap.plan(events: events, repos: [repo("A/B", pushed: "2026-12-08T04:28:04Z")], now: now).first?.since
      == GitHubPushGap.date("2026-12-07T14:58:40Z"), "repo names match in any case")
let unlisted = GitHubPushGap.plan(events: events, repos: [repo("a/c", pushed: "2026-12-08T03:00:00Z")], now: now)
check(unlisted.first?.since == now.addingTimeInterval(-GitHubPushGap.window),
      "a repo with no listed push reads from the feed's oldest entry, floored at the window")
let short = [ev("PushEvent", "a/b", "2026-12-07T20:00:00Z", head: "x")]
check(GitHubPushGap.plan(events: short, repos: [repo("a/c", pushed: "2026-12-08T03:00:00Z")], now: now).first?.since
      == GitHubPushGap.date("2026-12-07T20:00:00Z"), "never further back than the feed vouches for")
check(GitHubPushGap.plan(events: events, repos: [repo("a/d", pushed: "2026-12-01T00:00:00Z")], now: now).isEmpty,
      "a repo quiet past the window is not read")
let many = (0..<6).map { repo("a/r\($0)", pushed: "2026-12-08T04:0\($0):00Z") }
check(GitHubPushGap.plan(events: events, repos: many, now: now).count == GitHubPushGap.repoCap, "at most the cap a refresh")

// ── The commits ──────────────────────────────────────────────────────────
let since = GitHubPushGap.date("2026-12-07T14:58:40Z")!
let page: [[String: Any]] = [
    commit("c2", "Record build 1141", "2026-12-08T04:28:04Z"),
    commit("c1", "Activity's sub pages\n\nThe why.", "2026-12-08T04:10:46Z"),
    commit("h1", "Listed already", "2026-12-07T15:10:00Z"),
    commit("c0", "Before the push", "2026-12-07T14:58:00Z"),
]
let listed = GitHubPushGap.listedHeads(events)
check(listed == ["old", "h1", "h0"], "the listed heads are the pushes' heads")
let commits = GitHubPushGap.commits(page, since: since, listed: listed)
check(commits.map(\.sha) == ["c2", "c1"], "a listed head and a commit before the gap are dropped")
check(commits.first?.subject == "Record build 1141" && commits.first?.body == nil, "a one-line message has no body")
check(commits.last?.body == "Activity's sub pages\n\nThe why.", "a longer message keeps the whole")
check(commits.first?.url == "https://github.com/a/b/commit/c2", "the row opens the commit")
check(GitHubPushGap.commits(["message": "x"], since: since, listed: []).isEmpty, "a body that is not a page lands nothing")

// ── Remembered heads ─────────────────────────────────────────────────────
check(GitHubPushGap.remembered(["a", "b"], adding: ["b", "c"]) == ["a", "b", "c"], "remembered once each, newest last")
check(GitHubPushGap.remembered(["a", "b", "c"], adding: ["d"], cap: 2) == ["c", "d"], "the oldest fall off at the cap")

print(failures == 0 ? "github-push-gap-selftest: all checks ✓" : "github-push-gap-selftest: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
SWIFT

swiftc -O -o "$TMP/run" "$GAP" "$SHAPE" "$SEAM" "$TMP/main.swift" 2>&1 | grep -v "^$" || true
[[ -x "$TMP/run" ]] || { echo "✗ github-push-gap-selftest: compile failed"; exit 1; }
"$TMP/run"
