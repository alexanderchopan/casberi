import SwiftUI
import SwiftData

/// What Home's + holds, in the order you are offered it (owner, 2026-12-21):
/// what you can add, then Settings, last. On the menu each is a face and one
/// word; said, it is the thing itself ("A contact"), because the question
/// already says "add" (owner, 2026-12-22).
///
/// **THE + AND SETTINGS ARE ONE THING (owner, 2026-12-23: "in the same way we
/// learned the move and home card are 'one thing', in reality so are settings
/// and the plus menu").** Your face left the card's corner, where it was a
/// second door beside the balance; Settings is the +'s last row, and opens in
/// the chat as every other row does. The goal and Round-ups are one row,
/// Round-ups: "Savings" read as a savings account. The names are plural: what
/// the row opens lists what you have.
///
/// **NO SECOND LINE (owner, 2026-12-24: "we could have the entire menu
/// without subtext").** Most of the grey lines said the name again ("Watchlist"
/// over "Prices"). A name that could not stand alone was made to: Linked
/// accounts, Followed wallets, Round-ups.
enum HomeAddItem: String, CaseIterable, Identifiable {
    case contact, follow, link, subscription, watch, savings, coSigner, tacit, note, settings
    var id: String { rawValue }

    /// Its name, alone on its row.
    var label: String {
        switch self {
        case .contact: String(localized: "Contacts")
        case .follow: String(localized: "Followed wallets")
        case .link: String(localized: "Linked accounts")
        case .subscription: String(localized: "Subscriptions")
        case .watch: String(localized: "Watchlist")
        case .savings: String(localized: "Round-ups")
        case .coSigner: String(localized: "Co-signer")
        case .tacit: String(localized: "Tacit")
        case .note: String(localized: "Notes")
        case .settings: String(localized: "Settings")
        }
    }

    /// Its face on the menu.
    var glyph: String {
        switch self {
        case .contact: "person.2.fill"
        case .follow: "wallet.bifold.fill"
        case .link: "building.columns.fill"
        // Subscriptions' own, as on their tile: what comes round again.
        case .subscription: SubscriptionWords.planGlyph
        case .watch: "chart.line.uptrend.xyaxis"
        case .savings: "target"
        case .coSigner: "key.fill"
        case .tacit, .settings: "" // Tacit's logo and your own face, never a glyph
        case .note: "note.text"
        }
    }

    /// Your reply: the menu's own word (2026-12-23, one reply pattern).
    var words: String { label }

    /// What Casberi asks next.
    @MainActor var ask: String {
        switch self {
        // Every face asks for the new thing; what you have stands under it
        // (owner, 2026-12-22). It said "Here are your contacts".
        case .contact: String(localized: "Add who?")
        case .follow: String(localized: "Which wallet?")
        case .link: String(localized: "Which account?")
        case .subscription: String(localized: "What do you pay for?")
        case .watch: String(localized: "Which token?")
        case .savings: HomeSavings.standing.isEmpty ? String(localized: "Save how?")
            : String(localized: "Change what?")
        case .settings: String(localized: "Change what?")
        case .coSigner: String(localized: "What's its address?")
        case .tacit: YourAccountFacts.coSigners.first
            .map { String(localized: "Connect with your co-signer, \(AddressTail.short($0))?") }
            ?? String(localized: "Your account needs a co-signer first")
        case .note: String(localized: "What's the note?")
        }
    }
}

/// What stands of your savings, each a line said as Savings opens: how far
/// the goal is, and Round-ups while they are on.
@MainActor enum HomeSavings {
    static var roundUps: RoundUps.Setting { YourAccountDemo.isOn ? YourAccountDemo.roundUps : RoundUps.setting }

    static var standing: [String] {
        var out: [String] = []
        if let goal = SavingsGoalStore.shared.shown {
            let saved = SavingsGoal.savedNow()
            let sum = WalletValue.money(goal.dollars)
            out.append(BalancePrivacy.shared.withheld
                ? String(localized: "You're \(SavingsGoal.percent(saved: saved, goal: goal)) of the way to your goal")
                : saved >= goal.dollars ? String(localized: "You reached your goal, \(sum)")
                : String(localized: "You've saved \(WalletValue.money(saved)) of \(sum)"))
        }
        if roundUps.on { out.append(String(localized: "Round-ups is on, to the next $\(roundUps.step)")) }
        return out
    }

    static var goalAsk: String {
        SavingsGoalStore.shared.shown != nil ? String(localized: "New goal?")
            : String(localized: "How much?")
    }

    static var roundUpsAsk: String {
        roundUps.on ? String(localized: "What should they be now?")
            : String(localized: "Round up every buy, send and swap, and earn on the change?")
    }
}

/// What Home hands the + as it opens (`ShellChrome.homeAdding`): the choices,
/// what your account holds, and the two doors out of the thread.
struct HomeAdding {
    let items: [HomeAddItem]
    let held: [WatchTokenSheet.Held]
    /// Your account's page, or the setup it still needs.
    /// The page of an app already linked.
    let openApp: @MainActor (String) -> Void
    let id = UUID()
    /// The row it opens at, its question already asked: Settings, Savings or
    /// Wallets, from a door elsewhere. Nil opens the list.
    var at: HomeAddItem? = nil
    /// One of Home's bubbles opened it: your message is the bubble's own name,
    /// and Contacts asks which, as the list is what you came for.
    var fromBubble = false
    /// With `at` Settings, the step of it a door named: Security.
    var asks: SettingsAsk? = nil
    /// A Safe you sign for, opened, and this phone set up to sign for
    /// another: Wallets lists them (owner, 2026-12-23, as Your accounts left).
    var openSafe: @MainActor (SafeRoster.Safe) -> Void = { _ in }
    var signForAnother: @MainActor () -> Void = {}
    /// You came back to it from a page it opened: it stands at once, where
    /// from a door it rises.
    var standing = false
    /// The last thing Home's chat said, which this thread carries on from.
    var before: (asked: String, told: Text)? = nil
    #if DEBUG
    /// `-homeAddOpen` opens it once a launch.
    @MainActor static var sampled = false
    #endif
}

// MARK: - How it opens

/// **THE + OPENS ON BLACK, AS MOVE DOES (owner, 2026-12-21: "black is the way
/// it needs to be. otherwise it will feel like a different experience").** A
/// cover with nothing drawn behind it, raised without the system's slide: the
/// page's black fades in and the choices rise on it, as Move's cards do. A
/// cover rather than Move's layer because the thread types and raises pages.
/// It reads its own flag, so a press redraws nothing under it.
struct HomeAddCover<Page: View>: ViewModifier {
    @Environment(ShellChrome.self) private var chrome
    @State private var raised: HomeAdding?
    /// The thread, dressed by the shell with what a cover does not inherit.
    @ViewBuilder let page: (_ adding: HomeAdding, _ onCancel: @escaping () -> Void) -> Page

    /// The thread's ✕, and its pull down.
    private func onCancel() { chrome.homeAdding = nil }

    func body(content: Content) -> some View {
        // Read here, not only in the cover's closures: a second thread asked
        // for while the first stands has to redraw it.
        let raised = raised
        return content
            // By which thread, not whether there is one: a link to Settings
            // while the list is up puts one away and asks for another at once.
            .onChange(of: chrome.homeAdding?.id, initial: true) { _, asked in
                let on = asked != nil
                // Read before the thread draws: its body never reads defaults.
                if on { _ = HomeAddPastStore.shared }
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { self.raised = on ? chrome.homeAdding : nil }
            }
            .fullScreenCover(isPresented: Binding(get: { raised != nil },
                                                  set: { if !$0 { onCancel() } })) {
                if let raised {
                    page(raised, onCancel)
                        .id(raised.id)
                        .modifier(PadPhoneColumn(ground: false))
                        .presentationBackground(.clear)
                } else {
                    Color.clear.presentationBackground(.clear)
                }
            }
    }
}

// MARK: - The thread

/// **ADDING IS A CHAT, WHOLE (owner, 2026-12-21: "we want to feel like user
/// can do it all there not navigate to some far corner of the app").** Casberi
/// asks, your answer is a bubble on your side, and the next question comes
/// under it, to the thing itself: "Netflix renews on Friday, $15". What you
/// type goes in the field beside the ✕, where the + stood, as Messages' field
/// stands beside its own +. A tap on an answer goes back to its question.
struct HomeAddChat: View {
    let adding: HomeAdding
    let onCancel: () -> Void

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(HomeRoute.self) private var route
    @Environment(BridgeStore.self) private var bridges
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the conversation stands: the question last asked.
    enum Stage: Equatable {
        case menu
        case contact, follow
        case link, linking(app: String), wallet(app: String), simplefin
        case subscription, price(SubscriptionAddTray.Pick)
        case watch, savings, goal, goalBy(Double), roundUps, coSigner, tacit, note
        case settings, setting(SettingsAsk)
        case done(HomeAddFace?, Text)

        /// Casberi speaks on under its own question: the same side, no air.
        var speaks: Bool {
            switch self {
            case .done, .note, .menu, .settings, .setting: true
            default: false
            }
        }
    }

    private struct PageBox: Equatable { var frame: CGRect; var width: CGFloat }

    /// One bubble already said. An answer keeps the question it answered.
    struct Line: Identifiable, Equatable {
        let id = UUID()
        let words: String
        var answers: Stage?
        /// Your account is not backed up, said with its reply under it.
        var asksBackup = false
    }

    @State private var item: HomeAddItem?
    @State private var stage: Stage = .menu
    @State private var lines: [Line] = []
    @State private var typed = ""
    /// The question asked last; an older one still on its beat is dropped.
    @State private var asking = 0
    /// The question is still on its beat: what answers it waits with it.
    @State private var waiting = false
    /// What was added, for Home's chat to hold once the thread is put away.
    @State private var landing: [HomeAddPast] = []
    /// Which of `landing` a new goal, or new Round-ups, stands in for.
    @State private var landedGoal: UUID?
    @State private var landedRoundUps: UUID?
    /// Earlier adds whose pages still stand.
    @State private var alive: Set<UUID> = []
    /// What you added before is shown; it opens folded.
    @State private var showsEarlier = false
    @Namespace private var flight
    @State private var roundUps = HomeSavings.roundUps
    /// Aave's USDC rate on Base; read as Round-ups is asked, nil until then.
    @State private var baseRate: Double?
    @State private var notes: [Thing] = []
    /// The site an account is made on, raised over the thread: Tacit's, SimpleFIN's.
    @State private var site: Site?
    private enum Site: Hashable, Identifiable { case tacit, simplefin, read(SettingsRead); var id: Self { self } }
    /// A Setup Token on its way to SimpleFIN.
    @State private var claiming = false
    /// A node's address being asked which network it is.
    @State private var asksNode = false
    /// The page of the thing just added, which its bubble opens.
    @State private var lands: (@MainActor () -> Void)?
    @State private var ground = false
    @State private var up = false
    @State private var leaving = false
    /// When the page came up.
    @State private var rose = Date.distantPast
    @State private var fits = true
    /// The page's own box on the screen, down to its safe bottom, and how
    /// far the iPad scales it (`PadPhoneColumn`); 1 on the phone.
    @State private var box: CGRect = .zero
    @State private var scale: CGFloat = 1
    @FocusState private var focused: Bool

    init(adding: HomeAdding, onCancel: @escaping () -> Void) {
        self.adding = adding
        self.onCancel = onCancel
        // Opened at a row, it never shows the list first.
        guard let at = adding.at else { return }
        _item = State(initialValue: at)
        // Every row a page's reply names (2026-12-24): Watchlist, Subscriptions
        // and Linked opened on Settings' plate under their own question.
        var stage: Stage = switch at {
        case .savings: .savings
        case .follow: .follow
        case .watch: .watch
        case .subscription: .subscription
        case .link: .link
        case .contact: .contact
        case .note: .note
        default: .settings
        }
        var lines = Self.opening(at, tapped: !adding.fromBubble)
            + [Line(words: adding.fromBubble && at == .contact ? String(localized: "Which contact?") : at.ask)]
        if adding.fromBubble, at == .link { lines[0] = Line(words: WalletSection.apps.label, answers: .menu) }
        if at == .settings, let asks = adding.asks {
            lines.append(Line(words: asks.words, answers: .settings))
            if let question = asks.question { lines.append(Line(words: question)) }
            stage = .setting(asks)
        }
        _stage = State(initialValue: stage)
        _lines = State(initialValue: lines)
        _ground = State(initialValue: adding.standing)
        _up = State(initialValue: adding.standing)
    }

    /// Your reply, then what stands of it, before the question.
    /// `tapped`: a page's or Home's own reply opened it, so your message is
    /// what that reply said, not the menu's name for it.
    private static func opening(_ item: HomeAddItem, tapped: Bool = false) -> [Line] {
        let words = switch item {
        case .follow where tapped: String(localized: "Follow a wallet")
        case .watch where tapped: String(localized: "Watch a token")
        case .link where tapped: String(localized: "Link an account")
        case .subscription where tapped: SubscriptionWords.track
        default: item.words
        }
        var out = [Line(words: words, answers: .menu)]
        if item == .savings { out += HomeSavings.standing.map { Line(words: $0) } }
        if item == .settings, SettingsStanding.needsBackup {
            out.append(Line(words: String(localized: "Your account isn't backed up"), asksBackup: true))
        }
        return out
    }

    /// The list stands on glass over Home, dimmed (owner, 2026-12-22, of
    /// four drawn: "most like Messages"). Black again once you open Earlier or
    /// pick, where a thread needs its page.
    private var overHome: Bool {
        stage == .menu && !showsEarlier
    }
    /// In a thread the ✕ stands where every page's way out does, on the left,
    /// at the height of the +. Over the list it stands on the + (`plusEdge`).
    private var seat: DSFindSeat {
        let plus = chrome.homePlusFrame
        let side = HomePlusGlyph.side
        guard box.maxY > 0, plus.width > 0 else { return DSFindSeat(leading: DS.Space.s4, side: side, lift: DS.Space.s2, back: stage != .menu) }
        return DSFindSeat(leading: DS.Space.s4, side: side,
                          lift: max(DS.Space.s2, (box.maxY - plus.maxY) / scale), back: stage != .menu)
    }

    /// The +'s own distance from the trailing edge.
    private var plusEdge: CGFloat {
        let plus = chrome.homePlusFrame
        guard box.maxX > 0, plus.width > 0 else { return DS.Space.s4 }
        return max(0, (box.maxX - plus.maxX) / scale)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Black, as Move's menu is (owner, 2026-12-22, of Home blurred
            // behind it for an afternoon: "obviously different experience
            // from when you open Move", and it turned black on typing).
            DS.page.ignoresSafeArea()
                // On the iPad the page is a scaled column; its black is not.
                .padding(DS.isPad ? -PadLayout.phoneColumn : 0)
                .opacity(ground ? (overHome ? Self.dim : 1) : 0)
                .animation(reduceMotion ? nil : DS.Motion.standard, value: overHome)
            Group {
                if stage == .menu { menu } else { thread }
            }
            // The thread runs up under the clock since it keeps what came
            // before: it thins out there, as it does at the foot.
            .overlay(alignment: .top) {
                Color.clear.frame(height: DS.Space.s4)
                    .background {
                        LinearGradient(stops: [.init(color: DS.page, location: 0), .init(color: DS.page, location: 0.7),
                                               .init(color: DS.page.opacity(0), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea(edges: .top)
                    }
                    .opacity(overHome ? 0 : 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .opacity(up ? 1 : 0)
            .offset(y: up || reduceMotion ? 0 : 56)
            foot
        }
        .environment(\.dsFindSeat, seat)
        .background {
            Color.clear
                .onGeometryChange(for: PageBox.self) {
                    PageBox(frame: $0.frame(in: .global), width: $0.size.width)
                } action: { now in
                    // The iPad's column shrinks over the keyboard, which the
                    // seat must not follow: the same width keeps its floor.
                    if DS.isPad, now.frame.width == box.width, now.frame.maxY < box.maxY { return }
                    box = now.frame
                    scale = now.width > 0 ? now.frame.width / now.width : 1
                }
                .ignoresSafeArea(.keyboard)
        }
        .animation(reduceMotion ? nil : DS.Motion.standard, value: stage)
        .onAppear(perform: rise)
        .accessibilityAction(.escape) { close() }
        // An app linked from its page, raised over the thread, is said here.
        .onChange(of: linkedNow) { _, now in
            guard now, let app = linking else { return }
            finish(.app(app), Text("\(HomeThread.figure(app)) is linked"),
                   said: String(localized: "\(app) is linked"), page: .app(app))
        }
        .onChange(of: route.sheet == nil) { _, gone in
            // Closed without linking: the question stands again.
            guard gone, case .linking = stage, !linkedNow else { return }
            back(to: .link)
        }
        // What the list's own tap reads, for a thread opened at Notes.
        .onAppear {
            guard adding.at == .note else { return }
            notes = recentNotes()
            typed = chrome.homeNoteDraft
        }
        #if DEBUG
        .task {
            // `-homeAddPick tacit`: that reply given as the thread opens;
            // `goal` and `roundUps` are Savings' two, a question further in.
            guard adding.at == nil, let named = UserDefaults.standard.string(forKey: "homeAddPick") else { return }
            try? await Task.sleep(for: .milliseconds(700))
            if named == "goal" || named == "roundUps" {
                choose(.savings, beat: false)
                if named == "goal" { askGoal() } else { askRoundUps() }
                return
            }
            guard let pick = HomeAddItem(rawValue: named) else { return }
            choose(pick)
            // `-homeAddSetting security`: with `settings`, that step of it.
            if pick == .settings, let raw = UserDefaults.standard.string(forKey: "homeAddSetting"),
               let step = SettingsAsk(named: raw) {
                try? await Task.sleep(for: .milliseconds(900))
                setting(step, step.words)
            }
            // `-homeAddLinkSample Coinbase`: with `link`, that app picked and,
            // under its page, linked, as a key taken would.
            guard pick == .link, let app = UserDefaults.standard.string(forKey: "homeAddLinkSample") else { return }
            // The demo has it already: put away first, under its own id.
            let id = bridges.bridges.first { $0.name == app }?.id ?? app.lowercased()
            bridges.remove(id)
            try? await Task.sleep(for: .milliseconds(600))
            link(app)
            try? await Task.sleep(for: .seconds(app == SimpleFINShape.source ? 25 : 3))
            bridges.registerConnected(id: id, name: app, proof: "sample")
            try? await Task.sleep(for: .milliseconds(900))
            route.closeConnectForm()
        }
        #endif
    }

    /// A note not sent yet waits for you, until the app is quit.
    private func holdNote() {
        if stage == .note { chrome.homeNoteDraft = typed }
    }

    private func rise() {
        rose = .now
        alive = Set(HomeAddPastStore.shared.shown.filter { $0.page.map(stands) ?? false }.map(\.id))
        guard !up else { return }
        withAnimation(DS.Motion.glide.speed(1.8)) { ground = true }
        withAnimation(DS.Motion.glide.delay(0.07)) { up = true }
    }

    /// It goes the way it came: what it says sinks and is gone, then Home
    /// comes back, so the two are never read through each other. It shrank
    /// into the +, which it no longer opens from. `then` runs on Home.
    private func close(then: (@MainActor () -> Void)? = nil) {
        // Once: a second tap while it sinks would open the next page twice.
        guard !leaving else { return }
        leaving = true
        holdNote()
        focused = false
        // It rose out of a row of Home's: back onto it.
        if then == nil, PageGrow.shared.lower(adding.id, { gone(nil) }) { return }
        withAnimation(DS.Motion.glide.speed(1.8)) { up = false }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            // In a pass of its own: a second animation in the first one's pass
            // ended at once, and the cover was gone before anything had moved.
            withAnimation(DS.Motion.glide.speed(1.8)) { ground = false } completion: { gone(then) }
        }
    }

    private func gone(_ then: (@MainActor () -> Void)?) {
        onCancel()
        let quietly = then != nil
        withAnimation(DS.Motion.standard) { HomeChat.shared.landed(landing, quietly: quietly) }
        guard let then else { return }
        // A sheet asked for while the cover is still leaving is dropped.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            then()
        }
    }

    // MARK: The foot

    private var foot: some View {
        HStack(spacing: DS.Space.s2) {
            // The list came out of the +, so its ✕ is on it: on the left, the
            // + showed dimmed across from it.
            if stage == .menu { Spacer(minLength: 0) }
            Button {
                // **A SECOND TAP ON THE + IS NOT A CLOSE (owner, 2026-12-22:
                // "the plus button not always firing").** The ✕ stands where
                // the + stood: tapped again while the page was slow to rise,
                // it shut the page as it came, as if the + had done nothing.
                guard Date.now.timeIntervalSince(rose) > 0.7 else { return }
                DSHaptic.selection()
                close()
            } label: {
                FootDisc(glyph: "xmark", side: seat.side)
            }
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text("Close"))
            // **BACK, ON EVERY STEP (owner, 2026-12-23: "what is needed on all
            // these settings and quick launch plus menu sections is back
            // button").** The swipe and a tap on your own bubble did it, and
            // nothing on the screen said so. The ✕ keeps the left.
            if stage != .menu {
                Button {
                    DSHaptic.selection()
                    stepBack()
                } label: {
                    FootDisc(glyph: FootDisc.back, side: seat.side)
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Back"))
                .transition(.opacity)
            }
            if stage != .menu { Spacer(minLength: 0) }
        }
        .padding(.leading, seat.leading)
        .padding(.trailing, stage == .menu ? plusEdge : DS.Space.s4)
        .padding(.bottom, seat.lift)
        .opacity(up ? 1 : 0)
    }

    // MARK: The choices

    /// Asked at the foot, by the thumb; it scrolls once it does not fit.
    private var menu: some View {
        ScrollView {
            // **FACES, NOT SENTENCES (owner, 2026-12-22: "yes that is
            // good").** Eight bubbles were a wall. The choices are faces with
            // one word each, as Messages' own drawer is; the sentence is
            // only what you said, once you have picked.
            VStack(alignment: .trailing, spacing: DS.Space.s3) {
                earlier
                faces
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s4)
        }
        .defaultScrollAnchor(.bottom)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height <= $0.containerSize.height } action: { _, now in fits = now }
        .scrollDismissesKeyboard(.interactively)
        // **NO FIELD ON THE LIST (owner, 2026-12-23: "why not remove the
        // search bar part").** It read as a search that did nothing.
        .dsFindField { Color.clear.frame(height: seat.lift + seat.side) }
        // The black closes it, as Move's does: a tap on it, or a pull down.
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .accessibilityAction(.escape) { close() }
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            if fits, drag.translation.height > 60 { close() }
        })
        .transition(.opacity)
    }

    /// **A LIST ON GLASS, OUT OF THE + (owner, 2026-12-22, of a canvas of
    /// four: the grid of faces "feels like a launcher"; a list reads as
    /// choices, and on glass it is "most like Messages").** Each choice is its
    /// face and its name.
    private var faces: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(adding.items) { item in
                Button {
                    DSHaptic.selection()
                    choose(item)
                } label: {
                    HStack(spacing: DS.Space.s3) {
                        Color.clear
                            .frame(width: DS.Mark.row, height: DS.Mark.row)
                            .background(DS.textPrimary.opacity(0.08), in: Circle())
                            .overlay {
                                // Tacit's face is always its logo (owner, 2026-12-22).
                                if item == .tacit {
                                    BridgeIcon(name: TacitAccount.name, size: DS.Face.row, circular: true)
                                } else if item == .settings {
                                    YouFace(size: DS.Mark.row)
                                } else {
                                    Image(systemName: item.glyph)
                                        .dsMarkGlyph(DS.Mark.row)
                                        .foregroundStyle(DS.newInk)
                                }
                            }
                        Text(verbatim: item.label)
                            .dsText(.heading20).foregroundStyle(DS.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, DS.Space.s3)
                    .frame(minHeight: MoveSentence.factHeight + DS.Space.s2)
                    .contentShape(Rectangle())
                    // The row you tap is the reply it becomes.
                    .modifier(HomeAddFlies(item: item, flight: flight, source: stage == .menu))
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text(verbatim: item.label))
            }
        }
        .padding(.vertical, DS.Space.s2)
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : Self.listWide, alignment: .leading)
        .dsGlass(cornerRadius: DSFindSeat.height / 2, tint: PlaceTabBar.lens)
        // **OUT OF THE + (owner, 2026-12-22: "why aren't ours smoother").**
        // The list grows from the + at the right foot; closing, it goes back.
        .scaleEffect(up || reduceMotion ? 1 : 0.3, anchor: .bottomTrailing)
        .animation(reduceMotion ? nil : up ? DS.Motion.folder : DS.Motion.glide.speed(1.6), value: up)
        .frame(maxWidth: .infinity, alignment: .trailing)
        // Its edge is the ✕'s, under it.
        .padding(.trailing, plusEdge - DS.Space.s4)
    }
    /// The list's width: its longest line and air, short of the far side.
    private static let listWide: CGFloat = 300
    /// How dark Home stands behind the list.
    private static let dim: Double = 0.68

    // MARK: Earlier

    /// **THE THREAD STAYS (owner, 2026-12-22: "keep the thread").** What you
    /// added before, above the question: a day's grey line, your reply, the
    /// thing it made. One that still has a page opens it.
    @ViewBuilder private var earlier: some View {
        let days = HomeAddPastRules.days(HomeAddPastStore.shared.shown)
        // **FOLDED AT REST (owner, 2026-12-22):** the page opens on the
        // question alone; one grey word brings back what came before.
        if !days.isEmpty, !showsEarlier {
            Button {
                DSHaptic.selection()
                withAnimation(reduceMotion ? nil : DS.Motion.standard) { showsEarlier = true }
            } label: {
                Text("Earlier").dsText(.label15).foregroundStyle(DS.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Space.s3)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
        } else if !days.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                ForEach(days, id: \.day) { day in
                    Text(verbatim: Self.stamp(day.day))
                        .dsText(.label15).foregroundStyle(DS.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, DS.Space.s3)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(day.adds) { one in
                        bubble(one.asked)
                            .padding(.leading, DS.Space.s8)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        let face = one.face.map(HomeAddFace.init)
                        if let page = one.page, alive.contains(one.id) {
                            Button {
                                DSHaptic.selection()
                                opens(page)()
                            } label: { ending(face, Text(verbatim: one.ended), opens: true) }
                            .buttonStyle(PressSpring())
                            .accessibilityHint(Text("Opens its page"))
                        } else {
                            ending(face, Text(verbatim: one.ended), opens: false)
                        }
                    }
                }
            }
            .padding(.bottom, DS.Space.s3)
        }
    }

    /// "Today", "Yesterday", else "December 12".
    private static func stamp(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return said(day)
    }

    /// Whether the page an earlier add made is still there to open.
    private func stands(_ page: HomeAddPast.Page) -> Bool {
        switch page {
        case .wallet, .plans, .contact: return true
        case .app(let name): return isYours(name)
        case .token(let id): return Watchlist.shared.contains(id)
        case .note(let id):
            var ask = FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id })
            ask.fetchLimit = 1
            return ((try? modelContext.fetch(ask)) ?? []).live.isEmpty == false
        }
    }

    /// The page of a thing added, from the thread.
    private func opens(_ page: HomeAddPast.Page) -> @MainActor () -> Void {
        switch page {
        case .wallet(let address): return { close { chrome.landOnAccount(address) } }
        case .app(let name): return { close { adding.openApp(name) } }
        case .token(let id):
            return {
                close {
                    chrome.openWallet()
                    chrome.watchedTokenID = id
                    chrome.walletSection = .watchedToken
                }
            }
        case .plans:
            return {
                close {
                    chrome.openWallet()
                    chrome.walletSection = .subscriptions
                }
            }
        case .contact(let name): return { close { route.push(.contacts(name)) } }
        // Over the thread, as the notes under the question open.
        case .note(let id): return { chrome.editNote(id, typing: false) }
        }
    }

    // MARK: What is said

    @ViewBuilder private var thread: some View {
        Group {
            switch stage {
            case .contact:
                ContactsPage(query: "").inThread(said, added: contactKept)
            case .follow, .wallet:
                WalletFollowSheet().inThread(said, safes: stage == .follow ? AnyView(safes) : nil, opens: { address in
                    // One you follow opens (owner, 2026-12-23); Which wallet?
                    // still takes it as the answer.
                    guard stage == .follow else { return false }
                    close { chrome.landOnAccount(address) }
                    return true
                }) { address, name in
                    answer(name)
                    finish(.wallet(address), Text("Following \(HomeThread.figure(name))"),
                           said: String(localized: "Following \(name)"), page: .wallet(address))
                }
            case .watch:
                WatchTokenSheet(held: adding.held).inThread(said) { symbol, price in
                    answer(symbol)
                    let id = Watchlist.shared.tokens.last { $0.symbol == symbol }?.id
                    finish(.token(symbol), price.map { Text("Watching \(symbol), \(HomeThread.figure($0))") }
                           ?? Text("Watching \(HomeThread.figure(symbol))"),
                           said: price.map { String(localized: "Watching \(symbol), \($0)") }
                               ?? String(localized: "Watching \(symbol)"),
                           page: id.map { .token($0) })
                }
                .opening { id in opens(.token(id))() }
            case .subscription:
                SubscriptionAddTray().inThread(said, pick: { pick in
                    answer(pick.name)
                    ask(String(localized: "How much is it?"), .price(pick))
                }, added: { answer($0.name); tracked($0) })
                .opening { opens(.plans)() }
            case .price(let pick):
                SubscriptionAddTray(prefill: pick).inThread(said, pick: { _ in }, added: {
                    answer($0.amount == 0 ? SubscriptionWords.free : Self.money($0.amount, $0.currency))
                    tracked($0)
                })
            case .coSigner:
                // **SECURITY'S OWN FIELD, HERE (owner, 2026-12-22: "why can't
                // it just embed same thing that account has").** One piece
                // of code adds a key; the + only stands it under its question.
                HomeAddCoSigner(head: said) { owner in
                    let who = AddressTail.short(owner)
                    answer(who)
                    finish(nil, Text("\(HomeThread.figure(who)) is your co-signer"),
                           said: String(localized: "\(who) is your co-signer"))
                }
            case .link, .linking:
                HomeAddAccounts(head: said, pick: link)
            default:
                talk
            }
        }
        .environment(\.threadPlates, true)
        .transition(arrives)
        // Every page swipes right to the one it came from.
        .simultaneousGesture(DragGesture(minimumDistance: 30, coordinateSpace: .global).onEnded { drag in
            guard !chrome.sidewaysFrame.contains(drag.startLocation) else { return }
            if drag.translation.width > 90, abs(drag.translation.height) < 60 { stepBack() }
        })
    }

    /// The Safes you hold a key to, and the way to sign for one more. Only
    /// with an account, whose key signs.
    @ViewBuilder private var safes: some View {
        if YourAccountDemo.shownAddress != nil {
            WalletUnsignedSection(part: .lines, onOpenSafe: { safe in close { adding.openSafe(safe) } },
                                  onSignForAnother: { close { adding.signForAnother() } })
        }
    }

    /// A conversation with nothing to search: the bubbles, what you can
    /// answer with, and the field at the foot where words are wanted.
    private var talk: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    said
                    // Your side answers a line below, as a reply does.
                    if !waiting {
                        answers.padding(.horizontal, DS.Space.s4)
                            .padding(.top, stage.speaks ? 0 : DS.Space.s2)
                            .transition(.opacity)
                    }
                    Color.clear.frame(height: DS.Space.s4).id("end")
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .dsFindField {
                if let field { composer(field) } else { Color.clear.frame(height: seat.lift + seat.side) }
            }
            .onChange(of: stage) { _, _ in follow(reader) }
            .onChange(of: focused) { _, _ in follow(reader) }
        }
        .sheet(item: $site) { site in
            switch site {
            case .tacit:
                AztecBrowserView(url: TacitSite.url, ethereum: true, throughTor: true,
                                 onlyCoSigner: YourAccountFacts.coSigners.first)
                    .presentationDragIndicator(.visible)
            case .simplefin:
                if let url = URL(string: SimpleFINShape.createURL) {
                    DSWebSheet(url: url) { self.site = nil }
                }
            case .read(let page):
                SettingsReadSheet(page: page).presentationDragIndicator(.visible)
            }
        }
    }

    /// The newest line stays in view as the thread and the keyboard grow.
    private func follow(_ reader: ScrollViewProxy) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(reduceMotion ? nil : DS.Motion.standard) { reader.scrollTo("end", anchor: .bottom) }
        }
    }

    /// Added: an answer can no longer be changed here, or it would add a
    /// second one. A goal and Round-ups replace themselves, so theirs can.
    private var settled: Bool {
        guard case .done = stage else { return false }
        return item != .savings
    }

    /// Everything said so far, at the head of every step.
    private var said: AnyView {
        // **AIR BETWEEN SPEAKERS (owner, 2026-12-22: "some spacing between the
        // questions and replies").** A reply sits a step under its question,
        // and the next question two steps under that, as Messages parts turns.
        AnyView(VStack(alignment: .leading, spacing: DS.Space.s3) {
            // Home's own last words, so this reads on from them. Settings is
            // a page of its own.
            if let before = adding.before, item != .settings {
                bubble(before.asked)
                    .padding(.leading, DS.Space.s8)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                told("", before.told).padding(.bottom, DS.Space.s3)
            }
            ForEach(Array(lines.enumerated()), id: \.element.id) { i, line in
                if let at = line.answers, !settled {
                    // Your pick flew here from its place on the menu. Two of
                    // yours together stand close, with no question between.
                    picked(line.words, flies: at == .menu && i == 0 ? item : nil) { back(to: at, from: line.id) }
                        .accessibilityHint(Text("Choose something else"))
                        .padding(.bottom, lines.dropFirst(i + 1).first?.answers == nil ? DS.Space.s3 : 0)
                } else if line.answers != nil {
                    bubble(line.words)
                        .padding(.leading, DS.Space.s8)
                        .padding(.bottom, DS.Space.s3)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else if line.asksBackup {
                    // Security says it itself once you are there.
                    if stage == .settings { backupAsk(line.words).transition(arrives) }
                } else {
                    told(line.words).transition(arrives)
                }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s2)
        .padding(.bottom, DS.Space.s3))
    }

    /// What you can answer with, under the question.
    @ViewBuilder private var answers: some View {
        VStack(alignment: .trailing, spacing: DS.Space.s2) {
            // **DEALT, NOT ALL AT ONCE (owner, 2026-12-22, asked to tighten
            // the motion):** each answer lands a beat after the one over it,
            // as Home's bubbles do; they came with their question in one fade.
            Group(subviews: choices) { each in
                ForEach(Array(each.enumerated()), id: \.element.id) { i, one in
                    one.modifier(HomeAddDealt(order: i))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder private var choices: some View {
        switch stage {
        case .settings: settingsPlate
        case .setting(let step):
            SettingsStep(ask: step, go: { setting($0, $1) }, settle: settle, say: say, read: { site = .read($0) })
        case .savings: savingsAsk
        case .goal: goalAsk
        case .goalBy(let sum): goalBy(sum)
        case .roundUps: roundUpsAsk
        case .tacit: tacit
        case .simplefin: simplefin
        case .note: recent
        case .done(let face, let words): done(face, words)
        default: EmptyView()
        }
    }

    // MARK: The end

    /// **IT ENDS ON THE THING ITSELF (owner, 2026-12-21),** said with its own
    /// face, never "Done"; and the way to add one more of the same.
    @ViewBuilder private func done(_ face: HomeAddFace?, _ words: Text) -> some View {
        // **WHAT HAS A PAGE OPENS IT (owner, 2026-12-21: "you should be able
        // to tap it and see their page").** A > says so, as on Home.
        if let lands {
            Button {
                DSHaptic.selection()
                lands()
            } label: { ending(face, words, opens: true) }
            .buttonStyle(PressSpring())
            .accessibilityHint(Text("Opens its page"))
        } else {
            ending(face, words, opens: false)
        }
        // One quiet line where it fits (owner, 2026-12-22): they stood
        // stacked, a second menu under the ending.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { after }
            VStack(alignment: .trailing, spacing: 0) { after }
        }
    }

    @ViewBuilder private var after: some View {
        if let item, [.contact, .follow, .link, .subscription, .watch, .note].contains(item) {
            quiet(String(localized: "Add another")) { choose(item) }
        }
        if item == .note {
            quiet(String(localized: "All notes")) {
                close {
                    ActivitySeen.shared.leavingForPage()
                    route.push(.notes)
                }
            }
        }
        if !adding.items.isEmpty {
            quiet(String(localized: "Something else")) { withAnimation(DS.Motion.standard) { restart() } }
        }
    }

    private func ending(_ face: HomeAddFace?, _ words: Text, opens: Bool) -> some View {
        HStack(alignment: .bottom, spacing: DS.Space.s2) {
            if let face {
                face.frame(width: DS.Mark.row, height: DS.Mark.row).accessibilityHidden(true)
            }
            HStack(spacing: DS.Space.s2) {
                words.dsText(.body20).foregroundStyle(DS.newsInk)
                    .fixedSize(horizontal: false, vertical: true)
                if opens { HomeOpens() }
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.says())
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Asking and answering

    private func choose(_ item: HomeAddItem, beat: Bool = true) {
        self.item = item
        typed = ""
        lines = Self.opening(item)
        let next: Stage = switch item {
        case .contact: .contact
        case .follow: .follow
        case .link: .link
        case .subscription: .subscription
        case .watch: .watch
        case .savings: .savings
        case .settings: .settings
        case .coSigner: .coSigner
        case .tacit: .tacit
        case .note: .note
        }
        if item == .note { notes = recentNotes() }
        ask(item.ask, next, beat: beat)
        if item == .note { typed = chrome.homeNoteDraft }
    }

    /// **THE QUESTION COMES A BEAT AFTER YOUR REPLY (owner, 2026-12-22),** as
    /// an answer does in Messages, with one soft tap. Its page stands at
    /// once: nothing waits on the beat. Under Reduce Motion it is there.
    private func ask(_ question: String, _ next: Stage, beat: Bool = true) {
        typed = ""
        stage = next
        asking += 1
        let mine = asking
        // The field of the page before is still mounted in this pass, and
        // would take the focus and leave with it: the new one is asked for
        // once it stands.
        focused = false
        if field != nil {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(80))
                if asking == mine, field != nil { focused = true }
            }
        }
        guard beat, !reduceMotion else { lines.append(Line(words: question)); return }
        waiting = true
        Task { @MainActor in
            // Longer than your reply's trip up the page, so it lands first.
            try? await Task.sleep(for: .milliseconds(420))
            guard asking == mine, stage == next else { return }
            // Answered inside the beat: the question still stands over its answer.
            let at = lines.firstIndex { $0.answers == next } ?? lines.endIndex
            withAnimation(DS.Motion.standard) {
                lines.insert(Line(words: question), at: at)
                waiting = false
            }
            DSHaptic.tap()
        }
    }

    private func answer(_ words: String) {
        lines.append(Line(words: words, answers: stage))
    }

    /// `said`: the ending in plain words, for the thread to keep and Home to
    /// say. `page`: the page the thing has.
    private func finish(_ face: HomeAddFace?, _ words: Text, said: String, page: HomeAddPast.Page? = nil) {
        lands = page.map(opens)
        let asked = lines.first?.words ?? item?.words ?? ""
        let one = HomeAddPast(asked: asked, ended: said, face: face?.past, page: page)
        HomeAddPastStore.shared.keep(one)
        // A goal and Round-ups each replace themselves, so the last stands.
        if item == .savings {
            if case .roundUps = stage {
                landing.removeAll { $0.id == landedRoundUps }
                landedRoundUps = one.id
            } else {
                landing.removeAll { $0.id == landedGoal }
                landedGoal = one.id
            }
        }
        landing.append(one)
        asking += 1
        waiting = false
        focused = false
        typed = ""
        DSHaptic.success()
        stage = .done(face, words)
    }

    private func restart() {
        holdNote()
        typed = ""
        focused = false
        lines = []
        item = nil
        asking += 1
        waiting = false
        alive = Set(HomeAddPastStore.shared.shown.filter { $0.page.map(stands) ?? false }.map(\.id))
        stage = .menu
    }

    /// The first page is the list, or Home where one of its bubbles opened this.
    private func toStart() {
        if adding.at != nil { close() } else { restart() }
    }

    /// The page before this one, a step at a time; the list, once a thing is
    /// added, since what was done is not unsaid.
    private func stepBack() {
        if case .done = stage { toStart(); return }
        guard let last = lines.last(where: { $0.answers != nil }),
              let at = last.answers else { toStart(); return }
        back(to: at, from: last.id)
    }

    /// Back to the question an answer was given to, that answer unsaid.
    /// `from`: the answer tapped, where one question was answered twice.
    private func back(to at: Stage, from line: UUID? = nil) {
        guard at != .menu, let index = lines.firstIndex(where: { line == nil ? $0.answers == at : $0.id == line })
        else { toStart(); return }
        lines.removeSubrange(index...)
        typed = ""
        asking += 1
        waiting = false
        stage = at
        focused = field != nil
    }

    // MARK: Typing an answer

    private struct Field {
        let placeholder: String
        var keyboard: UIKeyboardType = .default
        var capitals: TextInputAutocapitalization = .never
        var long = false
    }

    private var field: Field? {
        switch stage {
        case .goal: Field(placeholder: String(localized: "Amount"), keyboard: .decimalPad)
        case .note: Field(placeholder: String(localized: "Note"), capitals: .sentences, long: true)
        case .simplefin where !claiming: Field(placeholder: String(localized: "Setup Token"))
        case .setting(.name): Field(placeholder: String(localized: "Name"), capitals: .words)
        case .setting(.node(let key)):
            Field(placeholder: OwnNodeLine.all.first { $0.id == key }?.prompt ?? OwnNode.fieldPrompt, keyboard: .URL)
        default: nil
        }
    }

    private var takesPaste: Bool {
        if case .setting(.node) = stage { return true }
        return stage == .simplefin
    }

    private var ready: Bool { !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The field at the foot, beside the ✕: what you type is said, not saved
    /// from a form.
    private func composer(_ field: Field) -> some View {
        HStack(alignment: .bottom, spacing: DS.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                TextField(field.placeholder, text: $typed, axis: field.long ? .vertical : .horizontal)
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .tint(DS.pickInk)
                    .lineLimit(field.long ? 1...6 : 1...1)
                    .textInputAutocapitalization(field.capitals)
                    .autocorrectionDisabled(!field.long)
                    .keyboardType(field.keyboard)
                    .submitLabel(.send)
                    .onSubmit { if ready { send() } }
                    .focused($focused)
            }
            .padding(.vertical, DS.Space.s3)
            // A token or a node's address is copied, never typed: one tap
            // pastes it and sends it.
            if !ready, takesPaste, UIPasteboard.general.hasStrings {
                PasteButton(payloadType: String.self) { strings in
                    if let token = strings.first { typed = token; send() }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .tint(DS.pickInk)
                .frame(minWidth: DS.Hit.min, minHeight: DS.Hit.min)
                .padding(.bottom, DS.Space.hair)
            }
            if ready {
                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .dsGlyph(.body, weight: .bold)
                        .foregroundStyle(DS.onPickInk)
                        .frame(width: DS.Mark.row + DS.Space.s1, height: DS.Mark.row + DS.Space.s1)
                        .background(DS.pickInk, in: Circle())
                        .dsTapTarget(Circle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Send"))
                .padding(.bottom, DS.Space.s1)
                .transition(.opacity)
            }
        }
        .padding(.leading, DS.Space.s4)
        .padding(.trailing, DS.Space.s2)
        .dsGlass(cornerRadius: DSFindSeat.height / 2)
        .padding(.leading, seat.field)
        .padding(.trailing, DS.Space.s4)
        .padding(.bottom, seat.fieldLift)
        .animation(DS.Motion.standard, value: ready)
    }

    private func send() {
        guard ready else { return }
        let words = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        switch stage {
        case .goal:
            guard let sum = SavingsGoal.dollars(typed: words) else { return }
            answer(WalletValue.money(sum))
            ask(String(localized: "By when?"), .goalBy(sum))
            return
        case .note:
            keepNote(words)
        case .simplefin:
            claim(words)
            return
        case .setting(.name):
            guard let name = ProfileStore.preparedName(words) else { return }
            ProfileStore.shared.name = name
            settle(name, String(localized: "Hello, \(name)"), .you)
            return
        case .setting(.node(let key)):
            askNode(key, words)
            return
        default: break
        }
        // Return puts the keyboard away; the next question brings it straight back.
        guard field != nil else { return }
        focused = true
        Task { @MainActor in if field != nil { focused = true } }
    }

    // MARK: A contact

    /// Kept from New contact, on the Contacts you already have.
    private func contactKept(_ name: String, _ reach: String) {
        var face = HomeAddFace.person(name)
        if case .wallet(let address)? = NewContact.reach(reach) { face = .wallet(address) }
        answer(name)
        finish(face, Text("\(HomeThread.figure(name)) is in your contacts"),
               said: String(localized: "\(name) is in your contacts"), page: .contact(name))
    }

    // MARK: An account

    private func isYours(_ name: String) -> Bool {
        bridges.bridges.contains { $0.name == name && $0.status != .paused }
    }

    /// The app being linked, on its own page or here.
    private var linking: String? {
        switch stage {
        case .linking(let app): app
        case .simplefin: SimpleFINShape.source
        default: nil
        }
    }

    private var linkedNow: Bool { linking.map(isYours) ?? false }

    /// The app's own sign-in or key page is the one thing that rises over the
    /// thread (`MainSurface.raisedSheet`); an app read from a wallet asks which.
    private func link(_ app: String) {
        if isYours(app) {
            guard !leaving else { return }
            // Straight onto its page, out of the row you picked.
            if PageGrow.shared.through(LinkList.row(app), leave: { leaving = true; focused = false; onCancel() },
                                       then: { adding.openApp(app) }) { return }
            close { adding.openApp(app) }
            return
        }
        answer(app)
        if app == SimpleFINShape.source {
            lines.append(Line(words: String(localized: "SimpleFIN connects your bank")))
            ask(String(localized: "About $1.50 a month, to them"), .simplefin)
            focused = false
            return
        }
        switch BridgeRouter.destination(forOffer: app) {
        case .wallet?:
            ask(String(localized: "Which wallet does \(app) use?"), .wallet(app: app))
        case .some:
            stage = .linking(app: app)
            route.openSetup(forOffer: app)
        case nil:
            guard let offer = BridgeCatalog.offers.first(where: { $0.name == app }) else { return }
            stage = .linking(app: app)
            BridgeConnect.connect(offer, store: bridges, context: modelContext) { ok in
                guard !ok else { return }
                back(to: .link)
                chrome.flash(String(localized: "Couldn't connect \(app)."), tone: .failure)
            }
        }
    }

    // MARK: SimpleFIN

    /// **YOUR BANK, SET UP HERE (owner, 2026-12-21: "a simplefin way to set up
    /// like we do human passport and tacit"):** its site rises over the thread,
    /// and the Setup Token it gives you is pasted in the field.
    @ViewBuilder private var simplefin: some View {
        if claiming {
            DSSpinner()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Text("Claiming the token…"))
        } else {
            DSAskButton(word: String(localized: "Open SimpleFIN")) { site = .simplefin }
            told(String(localized: "Connect your bank there, paste the token here"))
                .padding(.top, DS.Space.s2)
        }
    }

    /// The token itself is never said back: it opens your bank's reads.
    private func claim(_ token: String) {
        guard !claiming else { return }
        answer(String(localized: "Setup Token"))
        typed = ""
        focused = false
        claiming = true
        Task { @MainActor in
            let outcome = await SimpleFINConnect.connect(token)
            claiming = false
            if let sentence = SimpleFINConnect.sentence(outcome) {
                if stage == .simplefin { lines.append(Line(words: sentence)) }
                return
            }
            // Now yours, which ends the thread (`linkedNow`); its first read follows.
            SimpleFINWatch.registerBridge(store: bridges)
            _ = await SimpleFINIngest.refresh(context: modelContext, force: true)
            SimpleFINWatch.registerBridge(store: bridges)
        }
    }

    // MARK: A subscription

    private func tracked(_ kept: Subscriptions.Manual) {
        let next = Subscriptions.nextRenewal(anchor: kept.anchor, yearly: kept.yearly, now: .now)
        let price = kept.amount == 0 ? SubscriptionWords.free : Self.money(kept.amount, kept.currency)
        finish(.plan(kept.name), Text("\(kept.name) renews on \(Self.said(next)), \(HomeThread.figure(price))"),
               said: String(localized: "\(kept.name) renews on \(Self.said(next)), \(price)"), page: .plans)
        Task { await SubscriptionsReading.shared.refresh(modelContext) }
    }

    // MARK: Settings

    /// **NOT BACKED UP IS SAID, AND ANSWERED (owner, 2026-12-23).** The one
    /// thing Settings has to say leads it, as Home asks it: the words that
    /// ask in amber, your reply under them.
    private func backupAsk(_ words: String) -> some View {
        VStack(alignment: .trailing, spacing: DS.Space.s3) {
            told(words, Text("Your account \(Text("isn't backed up").fontWeight(.medium).foregroundStyle(DS.attentionInk))"))
            DSAskButton(word: String(localized: "Back up")) { setting(.security, SettingsAsk.security.words) }
        }
        .padding(.bottom, DS.Space.s3)
    }

    private var settingsPlate: some View {
        #if DEBUG || TESTS
        SettingsPlate(go: { setting($0, $1) }, createAccount: { close { chrome.moveTray = true } },
                      tests: { close { PhoneTestsWindow.show(in: chrome) } })
        #else
        SettingsPlate(go: { setting($0, $1) }, createAccount: { close { chrome.moveTray = true } })
        #endif
    }

    /// **A SETTING IS THE NEXT STEP, NEVER A PAGE (owner, 2026-12-23: "they
    /// need to be embedded not some separate world of a page you go to").**
    /// The row you tapped is your bubble; its question, where it has one,
    /// comes under it, and what it holds stands in place.
    private func setting(_ step: SettingsAsk, _ words: String) {
        answer(words)
        // Export keys stays on Security's own reading: no beat, which would
        // take the plate away and read every network again.
        if let question = step.question {
            ask(question, .setting(step), beat: step != .exportKeys)
        } else {
            stand(at: .setting(step))
        }
    }

    /// A step with nothing to ask.
    private func stand(at next: Stage) {
        typed = ""
        focused = false
        asking += 1
        waiting = false
        stage = next
    }

    /// Answered: your words, what came of them, and the step it belongs to.
    private func settle(_ words: String, _ said: String, _ step: SettingsAsk) {
        answer(words)
        lines.append(Line(words: said))
        stand(at: .setting(step))
    }

    /// A result that lands while you stand somewhere in Settings.
    private func say(_ words: String) {
        guard item == .settings else { return }
        withAnimation(DS.Motion.standard) { lines.append(Line(words: words)) }
    }

    /// Your node, asked for its network before it is used: the
    /// answer is a line, and one that fails leaves the question standing.
    private func askNode(_ key: Int, _ words: String) {
        guard !asksNode, let line = OwnNodeLine.all.first(where: { $0.id == key }) else { return }
        let model = OwnNodeModel.shared
        answer(OwnNodeLine.host(words))
        typed = ""
        asksNode = true
        model.verdicts[key] = nil
        model.typed[key] = words
        Task { @MainActor in
            await line.check()
            asksNode = false
            guard stage == .setting(.node(key)), let verdict = model.verdicts[key] else { return }
            let said = line.said(verdict)
            lines.append(Line(words: said.text))
            if said.ok { stand(at: .setting(.nodes)) } else { model.typed[key] = nil; focused = true }
        }
    }

    // MARK: Savings

    /// The goal and Round-ups, one row since 2026-12-23: both put money away.
    @ViewBuilder private var savingsAsk: some View {
        let goal = SavingsGoalStore.shared.shown != nil ? String(localized: "Change the goal") : String(localized: "Set a goal")
        reply(goal) { askGoal(goal) }
        let change = roundUps.on ? String(localized: "Change Round-ups") : String(localized: "Turn on Round-ups")
        reply(change) { askRoundUps(change) }
    }

    private func askGoal(_ words: String = String(localized: "Set a goal")) {
        answer(words)
        ask(HomeSavings.goalAsk, .goal)
    }

    private func askRoundUps(_ words: String = String(localized: "Turn on Round-ups")) {
        answer(words)
        ask(HomeSavings.roundUpsAsk, .roundUps)
    }

    // MARK: A goal

    /// **THE GOAL IS A CONVERSATION (owner, 2026-12-22):** the sum is typed
    /// as your reply, then "By when?" with a day to tap. It was a form under
    /// the question. Nothing here moves money.
    @ViewBuilder private var goalAsk: some View {
        if SavingsGoalStore.shared.goal != nil {
            quiet(String(localized: "Remove goal")) {
                withAnimation(DS.Motion.standard) { SavingsGoalStore.shared.set(nil) }
                answer(String(localized: "Remove goal"))
                finish(nil, Text("Your goal is removed"), said: String(localized: "Your goal is removed"))
            }
        }
    }

    @ViewBuilder private func goalBy(_ sum: Double) -> some View {
        reply(String(localized: "No date")) { keepGoal(sum, by: nil, saying: String(localized: "No date")) }
        ForEach([3, 6, 12], id: \.self) { months in
            if let day = Calendar.current.date(byAdding: .month, value: months, to: .now) {
                let words = months == 12 ? String(localized: "In a year") : String(localized: "In \(months) months")
                reply(words) { keepGoal(sum, by: day, saying: words) }
            }
        }
    }

    private func keepGoal(_ dollars: Double, by: Date?, saying: String) {
        let goal = SavingsGoal.Goal(dollars: dollars, by: by)
        withAnimation(DS.Motion.standard) { SavingsGoalStore.shared.set(goal) }
        answer(saying)
        let money = WalletValue.money(dollars)
        let sum = HomeThread.figure(money)
        guard let by else {
            finish(nil, Text("Your goal is \(sum)"), said: String(localized: "Your goal is \(money)"))
            return
        }
        if let weekly = SavingsGoal.weekly(goal: dollars, saved: SavingsGoal.savedNow(), by: by, now: .now) {
            finish(nil, Text("Your goal is \(sum) by \(Self.said(by)), \(weekly)"),
                   said: String(localized: "Your goal is \(money) by \(Self.said(by)), \(weekly)"))
        } else {
            finish(nil, Text("Your goal is \(sum) by \(Self.said(by))"),
                   said: String(localized: "Your goal is \(money) by \(Self.said(by))"))
        }
    }

    // MARK: Round-ups

    /// **ROUND-UPS IS TWO REPLIES (owner, 2026-12-22):** it was a settings
    /// page under a chat line, a switch and a pick. The sum is your answer;
    /// off is the quiet word under it, where they are on.
    @ViewBuilder private var roundUpsAsk: some View {
        ForEach([1, 5], id: \.self) { step in
            let words = String(localized: "To the next $\(step)")
            reply(words) { keepRoundUps(on: true, step: step, saying: words) }
        }
        if roundUps.on {
            quiet(String(localized: "Turn off")) {
                keepRoundUps(on: false, step: roundUps.step, saying: String(localized: "Turn off"))
            }
        }
        // What the change earns and when it turns private, each rate read
        // live (`MoneyPlate.roundUps`). It stood on Round-ups' own tray.
        told(MoneyPlate.roundUps(
            baseRate: baseRate,
            privateRate: DemoMode.isActive ? 0.0379 : PrivateMoneyStore.shared.yieldRate(symbol: "USDC"),
            privateFee: DemoMode.isActive ? "20" : PrivateMoneyStore.shared.yieldFeePercent(symbol: "USDC")))
            .padding(.top, DS.Space.s2)
            .task {
                if PrivateMove.available { await PrivateMoneyStore.shared.readYield(including: .ethereum) }
                if baseRate == nil {
                    baseRate = await MoneyPlate.baseUSDCRate(demo: DemoMode.isActive || YourAccountDemo.isOn)
                }
            }
    }

    private func keepRoundUps(on: Bool, step: Int, saying: String) {
        var next = roundUps.simple
        next.on = on
        next.step = step
        let was = RoundUps.setting.on
        withAnimation(DS.Motion.standard) { roundUps = next }
        RoundUps.setting = next
        // Off, what is set aside reads as lent, so Withdraw offers it.
        if was != on, let account = YourAccountDemo.shownAddress, !YourAccountDemo.isDemo(account) {
            Task { await LendMove.holdings.read(account: account) }
        }
        answer(saying)
        guard on else {
            // Off with money in it: where it is, and the way out.
            if DustSweep.isPositive(RoundUpsPot.shownPot) {
                let pot = BalancePrivacy.shared.value(RoundUpsPot.figure(RoundUpsPot.shownPot))
                lines.append(Line(words: String(localized: "\(pot) is still in Aave on Base. Withdraw it in Earn.")))
            }
            finish(nil, Text("Round-ups is off"), said: String(localized: "Round-ups is off"))
            return
        }
        finish(nil, Text("Round-ups is on, to the next $\(step)"),
               said: String(localized: "Round-ups is on, to the next $\(step)"))
    }

    // MARK: Tacit

    /// **NO ACCOUNT YET (2026-12-21):** it is made on tacit.finance with the
    /// co-signer's own wallet, here or on your computer; Casberi never makes one.
    @ViewBuilder private var tacit: some View {
        let coSigner = YourAccountFacts.coSigners.first
        if coSigner == nil, !DemoMode.isActive {
            DSAskButton(word: String(localized: "Add a co-signer")) {
                choose(.coSigner)
            }
        } else {
            DSAskButton(word: String(localized: "Connect")) {
                bridges.registerConnected(id: TacitAccount.seatID, name: TacitAccount.name,
                                          proof: String(localized: "Read only"))
                if let coSigner, !DemoMode.isActive {
                    Task { await TacitAccount.shared.open(coSigner: coSigner) }
                }
                answer(String(localized: "Connect"))
                finish(.app(TacitAccount.name), Text("\(HomeThread.figure(TacitAccount.name)) is linked"),
                       said: String(localized: "\(TacitAccount.name) is linked"), page: .app(TacitAccount.name))
            }
        }
        told(String(localized: "No Tacit account? Make one at tacit.finance with your co-signer"))
            .padding(.top, DS.Space.s2)
        if coSigner != nil || DemoMode.isActive {
            reply(String(localized: "Make it here")) { site = .tacit }
        }
        ShareLink(item: TacitSite.url) {
            bubble(String(localized: "Send the link to your computer"))
        }
        .buttonStyle(PressSpring())
    }

    // MARK: A note

    /// Your last few as slips in the pocket Notes keeps them in
    /// (`NotePocket`, owner, 2026-12-23), each a tap from opening, and the
    /// pocket's foot opens them all: the + is where notes live. They were
    /// plain rows, and All notes stood only after you had kept one.
    @ViewBuilder private var recent: some View {
        if !notes.isEmpty {
            let rows = notes.keyed
            VStack(alignment: .leading, spacing: 0) {
                // Keyed by the row's own key, never the note's (docs/liveness.md).
                ForEach(Array(rows.enumerated()), id: \.element.id) { at, row in
                    if let note = row.live {
                        Button {
                            DSHaptic.selection()
                            focused = false
                            chrome.editNote(note.id, typing: false)
                        } label: { NoteSlipRow(thing: note, index: at) }
                        .buttonStyle(RowPress())
                    }
                }
                NotePocketFoot(slips: rows.count) {
                    NotePocketAct(word: String(localized: "All notes"), ink: DS.textPrimary, opens: true) {
                        close {
                            ActivitySeen.shared.leavingForPage()
                            route.push(.notes)
                        }
                    }
                }
            }
            .padding(.top, HomePlaceBand.inset)
            .background(NotePocket.card, in: WalletCardFace.shape)
            .cardEdge(WalletCardFace.shape)
        }
    }

    private func recentNotes() -> [Thing] {
        let mine = NoteSheetSource.keptSource
        var ask = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == mine },
                                         sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        ask.fetchLimit = 24
        let found = ((try? modelContext.fetch(ask)) ?? []).live
        return Array(found.filter { Pinboard.isNote($0) && !NoteLock.isLocked($0) && !$0.title.isEmpty }.prefix(3))
    }

    private func keepNote(_ words: String) {
        guard let note = NoteCaptureSheet.keep(words, in: modelContext) else { return }
        chrome.homeNoteDraft = ""
        answer(words)
        let id = note.id
        // Over the thread, as the notes above it open.
        finish(nil, Text("Kept in Notes"), said: String(localized: "Kept in Notes"), page: .note(id))
        // **YOU LAND IN THE NOTE (owner, 2026-12-24: "it creates one and
        // just leaves me in the lists but not inside the note").** The first
        // line is its title; the page opens over the thread, typing, so the
        // rest follows without a second tap.
        chrome.editNote(id, typing: true)
    }

    // MARK: The parts

    private var arrives: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }

    /// `inked`: the same words, some in an ink of their own.
    private func told(_ words: String, _ inked: Text? = nil) -> some View {
        HomeAddTold(words: inked ?? Text(verbatim: words))
    }

    /// `flies`: the menu's choice this bubble is. The one on the menu and the
    /// one said in the thread are one bubble, so the pick travels to its
    /// place (owner, 2026-12-22) instead of fading out and in.
    private func bubble(_ words: String, run: DSThreadRun = DSThreadRun(),
                        flies: HomeAddItem? = nil) -> some View {
        Text(verbatim: words)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.lifted, in: DSBubble.says(yours: true, run: run))
            .contentShape(Rectangle())
            .modifier(HomeAddFlies(item: flies, flight: flight, source: stage != .menu))
    }

    /// A choice not yet made: a key, so it reads as a button.
    private func reply(_ words: String, act: @escaping () -> Void) -> some View {
        HomeAddReply(words: words, act: act)
    }

    /// One you made: said, so flat, and a tap goes back to it.
    private func picked(_ words: String, flies: HomeAddItem? = nil, act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            bubble(words, flies: flies)
        }
        .buttonStyle(PressSpring())
        // A long one still starts short of the other side.
        .padding(.leading, DS.Space.s8)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func quiet(_ word: String, act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            Text(verbatim: word).dsText(.body20).foregroundStyle(DS.textSecondary)
                .padding(.vertical, DS.Space.s2)
                .padding(.leading, DS.Space.s4)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }

    /// "Friday" within the week, else "January 21".
    private static func said(_ day: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: day)).day ?? 0
        if (1...6).contains(days) { return day.formatted(.dateTime.weekday(.wide)) }
        let thisYear = calendar.isDate(day, equalTo: .now, toGranularity: .year) || days < 180
        return thisYear ? day.formatted(.dateTime.month(.wide).day()) : day.formatted(.dateTime.month(.wide).day().year())
    }

    /// "$12", never "$12.00": it is said, not billed.
    private static func money(_ amount: Double, _ code: String) -> String {
        amount.formatted(.currency(code: code).presentation(.narrow)
            .precision(.fractionLength(amount == amount.rounded() ? 0 : 2)))
    }

}

/// Casberi's line, for a step that says one of its own.
struct HomeAddTold: View {
    let words: Text

    var body: some View {
        words
            .dsText(.body20)
            .foregroundStyle(DS.newsInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.says())
            .padding(.trailing, DS.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A reply you can tap, for a step that offers one of its own.
struct HomeAddReply: View {
    let words: String
    var ink: Color = DS.textPrimary
    let act: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            Text(verbatim: words)
                .dsText(.body20)
                .foregroundStyle(ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
        }
        .buttonStyle(PressKey())
        .padding(.leading, DS.Space.s8)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// An answer lands in its turn under the question.
private struct HomeAddDealt: ViewModifier {
    let order: Int
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(here || reduceMotion ? 1 : 0)
            .offset(y: here || reduceMotion ? 0 : DS.Space.s2)
            .onAppear {
                withAnimation(DS.Motion.standard.delay(0.08 + Double(order) * 0.08)) { here = true }
            }
    }
}

/// One bubble in two places: the menu's choice and the reply it became.
private struct HomeAddFlies: ViewModifier {
    let item: HomeAddItem?
    let flight: Namespace.ID
    let source: Bool

    func body(content: Content) -> some View {
        if let item {
            content.matchedGeometryEffect(id: item, in: flight, properties: .position, isSource: source)
        } else {
            content
        }
    }
}

/// Whose face says the thing you added.
enum HomeAddFace: View, Equatable {
    case wallet(String), app(String), token(String), plan(String), person(String)

    /// As the thread keeps it (`HomeAddPast`).
    var past: HomeAddPast.Face {
        switch self {
        case .wallet(let a): .wallet(a)
        case .app(let n): .app(n)
        case .token(let s): .token(s)
        case .plan(let n): .plan(n)
        case .person(let n): .person(n)
        }
    }

    init(_ past: HomeAddPast.Face) {
        self = switch past {
        case .wallet(let a): .wallet(a)
        case .app(let n): .app(n)
        case .token(let s): .token(s)
        case .plan(let n): .plan(n)
        case .person(let n): .person(n)
        }
    }

    var body: some View {
        switch self {
        case .wallet(let address): WalletFace(address: address, size: DS.Face.row, circular: true)
        case .app(let name): BridgeIcon(name: name, size: DS.Face.row, circular: true)
        case .token(let symbol): AssetMark(name: symbol, size: DS.Face.row)
        case .plan(let name): SubscriptionFace(name: name)
        case .person(let name):
            Circle().fill(DSBubble.quiet)
                .overlay {
                    Text(verbatim: ContactFace.initials(name)).dsMarkGlyph(DS.Face.row, rounded: true)
                        .foregroundStyle(DS.textSecondary)
                }
        }
    }
}

/// Every app and bank you can link, A–Z.
private struct HomeAddAccounts: View {
    let head: AnyView
    let pick: (String) -> Void
    @Environment(\.dsFindSeat) private var seat

    /// Linked's own list and order. Contacts is Add a contact's.
    ///
    /// **NO SEARCH (owner, 2026-12-23: "linked doesn't need a search b/c
    /// there aren't that many").** The list is short and A–Z; the foot holds
    /// the ✕ and Back alone.
    private var names: [String] {
        BridgeCatalog.offers.filter { SettingsHome.inLibrary($0) && $0.name != "Contacts" }.map(\.name)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head
                LinkList(names: names) { name in pick(name) }
                    .threadPlate(bleed: DS.Space.s4)
                .padding(.horizontal, DS.Space.s4 + DSTrayFew.inset)
            }
            .padding(.bottom, DS.Space.trayFoot)
        }
        .dsFindField { Color.clear.frame(height: (seat?.lift ?? 0) + (seat?.side ?? 0)) }
    }
}

/// **The co-signer's address, typed at the foot (2026-12-23).** The check,
/// the warning and the signing stay Security's own (`MoveSecurity`); only the
/// field moved to where every other step types.
private struct HomeAddCoSigner: View {
    let head: AnyView?
    let added: (String) -> Void
    @State private var typed = ""
    @FocusState private var focused: Bool

    var body: some View {
        HomeAddPage(head: head) {
            if let account = YourAccountDemo.shownAddress {
                MoveSecurity(part: .coSigner, account: account, added: added, typed: $typed)
                    .padding(.horizontal, DSTrayFew.inset)
            }
        }
        .dsFindField {
            DSTraySearchField(placeholder: String(localized: "Its address"),
                              text: $typed, focus: $focused, submitLabel: .done) {
                // An address is copied, never typed.
                if UIPasteboard.general.hasStrings {
                    PasteButton(payloadType: String.self) { strings in
                        if let s = strings.first { typed = s }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .tint(DS.pickInk)
                    .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .onAppear { focused = true }
    }
}

/// **ONE DISC AT EVERY FOOT.** The + thread's close and back, and back on
/// Move's forms, which drew a bare arrow where every other page has a button.
struct FootDisc: View {
    static let back = "chevron.backward"
    let glyph: String
    var side: CGFloat = HomePlusGlyph.side
    var ink: Color = DS.textPrimary

    var body: some View {
        Image(systemName: glyph)
            // Move's ✕ weight: one close, one weight.
            .dsGlyph(.body, weight: .bold)
            .foregroundStyle(ink)
            .frame(width: side, height: side)
            .dsGlass(cornerRadius: side / 2, tint: PlaceTabBar.lens)
            .dsTapTarget(Circle())
    }
}

/// One of the app's own pages, standing in the Add thread: what was said, then
/// its fields, over room for the ✕.
struct HomeAddPage<Fields: View>: View {
    let head: AnyView?
    /// Its own act, at the foot beside the ✕, over the keyboard.
    var act: (word: String, on: Bool, run: () -> Void)? = nil
    @ViewBuilder let fields: () -> Fields
    @Environment(\.dsFindSeat) private var seat
    @State private var position = ScrollPosition()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let head { head }
                fields()
                    .padding(.horizontal, DS.Space.s4)
                    .padding(.top, DS.Space.s2)
                    .padding(.bottom, DS.Space.s4)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        // Once the fields no longer fit over the keyboard, the last one stands
        // above the ✕, as a thread keeps its newest words in view.
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentSize.height > $0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom
        } action: { _, over in
            if over { withAnimation(DS.Motion.standard) { position.scrollTo(edge: .bottom) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField {
            HStack(spacing: 0) {
                Spacer(minLength: seat?.field ?? 0)
                if let act, act.on { DSAskButton(word: act.word, action: act.run).transition(.opacity) }
            }
            .frame(height: seat?.side ?? 0)
            .padding(.trailing, DS.Space.s4)
            .padding(.bottom, seat?.lift ?? 0)
        }
    }
}

/// Tacit's own site, where an account is made and its links are paid.
enum TacitSite {
    static let url = URL(string: "https://tacit.finance")!
}
