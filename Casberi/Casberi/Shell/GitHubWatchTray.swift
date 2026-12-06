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

    /// One search hit: a repo or a person, followed only when TAPPED.
    enum Choice: Identifiable {
        case repo(GitHubRepoWatch.Resolved)
        case person(GitHubPersonWatch.Resolved)

        var id: String {
            switch self {
            case .repo(let r):   "repo:\(r.fullName.lowercased())"
            case .person(let p): "person:\(p.login.lowercased())"
            }
        }
        var title: String {
            switch self {
            case .repo(let r):   r.fullName
            case .person(let p): p.login
            }
        }
        var avatarURL: String? {
            switch self {
            case .repo(let r):   r.avatarURL
            case .person(let p): p.avatarURL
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

    /// Repos first, then people, best match first. Empty when nothing
    /// matches, the key is missing or GitHub would not answer.
    static func search(_ query: String) async -> [Choice] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let token = TokenVault.get(TokenBridge.github.tokenKey) else { return [] }
        func get(_ path: String, _ perPage: Int) async -> [[String: Any]] {
            var c = URLComponents(string: "https://api.github.com/search/\(path)")
            c?.queryItems = [URLQueryItem(name: "q", value: q),
                             URLQueryItem(name: "per_page", value: String(perPage))]
            guard let u = c?.url?.absoluteString else { return [] }
            return (await IngestSupport.getJSON(u, auth: "Bearer \(token)") as? [String: Any])?["items"]
                as? [[String: Any]] ?? []
        }
        let repos = await get("repositories", 6)
            .compactMap { repo -> Choice? in
                guard let full = repo["full_name"] as? String,
                      let html = repo["html_url"] as? String else { return nil }
                return .repo(.init(fullName: full, htmlURL: html,
                                   avatarURL: IngestSupport.imageURL(
                                    (repo["owner"] as? [String: Any])?["avatar_url"] as? String),
                                   language: repo["language"] as? String,
                                   stars: repo["stargazers_count"] as? Int ?? 0))
            }
        let people = await get("users", 3)
            .compactMap { user -> Choice? in
                guard let login = user["login"] as? String,
                      let html = user["html_url"] as? String else { return nil }
                return .person(.init(login: login, name: nil, htmlURL: html,
                                     avatarURL: IngestSupport.imageURL(user["avatar_url"] as? String),
                                     bio: nil))
            }
        return repos + people
    }

    /// Follows a tapped hit. A person is read again in full first, so the row
    /// carries their name and bio as a pasted login's does.
    static func follow(_ choice: Choice, context: ModelContext) async -> Outcome {
        switch choice {
        case .repo(let r):
            guard let thing = GitHubRepoWatch.add(r, context: context) else {
                return Outcome(proof: .failed(String(localized: "\(r.fullName) is already followed.")))
            }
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
    @State private var choices: [GitHubWatchAdd.Choice] = []

    var body: some View {
        DSTray(title: String(localized: "Follow on GitHub"), height: 620,
               detents: [.large]) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    DSSlabField(placeholder: AccountPageShape.findPlaceholder(
                                    String(localized: "a repo or person")),
                                text: $query, actionLabel: String(localized: "Follow"),
                                busy: busy, action: watch)
                    ForEach(choices) { choice in
                        GitHubChoiceRow(choice: choice) { follow(choice) }
                    }
                    BridgeSyncStatusRows(syncing: busy,
                                         syncingLine: TokenSetupScreen.looksLikeRepo(query)
                                            ? String(localized: "Looking it up…")
                                            : String(localized: "Looking them up…"),
                                         proof: result,
                                         faces: faces, faceFallback: TokenBridge.github.rawValue)
                    DSSlabNote(text: "Private. Nobody is followed or notified.")
                    DSSlabSwitch(title: String(localized: "Releases only"),
                                 detail: String(localized: "A followed repo brings its new releases, not its issues and pull requests."),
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
        .task(id: query) {
            guard GitHubWatchAdd.isSearch(query) else { choices = []; return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let found = await GitHubWatchAdd.search(query)
            guard !Task.isCancelled else { return }
            choices = found
        }
    }

    private func watch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy else { return }
        DSHaptic.tap()
        busy = true
        faces = []
        Task {
            if GitHubWatchAdd.isSearch(q) {
                // A word searches; only a tapped row follows.
                choices = await GitHubWatchAdd.search(q)
                busy = false
                result = choices.isEmpty
                    ? .failed(String(localized: "Nothing on GitHub matches “\(q)”.")) : nil
                return
            }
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
        choices = []
        faces = outcome.faces
        // The room's menu reads this store; refreshed here so the face
        // is in the menu when the tray comes down, and the watched
        // repo's releases and issues land now.
        GitHubWatchStore.shared.refresh(context: modelContext)
        Task { _ = await TokenIngest.refresh(.github, context: modelContext) }
    }
}

/// One GitHub search hit as a row: its face, its name, a follow mark. Shared
/// by both GitHub follow trays so they draw a hit the same way.
struct GitHubChoiceRow: View {
    let choice: GitHubWatchAdd.Choice
    let follow: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.s3) {
            WatchFace(url: choice.avatarURL, lettered: choice.title)
            Text(verbatim: choice.title).dsText(.body17).foregroundStyle(DS.textPrimary).lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Button(action: follow) {
                DSFollowMark(on: false)
            }
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text("Follow \(choice.title)"))
        }
        .frame(minHeight: DSFeed.headHeight)
    }
}
