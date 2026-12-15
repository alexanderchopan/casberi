#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Walletbeat and ETHBEAT as scans (2026-12-06, `BeatScan`), compiled AS SHIPPED.
#
# Nothing on this host can make ETHBEAT re-rate Tacit Pay or Walletbeat publish
# Casberi, and ETHBEAT's privacy list has no JSON door: it is the server-rendered
# data of a ~590KB page. So `BeatScan.swift` is compiled whole with the two rating
# files it reads, and asserted against a fixture shaped like that page as read on
# 2026-12-06: a project whose worst cell is `bad` reads Flagged, a red setup is
# Flagged, a short exit window is a caveat, a network ETHBEAT does not rate says
# so rather than vanishing, Casberi unpublished says "Not on Walletbeat yet", and
# the diff names a grade that moved. Then each rule is broken on a copy and the
# run must fail, so a check that cannot fail certifies nothing.

set -euo pipefail
cd "$(dirname "$0")/.."

SCAN="Casberi/Casberi/Model/BeatScan.swift"
L2="Casberi/Casberi/Model/L2beatRating.swift"
WB="Casberi/Casberi/Model/WalletbeatRating.swift"
for f in "$SCAN" "$L2" "$WB"; do [[ -f "$f" ]] || { echo "✗ $f not found"; exit 1; }; done

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { failures += 1; print("  ✗ \(what)") }
}

// A page shaped like ETHBEAT's /privacy/summary (2026-12-06), two projects.
let json = """
{"page":"PrivacySummaryPage","props":{"groups":[{"field":"linkage","entries":[
 {"id":"railgun","name":"Railgun","href":"/privacy/projects/railgun","isUnderReview":false,
  "adversaries":{"cells":[
   {"label":"Public observer","value":"Link private","sentiment":"good","reason":"r1"},
   {"label":"Future adversary","value":"Link exposed","sentiment":"bad","reason":"r2"}]},
  "exitWindow":{"value":"7d","sentiment":"warning","description":"seven days"},
  "trustedSetup":{"risk":"yellow","name":"Railgun","shortDescription":"setup"}},
 {"id":"tacit-pay","name":"Tacit Pay","href":"/privacy/projects/tacit-pay","isUnderReview":false,
  "adversaries":{"cells":[
   {"label":"Chain analyst","value":"Link at risk","sentiment":"warning","reason":"r3"}]},
  "exitWindow":{"value":"Infinite","sentiment":"good","description":"immutable"},
  "trustedSetup":{"risk":"red","name":"Transact circuit ceremony","shortDescription":"no announcement"}}
]}]}}
"""
let html = "<html><script type=\"application/json\" id=\"ssr-data\">\(json)</script><script>x</script></html>"
let privacy = EthbeatPrivacyParse.projects(fromHTML: html)
check(privacy.count == 2, "both projects parse (got \(privacy.count))")
check(EthbeatPrivacyParse.projects(fromHTML: "<html></html>").isEmpty, "a page of another shape reads as none")

let railgun = BeatScan.place(privacy.first { $0.id == "railgun" }!, role: "Private")
check(railgun.tone == .flagged, "a bad adversary cell flags the place")
check(railgun.line == "Future adversary: Link exposed", "the worst finding leads, in ETHBEAT's words (got \(railgun.line))")
check(railgun.findings.contains { $0.title == "Exit window: 7d" && $0.tone == .caveat }, "a warning exit window is a caveat")
check(!railgun.findings.contains { $0.title.hasPrefix("Public observer") }, "a good cell is not a finding")

let tacit = BeatScan.place(privacy.first { $0.id == "tacit-pay" }!, role: "Private")
check(tacit.tone == .flagged, "a red trusted setup flags the place")
check(tacit.url == "https://ethbeat.org/privacy/projects/tacit-pay", "the place opens its ETHBEAT page")

let reading = BeatScan.ethbeatReading(
    networks: [(id: "eth-mainnet", name: "Ethereum"), (id: "tempo-mainnet", name: "Tempo")],
    privatePlaces: [(id: "tacit", name: "Tacit"), (id: "railgun", name: "Railgun"), (id: "pools", name: "Privacy Pools")],
    chains: [:], privacy: privacy, at: Date(timeIntervalSince1970: 0))
check(reading.places.count == 5, "every place you use is in the reading, rated or not (got \(reading.places.count))")
check(reading.places.first?.tone == .flagged, "worst first")
check(reading.places.contains { $0.name == "Tempo" && $0.tone == .unrated && $0.line == "Not rated by ETHBEAT" },
      "a network ETHBEAT does not rate says so")
check(reading.places.contains { $0.id == "privacy-pools-v2" && $0.tone == .unrated },
      "a private place missing from the page is unrated, never fine")
check(reading.networksAsOf == nil && reading.oldest == reading.scannedAt, "a fresh scan carries no older date")
check(reading.rowLine == "2 of 5 flagged", "the row counts flagged places (got \(reading.rowLine))")

// A Stage 1 rollup with a red risk is a caveat, not flagged; a chain with no stage takes its worst risk.
let bad = L2beatRisk(axis: .exitWindow, value: "None", sentiment: .bad, explanation: "e")
let stage1 = L2beatProject(id: "base", slug: "base", name: "Base Chain", layer: .layer2, hostChain: nil, category: nil,
                           stage: .stage1, underReview: false, archived: false, risks: [bad])
let base = BeatScan.place(stage1, name: "Base", role: "Public")
check(base.tone == .caveat, "Stage 1 grades a caveat whatever its risks")
check(base.findings.count == 1, "its red risk is still a finding")
let unstaged = L2beatProject(id: "robinhood", slug: "robinhood", name: "Robinhood Chain", layer: .layer2, hostChain: nil,
                             category: nil, stage: .notApplicable, underReview: false, archived: false, risks: [bad])
check(BeatScan.place(unstaged, name: "Robinhood", role: "Public").tone == .flagged, "no stage: the worst risk grades it")

// Network ratings this scan could not read keep the day they were read (#645).
func stale(_ networks: [(id: String, name: String)]) -> BeatScan.Reading {
    BeatScan.ethbeatReading(networks: networks, privatePlaces: [], chains: ["base": stage1], privacy: privacy,
                            chainsAsOf: Date(timeIntervalSince1970: 100), at: Date(timeIntervalSince1970: 900))
}
check(stale([(id: "base-mainnet", name: "Base")]).networksAsOf == Date(timeIntervalSince1970: 100), "kept network ratings say their day")
check(stale([(id: "base-mainnet", name: "Base")]).oldest == Date(timeIntervalSince1970: 100), "the row says the older day")
check(stale([(id: "eth-mainnet", name: "Ethereum")]).networksAsOf == nil, "no rated network, no older date")

// Walletbeat: Casberi unpublished, another wallet unreadable.
let wb = BeatScan.walletbeatReading(
    wallets: [(id: "casberi", name: "Casberi", role: "This app"), (id: "rabby", name: "Rabby", role: "Connected")],
    cards: [:], unpublished: ["casberi"], at: Date(timeIntervalSince1970: 0))
check(wb.places.first { $0.id == "casberi" }?.line == "Not on Walletbeat yet", "an unpublished wallet says so")
check(wb.places.first { $0.id == "rabby" }?.line == "Couldn't read Walletbeat", "an unread wallet is not called unpublished")

// A wallet Walletbeat has barely checked still flags on a stated failure (Casberi, 2026-12-06).
func attr(_ n: String, _ v: WalletbeatVerdict) -> WalletbeatAttribute {
    WalletbeatAttribute(id: n, dimension: .security, name: n, question: "q", verdict: v, explanation: "e")
}
let thin = WalletbeatCard(walletID: "casberi", name: "Casberi", hardware: false, stage: nil, lastUpdated: nil, site: nil,
    attributes: [attr("Security audits", .fail), attr("Open source", .pass), attr("Funding", .pass)]
        + (0..<25).map { attr("u\($0)", .unrated) },
    fetchedAt: Date(timeIntervalSince1970: 0))
let thinPlace = BeatScan.place(thin, role: "This app")
check(thinPlace.tone == .flagged && thinPlace.line == "Security audits",
      "a stated failure flags a barely-checked wallet (got \(thinPlace.tone) \(thinPlace.line))")

// What moved.
let before = BeatScan.Reading(kind: .ethbeat, scannedAt: .distantPast, places: [
    BeatScan.Place(id: "tacit-pay", name: "Tacit Pay", role: "Private", tone: .caveat, line: "x", findings: []),
    BeatScan.Place(id: "gone", name: "Gone", role: "Public", tone: .fine, line: "x", findings: []),
])
let moved = BeatScan.changes(from: before, to: reading)
check(moved.first == "Tacit Pay: Caveat → Flagged", "a grade that moved leads the changes (got \(moved.first ?? "none"))")
check(moved.contains("Gone no longer yours"), "a place you left is named")
check(moved.contains("Railgun added"), "a new place is named")
check(BeatScan.changes(from: nil, to: reading).isEmpty, "a first scan has no changes")

// Your money in it (2026-12-12).
let amounts = BeatScan.amounts(
    networks: [(id: "eth-mainnet", usd: 4405), (id: "tempo-mainnet", usd: nil)],
    privatePlaces: [(id: "railgun", usd: 1050), (id: "tacit", usd: 190), (id: "pools", usd: nil)])
check(amounts["railgun"] == 1050 && amounts["tacit-pay"] == 190, "a private place counts under ETHBEAT's id")
check(amounts["eth-mainnet"] == 4405, "an unrated network counts under its own id")
check(amounts["privacy-pools-v2"] == nil && amounts["tempo-mainnet"] == nil, "a place with no price is left out, never zero")
let fmt: (Double) -> String = { "$\(Int($0))" }
check(BeatScan.moneyLine(reading, amounts: amounts, money: fmt) == "$1240 sits where ETHBEAT flags",
      "the row counts the dollars where ETHBEAT flags (got \(BeatScan.moneyLine(reading, amounts: amounts, money: fmt) ?? "nil"))")
check(BeatScan.moneyLine(reading, amounts: ["eth-mainnet": 10], money: fmt) == nil, "no priced flagged place: no money line")
check(BeatScan.moneyLine(wb, amounts: amounts, money: fmt) == nil, "Walletbeat's reading has no money line")

// Their posts about your places.
let t0 = Date(timeIntervalSince1970: 0)
let found = BeatScan.posts([
    (handle: "railgun", title: "old", date: t0, url: nil),
    (handle: "railgun", title: "newer", date: t0 + 20, url: nil),
    (handle: "railgun", title: "newest", date: t0 + 30, url: nil),
    (handle: "zksync", title: "not yours", date: t0 + 40, url: nil),
    (handle: nil, title: "no place", date: t0 + 50, url: nil),
], in: reading, after: t0 + 10)
check(found.count == 1 && found.first?.title == "newest", "one post per place, newest, yours only, after the scan (got \(found.map(\.title)))")

check(BeatScan.posts([(handle: "railgun", title: "before", date: t0, url: nil)], in: reading, after: t0 + 10).isEmpty,
      "a post from before the scan is not new")

// Casberi leads its own Walletbeat reading, whatever its grade.
let rabbyBad = WalletbeatCard(walletID: "rabby", name: "Rabby", hardware: false, stage: nil, lastUpdated: nil, site: nil,
    attributes: [attr("Scam alerts", .fail)], fetchedAt: t0)
let wbLead = BeatScan.walletbeatReading(
    wallets: [(id: "rabby", name: "Rabby", role: "Connected"), (id: "casberi", name: "Casberi", role: "This app")],
    cards: ["rabby": rabbyBad], unpublished: ["casberi"], at: t0)
check(wbLead.places.first?.id == "casberi", "Casberi leads its own reading (got \(wbLead.places.first?.id ?? "none"))")

if failures > 0 { print("beat-scan-selftest: ✗ \(failures) assertion(s) failed"); exit(1) }
print("beat-scan-selftest: OK")
SWIFT

run() {  # $1 = BeatScan.swift to compile
  local out="$TMP/bin"
  swiftc -O -module-name BeatScanTest -o "$out" "$1" "$L2" "$WB" "$TMP/main.swift" 2>"$TMP/build.log" || {
    echo "✗ compile failed"; cat "$TMP/build.log"; return 2; }
  "$out"
}

run "$SCAN"

# Each rule broken on a copy: the run must fail.
mutate() {  # $1 = description, $2 = python replace pair
  local copy="$TMP/mut.swift"
  python3 -I - "$SCAN" "$copy" "$2" "$3" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
assert old in s, f"mutation anchor missing: {old}"
open(dst, "w").write(s.replace(old, new, 1))
PY
  if run "$copy" >/dev/null 2>&1; then echo "✗ mutation survived: $1"; exit 1; fi
}
mutate "a bad cell no longer flags" 'case .bad: .flagged' 'case .bad: .caveat'
mutate "a red setup no longer flags" 'risk == "red" ? .flagged : .caveat' 'risk == "red" ? .caveat : .caveat'
mutate "an unrated network dropped" 'places.append(unratedNetwork(' '_ = (unratedNetwork('
mutate "stage no longer grades" 'case .stage1?: .caveat' 'case .stage1?: .flagged'
mutate "a thin card's failure ignored" 'worst.tone > tone {' 'false {'
mutate "grade change not reported" 'if was.tone != place.tone {' 'if false {'
mutate "money counted on the wrong grade" 'let flagged = sum(.flagged)' 'let flagged = sum(.fine)'
mutate "an unpriced place counted" 'guard let usd = place.usd, usd > 0,' 'guard let usd = place.usd ?? 0,'
mutate "a post older than the scan kept" 'where thing.date > after {' 'where true {'
mutate "Casberi sorted among the rest" 'ordered.insert(ordered.remove(at: mine), at: 0)' '_ = mine'

echo "beat-scan-selftest: OK — assertions pass and every mutation is caught."
