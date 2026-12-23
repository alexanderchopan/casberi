import SwiftUI
import SwiftData

/// **THE FIRST SCREEN: EVERY LOGO SAYS SOMETHING (owner, 2026-12-20:
/// "perhaps they could be like widget chat bubbles that each filld someone and
/// populate the screen").** It replaced the rain of the whole catalogue
/// (§1083), which stopped saying anything once the apps were money apps only.
/// Home's bubbles land one at a time, told on the left and yours on the right,
/// one for every money app, the older ones leaving off the top, and end on
/// Home's own "Make private" line. They are a picture, not
/// controls: a tap anywhere opens the app, and the cover lifts by itself.
///
/// It is OPAQUE, and a demo already running pours UNDER it (measured
/// 2026-09-05: a live feed behind the copy collided with it, and a pour begun
/// before the first paint left the page black for fifteen seconds). Under the
/// pour, and under Reduce Motion, the bubbles are simply there.
struct IntroCover: View {
    /// Raised again from Settings: the story plays whatever the app holds.
    var replay = false
    /// Called once, on the gesture that lifts the cover. The caller owns what
    /// "started" means (`onboarded`, the filter reset).
    let onStart: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store

    /// The line standing in each row now (row → index into `lines`).
    @State private var standing: [Int: Int] = [:]
    /// How many rows the room under the headline holds.
    @State private var rows = 0
    /// One gesture, one exit — a tap and a drag can both land in one frame.
    @State private var leaving = false
    /// **THE WHOLE STORY, NO TAP (owner, 2026-12-22: "why don't we show the
    /// entire reel", then "i still think we should show the bubbles at first
    /// they are the things that end up going into the app").** The website
    /// film's beats in the narrative's second sentence (owner, 2026-12-22:
    /// "Casberi Wallet links accounts, shows balances and moves money
    /// privately."; the problem sentence before it is left unsaid here, the
    /// owner's "up to you": someone who installed it needs no convincing, and
    /// the bubbles are the picture of "links accounts"), drawn here so every
    /// word is translated and sharp:
    /// the bubbles open it, then they become one balance, a payment goes
    /// private, the accounts stand, the five moves each show one result, and
    /// the slogan closes it. It plays by itself; a tap anywhere still leaves.
    @State private var beat: Beat = .scattered
    /// The move showing in the verbs' beat.
    @State private var verb = 0
    /// Its card is standing: one leaves before the next arrives.
    @State private var verbCard = true
    /// The public payment has been made private.
    @State private var madePrivate = false
    /// The story has played through.
    @State private var played = false

    private enum Beat: Int { case scattered, allOfIt, balance, privately, accounts, verbs, slogan }

    // MARK: - The bubbles

    /// **POPPED ALL OVER, NOT IN A LINE (owner, 2026-12-20: "jittery… i was
    /// imagining would pop up all over the screen not just in sequence bc that
    /// takes too long").** Every row of the room has its own place, so nothing
    /// ever shifts under another bubble (the jitter was the column re-laying
    /// out on each arrival). Two waves: the room fills in a burst, then a
    /// third of the rows swap to another app, then the ask.
    private static let stagger: Double = 0.07
    private static let firstBeat: Double = 0.3
    private static let holdBetween: Double = 0.55
    private static let rowHeight: CGFloat = 60
    /// With nothing moving, seconds from appear until the cover lifts.
    private static let stillLift: Double = 3.5

    private enum Mark { case app(String), asset(String) }

    private struct Line {
        let mark: Mark
        let title: String
        var under: String?
        var amount: String?
        var yours = false
    }

    /// Example money, never anyone's. Every money app: the ones you link, and
    /// the ones you can pay (`PeerApp`). `catalog-sync.sh` checks the names.
    /// **EVERY BUBBLE SAYS SOMETHING (owner, 2026-12-22: "show a blurb from
    /// every app. otherwise it just looks like we are only talking about that
    /// one").** Ten of these were a name and a balance; each now carries what
    /// its app would tell you, so the rain reads as all your money talking.
    private static var lines: [Line] {
        func app(_ name: String, _ title: String? = nil, _ under: String? = nil,
                 _ amount: String? = nil) -> Line {
            Line(mark: .app(name), title: title ?? name, under: under, amount: amount)
        }
        let all: [Line] = [
            app("Wise", String(localized: "Wise is holding £200"), String(localized: "Open Wise to finish")),
            Line(mark: .asset("ETH"), title: "ETH", under: String(localized: "Up 2.1% today"), amount: "$3,266"),
            app("Cash App", String(localized: "Sent to Sam"), "Cash App", "$25"),
            app("Coinbase", String(localized: "Bought ETH"), "Coinbase", "$250"),
            app("Safe", String(localized: "Sign for Everyday"), String(localized: "2 of 3 signed")),
            // Among the first to land (owner, 2026-12-22: "put it in opening
            // bubbles"): an account you already have, read here, under its logo.
            app("Tacit", String(localized: "Private balance"), "Tacit", "$1,200"),
            app("PayPal", String(localized: "Sent to Maya"), "PayPal", "$32"),
            app("Stripe", String(localized: "Payout on its way"), String(localized: "Arrives Monday"), "+$1,240"),
            app("Zelle", String(localized: "Rent sent"), "Zelle", "$1,850"),
            app("Kraken", String(localized: "Deposit arrived"), "Kraken", "+$500"),
            app("Rocket Money", String(localized: "Bill due Friday"), "Rocket Money", "$64"),
            app("Revolut", String(localized: "Sent to Leo"), "Revolut", "€40"),
            app("Morpho", String(localized: "Your loan can fall 24%"), String(localized: "Add to it or repay")),
            app("Venmo", String(localized: "Split dinner"), "Venmo", "$18"),
            app("Binance", String(localized: "Withdrawal sent"), "Binance", "$120"),
            app("Privacy.com", String(localized: "Card paid Netflix"), "Privacy.com", "$15.49"),
            app("Acorns", String(localized: "Round-ups invested"), "Acorns", "$12"),
            app("Gemini Exchange", String(localized: "Order filled"), "Gemini", "$300"),
            app("Polar", String(localized: "New sale"), "Polar", "+$29"),
            app("MetaMask Card", String(localized: "Card paid for a ride"), "MetaMask Card", "$23.80"),
            app("CardPointers", String(localized: "Offer ends Friday"), "CardPointers"),
            app("ether.fi", String(localized: "Earning 3.1%"), "ether.fi", "$5,480"),
            app("Dodo Payments", String(localized: "New sale"), "Dodo Payments", "+$18"),
            app("SimpleFIN", String(localized: "Checking"), "SimpleFIN", "$2,140"),
            app("Bitrefill", String(localized: "Gift card delivered"), "Bitrefill", "$50"),
            app("Plasma One", String(localized: "Card paid for coffee"), "Plasma One", "$6.50"),
            app("Privy", String(localized: "Topped up"), "Privy", "$20"),
            app("Apple Wallet", String(localized: "Notion went up"), String(localized: "$10.00 to $12.00")),
        ]
        // Told and yours take turns.
        return all.enumerated().map { i, line in
            var line = line
            line.yours = i % 2 == 1
            return line
        }
    }

    private var still: Bool {
        #if DEBUG
        // `-introMotion YES`: the story plays under a demo too, to record it.
        if UserDefaults.standard.bool(forKey: "introMotion") { return reduceMotion }
        #endif
        return reduceMotion || (DemoMode.isActive && !replay)
    }

    /// The bubbles standing now, newest at the foot.
    private var thread: some View {
        let all = Self.lines
        return VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                ZStack {
                    if let i = row < rows ? (still ? row % all.count : standing[row]) : nil {
                        let line = all[i]
                        let right = [false, true, true, false, true, false, false, true][row % 8]
                        bubble(line)
                            .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
                            .padding(right ? .trailing : .leading, Self.inset(row))
                            .id(i)
                            .transition(.asymmetric(
                                insertion: .scale(scale: DSBubble.dealt, anchor: right ? .trailing : .leading)
                                    .combined(with: .opacity),
                                removal: .opacity))
                    }
                }
                .frame(height: Self.rowHeight)
            }
        }
    }

    /// How far a row sits in from its edge, so the rows scatter rather than
    /// stack in two columns.
    private static func inset(_ row: Int) -> CGFloat {
        [0, 6, 34, 20, 2, 40, 12, 28][row % 8]
    }

    /// Fills the room in a burst, swaps a third of it, then the ask.
    private func land() async {
        guard !still else { return }
        // The film tells the story; the cover lifts when it ends.
        if let film = IntroFilm.url {
            try? await Task.sleep(for: .seconds(await IntroFilm.seconds(film)))
            played = true
            return
        }
        try? await Task.sleep(for: .seconds(Self.firstBeat))
        while rows == 0 && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        let n = rows
        let count = Self.lines.count
        // Rows in a scattered order, the same every run.
        let order = (0..<n).sorted { (($0 * 7 + 3) % max(n, 1), $0) < (($1 * 7 + 3) % max(n, 1), $1) }
        for (k, row) in order.enumerated() {
            withAnimation(DS.Motion.folder) { standing[row] = (k * 5) % count }
            try? await Task.sleep(for: .seconds(Self.stagger))
        }
        try? await Task.sleep(for: .seconds(Self.holdBetween))
        // Leave first, then arrive: a swap in place crossfades two bubbles
        // on top of each other.
        let swapping = order.enumerated().filter { $0.offset % 3 == 0 }
        for (_, row) in swapping {
            withAnimation(DS.Motion.leave) { standing[row] = nil }
            try? await Task.sleep(for: .seconds(0.04))
        }
        try? await Task.sleep(for: .seconds(0.12))
        for (k, row) in swapping {
            withAnimation(DS.Motion.folder) { standing[row] = (n + k * 5 + 2) % count }
            try? await Task.sleep(for: .seconds(Self.stagger))
        }
        try? await Task.sleep(for: .seconds(Self.holdBetween + 0.5))
        await go(.allOfIt, for: 1.2)
        await go(.balance, for: 2.4)
        await go(.privately, for: 1.0)
        withAnimation(DS.Motion.stamp) { madePrivate = true }
        try? await Task.sleep(for: .seconds(1.5))
        await go(.accounts, for: 2.8)
        await go(.verbs, for: 1.0)
        for next in 1..<Self.moves.count {
            // Leave first, then arrive, as the bubbles do: swapped in place,
            // two cards crossfade on top of each other.
            withAnimation(DS.Motion.leave) { verbCard = false }
            try? await Task.sleep(for: .seconds(0.16))
            verb = next
            withAnimation(DS.Motion.folder) { verbCard = true }
            try? await Task.sleep(for: .seconds(1.0))
        }
        await go(.slogan, for: 1.6)
        played = true
    }

    private func go(_ next: Beat, for seconds: Double) async {
        withAnimation(DS.Motion.folder) { beat = next }
        try? await Task.sleep(for: .seconds(seconds))
    }

    // MARK: - The story's lines

    private func pink(_ words: String) -> Text { Text(verbatim: words).foregroundStyle(DS.moveInk) }

    /// The line over each beat. One word of it is pink, as the film's is.
    private var headline: Text {
        switch still ? .slogan : beat {
        // One sentence, said a part at a time: what has not been said yet
        // holds its place unseen, so the line never re-flows.
        case .scattered, .allOfIt, .balance, .privately:
            Text("Casberi Wallet \(part(String(localized: "links accounts,"), .allOfIt)) \(part(String(localized: "shows balances"), .balance)) \(part(String(localized: "and moves money privately."), .privately))")
        case .accounts: Text("One account to keep it \(pink(String(localized: "secure."))) Others to keep it \(pink(String(localized: "private.")))")
        case .verbs:
            Text("\(moveWord(0)), \(moveWord(1)), \(moveWord(2)), \(moveWord(3)) and \(moveWord(4)).")
        case .slogan: Text("Keep it moving \(pink(String(localized: "privately.")))")
        }
    }

    /// A part of the sentence: pink while it is being said, white once said,
    /// unseen before.
    private func part(_ words: String, _ at: Beat) -> Text {
        // The bubbles are the accounts being linked: the first part is
        // said over them and over the card they become.
        let saying = beat == at || (at == .allOfIt && beat == .scattered)
        return Text(verbatim: words).foregroundStyle(saying ? DS.moveInk
                                                     : beat.rawValue > at.rawValue ? DS.textPrimary : Color.clear)
    }

    private func moveWord(_ i: Int) -> Text {
        Text(verbatim: Self.moves[i].word).foregroundStyle(i == verb ? DS.moveInk : DS.textPrimary)
    }

    private struct Move {
        let word: String
        let marks: [Mark]
        let title: String
        let figure: String
        let under: String
        let stamp: String
    }

    /// Example money, as the film shows it: one result a move, never a form.
    private static var moves: [Move] {
        [Move(word: String(localized: "Buy"), marks: [.app("Bitrefill")], title: String(localized: "Gift card"),
              figure: "$25", under: String(localized: "Paid with \("USDC")"), stamp: String(localized: "Bought")),
         Move(word: String(localized: "send"), marks: [.app("Venmo")], title: String(localized: "Sent to Maya"),
              figure: "$20", under: "Venmo", stamp: String(localized: "Sent")),
         Move(word: String(localized: "swap"), marks: [.asset("USDC"), .asset("ETH")],
              title: String(localized: "\("USDC") for \("ETH")"),
              figure: "38.38", under: String(localized: "In Railgun, privately"), stamp: String(localized: "Swapped")),
         Move(word: String(localized: "earn"), marks: [.asset("USDC")], title: String(localized: "\("USDC") on \("Aave")"),
              figure: "5.1%", under: String(localized: "Take it back any time"), stamp: String(localized: "Earning")),
         Move(word: String(localized: "round up"), marks: [.app("Privacy Pools")], title: String(localized: "Round-ups"),
              figure: "$4.20", under: String(localized: "Your change, set aside"), stamp: String(localized: "Saved"))]
    }

    @ViewBuilder
    private func mark(_ mark: Mark, size: CGFloat = DS.Mark.row) -> some View {
        switch mark {
        case .app(let name): BridgeIcon(name: name, size: size)
        case .asset(let symbol): AssetMark(name: symbol, size: size)
        }
    }

    /// A card of the story: Home's own paper and corner.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3, content: content)
            .padding(DS.Space.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSBubble.news, in: RoundedRectangle(cornerRadius: HomeWidgetShape.corner, style: .continuous))
    }

    /// What stands under the line once the bubbles have gone in.
    @ViewBuilder
    private var stage: some View {
        switch beat {
        case .scattered, .slogan:
            EmptyView()
        case .allOfIt, .balance:
            card {
                // The apps the bubbles spoke for, now in one place; then what
                // they hold, and the card grows to take it.
                HStack(spacing: -6) {
                    ForEach(Array(Self.lines.prefix(9).enumerated()), id: \.offset) { _, line in
                        mark(line.mark, size: FeedScreen.settingsMark).clipShape(Circle())
                    }
                }
                if beat == .balance {
                    Text(verbatim: "$38,176").dsText(.price64).foregroundStyle(DS.confirmInk)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .transition(.scale(scale: DSBubble.dealt, anchor: .topLeading).combined(with: .opacity))
                }
            }
        case .privately:
            card {
                HStack(spacing: DS.Space.s2) {
                    AssetMark(name: "USDC", size: 20)
                    Text(verbatim: madePrivate ? String(localized: "Made private")
                         : String(localized: "\("USDC") arrived, in public"))
                        .dsText(.body20).foregroundStyle(madePrivate ? DS.textPrimary : DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                // Its reply stands under it on your side, as on Home: beside
                // it the words were cut short at phone width.
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if madePrivate {
                        DSStamp(word: String(localized: "Private"), weight: .shielded)
                            .transition(.scale(scale: DSBubble.dealt).combined(with: .opacity))
                    } else {
                        DSReplyBubble(word: String(localized: "Make private"), action: {}).fixedSize()
                    }
                }
            }
        case .accounts:
            card {
                accountRow(.app("Safe"), "Safe", String(localized: "Secure"))
                accountRow(.app("Aztec"), "Aztec", String(localized: "Private"))
                accountRow(.app("Privacy Pools"), "Privacy Pools", String(localized: "Private"))
                accountRow(.app("Railgun"), "Railgun", String(localized: "Private"))
                // Made in the app since 2026-12 (owner: "yes add tacit please").
                accountRow(.app("Tacit"), "Tacit", String(localized: "Private"))
            }
        case .verbs:
            let move = Self.moves[verb]
            if verbCard { card {
                HStack(spacing: DS.Space.s2) {
                    HStack(spacing: -6) {
                        ForEach(Array(move.marks.enumerated()), id: \.offset) { _, one in mark(one) }
                    }
                    Text(verbatim: move.title).dsText(.heading20).foregroundStyle(DS.textPrimary).lineLimit(1)
                    Spacer(minLength: DS.Space.s2)
                    DSStamp(word: move.stamp, weight: .good)
                }
                Text(verbatim: move.figure).dsText(.price64).foregroundStyle(DS.textPrimary)
                Text(verbatim: move.under).dsText(.label15).foregroundStyle(DS.textSecondary)
            }
            .transition(.asymmetric(insertion: .scale(scale: DSBubble.dealt, anchor: .top).combined(with: .opacity),
                                    removal: .opacity)) }
        }
    }

    private func accountRow(_ which: Mark, _ name: String, _ word: String) -> some View {
        HStack(spacing: DS.Space.s3) {
            mark(which, size: FeedScreen.settingsMark).clipShape(Circle())
            Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: word).dsText(.body20).foregroundStyle(DS.textSecondary)
        }
    }

    private func bubble(_ line: Line) -> some View {
        HStack(spacing: DS.Space.s3) {
            switch line.mark {
            case .app(let name): BridgeIcon(name: name, size: DS.Mark.row)
            case .asset(let symbol): AssetMark(name: symbol, size: DS.Mark.row)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: line.title).dsText(.body20).foregroundStyle(DS.textPrimary)
                if let under = line.under {
                    Text(verbatim: under).dsText(.subhead15).foregroundStyle(DS.textSecondary)
                }
            }
            .lineLimit(1)
            if let amount = line.amount {
                Text(verbatim: amount).dsText(.price20).foregroundStyle(DS.textPrimary)
                    .padding(.leading, DS.Space.s3)
                    .fixedSize()
            }
        }
        .padding(.horizontal, DS.Space.s3)
        .padding(.vertical, DS.Space.s2 + DS.Space.s1)
        .background(line.yours ? DSBubble.lifted : DSBubble.news,
                    in: DSBubble.says(yours: line.yours))
    }

    /// Home's own ask (`homeAskPrivateRow`), as it reads there.
    private var askLine: some View {
        HStack(spacing: DS.Space.s2) {
            AssetMark(name: "USDC", size: 20)
            Text(verbatim: String(localized: "\("USDC") arrived, in public"))
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DS.Space.s2)
            DSReplyBubble(word: String(localized: "Make private"), action: {}).fixedSize()
        }
    }

    // MARK: - The cover

    /// The cover spoken as ONE label, composed from the two strings its
    /// headline draws.
    private var coverSpoken: String {
        [String(localized: "Keep it moving"), String(localized: "privately.")]
            .joined(separator: " ")
    }

    var body: some View {
        ZStack {
            DS.page.ignoresSafeArea()

            if let film = IntroFilm.url, !still {
                // The film's own paper, whatever the theme.
                Color.black.ignoresSafeArea()
                IntroFilm(url: film)
                    .aspectRatio(9.0 / 16.0, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
            } else {
            VStack(alignment: .leading, spacing: 0) {
                CasberiAppIcon(size: 56)
                    .padding(.top, DS.Space.s8)
                    .padding(.bottom, DS.Space.s3)
                    .accessibilityHidden(true)
                headline
                    .dsText(.heading40).foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(still ? Beat.slogan : [.scattered, .balance, .privately].contains(beat) ? Beat.allOfIt : beat)
                    .transition(.opacity)

                // The room under the headline, filled from the foot; what
                // does not fit leaves off the top, faded, never cut hard.
                GeometryReader { geo in
                    ZStack(alignment: .top) {
                        if still || beat == .scattered {
                            thread.transition(.scale(scale: DSBubble.dealt, anchor: .top).combined(with: .opacity))
                        } else {
                            stage
                                .id(beat == .balance ? Beat.allOfIt : beat)
                                .transition(.scale(scale: DSBubble.dealt, anchor: .top).combined(with: .opacity))
                        }
                    }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: still || beat == .scattered ? .center : .top)
                        .onAppear { rows = max(1, Int(geo.size.height / Self.rowHeight)) }
                        .onChange(of: geo.size.height) { _, h in
                            if standing.isEmpty { rows = max(1, Int(h / Self.rowHeight)) }
                        }
                }
                .clipped()
                .padding(.top, DS.Space.s4)
                .allowsHitTesting(false)
                askLine
                    .opacity(still ? 1 : 0)
                    .padding(.top, DS.Space.s4)
                    .padding(.bottom, DS.Space.s4)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, DS.Space.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dsAdaptiveContentWidth()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { start() }
        // The first scroll leaves the cover, not the rows under it.
        .gesture(DragGesture(minimumDistance: 24).onChanged { _ in start() })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(coverSpoken))
        // What activating DOES, not how — VoiceOver already says how.
        .accessibilityHint(Text("Opens Casberi now"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { start() }
        .task { await land() }
        .task {
            // **NEVER OVER YOUR OWN THINGS (2026-10-16, user: "i opened the
            // app and it started me in demo mode", then "when i exit my notes
            // in feed do not show").** `begin` replaces the connected apps
            // with the demo's and Exit empties them, so a cover raised on an
            // install that already holds the person's own apps or things
            // (`onboarded` read false for any reason) lifts at once instead.
            if !replay, !DemoMode.isActive, Self.holdsYourOwn(store: store, context: modelContext) {
                NSLog("[Casberi] introCover: your own things are here, no demo")
                onStart()
                return
            }
            // **NO DEMO BEGINS HERE (prd §1741).** The cover lifts into the
            // person's own empty Feed, which says what to do next. A demo
            // already running (`-demoEnter`, or one begun before this build)
            // still pours under the cover, so the page behind is full.
            let mounted = Date.timeIntervalSinceReferenceDate
            if DemoMode.isActive, !replay {
                // A beat, so the bubbles are on screen before the pour
                // takes the main actor.
                try? await Task.sleep(for: .milliseconds(300))
                await DemoMode.pourIfNeeded(context: modelContext)
                // "Returned" is not "landed": another caller may hold the
                // pour, and the feed's query takes a beat to show the rows.
                var settling = 0
                while DemoMode.pourOutstanding && settling < 600 {
                    try? await Task.sleep(for: .milliseconds(50))
                    settling += 1
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
            if still {
                let remaining = Self.stillLift - (Date.timeIntervalSinceReferenceDate - mounted)
                if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
            } else {
                // After the story has played, however long its beats took.
                while !played && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
            start()
        }
        #if DEBUG
        // `-howItWorksCTA <s>` lifts the cover after a delay — the same hook
        // name the old greeting's CTA answered to, so every launch recipe
        // that used it still lands in the demo.
        .onAppear {
            let delay = UserDefaults.standard.double(forKey: "howItWorksCTA")
            guard delay > 0 else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                NSLog("howItWorksCTA: fired (demo)")
                start()
            }
        }
        #endif
    }

    /// Whether this install already holds the person's own: a connected
    /// app, or any of the newest things that is not a demo row.
    @MainActor
    static func holdsYourOwn(store: BridgeStore, context: ModelContext) -> Bool {
        // Before the first unlock nothing saved can be read, so an empty
        // read proves nothing (prd §1361): no demo over a list not yet seen.
        guard UIApplication.shared.isProtectedDataAvailable else { return true }
        store.hydrateIfNeeded()
        if !store.bridges.isEmpty { return true }
        var newest = FetchDescriptor<Thing>(sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        newest.fetchLimit = 50
        return ((try? context.fetch(newest)) ?? []).contains { thing in
            guard let ref = thing.sourceRef else { return true }
            return !DemoSeedAll.refPrefixes.contains { ref.hasPrefix($0) }
        }
    }

    private func start() {
        guard !leaving else { return }
        DSHaptic.tap()
        leaving = true
        onStart()
    }
}
