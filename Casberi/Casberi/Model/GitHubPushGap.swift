import Foundation

/// The pushes GitHub's events feed has not listed yet, read off your own
/// repos' commits (2026-12-08, user: "why isn't our recent GitHub activity
/// here"). Foundation only, so `github-push-gap-selftest.sh` compiles it whole.
///
/// ## WHAT WAS MEASURED (2026-12-08, alexanderchopan/casberi)
///
///   · `/repos/<r>/events` listed a pull request opened two minutes before,
///     and its newest PushEvent was 14 hours old: sixteen commits pushed to
///     `main` since were missing. GitHub documents the feed as up to six
///     hours late; pushes ran later than that.
///   · The feed's entries are NOT in time order; the newest is found by date.
///   · `/user/repos`' `pushed_at` moved within a second of a push.
///   · `/repos/<r>/commits` answers those commits with `author: null` (the
///     commit email is not on the account), so the read is never filtered by
///     author: a repo you OWN, its default branch.
///
/// So: for each of your repos pushed since the feed's newest push to it, read
/// its commits since that push (or, when the feed holds no push to it, since
/// the feed's oldest entry, which is as far back as the feed can vouch for),
/// each a row. A later PushEvent whose head is a commit already landed here is
/// skipped (`GitHubFeedFetch.gapHeadsKey`), so a push is never two rows.
enum GitHubPushGap {

    /// At most this many repos read a refresh, one request each.
    static let repoCap = 3
    /// Never read further back than this.
    static let window: TimeInterval = 2 * 24 * 3600

    struct Read: Equatable {
        let repo: String
        let since: Date
    }

    struct Commit: Equatable {
        let sha: String
        let subject: String
        /// The whole message when it is more than the subject.
        let body: String?
        let url: String
        let date: Date
    }

    /// Which of your repos to read and from when. `events` is the feed's page,
    /// `repos` is `/user/repos?affiliation=owner&sort=pushed`.
    static func plan(events: [[String: Any]], repos: [[String: Any]], now: Date) -> [Read] {
        var newestPush: [String: Date] = [:]
        var oldest: Date?
        for ev in events {
            guard let at = date(ev["created_at"]) else { continue }
            oldest = min(oldest ?? at, at)
            guard ev["type"] as? String == "PushEvent",
                  let repo = ((ev["repo"] as? [String: Any])?["name"] as? String)?.lowercased() else { continue }
            newestPush[repo] = max(newestPush[repo] ?? at, at)
        }
        let floor = now.addingTimeInterval(-window)
        var reads: [Read] = []
        for raw in repos {
            guard let name = raw["full_name"] as? String,
                  let pushed = date(raw["pushed_at"]), pushed > floor else { continue }
            let since = max(newestPush[name.lowercased()] ?? oldest ?? floor, floor)
            guard pushed > since else { continue }
            reads.append(Read(repo: name, since: since))
        }
        return Array(reads.sorted { $0.since > $1.since }.prefix(repoCap))
    }

    /// The heads of the pushes the feed DID list, so a commit it already
    /// carries is never a second row.
    static func listedHeads(_ events: [[String: Any]]) -> Set<String> {
        Set(events.compactMap { ev -> String? in
            guard ev["type"] as? String == "PushEvent" else { return nil }
            return (ev["payload"] as? [String: Any])?["head"] as? String
        })
    }

    /// One page of `/repos/<r>/commits`, newest first, without the ones the
    /// feed already listed, or committed at or before `since`.
    static func commits(_ json: Any?, since: Date, listed: Set<String>) -> [Commit] {
        guard let page = json as? [[String: Any]] else { return [] }
        return page.compactMap { raw in
            guard let sha = raw["sha"] as? String, !sha.isEmpty, !listed.contains(sha),
                  let commit = raw["commit"] as? [String: Any],
                  let message = commit["message"] as? String,
                  let subject = message.split(separator: "\n").first
                    .map({ $0.trimmingCharacters(in: .whitespaces) }), !subject.isEmpty,
                  let url = raw["html_url"] as? String,
                  let at = date((commit["committer"] as? [String: Any])?["date"])
                    ?? date((commit["author"] as? [String: Any])?["date"]),
                  at > since else { return nil }
            let whole = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return Commit(sha: sha, subject: subject,
                          body: whole == subject ? nil : GitHubEventShape.clamp(whole),
                          url: url, date: at)
        }
    }

    /// The heads this app landed, newest last, capped, after adding `new`.
    static func remembered(_ old: [String], adding new: [String], cap: Int = 300) -> [String] {
        var seen = Set<String>()
        let merged = (old + new).reversed().filter { seen.insert($0).inserted }
        return Array(merged.prefix(cap).reversed())
    }

    static func date(_ raw: Any?) -> Date? {
        guard let s = raw as? String else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }
}
