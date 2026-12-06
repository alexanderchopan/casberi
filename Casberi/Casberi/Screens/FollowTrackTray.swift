import SwiftUI
import SwiftData

/// **THE VERB OF A FOLLOW LIST, IN ITS ROOM (prd §1118).** Media's Track a
/// subscription and Work's Watch something: pick the app, type the name, and
/// it joins the list the tray closes onto. Each app follows through the add
/// and the read its own page already has (`HandleBridge`, `PackageStore`,
/// `HuggingFaceStore`), so the page and the tray never
/// disagree about what a follow is. GitHub follows a person or a repo here
/// too once it is connected (`GitHubWatchAdd`, prd §1300), the same verb its
/// own tray (§1030) runs; before that its chip opens GitHub's page.
///
/// The field sits at the bottom on glass, where the thumb is (prd §752).
/// Optional environment only (prd §872).
struct FollowTrackTray: View {
    enum Target: String, CaseIterable, Identifiable {
        case youtube = "YouTube", podcasts = "Podcasts", pinterest = "Pinterest"
        case github = "GitHub", npm = "npm", pypi = "PyPI", huggingFace = "Hugging Face"

        var id: String { rawValue }

        static func of(_ room: Following.Room) -> [Target] {
            switch room {
            case .reading: []
            case .media:   [.youtube, .podcasts, .pinterest]
            case .work:    [.github, .npm, .pypi, .huggingFace]
            }
        }

        var handle: HandleBridge? { HandleBridge(rawValue: rawValue) }
        var registry: PackageRegistry? {
            switch self {
            case .npm:  .npm
            case .pypi: .pypi
            default:    nil
            }
        }

        var placeholder: String {
            switch self {
            case .youtube:     String(localized: "@handle or channel link")
            case .podcasts:    String(localized: "Search a show")
            case .pinterest:   String(localized: "A username or board link")
            case .github:      String(localized: "A person or owner/repo")
            case .npm:         String(localized: "A package on npm")
            case .pypi:        String(localized: "A package on PyPI")
            case .huggingFace: String(localized: "An author on Hugging Face")
            }
        }
    }

    let room: Following.Room
    /// GitHub's connect, raised by the room once this one has closed, while
    /// GitHub is not connected.
    var onGitHub: (() -> Void)? = nil
    /// After a follow landed and the tray closed: Apps takes the person to
    /// the room that now lists it (prd §1119); a room is already there.
    var onTracked: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ShellChrome.self) private var chrome: ShellChrome?
    @Environment(BridgeStore.self) private var store: BridgeStore?

    @State private var target: Target
    /// Whether a door picked the app; otherwise a connected GitHub leads.
    private let seatPicked: Bool
    @State private var query = ""
    @State private var hits: [UserSearch.Hit] = []
    @State private var githubHits: [GitHubWatchAdd.Choice] = []
    @State private var busy = false
    @State private var failure: String?
    @FocusState private var fieldFocused: Bool

    /// A name to start from (prd §1186): a video's Follow tile opens the tray
    /// on its channel.
    var initialQuery: String? = nil

    init(room: Following.Room, seat: String? = nil, initialQuery: String? = nil,
         onGitHub: (() -> Void)? = nil, onTracked: (() -> Void)? = nil) {
        self.room = room
        self.initialQuery = initialQuery
        self.onGitHub = onGitHub
        self.onTracked = onTracked
        let picked = seat.flatMap(Target.init(rawValue:)).flatMap { Target.of(room).contains($0) ? $0 : nil }
        self.seatPicked = picked != nil
        _target = State(initialValue: picked ?? Target.of(room).first(where: { $0 != .github }) ?? .youtube)
    }

    var body: some View {
        // AN APP PICKED ON THE WAY IN IS NOT PICKED AGAIN (prd §1303): a +
        // row or an app's door names it, so the tray is that app's, by name,
        // with no chips; the room's own verb still offers them all.
        DSTray(title: seatPicked ? target.rawValue : room.verb, height: 520,
               detents: [.large], scrollsItself: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    if !seatPicked { picker }
                    if target == .podcasts, !hits.isEmpty {
                        ForEach(hits) { hit in hitRow(hit) }
                    }
                    if target == .github, !githubHits.isEmpty {
                        ForEach(githubHits) { choice in
                            GitHubChoiceRow(choice: choice) { Task { await follow(choice) } }
                                .padding(.horizontal, DS.Space.s4)
                        }
                    }
                    if let failure {
                        DSFootnote(Text(verbatim: failure))
                            .padding(.horizontal, DS.Space.s4)
                    }
                }
                .padding(.bottom, 96)
            }
            .scrollDismissesKeyboard(.interactively)
            .dsFindField {
                DSTraySearchField(placeholder: target.placeholder, text: $query, focus: $fieldFocused,
                                  searching: busy, keyboard: target == .podcasts ? .default : .URL,
                                  submitLabel: target == .podcasts ? .search : .go,
                                  onSubmit: { Task { await submit() } })
            }
        }
        .onAppear {
            if let initialQuery, query.isEmpty { query = initialQuery }
            if !seatPicked, githubConnected, Target.of(room).contains(.github) { target = .github }
            fieldFocused = true
        }
        .task(id: target == .podcasts ? query : "") {
            guard target == .podcasts else { return }
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard q.count >= 2 else { hits = []; return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            hits = Array(await HandleBridge.podcasts.search(q).prefix(8))
        }
        .task(id: target == .github ? query : "") {
            // A word searches GitHub; only a tapped row follows (2026-12-06).
            guard target == .github, GitHubWatchAdd.isSearch(query), !DemoMode.isActive else {
                githubHits = []; return
            }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let found = await GitHubWatchAdd.search(query)
            guard !Task.isCancelled else { return }
            githubHits = found
        }
    }

    /// One app at a time, the room's apps in the catalogue's words.
    private var picker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.s2) {
                // GitHub follows here once connected (prd §1300); before
                // that its chip opens GitHub's page, and where the room can't
                // raise it (Apps) the chip is not drawn, as it would do nothing.
                ForEach(Target.of(room).filter { $0 != .github || githubConnected || onGitHub != nil }) { t in
                    Button {
                        if t == .github, !githubConnected, let onGitHub {
                            dismiss()
                            onGitHub()
                            return
                        }
                        withAnimation(DS.Motion.standard) {
                            target = t
                            failure = nil
                            hits = []
                            githubHits = []
                        }
                    } label: {
                        Chip(text: t.rawValue, selected: target == t)
                    }
                    .buttonStyle(PressSpring())
                }
            }
            .padding(.horizontal, DS.Space.s4)
        }
        .padding(.top, DS.Space.s2)
    }

    private func hitRow(_ hit: UserSearch.Hit) -> some View {
        HStack(spacing: DS.Space.s3) {
            WatchFace(url: hit.avatarURL, lettered: hit.displayName)
            Text(verbatim: hit.displayName).dsText(.body17).foregroundStyle(DS.textPrimary).lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Button {
                Task { await track(hit: hit) }
            } label: {
                DSFollowMark(on: false)
            }
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text("Follow \(hit.displayName)"))
        }
        .frame(minHeight: DSFeed.headHeight)
        .padding(.horizontal, DS.Space.s4)
    }

    /// GitHub follows with the account's key, so its chip follows here only
    /// once GitHub is connected.
    private var githubConnected: Bool {
        store?.bridges.contains { $0.name == "GitHub" && $0.status != .paused } ?? false
    }

    // MARK: - Tracking

    private func submit() async {
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !busy else { return }
        if target == .podcasts {
            if let first = hits.first { await track(hit: first) }
            return
        }
        guard !DemoMode.isActive else {
            chrome?.flash(String(localized: "Following works once you leave the demo."))
            return
        }
        busy = true
        defer { busy = false }
        failure = nil
        let name: String
        let added: Int?
        if let bridge = target.handle {
            name = bridge.normalize(raw)
            guard !name.isEmpty else { return }
            bridge.addName(name)
            added = await bridge.refresh(context: modelContext)
            if added == nil, bridge.feedKind?.store.entries
                .first(where: { $0.input.caseInsensitiveCompare(name) == .orderedSame })?.feedURL.isEmpty ?? true {
                bridge.removeName(name, context: modelContext)
                failure = String(localized: "Couldn't find that on \(bridge.rawValue)")
                return
            }
            store?.registerConnected(id: bridge.bridgeID, name: bridge.rawValue,
                                     proof: String(localized: "Synced just now"), can: [bridge.canLine])
        } else if let registry = target.registry {
            name = registry.normalize(raw)
            guard !name.isEmpty, PackageStore.shared.add(registry, name) else {
                failure = String(localized: "Already following \(raw)")
                return
            }
            added = await PackageIngest.refresh(registry, context: modelContext)
            store?.registerConnected(
                id: registry.bridgeID, name: registry.displayName, proof: String(localized: "Synced just now"),
                can: ["Reads the current version of the packages you follow.",
                      "Read-only — it never installs, publishes, or signs in."])
        } else if target == .huggingFace {
            name = HuggingFaceStore.normalize(raw)
            guard !name.isEmpty, HuggingFaceStore.shared.add(name) else {
                failure = String(localized: "Already following \(raw)")
                return
            }
            added = await HuggingFaceIngest.refresh(context: modelContext)
            store?.registerConnected(id: "huggingface", name: "Hugging Face", proof: String(localized: "Synced just now"),
                                     can: ["Reads new models, datasets and Spaces from the authors you follow.",
                                           "Read-only — never publishes, stars, or downloads weights."])
        } else if target == .github {
            // A word searches and shows rows; it never follows on its own.
            if GitHubWatchAdd.isSearch(raw) {
                githubHits = await GitHubWatchAdd.search(raw)
                if githubHits.isEmpty { failure = String(localized: "Nothing on GitHub matches “\(raw)”.") }
                return
            }
            // The verb GitHub's own tray runs (§1030): a person, or a repo.
            guard let outcome = await GitHubWatchAdd.watch(raw, context: modelContext) else {
                failure = String(localized: "Connect GitHub first.")
                return
            }
            guard outcome.added else {
                if case .failed(let words) = outcome.proof { failure = words }
                return
            }
            name = outcome.name ?? raw
            GitHubWatchStore.shared.refresh(context: modelContext)
            added = await TokenIngest.refresh(.github, context: modelContext)
        } else {
            return
        }
        _ = added
        landed(name)
    }

    private func follow(_ choice: GitHubWatchAdd.Choice) async {
        guard !DemoMode.isActive else {
            chrome?.flash(String(localized: "Following works once you leave the demo."))
            return
        }
        guard !busy else { return }
        busy = true
        defer { busy = false }
        failure = nil
        let outcome = await GitHubWatchAdd.follow(choice, context: modelContext)
        guard outcome.added else {
            if case .failed(let words) = outcome.proof { failure = words }
            return
        }
        GitHubWatchStore.shared.refresh(context: modelContext)
        Task { _ = await TokenIngest.refresh(.github, context: modelContext) }
        landed(outcome.name ?? choice.title)
    }

    private func track(hit: UserSearch.Hit) async {
        guard !DemoMode.isActive else {
            chrome?.flash(String(localized: "Following works once you leave the demo."))
            return
        }
        busy = true
        defer { busy = false }
        let bridge = HandleBridge.podcasts
        bridge.add(hit: hit)
        _ = await bridge.refresh(context: modelContext)
        store?.registerConnected(id: bridge.bridgeID, name: bridge.rawValue,
                                 proof: String(localized: "Synced just now"), can: [bridge.canLine])
        landed(hit.displayName)
    }

    /// Says so, and closes onto the list the follow joined.
    private func landed(_ name: String) {
        // The success flash carries the one buzz (prd §1587).
        chrome?.flash(room == .work ? String(localized: "Following \(name)")
                                    : String(localized: "Following \(name)"), tone: .success)
        dismiss()
        onTracked?()
    }
}
