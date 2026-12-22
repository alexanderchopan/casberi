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
    /// The ask has landed.
    @State private var asked = false
    /// One gesture, one exit — a tap and a drag can both land in one frame.
    @State private var leaving = false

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
    /// Seconds the ask stands before the cover lifts on its own; with nothing
    /// moving, seconds from appear.
    private static let askRead: Double = 2.0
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

    private var still: Bool { reduceMotion || DemoMode.isActive }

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
        try? await Task.sleep(for: .seconds(Self.holdBetween / 2))
        withAnimation(DS.Motion.standard) { asked = true }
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

            VStack(alignment: .leading, spacing: 0) {
                CasberiAppIcon(size: 56)
                    .padding(.top, DS.Space.s8)
                    .padding(.bottom, DS.Space.s3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Keep it moving").foregroundStyle(DS.textPrimary)
                    Text("privately.").foregroundStyle(DS.pickInk)
                }
                .dsText(.heading40)
                .fixedSize(horizontal: false, vertical: true)

                // The room under the headline, filled from the foot; what
                // does not fit leaves off the top, faded, never cut hard.
                GeometryReader { geo in
                    thread
                        .frame(maxHeight: .infinity, alignment: .center)
                        .onAppear { rows = max(1, Int(geo.size.height / Self.rowHeight)) }
                        .onChange(of: geo.size.height) { _, h in
                            if standing.isEmpty { rows = max(1, Int(h / Self.rowHeight)) }
                        }
                }
                .clipped()
                .padding(.top, DS.Space.s4)
                .allowsHitTesting(false)
                askLine
                    .opacity(still || asked ? 1 : 0)
                    .padding(.top, DS.Space.s4)
                    .padding(.bottom, DS.Space.s4)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, DS.Space.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dsAdaptiveContentWidth()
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
            if !DemoMode.isActive, Self.holdsYourOwn(store: store, context: modelContext) {
                NSLog("[Casberi] introCover: your own things are here, no demo")
                onStart()
                return
            }
            // **NO DEMO BEGINS HERE (prd §1741).** The cover lifts into the
            // person's own empty Feed, which says what to do next. A demo
            // already running (`-demoEnter`, or one begun before this build)
            // still pours under the cover, so the page behind is full.
            let mounted = Date.timeIntervalSinceReferenceDate
            if DemoMode.isActive {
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
                // After the ask has landed, however long the beats took.
                while !asked && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                try? await Task.sleep(for: .seconds(Self.askRead))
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
