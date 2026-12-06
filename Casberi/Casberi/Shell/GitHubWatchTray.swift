import SwiftUI
import SwiftData

/// Watch a repo or a person on GitHub — ONE verb for the account page's
/// field and the room's tray (prd §1030), so the two can never disagree about
/// what a paste means or what a failure says.
///
/// The shape of what was pasted decides the verb: a path with an owner AND a
/// name is a repo, anything else is an account (`TokenSetupScreen.looksLikeRepo`).
/// Neither touches the GitHub account — nothing is starred, subscribed or
/// followed. The person failure names the two ways a paste fails there (a
/// profile URL and a REPO URL look alike, and `GitHubLinks.personLogin`
/// refuses the second rather than quietly watching its owner), and a person's
/// success carries their face (prd §519).
@MainActor
enum GitHubWatchAdd {
    struct Outcome {
        let proof: BridgeProof
        /// The face of whoever just landed — a person's avatar, never a repo's.
        var faces: [String] = []
        /// Whether a watch row was written; a failure or a repeat writes none.
        var added = false
        /// What is followed now, in its own words (Work's tray says it).
        var name: String? = nil
    }

    /// One search hit. A repo or a person is followed only when TAPPED; an
    /// organisation is a door to its repos (2026-12-06: "safe" found
    /// strangers' repos, while the org `safe-global` is what was meant).
    enum Choice: Identifiable {
        case repo(GitHubRepoWatch.Resolved)
        case person(GitHubPersonWatch.Resolved)
        case org(login: String, avatarURL: String?)

        var id: String {
            switch self {
            case .repo(let r):      "repo:\(r.fullName.lowercased())"
            case .person(let p):    "person:\(p.login.lowercased())"
            case .org(let login, _): "org:\(login.lowercased())"
            }
        }
        var title: String {
            switch self {
            case .repo(let r):      r.fullName
            case .person(let p):    p.login
            case .org(let login, _): login
            }
        }
        var avatarURL: String? {
            switch self {
            case .repo(let r):      r.avatarURL
            case .person(let p):    p.avatarURL
            case .org(_, let url):  url
            }
        }
    }

    /// A bare word ("safe") is a SEARCH, never a follow. It used to be read
    /// as an exact login, and "safe" is somebody's account, so typing a
    /// project's name followed a stranger with no list shown (2026-12-06).
    /// An `owner/repo`, a link or an `@login` still says exactly what to follow.
    static func isSearch(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return !q.isEmpty && !q.hasPrefix("@") && !q.contains("/")
    }

    /// Organisations first (one named exactly the word leads), then repos by
    /// GitHub's best match, then people. A project is usually its org, so
    /// that is where the word most often means. Empty when nothing matches,
    /// the key is missing or GitHub would not answer.
    static func search(_ query: String) async -> [Choice] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let token = TokenVault.get(TokenBridge.github.tokenKey) else { return [] }
        func get(_ path: String, _ terms: String, _ perPage: Int) async -> [[String: Any]] {
            var c = URLComponents(string: "https://api.github.com/search/\(path)")
            c?.queryItems = [URLQueryItem(name: "q", value: terms),
                             URLQueryItem(name: "per_page", value: String(perPage))]
            guard let u = c?.url?.absoluteString else { return [] }
            return (await IngestSupport.getJSON(u, auth: "Bearer \(token)") as? [String: Any])?["items"]
                as? [[String: Any]] ?? []
        }
        let orgs = await get("users", "\(q) type:org", 3)
            .compactMap { org -> Choice? in
                guard let login = org["login"] as? String else { return nil }
                return .org(login: login, avatarURL: IngestSupport.imageURL(org["avatar_url"] as? String))
            }
        let exact = { (c: Choice) in c.title.caseInsensitiveCompare(q) == .orderedSame }
        let orgsLed = orgs.filter(exact) + orgs.filter { !exact($0) }
        let repos = await get("repositories", q, 6).compactMap(repo)
        let people = await get("users", "\(q) type:user", 2)
            .compactMap { user -> Choice? in
                guard let login = user["login"] as? String,
                      let html = user["html_url"] as? String else { return nil }
                return .person(.init(login: login, name: nil, htmlURL: html,
                                     avatarURL: IngestSupport.imageURL(user["avatar_url"] as? String),
                                     bio: nil))
            }
        return orgsLed + repos + people
    }

    /// An organisation's repos, most starred first, archived ones left out.
    static func repos(ofOrg login: String) async -> [Choice] {
        guard let token = TokenVault.get(TokenBridge.github.tokenKey),
              let safe = login.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let items = await IngestSupport.getJSON(
                "https://api.github.com/orgs/\(safe)/repos?sort=pushed&per_page=50",
                auth: "Bearer \(token)") as? [[String: Any]] else { return [] }
        return items
            .filter { !(($0["archived"] as? Bool) ?? false) }
            .sorted { ($0["stargazers_count"] as? Int ?? 0) > ($1["stargazers_count"] as? Int ?? 0) }
            .prefix(12)
            .compactMap(repo)
    }

    private static func repo(_ repo: [String: Any]) -> Choice? {
        guard let full = repo["full_name"] as? String,
              let html = repo["html_url"] as? String else { return nil }
        return .repo(.init(fullName: full, htmlURL: html,
                           avatarURL: IngestSupport.imageURL(
                            (repo["owner"] as? [String: Any])?["avatar_url"] as? String),
                           language: repo["language"] as? String,
                           stars: repo["stargazers_count"] as? Int ?? 0))
    }

    /// A repo just followed starts releases-only when the trays' switch says
    /// so (`GitHubFeeds.releasesOnly`); its page changes it after.
    private static func startRepo(_ fullName: String) {
        let feeds = GitHubFeeds.shared
        if feeds.releasesOnly { feeds.setReleasesOnly(true, repo: fullName) }
    }

    /// Follows a tapped hit. A person is read again in full first, so the row
    /// carries their name and bio as a pasted login's does.
    static func follow(_ choice: Choice, context: ModelContext) async -> Outcome {
        switch choice {
        case .org(let login, _):
            // Not followable: the results open its repos instead.
            return Outcome(proof: .failed(String(localized: "Pick one of \(login)'s repos.")))
        case .repo(let r):
            guard let thing = GitHubRepoWatch.add(r, context: context) else {
                return Outcome(proof: .failed(String(localized: "\(r.fullName) is already followed.")))
            }
            startRepo(r.fullName)
            return Outcome(proof: .says(String(localized: "Following \(thing.title)")), added: true,
                           name: thing.title)
        case .person(let p):
            var person = p
            if let token = TokenVault.get(TokenBridge.github.tokenKey),
               let full = await GitHubPersonWatch.resolve(p.login, token: token) { person = full }
            guard let thing = GitHubPersonWatch.add(person, context: context) else {
                return Outcome(proof: .failed(String(localized: "\(person.login) is already followed.")))
            }
            return Outcome(proof: .says(String(localized: "Following \(thing.title)")),
                           faces: [person.avatarURL].compactMap { $0 }, added: true, name: thing.title)
        }
    }

    /// Nil when there is nothing to do: an empty paste, or no GitHub key on
    /// this device (a demo seat, or a key deleted under the room). A bare
    /// word is refused here: callers send it to `search` (`isSearch`).
    static func watch(_ query: String, context: ModelContext) async -> Outcome? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let token = TokenVault.get(TokenBridge.github.tokenKey) else { return nil }
        guard !isSearch(q) else {
            return Outcome(proof: .failed(String(localized: "Pick one from the list, or type owner/repo.")))
        }
        if TokenSetupScreen.looksLikeRepo(q) {
            guard let resolved = await GitHubRepoWatch.resolve(q, token: token) else {
                return Outcome(proof: .failed(String(localized: "Couldn't find that repo on GitHub.")))
            }
            guard let thing = GitHubRepoWatch.add(resolved, context: context) else {
                return Outcome(proof: .failed(String(localized: "\(resolved.fullName) is already followed.")))
            }
            startRepo(resolved.fullName)
            return Outcome(proof: .says(String(localized: "Following \(thing.title)")), added: true,
                           name: thing.title)
        }
        guard let resolved = await GitHubPersonWatch.resolve(q, token: token) else {
            return Outcome(proof: .failed(String(localized: "No such account on GitHub — a username, or a link to a profile.")))
        }
        guard let thing = GitHubPersonWatch.add(resolved, context: context) else {
            return Outcome(proof: .failed(String(localized: "\(resolved.login) is already followed.")))
        }
        return Outcome(proof: .says(String(localized: "Following \(thing.title)")),
                       faces: [resolved.avatarURL].compactMap { $0 }, added: true, name: thing.title)
    }
}

/// THE GITHUB ROOM'S NEXT STEP (prd §1030, user: "we could add a prompt there
/// when they connect", then "ok do both").
///
/// A connect lands in the room (§1029), which skipped the one thing the
/// account page offered after connecting: watching. Every feed is already on
/// by default (`GitHubFeeds.defaultOn`), so the step a new person misses is a
/// repo or a person to follow — and nothing in the room said watching
/// exists.
///
/// Raised twice, through `FeedScreen`'s one sheet: ONCE on the arrival a
/// connect made (`ShellChrome.connectLanding`), and from the room's Watch
/// tile, last in its grid (§1031), on any visit after. The feeds ride under the
/// field because they are the page's other first-run choice, and a person
/// who came here from a connect should not have to go back for them.
struct GitHubWatchTray: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable private var feeds = GitHubFeeds.shared

    @State private var query = ""
    @State private var busy = false
    @State private var result: BridgeProof?
    @State private var faces: [String] = []

    var body: some View {
        DSTray(title: String(localized: "Follow on GitHub"), height: 620,
               detents: [.large]) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    DSSlabField(placeholder: AccountPageShape.findPlaceholder(
                                    String(localized: "a repo or person")),
                                text: $query, actionLabel: String(localized: "Follow"),
                                busy: busy, action: watch)
                    GitHubSearchResults(query: query) { follow($0) }
                    BridgeSyncStatusRows(syncing: busy,
                                         syncingLine: TokenSetupScreen.looksLikeRepo(query)
                                            ? String(localized: "Looking it up…")
                                            : String(localized: "Looking them up…"),
                                         proof: result,
                                         faces: faces, faceFallback: TokenBridge.github.rawValue)
                    DSSlabNote(text: "Private. Nobody is followed or notified.")
                    DSSlabSwitch(title: String(localized: "Releases only"),
                                 detail: String(localized: "A repo you follow brings its new releases, not its issues and pull requests. Each repo's page can change it."),
                                 isOn: Binding(
                                    get: { feeds.releasesOnly },
                                    set: { on in
                                        feeds.setReleasesOnly(on)
                                        DSHaptic.tap()
                                    }))
                    Text("Feeds")
                        .dsText(.subhead12).foregroundStyle(DS.textTertiary)
                        .padding(.top, DS.Space.s3)
                    ForEach(GitHubFeed.allCases) { feed in
                        DSSlabSwitch(title: feed.title, detail: feed.blurb,
                                     isOn: Binding(
                                        get: { feeds.isOn(feed) },
                                        set: { _ in
                                            feeds.toggle(feed)
                                            DSHaptic.tap()
                                            // A newly-chosen feed lands now,
                                            // not next foreground — the
                                            // account page's own rule.
                                            Task { _ = await TokenIngest.refresh(.github, context: modelContext) }
                                        }))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func watch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // A word searches as it is typed (`GitHubSearchResults`); only a
        // tapped row follows it.
        guard !q.isEmpty, !busy, !GitHubWatchAdd.isSearch(q) else { return }
        DSHaptic.tap()
        busy = true
        faces = []
        Task {
            let outcome = await GitHubWatchAdd.watch(q, context: modelContext)
            busy = false
            guard let outcome else {
                result = .failed(String(localized: "Connect GitHub first."))
                return
            }
            land(outcome)
        }
    }

    private func follow(_ choice: GitHubWatchAdd.Choice) {
        guard !busy else { return }
        DSHaptic.tap()
        busy = true
        faces = []
        Task {
            let outcome = await GitHubWatchAdd.follow(choice, context: modelContext)
            busy = false
            land(outcome)
        }
    }

    private func land(_ outcome: GitHubWatchAdd.Outcome) {
        result = outcome.proof
        guard outcome.added else { return }
        query = ""
        faces = outcome.faces
        // The room's menu reads this store; refreshed here so the face
        // is in the menu when the tray comes down, and the watched
        // repo's releases and issues land now.
        GitHubWatchStore.shared.refresh(context: modelContext)
        Task { _ = await TokenIngest.refresh(.github, context: modelContext) }
    }
}

/// What a typed word finds on GitHub, as rows under the field: an org
/// opens its repos in place, a repo or person carries a follow mark. ONE
/// view for every GitHub follow field (the tray, Work's Follow, GitHub's
/// page), so a word means the same thing everywhere. It searches itself,
/// after a pause, whenever `query` is a bare word (`GitHubWatchAdd.isSearch`).
struct GitHubSearchResults: View {
    let query: String
    let follow: (GitHubWatchAdd.Choice) -> Void
    var inset: CGFloat = 0

    @State private var hits: [GitHubWatchAdd.Choice] = []
    @State private var org: String?
    @State private var searched = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let org {
                DSMoreLink(title: Text("All results for “\(query)”"), opens: false) {
                    self.org = nil
                    Task { await run() }
                }
                .accessibilityHint(Text("Leaves \(org)'s repos"))
                .padding(.horizontal, inset)
            }
            ForEach(hits) { choice in row(choice).padding(.horizontal, inset) }
            if searched, hits.isEmpty, GitHubWatchAdd.isSearch(query) {
                // A state, not an explanation: drawn as a row's words.
                Text("Nothing on GitHub matches “\(query)”.")
                    .dsText(.body17).foregroundStyle(DS.textTertiary)
                    .frame(minHeight: DSFeed.headHeight)
                    .padding(.horizontal, inset)
            }
        }
        .task(id: query) {
            org = nil
            searched = false
            guard GitHubWatchAdd.isSearch(query), !DemoMode.isActive else { hits = []; return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await run()
        }
    }

    private func run() async {
        let found = await GitHubWatchAdd.search(query)
        guard !Task.isCancelled, org == nil else { return }
        hits = found
        searched = true
    }

    @ViewBuilder private func row(_ choice: GitHubWatchAdd.Choice) -> some View {
        if case .org(let login, _) = choice {
            Button {
                DSHaptic.tap()
                org = login
                Task {
                    let repos = await GitHubWatchAdd.repos(ofOrg: login)
                    if org == login { hits = repos }
                }
            } label: {
                HStack(spacing: DS.Space.s3) {
                    WatchFace(url: choice.avatarURL, lettered: choice.title)
                    Text(verbatim: choice.title).dsText(.body17).foregroundStyle(DS.textPrimary).lineLimit(1)
                    Spacer(minLength: DS.Space.s2)
                    DSPushRowTrail()
                }
                .frame(minHeight: DSFeed.headHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityLabel(Text("\(choice.title)'s repos"))
        } else {
            HStack(spacing: DS.Space.s3) {
                WatchFace(url: choice.avatarURL, lettered: choice.title)
                Text(verbatim: choice.title).dsText(.body17).foregroundStyle(DS.textPrimary).lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                Button { follow(choice) } label: { DSFollowMark(on: false) }
                    .buttonStyle(PressSpring())
                    .accessibilityLabel(Text("Follow \(choice.title)"))
            }
            .frame(minHeight: DSFeed.headHeight)
        }
    }
}
