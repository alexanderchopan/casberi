import SwiftUI
import SwiftData

/// What Home's + can add, in the order you are offered them (owner,
/// 2026-12-21). Said as you would say them, a verb first, because each is
/// your reply to "What do you want to add?".
enum HomeAddItem: String, CaseIterable, Identifiable {
    case contact, follow, link, subscription, watch, goal, roundUps, tacit, note
    var id: String { rawValue }

    /// Your reply.
    var words: String {
        switch self {
        case .contact: String(localized: "Add a contact")
        case .follow: String(localized: "Follow a wallet")
        case .link: String(localized: "Link an account")
        case .subscription: SubscriptionWords.track
        case .watch: String(localized: "Watch a token")
        case .goal: String(localized: "Set a savings goal")
        case .roundUps: String(localized: "Round up payments")
        case .tacit: String(localized: "Add your Tacit account")
        case .note: String(localized: "Add a note")
        }
    }

    /// What Casberi asks next.
    @MainActor var ask: String {
        switch self {
        case .contact: String(localized: "What's their name?")
        case .follow: String(localized: "Whose wallet?")
        case .link: String(localized: "Which app or bank?")
        case .subscription: String(localized: "What do you pay for?")
        case .watch: String(localized: "Which token?")
        case .goal: SavingsGoalStore.shared.goal != nil ? String(localized: "What should it be now?")
            : String(localized: "How much do you want to save?")
        case .roundUps: RoundUps.setting.on ? String(localized: "Round-ups are on, to the next $\(RoundUps.setting.step). Change it?")
            : String(localized: "Round up each payment and earn on Aave in Privacy Pools?")
        case .tacit: YourAccountFacts.coSigners.first
            .map { String(localized: "Connect with your co-signer, \(AddressTail.short($0))?") }
            ?? String(localized: "Your account needs a co-signer first")
        case .note: String(localized: "What do you want to remember?")
        }
    }
}

/// What Home hands the + as it opens (`ShellChrome.homeAdding`): the choices,
/// what your account holds, and the two doors out of the thread.
struct HomeAdding {
    let items: [HomeAddItem]
    let held: [WatchTokenSheet.Held]
    /// Your account's page, or the setup it still needs.
    let settings: @MainActor () -> Void
    /// The page of an app already linked.
    let openApp: @MainActor (String) -> Void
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
        content
            .onChange(of: chrome.homeAdding != nil, initial: true) { _, on in
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { raised = on ? chrome.homeAdding : nil }
            }
            .fullScreenCover(isPresented: Binding(get: { raised != nil },
                                                  set: { if !$0 { onCancel() } })) {
                if let raised {
                    page(raised, onCancel).presentationBackground(.clear)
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
    @Environment(HomeRoute.self) private var route
    @Environment(BridgeStore.self) private var bridges
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the conversation stands: the question last asked.
    enum Stage: Equatable {
        case menu
        case contact, reach(name: String), named(reach: String)
        case follow
        case link, linking(app: String), wallet(app: String)
        case subscription, price(SubscriptionAddTray.Pick)
        case cadence(SubscriptionAddTray.Pick, Double)
        case renews(SubscriptionAddTray.Pick, Double, yearly: Bool)
        case watch
        case goal, goalDate(Double), goalDay(Double)
        case roundUps, tacit, note
        case done(HomeAddFace?, Text)

        /// A calendar stands under the question.
        var calendar: Bool {
            switch self {
            case .renews, .goalDay: true
            default: false
            }
        }

        /// Casberi speaks on under its own question: the same side, no air.
        var speaks: Bool {
            switch self {
            case .done, .note, .menu: true
            default: false
            }
        }
    }

    /// One bubble already said. An answer keeps the question it answered.
    struct Line: Identifiable, Equatable {
        let id = UUID()
        let words: String
        var answers: Stage?
    }

    @State private var item: HomeAddItem?
    @State private var stage: Stage = .menu
    @State private var lines: [Line] = []
    @State private var typed = ""
    @State private var day = Date.now
    @State private var notes: [Thing] = []
    @State private var tacitSite = false
    @State private var ground = false
    @State private var up = false
    @State private var leaving = false
    @State private var fits = true
    /// The screen's safe bottom, in the shell's own space.
    @State private var floor: CGFloat = 0
    @FocusState private var focused: Bool

    private var first: String { String(localized: "What do you want to add?") }
    /// The ✕ takes the +'s own seat.
    private var seat: DSFindSeat {
        let plus = chrome.homePlusFrame
        let side = HomePlusGlyph.side
        guard floor > 0, plus.width > 0 else { return DSFindSeat(leading: DS.Space.s4, side: side, lift: DS.Space.s2) }
        return DSFindSeat(leading: plus.minX, side: side, lift: max(DS.Space.s2, floor - plus.maxY))
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            DS.page.ignoresSafeArea()
                .opacity(ground ? 1 : 0)
            Group {
                if stage == .menu { menu } else { thread }
            }
            .opacity(up ? 1 : 0)
            .offset(y: up || reduceMotion ? 0 : 56)
            foot
        }
        .environment(\.dsFindSeat, seat)
        .background {
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { floor = $0 }
                .ignoresSafeArea(.keyboard)
        }
        .animation(reduceMotion ? nil : DS.Motion.standard, value: stage)
        .onAppear(perform: rise)
        .accessibilityAction(.escape) { close() }
        // An app linked from its page, raised over the thread, is said here.
        .onChange(of: linkedNow) { _, now in
            guard now, case .linking(let app) = stage else { return }
            finish(.app(app), Text("\(HomeThread.figure(app)) is linked"))
        }
        .onChange(of: route.sheet == nil) { _, gone in
            // Closed without linking: the question stands again.
            guard gone, case .linking = stage, !linkedNow else { return }
            back(to: .link)
        }
        #if DEBUG
        .task {
            // `-homeAddPick tacit`: that reply given as the thread opens.
            guard let pick = UserDefaults.standard.string(forKey: "homeAddPick").flatMap(HomeAddItem.init) else { return }
            try? await Task.sleep(for: .milliseconds(700))
            choose(pick)
            // `-homeAddLinkSample Coinbase`: with `link`, that app picked and,
            // under its page, linked, as a key taken would.
            guard pick == .link, let app = UserDefaults.standard.string(forKey: "homeAddLinkSample") else { return }
            // The demo has it already: put away first, under its own id.
            let id = bridges.bridges.first { $0.name == app }?.id ?? app.lowercased()
            bridges.remove(id)
            try? await Task.sleep(for: .milliseconds(600))
            link(app)
            try? await Task.sleep(for: .seconds(3))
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
        withAnimation(DS.Motion.glide.speed(1.8)) { ground = true }
        withAnimation(DS.Motion.glide.delay(0.07)) { up = true }
    }

    /// The thread sinks and Home comes back; `then` runs on Home.
    private func close(then: (@MainActor () -> Void)? = nil) {
        // Once: a second tap while it sinks would open the next page twice.
        guard !leaving else { return }
        leaving = true
        holdNote()
        focused = false
        withAnimation(DS.Motion.glide.speed(1.6)) { up = false }
        withAnimation(DS.Motion.glide.delay(0.12)) { ground = false } completion: {
            onCancel()
            guard let then else { return }
            // A sheet asked for while the cover is still leaving is dropped (§872).
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                then()
            }
        }
    }

    // MARK: The foot

    private var foot: some View {
        HStack(spacing: 0) {
            Button {
                DSHaptic.selection()
                close()
            } label: {
                Image(systemName: "xmark")
                    .dsGlyph(.body)
                    .foregroundStyle(DS.textPrimary)
                    .frame(width: seat.side, height: seat.side)
                    .dsGlass(cornerRadius: seat.side / 2, tint: PlaceTabBar.lens)
                    .dsTapTarget(Circle())
            }
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text("Close"))
            Spacer(minLength: 0)
            if stage == .menu {
                quiet(WalletSection.yourAccount.label) { close(then: adding.settings) }
                    .transition(.opacity)
            }
        }
        .padding(.leading, seat.leading)
        .padding(.trailing, DS.Space.s4)
        .padding(.bottom, seat.lift)
        .opacity(up ? 1 : 0)
    }

    // MARK: The choices

    /// Asked at the foot, by the thumb; it scrolls once it does not fit.
    private var menu: some View {
        ScrollView {
            VStack(alignment: .trailing, spacing: DS.Space.s2) {
                told(first).padding(.bottom, DS.Space.s2)
                ForEach(adding.items) { item in
                    reply(item.words, large: true) { choose(item) }
                }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s4)
        }
        .defaultScrollAnchor(.bottom)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height <= $0.containerSize.height } action: { _, now in fits = now }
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

    // MARK: What is said

    @ViewBuilder private var thread: some View {
        Group {
            switch stage {
            case .follow, .wallet:
                WalletFollowSheet().inThread(said) { address, name in
                    answer(name)
                    finish(.wallet(address), Text("Following \(HomeThread.figure(name))"))
                }
            case .watch:
                WatchTokenSheet(held: adding.held).inThread(said) { symbol, price in
                    answer(symbol)
                    finish(.token(symbol), price.map { Text("Watching \(symbol), \(HomeThread.figure($0))") }
                           ?? Text("Watching \(HomeThread.figure(symbol))"))
                }
            case .subscription:
                SubscriptionAddTray().inThread(said, pick: { pick in
                    answer(pick.name)
                    ask(String(localized: "How much is it?"), .price(pick))
                }, added: { answer($0.name); tracked($0) })
            case .link, .linking:
                HomeAddAccounts(head: said, pick: link)
            default:
                talk
            }
        }
        .transition(arrives)
        // Every page swipes right to the one it came from.
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { drag in
            // The calendar turns its months with the same swipe: there, only from the edge.
            if stage.calendar, drag.startLocation.x > DS.Space.s6 { return }
            if drag.translation.width > 90, abs(drag.translation.height) < 60 { restart() }
        })
    }

    /// A conversation with nothing to search: the bubbles, what you can
    /// answer with, and the field at the foot where words are wanted.
    private var talk: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    said
                    // Your side answers a line below, as a reply does.
                    answers.padding(.horizontal, DS.Space.s4)
                        .padding(.top, stage.speaks ? 0 : DS.Space.s2)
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
        .sheet(isPresented: $tacitSite) {
            AztecBrowserView(url: TacitSite.url, ethereum: true, throughTor: true,
                             onlyCoSigner: YourAccountFacts.coSigners.first)
                .presentationDragIndicator(.visible)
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
        return item != .goal && item != .roundUps
    }

    /// Everything said so far, at the head of every step.
    private var said: AnyView {
        AnyView(VStack(alignment: .leading, spacing: DS.Space.s2) {
            told(first)
            ForEach(lines) { line in
                if let at = line.answers, !settled {
                    reply(line.words) { back(to: at) }
                        .accessibilityHint(Text("Choose something else"))
                        .padding(.bottom, DS.Space.s2)
                } else if line.answers != nil {
                    bubble(line.words, large: false)
                        .padding(.leading, DS.Space.s8)
                        .padding(.bottom, DS.Space.s2)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    told(line.words)
                }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s2)
        .padding(.bottom, DS.Space.s2))
    }

    /// What you can answer with, under the question.
    @ViewBuilder private var answers: some View {
        VStack(alignment: .trailing, spacing: DS.Space.s2) {
            switch stage {
            case .price:
                reply(String(localized: "It's free"), large: true) { typed = "0"; send() }
            case .cadence(let pick, let amount):
                reply(String(localized: "Every month"), large: true) { cadence(pick, amount, yearly: false) }
                reply(String(localized: "Every year"), large: true) { cadence(pick, amount, yearly: true) }
            case .renews(let pick, let amount, let yearly):
                calendar
                DSAskButton(word: String(localized: "Track \(pick.name)")) {
                    guard let kept = SubscriptionStore.shared.add(name: pick.name, amount: amount, yearly: yearly, anchor: day,
                                                                  paysWith: nil, site: pick.site) else { return }
                    answer(Self.said(day))
                    tracked(kept)
                }
            case .goal where SavingsGoalStore.shared.goal != nil:
                quiet(String(localized: "Remove goal")) {
                    SavingsGoalStore.shared.set(nil)
                    answer(String(localized: "Remove goal"))
                    finish(nil, Text("Your goal is removed"))
                }
            case .goalDate(let dollars):
                reply(String(localized: "No date"), large: true) {
                    answer(String(localized: "No date"))
                    save(dollars, by: nil)
                }
                reply(String(localized: "Pick a date"), large: true) {
                    day = SavingsGoalStore.shared.goal?.by ?? Calendar.current.date(byAdding: .month, value: 3, to: .now) ?? .now
                    stage = .goalDay(dollars)
                }
            case .goalDay(let dollars):
                calendar
                DSAskButton(word: String(localized: "Save \(WalletValue.money(dollars))")) {
                    answer(Self.said(day))
                    save(dollars, by: day)
                }
            case .roundUps:
                ForEach([1, 5], id: \.self) { step in
                    reply(Self.roundTo(step), large: true) { roundUp(step) }
                }
                if RoundUps.setting.on {
                    quiet(String(localized: "Turn off")) {
                        var setting = RoundUps.setting
                        setting.on = false
                        RoundUps.setting = setting
                        answer(String(localized: "Turn off"))
                        finish(nil, Text("Round-ups are off"))
                    }
                }
            case .tacit: tacit
            case .note: recent
            case .done(let face, let words): done(face, words)
            default: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var calendar: some View {
        DatePicker("", selection: $day, in: Date.now..., displayedComponents: .date)
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(DS.pickInk)
            .padding(.horizontal, DS.Space.s2)
            .background(DSBubble.news, in: DSBubble.told())
    }

    // MARK: The end

    /// **IT ENDS ON THE THING ITSELF (owner, 2026-12-21),** said with its own
    /// face, never "Done"; and the way to add one more of the same.
    @ViewBuilder private func done(_ face: HomeAddFace?, _ words: Text) -> some View {
        HStack(alignment: .bottom, spacing: DS.Space.s2) {
            if let face {
                face.frame(width: DS.Mark.row, height: DS.Mark.row).accessibilityHidden(true)
            }
            words.dsText(.body20).foregroundStyle(DS.newsInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.quiet, in: DSBubble.says())
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
    }

    // MARK: Asking and answering

    private func choose(_ item: HomeAddItem) {
        self.item = item
        typed = ""
        lines = [Line(words: item.words, answers: .menu)]
        let next: Stage = switch item {
        case .contact: .contact
        case .follow: .follow
        case .link: .link
        case .subscription: .subscription
        case .watch: .watch
        case .goal: .goal
        case .roundUps: .roundUps
        case .tacit: .tacit
        case .note: .note
        }
        if item == .note { notes = recentNotes() }
        ask(item.ask, next)
        if item == .note { typed = chrome.homeNoteDraft }
    }

    private func ask(_ question: String, _ next: Stage) {
        typed = ""
        lines.append(Line(words: question))
        stage = next
        focused = field != nil
    }

    private func answer(_ words: String) {
        lines.append(Line(words: words, answers: stage))
    }

    private func finish(_ face: HomeAddFace?, _ words: Text) {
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
        stage = .menu
    }

    /// Back to the question an answer was given to, that answer unsaid.
    private func back(to at: Stage) {
        guard at != .menu, let index = lines.firstIndex(where: { $0.answers == at }) else { restart(); return }
        lines.removeSubrange(index...)
        typed = ""
        stage = at
        focused = field != nil
    }

    // MARK: Typing an answer

    private struct Field {
        let placeholder: String
        var keyboard: UIKeyboardType = .default
        var capitals: TextInputAutocapitalization = .never
        var lead: String? = nil
        var pastes = false
        var long = false
    }

    private var field: Field? {
        switch stage {
        case .contact: Field(placeholder: String(localized: "Name"), capitals: .words)
        case .named: Field(placeholder: String(localized: "Name"), capitals: .words)
        case .reach: Field(placeholder: String(localized: "Email or address"), keyboard: .emailAddress, pastes: true)
        case .price, .goal: Field(placeholder: String(localized: "0"), keyboard: .decimalPad, lead: "$")
        case .note: Field(placeholder: String(localized: "Note"), capitals: .sentences, long: true)
        default: nil
        }
    }

    private var ready: Bool {
        let words = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        switch stage {
        case .price: return Self.price(words) != nil
        case .goal: return SavingsGoal.dollars(typed: words) != nil
        default: return !words.isEmpty
        }
    }

    /// The field at the foot, beside the ✕: what you type is said, not saved
    /// from a form.
    private func composer(_ field: Field) -> some View {
        HStack(alignment: .bottom, spacing: DS.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if let lead = field.lead {
                    Text(verbatim: lead).dsText(.body20)
                        .foregroundStyle(typed.isEmpty ? DS.textTertiary : DS.textPrimary)
                }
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
            } else if field.pastes, UIPasteboard.general.hasStrings {
                // The system's paste: no "Allow Paste" question (prd §1587).
                PasteButton(payloadType: String.self) { strings in
                    if let words = strings.first { typed = words }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .tint(DS.pickInk)
                .frame(minWidth: DS.Hit.min, minHeight: DS.Hit.min)
                .padding(.bottom, DS.Space.s1)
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
        case .contact:
            answer(words)
            // An address pasted first is kept, and the name asked after it.
            if NewContact.reach(words) != nil {
                ask(String(localized: "What's their name?"), .named(reach: words))
            } else {
                ask(String(localized: "What's \(words)'s email or address?"), .reach(name: words))
            }
        case .named(let reach):
            keepContact(words, reach, said: words)
        case .reach(let name):
            keepContact(name, words)
        case .price(let pick):
            guard let amount = Self.price(words) else { return }
            answer(amount == 0 ? SubscriptionWords.free : Self.money(amount, "USD"))
            ask(String(localized: "How often?"), .cadence(pick, amount))
        case .goal:
            guard let dollars = SavingsGoal.dollars(typed: words) else { return }
            answer(WalletValue.money(dollars))
            ask(String(localized: "By when?"), .goalDate(dollars))
        case .note:
            keepNote(words)
        default: break
        }
        // Return puts the keyboard away; the next question brings it straight back.
        guard field != nil else { return }
        focused = true
        Task { @MainActor in if field != nil { focused = true } }
    }

    // MARK: A contact

    /// `said` is the answer when it was not the address: the name, asked last.
    private func keepContact(_ name: String, _ words: String, said: String? = nil) {
        let reach = NewContact.reach(words)
        var address: String?
        if case .wallet(let it)? = reach { address = it }
        answer(said ?? address.map { AddressTail.short($0) } ?? words)
        typed = ""
        guard reach != nil else {
            lines.append(Line(words: String(localized: "That's not an email, an address or a name like vitalik.eth.")))
            return
        }
        guard !DemoMode.isActive else {
            lines.append(Line(words: String(localized: "Adding works once you leave the demo.")))
            return
        }
        guard NewContact.save(name: name, reach: words) else { return }
        finish(address.map { .wallet($0) } ?? .person(name), Text("\(HomeThread.figure(name)) is in your contacts"))
    }

    // MARK: An account

    private func isYours(_ name: String) -> Bool {
        bridges.bridges.contains { $0.name == name && $0.status != .paused }
    }

    private var linkedNow: Bool {
        guard case .linking(let app) = stage else { return false }
        return isYours(app)
    }

    /// The app's own sign-in or key page is the one thing that rises over the
    /// thread (`MainSurface.raisedSheet`); an app read from a wallet asks which.
    private func link(_ app: String) {
        if isYours(app) { close { adding.openApp(app) }; return }
        answer(app)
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

    // MARK: A subscription

    private func cadence(_ pick: SubscriptionAddTray.Pick, _ amount: Double, yearly: Bool) {
        answer(yearly ? String(localized: "Every year") : String(localized: "Every month"))
        day = SubscriptionAddTray.firstRenewal(yearly: yearly)
        ask(String(localized: "When does it renew next?"), .renews(pick, amount, yearly: yearly))
    }

    private func tracked(_ kept: Subscriptions.Manual) {
        let next = Subscriptions.nextRenewal(anchor: kept.anchor, yearly: kept.yearly, now: .now)
        let price = kept.amount == 0 ? SubscriptionWords.free : Self.money(kept.amount, kept.currency)
        finish(.plan(kept.name), Text("\(kept.name) renews on \(Self.said(next)), \(HomeThread.figure(price))"))
        Task { await SubscriptionsReading.shared.refresh(modelContext) }
    }

    // MARK: A goal, and Round-ups

    private func save(_ dollars: Double, by: Date?) {
        SavingsGoalStore.shared.set(.init(dollars: dollars, by: by))
        let sum = HomeThread.figure(WalletValue.money(dollars))
        guard let by else { finish(nil, Text("Your goal is \(sum)")); return }
        if let weekly = SavingsGoalTray.weekly(goal: dollars, saved: SavingsGoal.savedNow(), by: by, now: .now) {
            finish(nil, Text("Your goal is \(sum) by \(Self.said(by)), \(weekly)"))
        } else {
            finish(nil, Text("Your goal is \(sum) by \(Self.said(by))"))
        }
    }

    private static func roundTo(_ step: Int) -> String { String(localized: "To the next $\(step)") }

    private func roundUp(_ step: Int) {
        answer(Self.roundTo(step))
        var setting = RoundUps.setting.simple
        setting.on = true
        setting.step = step
        RoundUps.setting = setting
        finish(nil, Text("Round-ups are on, to the next \(HomeThread.figure("$\(step)"))"))
    }

    // MARK: Tacit

    /// **NO ACCOUNT YET (2026-12-21):** it is made on tacit.finance with the
    /// co-signer's own wallet, here or on your computer; Casberi never makes one.
    @ViewBuilder private var tacit: some View {
        let coSigner = YourAccountFacts.coSigners.first
        if coSigner == nil, !DemoMode.isActive {
            DSAskButton(word: String(localized: "Add a co-signer")) {
                close { chrome.openYourAccount(at: FeedScreen.SecurityAnchor.account.id) }
            }
        } else {
            DSAskButton(word: String(localized: "Connect")) {
                bridges.registerConnected(id: TacitAccount.seatID, name: TacitAccount.name,
                                          proof: String(localized: "Read only"))
                if let coSigner, !DemoMode.isActive {
                    Task { await TacitAccount.shared.open(coSigner: coSigner) }
                }
                answer(String(localized: "Connect"))
                finish(.app(TacitAccount.name), Text("\(HomeThread.figure(TacitAccount.name)) is linked"))
            }
        }
        told(String(localized: "No Tacit account yet? Make one at tacit.finance with your co-signer's wallet"))
            .padding(.top, DS.Space.s2)
        if coSigner != nil || DemoMode.isActive {
            reply(String(localized: "Make it here")) { tacitSite = true }
        }
        ShareLink(item: TacitSite.url) {
            bubble(String(localized: "Send the link to your computer"), large: false)
        }
        .buttonStyle(PressSpring())
    }

    // MARK: A note

    /// Your last few, each a tap from opening: the + is where notes live.
    @ViewBuilder private var recent: some View {
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(notes.keyed) { row in
                    if let note = row.live {
                        Button {
                            DSHaptic.selection()
                            focused = false
                            chrome.editNote(note.id, typing: false)
                        } label: {
                            HStack(spacing: DS.Space.s2) {
                                Text(verbatim: note.title).dsText(.body20)
                                    .foregroundStyle(DS.textPrimary).lineLimit(1)
                                Spacer(minLength: 0)
                                HomeOpens()
                            }
                            .padding(.horizontal, DSThreadBubble.padH)
                            .frame(minHeight: DSFeed.headHeight)
                            .padding(.vertical, FeedScreen.rowAir)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                    }
                }
            }
            .padding(.vertical, DS.Space.s1)
            .background(DSBubble.news, in: DSBubble.told())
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
        guard NoteCaptureSheet.keep(words, in: modelContext) != nil else { return }
        chrome.homeNoteDraft = ""
        answer(words)
        finish(nil, Text("Kept in Notes"))
    }

    // MARK: The parts

    private var arrives: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }

    private func told(_ words: String) -> some View {
        Text(verbatim: words)
            .dsText(.body20)
            .foregroundStyle(DS.newsInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.says())
            .padding(.trailing, DS.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bubble(_ words: String, large: Bool) -> some View {
        Text(verbatim: words)
            .dsText(large ? .heading24 : .body20)
            .foregroundStyle(DS.textPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, large ? DS.Space.s4 : DSThreadBubble.padH)
            .padding(.vertical, large ? DS.Space.s2 : DSThreadBubble.padV)
            .background(DSBubble.lifted, in: DSBubble.says(yours: true))
            .contentShape(Rectangle())
    }

    /// Yours: large while it is a choice, a message once it is said.
    private func reply(_ words: String, large: Bool = false, act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            bubble(words, large: large)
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

    /// Zero is a price: a plan you hold for nothing (prd §1164).
    private static func price(_ words: String) -> Double? {
        guard let value = Double(words.replacingOccurrences(of: ",", with: ".")), value >= 0, value.isFinite else { return nil }
        return value
    }
}

/// Whose face says the thing you added.
enum HomeAddFace: View, Equatable {
    case wallet(String), app(String), token(String), plan(String), person(String)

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

/// Every app and bank you can link, A–Z, with its search under it.
private struct HomeAddAccounts: View {
    let head: AnyView
    let pick: (String) -> Void
    @Environment(BridgeStore.self) private var bridges
    @State private var query = ""
    @FocusState private var focused: Bool

    /// What you can still link, A–Z, then what you have, ticked.
    private var names: [(name: String, linked: Bool)] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let yours = Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
        let all = BridgeCatalog.offers.filter { SettingsHome.inLibrary($0) }.map(\.name)
            .filter { typed.isEmpty || $0.localizedCaseInsensitiveContains(typed) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return all.filter { !yours.contains($0) }.map { ($0, false) } + all.filter(yours.contains).map { ($0, true) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                head
                ForEach(names, id: \.name) { name, linked in
                    Button {
                        DSHaptic.selection()
                        focused = false
                        pick(name)
                    } label: {
                        DSFeedRow(name: name, line: BridgeCatalog.category(forSource: name).map { Text(verbatim: $0) }) {
                            BridgeIcon(name: name, size: DS.Face.row, circular: true)
                        } trailing: {
                            Image(systemName: linked ? "checkmark" : "plus").dsGlyph(.body)
                                .foregroundStyle(linked ? DS.textTertiary : DS.pickInk)
                        }
                        .frame(minHeight: DSFeed.headHeight)
                        .padding(.vertical, FeedScreen.rowAir)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .padding(.horizontal, DS.Space.s4)
                }
            }
            .padding(.bottom, DS.Space.trayFoot)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField {
            DSTraySearchField(placeholder: String(localized: "Search"), text: $query, focus: $focused,
                              searching: false, submitLabel: .done) { EmptyView() }
        }
    }
}
