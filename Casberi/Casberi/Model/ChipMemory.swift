import Foundation

/// Tap-learned ordering for the source strip (amends §131's chip order,
/// 2026-07-21): pure most-recent-first meant a chip you use constantly still
/// drifted back the moment something else landed anywhere in the corpus.
/// Each chip switch bumps a per-source counter; `MainSurface.chipLabels`
/// sorts by this weight first, falling back to the existing recency order
/// for ties (Swift's `sorted` is stable) — so a source you actually visit
/// anchors near the front, and everything you've never tapped still sorts
/// by "who I just heard from," exactly as before. Deterministic counters in
/// UserDefaults, no ratios, no ML, no edit surface — same shape as
/// `AskMemory`.
@MainActor
enum ChipMemory {
    private static let countsKey = "chips.visitCounts"
    private static let lastVisitKey = "chips.lastVisit"

    /// Moves `old`'s visits onto `new` (a category renamed, 2026-12-05):
    /// counts add, the later visit stands. A no-op when `old` has none.
    static func rename(_ old: String, to new: String) {
        var c = counts
        if let n = c.removeValue(forKey: old) {
            c[new, default: 0] += n
            counts = c
        }
        var v = lastVisit
        if let t = v.removeValue(forKey: old) {
            v[new] = max(v[new] ?? 0, t)
            lastVisit = v
        }
    }

    private static var counts: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: countsKey) as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: countsKey) }
    }

    private static var lastVisit: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: lastVisitKey) as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: lastVisitKey) }
    }

    /// A chip switch landing on `source` — "All" is excluded, since it's the
    /// baseline every session starts from, not a source competing for a
    /// front slot.
    static func visited(_ source: String) {
        guard source != "All" else { return }
        // The demo keeps its OWN record of the same event (prd §422): the
        // counters here are wiped per-source by `DemoSeedAll.teardown`, so
        // by the time the onboarding fork asks what somebody opened, the
        // answer has already been erased. Forwarded from this one place
        // rather than from `visited`'s six call sites — and in this
        // direction because `ChipMemory` already knows about the demo
        // (`seedDemo`/`forgetDemo` below) while `DemoMode` knows nothing
        // about chips.
        DemoMode.noteRoomVisit(source)
        var c = counts
        c[source, default: 0] += 1
        counts = c
        var v = lastVisit
        v[source] = Date.now.timeIntervalSinceReferenceDate
        lastVisit = v
    }

    /// Every landing key, the newest visit first — the tray's Recent row
    /// (prd §1136 item 8) reads it and keeps the apps.
    static func recent() -> [String] {
        lastVisit.sorted { $0.value > $1.value }.map(\.key)
    }

    /// The sort weight — halves for every `staleWindow` stretch since the
    /// last visit, so a source nobody's tapped in a week drifts back toward
    /// the recency-only tail on its own, no cap and nothing to manage.
    private static let staleWindow: Double = 7 * 86400
    static func weight(for source: String) -> Int {
        weight(for: source, counts: counts, lastVisit: lastVisit)
    }

    /// The shape `snapshot()` hands back, named once (2026-07-25) — the Today
    /// brief threads it through three signatures, and spelling the tuple out
    /// at each would mean four places to edit if a field is ever added.
    typealias Weights = (counts: [String: Int], lastVisit: [String: Double])

    /// Both backing dictionaries, read once — for a caller (a sort
    /// comparator) that would otherwise call `weight(for:)` once per
    /// comparison, each re-deserializing both UserDefaults dictionaries from
    /// scratch (2026-07-21 audit: an O(n log n) comparator over the chip
    /// list did exactly that).
    static func snapshot() -> Weights {
        (counts, lastVisit)
    }

    /// Same weight, computed against an already-read snapshot.
    static func weight(for source: String, counts: [String: Int], lastVisit: [String: Double]) -> Int {
        guard let raw = counts[source], let last = lastVisit[source] else { return 0 }
        let elapsed = Date.now.timeIntervalSinceReferenceDate - last
        guard elapsed > 0 else { return raw }
        let halvings = Int(elapsed / staleWindow)
        guard halvings > 0 else { return raw }
        return raw >> min(halvings, 30)
    }

    #if DEBUG
    private static var seededThisLaunch = false
    /// `-chipStats "Wallet:9,Photos:2"` (or `clear`) seeds visit counts
    /// headlessly — each seeded source's last-visit stamps to now, so it
    /// reads at full weight without waiting on the decay window. Runs once
    /// per launch.
    static func seedFromLaunchArgs() {
        guard !seededThisLaunch else { return }
        seededThisLaunch = true
        guard let spec = UserDefaults.standard.string(forKey: "chipStats"),
              !spec.isEmpty else { return }
        if spec == "clear" {
            counts = [:]
            lastVisit = [:]
            return
        }
        var c = counts
        var v = lastVisit
        let now = Date.now.timeIntervalSinceReferenceDate
        for pair in spec.split(separator: ",") {
            let parts = pair.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let n = Int(parts[1]) else { continue }
            c[parts[0]] = n
            v[parts[0]] = now
        }
        counts = c
        lastVisit = v
    }
    #endif

    /// Plant visit counts for the furnished demo corpus (`DemoSeedAll`).
    ///
    /// Same write as `seedFromLaunchArgs`, without the parsing — it exists
    /// because affinity is the panel's PRIMARY sort inside a grade, so a demo
    /// with no visit history ranks its tiles alphabetically once the grades
    /// tie. That looks arbitrary, and it silently starves whole figure kinds:
    /// with twenty slots and sixty rooms, every mood rail in the app sat below
    /// the cut behind rooms whose only advantage was a name starting with A.
    ///
    /// **Deliberately NOT `#if DEBUG`, and it was.** `DemoSeedAll` carries no
    /// `#if` of its own — it is gated at its CALL SITE by a runtime flag — so
    /// a DEBUG-only member here failed the Release build outright
    /// (`type 'ChipMemory' has no member 'seedDemo'`, 2026-08-07), which no
    /// DEBUG build and no static audit could see: `verify.sh` compiles Debug,
    /// and the break only surfaces in `testflight.sh`'s archive. The furnished
    /// demo is a SHIPPING surface now (the onboarding fork's fourth card), so
    /// the fix is to reach release rather than to guard the call.
    static func seedDemo(_ visits: [String: Int]) {
        var c = counts
        var v = lastVisit
        let now = Date.now.timeIntervalSinceReferenceDate
        for (source, n) in visits {
            c[source] = n
            v[source] = now
        }
        counts = c
        lastVisit = v
    }

    /// Forget the visit history `seedDemo` planted — the demo's exit path.
    ///
    /// Named sources only, never a blanket wipe: leaving the demo must not
    /// cost someone the tap-learning their own real use has earned. On the
    /// onboarding route there is nothing else here to protect, but this is
    /// also reachable from a dev install where there is.
    static func forgetDemo(_ sources: [String]) {
        var c = counts
        var v = lastVisit
        for source in sources {
            c.removeValue(forKey: source)
            v.removeValue(forKey: source)
        }
        counts = c
        lastVisit = v
    }
}
