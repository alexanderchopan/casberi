import SwiftData
import SwiftUI

/// **RECEIVE IS TWO CARDS: PRIVATE AND PUBLIC.** That is the one thing someone
/// being paid has to decide. Which place, which network and how soon are what
/// an expert knows, so none of it is asked: Token and Network narrow the cards
/// where someone has been told one, and the Private card gives the address
/// that fits. Both stand in exactly the room Home's own cards take
/// (`HomeHoldingsCard`), on Home and on Receive's own page, so nothing under
/// them moves.
///
/// **THE KEY IS THE NEXT THING TO DO.** Copy stands only where a tap copies.
/// Where several private addresses would do it says Choose, where one has to
/// be made first Get, where money is stuck Pay or Finish. Share stands beside
/// Copy from the start: sending an address is as common as copying it.
///
/// **A CARD AT REST IS ITS NAME.** Lines come when there is something to say:
/// it was copied, money came in, or nothing private fits what was asked. The
/// name makes room for them and takes it back.
///
/// **THE LOGOS ARE THE PLACES.** The Private card wears the ones it would
/// choose between, fewer as you pick, and opened, each goes out to its own
/// row. Tapped rather than asked, the card lists every private address, the
/// ones only a place's own accounts can pay too.
struct ReceiveCards: View {
    /// Nil before there is an account: Privacy Pools needs none, so the
    /// Private card stands alone.
    let account: String?
    /// The networks your one public address is good on from this phone.
    let networks: [String]
    /// The rows Home's cards are tall, which these share.
    let lines: Int
    /// Opens Send filled with the ETH an address is short of. Nil where no
    /// account of yours can pay.
    var payGas: ((_ address: String, _ eth: String) -> Void)? = nil
    /// On Home each card is the other side of the ones you hold.
    var turns = false

    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line

    /// What the addresses say, as the cards say it: a new payment waits here
    /// for its token to land.
    @State private var known: [ReceiveWords.News]?
    /// Money seen to come in, or to turn private, while this stood.
    @State private var events: [ReceiveWords.News] = []
    /// The one that came in last, which the card says over any other.
    @State private var fresh: String?
    /// Failed moves whose address is short of ETH.
    @State private var short: Set<String> = []
    /// What is being read, signed or tried again, and what its key says.
    @State private var busy: (id: String, words: String)?
    /// The place whose address you last gave out, which is looked at sooner.
    @State private var waitsOn: String?
    @State private var drop: Drop?
    /// The card under a payment just landed: true for Public.
    @State private var gives: Bool?

    /// Money on its way down to a card.
    private struct Drop {
        /// The payment it is, until it is down.
        var falling: String?
        let image: UIImage?
        let publicly: Bool
        let show: () -> Void
    }

    private var receive: HomeReceive { .shared }
    private var demo: Bool { DemoMode.isActive || account.map(YourAccountDemo.isDemo) ?? false }

    /// The addresses made for one payment, which need no account of yours.
    private static let oneTime = ["pools", "railgunOpen"]
    /// Between the two cards.
    private static let gap = DS.Space.s2 + DS.Space.hair
    /// How far a card goes down under what lands on it.
    private static let dip: CGFloat = 5

    var body: some View {
        let places = account == nil ? ReceivePlaces.privately.filter { Self.oneTime.contains($0.id) } : ReceivePlaces.privately
        let terms = ReceivePlaces.terms
        let whole = pitch * CGFloat(lines) + HomePlaceBand.run
        let two = account != nil && !places.isEmpty
        let half = two ? (whole - Self.gap) / 2 : whole
        let unit = pitch / HomeHoldingPitch.line
        let now = ReceiveNews.all(pays: payGas != nil, short: short)
        let givesPublic = receive.sharing == "public"
        ZStack(alignment: .top) {
            if account != nil {
                publicCard(terms, unit: unit, half: half, whole: whole)
                    .modifier(ReceiveTurn(on: turns, place: 2))
                    .offset(y: (givesPublic || !two ? 0 : half + Self.gap) + (gives == true ? Self.dip : 0))
                    .zIndex(givesPublic ? 5 : drop?.publicly == true ? 4 : 1)
                    // Under the one that stands open, it is not there to press.
                    .accessibilityHidden(!givesPublic && (receive.opened != nil || receive.sharing != nil))
            }
            if !places.isEmpty {
                privateCard(places, terms, unit: unit, half: half, whole: whole)
                    .modifier(ReceiveTurn(on: turns, place: 0))
                    .offset(y: gives == false ? Self.dip : 0)
                    .zIndex(2)
                    .accessibilityHidden(givesPublic)
            }
            if let drop, let image = drop.image {
                ReceiveDrop(image: image, to: (drop.publicly && two ? half + Self.gap : 0) + 34) { landed(drop) }
                    .frame(height: whole)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(drop.publicly ? 3 : 0)
            }
        }
        .frame(maxWidth: .infinity).frame(height: whole, alignment: .top)
        .animation(reduceMotion ? nil : DS.Motion.glide, value: givesPublic)
        // Privacy Pools' minimums for its lines, read once a minute at most,
        // and its one-time addresses looked at while the cards show.
        .task {
            if PrivateMove.available, !DemoMode.isActive {
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
            }
        }
        .task { if PrivateMove.freshAvailable { await ReceiveNews.watch(context: context) } }
        .task { await watchArrivals() }
        // Which token was the question; its address is made now.
        .task {
            guard receive.makes else { return }
            receive.makes = false
            guard let door = receive.ask.given(ReceivePlaces.doors("tacit")) else { return }
            if door.toMake { get(receive.ask) } else { copy("tacit", door) }
        }
        // Aztec notices a payment at a reading: waited on, it is read every
        // half minute. Not at once, so giving an address out starts no engine.
        .task(id: waitsOn) {
            guard waitsOn == "aztec", !DemoMode.isActive else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                await AztecAccountStore.shared.refresh()
            }
        }
        .onChange(of: now, initial: true) { _, now in heard(now) }
        .task(id: now.filter { $0.stage == .notMoved }.map(\.id)) {
            guard !DemoMode.isActive else { return }
            short = await ReceiveNews.readShort()
        }
        #if DEBUG
        .task { await arriveByHook() }
        #endif
    }

    // MARK: - Private

    private func privateCard(_ places: [ReceivePlaces.Place], _ terms: ReceiveWords.Terms,
                             unit: CGFloat, half: CGFloat, whole: CGFloat) -> some View {
        let ask = receive.ask
        let choices = ask.choices(places)
        let listed = receive.opened == .fitting ? choices : ask.listed(places)
        // A place's two stand on a card of their own: more than four rows left
        // no room for a thumb between one address and the next.
        let one = placeOpen, both = one != nil
        let shown = one.map { one in listed.filter { ReceivePlaces.home($0) == one } } ?? Self.byPlace(listed)
        let sharing = receive.sharing.flatMap { id in places.first { $0.id == id } }
        let open = receive.opened != nil && sharing == nil
        let news = news(in: open ? shown : choices)
        let copied = receive.copied.flatMap { id in places.first { $0.id == id } }
        let said: Said? = copied.flatMap { place in
            ask.given(place.doors).map { Said(lines: ReceiveWords.lines(place.id, $0, token: ask.token, terms)) }
        } ?? news.map(Said.init) ?? ask.lack(places.map(\.doors)).map { Said(lines: [ReceiveWords.lacks($0, token: ask.token)]) }
        let up = open || sharing != nil || said != nil
        // One logo a place, whichever of its addresses would do.
        let wears = sharing.map { [$0.id] } ?? Self.byPlace(open ? shown : choices.isEmpty ? places.map(\.id) : choices)
        let atRows = open && !both
        let title = sharing == nil ? one.map { ReceiveWords.name($0) } ?? String(localized: "Private") : String(localized: "Private")
        // The name gives up the logos' room while each stands at its row.
        let indent = atRows ? 0 : Metrics.mark + Metrics.beside
        let metrics = Metrics(unit: unit, half: half, whole: whole, rows: both ? 2 : max(3, shown.count),
                              said: said != nil && !open && sharing == nil)
        return ReceiveCardShell(height: open || sharing != nil ? whole : half, name: Text("Private"),
                                says: (said?.lines ?? []).joined(separator: ". ")) {
            tapPrivate(places, choices)
        } content: {
            head(title, metrics, up: up, indent: indent)
                .opacity(choices.isEmpty ? 0.35 : 1)
            ForEach(places, id: \.id) { place in
                let seat = metrics.seat(of: place.id, in: wears, open: atRows, up: up)
                ReceiveMark(image: ReceivePlaces.mark(place.id), side: seat.side)
                    .offset(x: seat.x, y: seat.y)
                    .opacity(!seat.worn ? 0 : choices.isEmpty ? 0.35 : 1)
            }
            .allowsHitTesting(false)
            if let sharing, let door = ask.given(sharing.doors) {
                share(sharing.id, door, terms, metrics)
            } else if open {
                if let said {
                    HStack(spacing: DS.Space.s2) {
                        // The name's own room: no line runs under it.
                        Text(verbatim: title).dsText(.heading24).lineLimit(1).fixedSize().hidden()
                        words(said, trailing: true).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(height: metrics.head)
                    .padding(.leading, DS.Space.s4 + indent)
                }
                rows(places, shown: shown, listed: listed, choices: choices, terms, metrics)
                    .id(one)
            } else {
                if let said { words(said).offset(y: metrics.under) }
                keys(places, choices: choices, news: copied == nil ? news : nil)
                    .frame(maxWidth: .infinity, alignment: .trailing).frame(height: metrics.head)
                    .offset(y: up ? 0 : metrics.rest)
            }
        }
        .animation(reduceMotion ? nil : DS.Motion.glide, value: Pose(up: up, open: atRows, sharing: sharing?.id, wears: wears))
    }

    /// The place whose two addresses stand open.
    private var placeOpen: String? {
        if case .place(let id)? = receive.opened { id } else { nil }
    }

    /// Each place once, by the first of its addresses.
    private static func byPlace(_ ids: [String]) -> [String] {
        ids.filter { id in id == ids.first { ReceivePlaces.home($0) == ReceivePlaces.home(id) } }
    }

    /// Every address in the open list, each with its own two keys. Chosen
    /// between, each says how soon. Where a place has two, its key opens them,
    /// named by who can pay each.
    private func rows(_ places: [ReceivePlaces.Place], shown: [String], listed: [String], choices: [String],
                      _ terms: ReceiveWords.Terms, _ metrics: Metrics) -> some View {
        let ask = receive.ask, both = placeOpen != nil
        return VStack(spacing: 0) {
            ForEach(shown, id: \.self) { id in
                if let place = places.first(where: { $0.id == id }) {
                    let door = ask.given(place.doors)
                    HStack(spacing: DS.Space.s2) {
                        // The card's own tap is under them.
                        Group {
                            Text(verbatim: both ? ReceiveWords.payers(door) : ReceiveWords.name(ReceivePlaces.home(id)))
                                .dsText(.heading20).fontWeight(.medium)
                                .foregroundStyle(DS.textPrimary)
                            if !both, !ask.isEmpty, choices.count > 1, choices.contains(id), door?.anyWallet == true, receive.copied != id,
                               let soon = ReceiveWords.soon(id) {
                                Text(verbatim: soon).dsText(.label15).foregroundStyle(DS.textSecondary)
                            }
                        }
                        .allowsHitTesting(false)
                        Spacer(minLength: 0)
                        if busy?.id == id {
                            ReceiveKey(word: busy?.words ?? "")
                        } else if !both, listed.contains(where: { $0 != id && ReceivePlaces.home($0) == ReceivePlaces.home(id) }) {
                            button(Text("Choose"), says: Text("Choose a \(ReceiveWords.name(ReceivePlaces.home(id))) address")) {
                                change { receive.copied = nil; receive.opened = .place(ReceivePlaces.home(id)) }
                            } label: { ReceiveKey(word: String(localized: "Choose")) }
                        } else if door?.toMake ?? true {
                            getKey(ask)
                        } else {
                            addressKeys(id, bare: true)
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.leading, (both ? Metrics.mark : Metrics.rowMark) + Metrics.beside)
                    .frame(height: metrics.row)
                }
            }
        }
        .padding(.leading, DS.Space.s4).padding(.trailing, DS.Space.s3)
        .offset(y: metrics.list)
        .transition(.asymmetric(insertion: .opacity.animation(DS.Motion.swap.delay(0.08)), removal: .opacity.animation(DS.Motion.swap.speed(2))))
    }

    /// The closed card's key: whatever comes next.
    @ViewBuilder
    private func keys(_ places: [ReceivePlaces.Place], choices: [String], news: ReceiveWords.News?) -> some View {
        let ask = receive.ask
        Group {
            if let busy, news?.id == busy.id || choices.contains(busy.id) {
                ReceiveKey(word: busy.words)
            } else if let news, let act = news.act {
                let word = switch act {
                case .pay: String(localized: "Pay")
                case .finish: String(localized: "Finish")
                case .again: String(localized: "Try again")
                }
                button(Text(verbatim: word)) { act_(act, news) } label: { ReceiveKey(word: word, white: true) }
            } else if let copied = receive.copied, choices.contains(copied) {
                addressKeys(copied)
            } else if let news, news.sameAddress {
                addressKeys(news.place)
            } else if choices.count > 1 {
                button(Text("Choose"), says: Text("Choose a private address")) {
                    change { receive.copied = nil; receive.opened = .fitting }
                } label: { ReceiveKey(word: String(localized: "Choose")) }
            } else if let one = choices.first, let place = places.first(where: { $0.id == one }) {
                if ask.given(place.doors)?.toMake ?? true { getKey(ask) } else { addressKeys(one) }
            }
        }
        .padding(.trailing, DS.Space.s3)
    }

    /// A tap on the card: what stands open shuts; nothing fitting, it asks
    /// for what would; else it lists every address, or gives the only one.
    private func tapPrivate(_ places: [ReceivePlaces.Place], _ choices: [String]) {
        let ask = receive.ask
        if receive.sharing != nil { change { receive.sharing = nil }; return }
        if receive.opened != nil { change { _ = receive.shut() }; return }
        guard !choices.isEmpty else {
            if let next = ask.instead(places.map(\.doors)) {
                DSHaptic.selection()
                change { receive.asked(next) }
            } else {
                // No network would help: another token would.
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { receive.pick(.token) }
            }
            return
        }
        let listed = ask.listed(places)
        guard listed.count < 2 else {
            DSHaptic.selection()
            let homes = Self.byPlace(listed).map(ReceivePlaces.home)
            change { receive.copied = nil; receive.opened = homes.count == 1 ? .place(homes[0]) : .every }
            return
        }
        guard let place = places.first(where: { $0.id == listed.first }) else { return }
        if let door = ask.given(place.doors), !door.toMake { copy(place.id, door) } else { get(ask) }
    }

    /// Tacit makes an address any wallet can pay, for one token at a time:
    /// with none asked, its key asks which and goes on from there.
    private func getKey(_ ask: ReceiveAsk) -> some View {
        button(Text("Get"), says: Text("Get a \(ask.token ?? ReceiveWords.name("tacit")) address")) { get(ask) } label: {
            ReceiveKey(word: String(localized: "Get"))
        }
    }

    // MARK: - Public

    private func publicCard(_ terms: ReceiveWords.Terms, unit: CGFloat, half: CGFloat, whole: CGFloat) -> some View {
        let ask = receive.ask
        let door = ask.given([.public.on(networks)])
        let nowhere = networks.isEmpty
        let sharing = receive.sharing == "public" && door != nil
        let copied = receive.copied == "public"
        // Never an address the account cannot follow, and never one without
        // its networks.
        let said: Said? = nowhere ? Said(lines: [String(localized: "Not on any network from this \(ThisDevice.name) yet")])
            : copied ? door.map { Said(lines: ReceiveWords.lines("public", $0, token: ask.token, terms)) }
            : door == nil ? nil : news(in: ["public"]).map(Said.init)
        let up = sharing || said != nil
        let metrics = Metrics(unit: unit, half: half, whole: whole, rows: 4, said: said != nil && !sharing)
        return ReceiveCardShell(height: sharing ? whole : half, name: Text("Public"),
                                says: (said?.lines ?? []).joined(separator: ". ")) {
            if receive.sharing != nil { change { receive.sharing = nil } }
            else if let door { if !nowhere { copy("public", door) } }
            // A network that is another's own: a tap asks without it.
            else { DSHaptic.selection(); change { receive.asked(ask.without(false)) } }
        } content: {
            head(String(localized: "Public"), metrics, up: up, indent: Metrics.mark + Metrics.beside)
            ReceiveMark(image: "brand-safe", side: Metrics.mark)
                .offset(x: DS.Space.s4, y: metrics.middle(up: up) - Metrics.mark / 2)
                .allowsHitTesting(false)
            if sharing, let door {
                share("public", door, terms, metrics)
            } else {
                if let said { words(said).offset(y: metrics.under) }
                if !nowhere, door != nil {
                    addressKeys("public")
                        .padding(.trailing, DS.Space.s3)
                        .frame(maxWidth: .infinity, alignment: .trailing).frame(height: metrics.head)
                        .offset(y: up ? 0 : metrics.rest)
                }
            }
        }
        .animation(reduceMotion ? nil : DS.Motion.glide, value: Pose(up: up, open: false, sharing: sharing ? "public" : nil, wears: []))
        // Asked a place's own accounts, it does not answer: darker, never
        // see-through.
        .colorMultiply(door == nil ? DSDim.stepsBack : .white)
        .animation(DS.Motion.swap, value: door == nil)
    }

    // MARK: - The parts

    /// Two lines at most, and the ink of the first.
    private struct Said: Equatable {
        let lines: [String]
        var ink = DS.textSecondary

        init(lines: [String]) { self.lines = lines }
        init(_ news: ReceiveWords.News) {
            lines = news.lines
            ink = switch news.tone {
            case .plain: DS.textPrimary
            case .good: DS.confirmInk
            case .warn: DS.attentionInk
            case .bad: DS.destructiveInk
            }
        }
    }

    /// What moves the card's own parts.
    private struct Pose: Equatable {
        let up: Bool, open: Bool, sharing: String?, wears: [String]
    }

    /// Where a card's parts stand, in the scale its height is drawn in.
    private struct Metrics {
        let unit: CGFloat, half: CGFloat, whole: CGFloat, rows: Int
        /// The closed card has lines to say, so its name gives them room.
        let said: Bool

        /// The logos beside the name, one or the group of them.
        static let mark: CGFloat = 32
        /// A logo at its row.
        static let rowMark: CGFloat = 28
        static let beside: CGFloat = DS.Space.s3

        /// The name's line, at the top of the card.
        var head: CGFloat { (said ? 50 : 62) * unit }
        /// How far down it stands at rest: the card's middle.
        var rest: CGFloat { (half - head) / 2 }
        /// The two lines under it.
        var under: CGFloat { 45 * unit }
        var list: CGFloat { 56 * unit }
        var row: CGFloat { (whole - list - DS.Space.s2) / CGFloat(rows) }

        func middle(up: Bool) -> CGFloat { head / 2 + (up ? 0 : rest) }

        /// A logo's place: at its row, alone beside the name, two laid one
        /// over the other, or up to four in the room of one.
        func seat(of id: String, in worn: [String], open: Bool, up: Bool) -> (x: CGFloat, y: CGFloat, side: CGFloat, worn: Bool) {
            let left = DS.Space.s4, top = middle(up: up) - Self.mark / 2
            guard let i = worn.firstIndex(of: id) else { return (left + Self.mark / 4, top + Self.mark / 4, Self.mark / 2, false) }
            if open { return (left, list + row * (CGFloat(i) + 0.5) - Self.rowMark / 2, Self.rowMark, true) }
            switch worn.count {
            case 1: return (left, top, Self.mark, true)
            case 2: return (left + 12 * CGFloat(i), top + 12 * CGFloat(i), 20, true)
            default: return (left + 17 * CGFloat(i % 2), top + 17 * CGFloat(i / 2), 15, true)
            }
        }
    }

    private func head(_ name: String, _ metrics: Metrics, up: Bool, indent: CGFloat) -> some View {
        Text(verbatim: name)
            .dsText(.heading24)
            .foregroundStyle(DS.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.leading, DS.Space.s4 + indent)
            .frame(height: metrics.head)
            .offset(y: up ? 0 : metrics.rest)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The lines come once the name has made room, and go before it is back.
    private func words(_ said: Said, trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 0) {
            ForEach(Array(said.lines.enumerated()), id: \.offset) { n, line in
                Text(verbatim: line)
                    .dsText(.label15)
                    .foregroundStyle(n == 0 ? said.ink : DS.textSecondary)
                    // The least stands at a line's end: smaller, never cut.
                    .lineLimit(1).minimumScaleFactor(0.45)
            }
        }
        .padding(.leading, trailing ? 0 : DS.Space.s4).padding(.trailing, DS.Space.s4)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .id(said.lines)
        .transition(.asymmetric(insertion: .opacity.animation(DS.Motion.swap.delay(0.14)), removal: .opacity.animation(DS.Motion.swap.speed(2))))
    }

    /// Share and Copy, two symbols. On the closed card each is a key; down
    /// the list, where there are several, the symbols alone. Copied, the
    /// second is a tick on white.
    private func addressKeys(_ id: String, bare: Bool = false) -> some View {
        let door = receive.ask.given(id == "public" ? [.public.on(networks)] : ReceivePlaces.doors(id))
        let name = ReceiveWords.name(id, door), copied = receive.copied == id
        // A place's two are told apart aloud as they are on the card.
        let payers = placeOpen == nil || id == "public" ? nil : ReceiveWords.payers(door)
        return HStack(spacing: 0) {
            button(payers.map { Text("Share the address for \($0)") } ?? Text("Share the \(name) address")) { change { receive.sharing = id } } label: {
                ReceiveKey(glyph: "square.and.arrow.up", bare: bare)
            }
            button(copied ? Text("Copied") : payers.map { Text("Copy the address for \($0)") } ?? Text("Copy the \(name) address")) {
                if let door { copy(id, door) }
            } label: {
                ReceiveKey(glyph: copied ? "checkmark" : "doc.on.doc", white: copied, bare: bare && !copied)
            }
        }
        // Their own touch runs past each; their edges stand where a word's does.
        .padding(.trailing, -ReceiveKey.past)
    }

    private func button<Label: View>(_ name: Text, says: Text? = nil, act: @escaping () -> Void,
                                     @ViewBuilder label: () -> Label) -> some View {
        Button {
            DSHaptic.tap()
            act()
        } label: { label() }
            .buttonStyle(PressKeyInside())
            .accessibilityLabel(says ?? name)
    }

    private func change(_ act: @escaping () -> Void) { withAnimation(DS.Motion.glide, act) }

    private func share(_ id: String, _ door: ReceiveAsk.Door, _ terms: ReceiveWords.Terms, _ metrics: Metrics) -> some View {
        ReceiveShare(id: id, door: door, token: receive.ask.token, terms: terms, later: demo ? { actsLater() } : nil,
                     read: { await address(id, door) }, failed: { unread(id); change { receive.sharing = nil } },
                     sent: { waitsOn = id })
            .id("\(id)|\(receive.ask.kept)")
            .padding(.horizontal, DS.Space.s4)
            .padding(.bottom, DS.Space.s3)
            .frame(height: metrics.whole - metrics.list, alignment: .top)
            .offset(y: metrics.list)
            .transition(.asymmetric(insertion: .opacity.animation(DS.Motion.swap.delay(0.08)), removal: .opacity.animation(DS.Motion.swap.speed(2))))
    }

    // MARK: - Giving an address

    private func actsLater() { chrome.flash(YourAccountDemo.actsLater) }

    /// The address a place gives now. Money under its least, or short of ETH,
    /// waits at one already given out, and that is the one to give again.
    private func address(_ id: String, _ door: ReceiveAsk.Door) async -> String? {
        if Self.oneTime.contains(id), let waits = news(in: [id]), waits.sameAddress,
           let entry = FreshReceive.shared.entries.first(where: { $0.id == waits.id }) { return entry.address }
        return await ReceivePlaces.address(id, door, token: receive.ask.token, account: account)
    }

    private func copy(_ id: String, _ door: ReceiveAsk.Door) {
        // The demo's addresses are no one's: money sent there is lost, so
        // none is ever copied.
        guard !demo else { actsLater(); return }
        guard busy == nil else { return }
        let ask = receive.ask
        Task { @MainActor in
            // Railgun's engine from cold: said only once it is a wait.
            let slow = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { busy = (id, String(localized: "Reading…")) }
            }
            let address = await address(id, door)
            slow.cancel()
            busy = nil
            guard let address else { unread(id); return }
            // Something else was asked while it was read.
            guard receive.ask == ask else { return }
            give(id, address)
        }
    }

    private func give(_ id: String, _ address: String) {
        DSPasteboard.copy(address)
        DSHaptic.tap()
        waitsOn = id
        change { receive.copied = id }
        AccessibilityNotification.Announcement(String(localized: "Copied")).post()
    }

    private func unread(_ id: String) {
        // Pools' book says what stopped it, in its own words.
        let why = Self.oneTime.contains(id) ? FreshReceive.shared.failure ?? String(localized: "No new address could be made") : nil
        chrome.flash(why ?? String(localized: "\(ReceiveWords.name(id)) did not answer"), tone: .failure)
    }

    /// Tacit's own address for a token is made when it is asked for: your
    /// co-signer signs, and what it made is copied.
    private func get(_ ask: ReceiveAsk) {
        guard ask.token != nil else {
            withAnimation(reduceMotion ? nil : DS.Motion.standard) { receive.get() }
            return
        }
        guard !demo else { actsLater(); return }
        guard busy == nil, let token = ask.token, let coSigner = YourAccountFacts.coSigners.first else { return }
        guard !StarfishReceive.shared.isBusy else {
            chrome.flash(String(localized: "Starfish is finishing another move. Try again in a minute"), tone: .failure)
            return
        }
        busy = ("tacit", String(localized: "Signing…"))
        Task { @MainActor in
            let made = StarfishReceive.shared
            await made.open(symbol: token, rewards: false, coSigner: coSigner)
            busy = nil
            guard made.symbol == token else { return }
            switch made.phase {
            case .ready(let address, _):
                if receive.ask == ask { give("tacit", address) }
                made.close()
            // An earlier one holds money: that is finished on its own page.
            case .finish: finish(token)
            case .failed(let why):
                chrome.flash(why, tone: .failure)
                made.close()
            default: made.close()
            }
        }
    }

    private func finish(_ token: String) {
        chrome.moveStarfishReceive = token
        chrome.moveTray = true
    }

    private func act_(_ act: ReceiveWords.News.Act, _ news: ReceiveWords.News) {
        switch act {
        case .finish: finish(news.token)
        case .again:
            busy = (news.id, String(localized: "Trying again…"))
            Task { @MainActor in
                await FreshReceive.shared.check(context: context, force: true)
                short = await ReceiveNews.readShort()
                busy = nil
            }
        case .pay:
            guard let payGas, let entry = FreshReceive.shared.entries.first(where: { $0.id == news.id }) else { return }
            busy = (news.id, String(localized: "Reading…"))
            Task { @MainActor in
                let eth = await FreshReceive.shared.gasToPay(entry)
                busy = nil
                if let eth { payGas(entry.address, eth) } else { short.remove(entry.id) }
            }
        }
    }

    // MARK: - Money coming in

    /// What a card with these places says, about the token being looked at:
    /// the one that just came in, then one that needs you, then the newest.
    private func news(in places: [String]) -> ReceiveWords.News? {
        let places = places.map(ReceivePlaces.home)
        let all = events + (known ?? []).filter { item in !events.contains { $0.id == item.id } }
        let mine = all.filter { places.contains(ReceivePlaces.home($0.place)) && $0.speaks(to: receive.ask.token) }
        return mine.first { $0.id == fresh } ?? mine.first { $0.act != nil } ?? mine.first
    }

    /// The addresses say something else. Money seen for the first time lands;
    /// money that was going in and is private now says so.
    private func heard(_ now: [ReceiveWords.News]) {
        guard let was = known else { known = now; return }
        guard was != now else { return }
        // On its way down already: what the addresses say is read as it lands.
        guard drop?.falling == nil else { return }
        let settled = was.filter { old in !now.contains { $0.id == old.id } }.compactMap(ReceiveNews.settled)
        let came = now.first { item in
            guard case .unread = item.stage else {
                let before = was.first { $0.id == item.id }?.stage
                return before == nil || (before.map { if case .tooLittle = $0 { true } else { false } } ?? false) && item.stage != before
            }
            return false
        }
        let show = {
            known = ReceiveNews.all(pays: payGas != nil, short: short)
            events = settled + events.filter { old in !settled.contains { $0.id == old.id } }
        }
        if let came { land(came, show) } else { withAnimation(DS.Motion.glide, show) }
    }

    private func watchArrivals() async {
        guard !DemoMode.isActive else { return }
        var mark = ReceiveArrivals.mark(context, account: account)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            for came in ReceiveArrivals.take(context, account: account, since: &mark) {
                land(came) { events.insert(came, at: 0) }
            }
        }
    }

    /// **MONEY DROPS INTO ITS CARD AS INTO A POCKET:** the token falls, goes
    /// behind the card's lit edge, and the card takes its weight. Under
    /// Reduce Motion, or where the card is not there to land on (a list or a
    /// message stands open), the line alone says it.
    private func land(_ came: ReceiveWords.News, _ record: @escaping () -> Void) {
        let publicly = came.place == "public"
        let show = {
            if publicly == (receive.copied == "public") { receive.copied = nil }
            fresh = came.id
            record()
        }
        let there = receive.picking == nil && receive.sharing == nil && !(publicly && receive.opened != nil) && drop == nil
        guard there, !reduceMotion else {
            withAnimation(DS.Motion.glide, show)
            DSHaptic.card()
            say(came)
            return
        }
        let next = Drop(falling: came.id, image: came.token.isEmpty ? nil : ReceiveDrop.image(came.token), publicly: publicly) { show(); say(came) }
        drop = next
        if next.image == nil { landed(next) }
    }

    private func landed(_ drop: Drop) {
        self.drop?.falling = nil
        DSHaptic.card()
        withAnimation(DS.Motion.glide, drop.show)
        // Whatever else changed while it fell.
        heard(ReceiveNews.all(pays: payGas != nil, short: short))
        withAnimation(DS.Motion.press) { gives = drop.publicly }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(DS.Motion.giveHold))
            withAnimation(DS.Motion.stamp) { gives = nil }
            try? await Task.sleep(for: .milliseconds(300))
            self.drop = nil
        }
    }

    private func say(_ came: ReceiveWords.News) {
        AccessibilityNotification.Announcement(came.lines.joined(separator: ". ")).post()
    }

    #if DEBUG
    /// `-receiveArrives <place>:<token>:<amount>:here|in|hour|few|gas|finish|failed`:
    /// that payment lands twelve seconds after Receive's cards stand, and one
    /// going in is private six seconds later.
    private func arriveByHook() async {
        guard let parts = UserDefaults.standard.string(forKey: "receiveArrives")?.split(separator: ":").map(String.init), parts.count == 4 else { return }
        try? await Task.sleep(for: .seconds(12))
        guard !Task.isCancelled else { return }
        let stage: ReceiveWords.News.Stage = switch parts[3] {
        case "in": .goingIn(hour: false)
        case "hour": .goingIn(hour: true)
        case "few": .tooLittle(least: "$11")
        case "gas": .needsETH(pays: payGas != nil)
        case "finish": .toFinish
        case "failed": .notMoved
        default: .here
        }
        var came = ReceiveWords.News(id: "hook", place: parts[0], token: parts[1], figure: "\(parts[2]) \(parts[1])", stage: stage)
        land(came) { events.insert(came, at: 0) }
        guard case .goingIn = stage else { return }
        try? await Task.sleep(for: .seconds(6))
        came.stage = .isPrivate
        withAnimation(DS.Motion.glide) { events = [came] }
    }
    #endif
}

/// On Home a card is the other side of one you hold (`HomeCardTurn`).
private struct ReceiveTurn: ViewModifier {
    let on: Bool
    let place: Int

    @ViewBuilder func body(content: Content) -> some View {
        if on { content.modifier(HomeCardTurn(place: place, back: true)) } else { content }
    }
}

/// A card's material and its own tap, under the keys that stand on it.
private struct ReceiveCardShell<Content: View>: View {
    let height: CGFloat
    let name: Text
    let says: String
    let act: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var pressed = false

    private var shape: UnevenRoundedRectangle { HomePlaceBand.shape(last: true) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button(action: act) { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(ReceiveCardPress(pressed: $pressed))
                .accessibilityLabel(name)
                .accessibilityValue(Text(verbatim: says))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: height, alignment: .top)
        .background { shape.fill(HomePlaceBand.face) }
        .clipShape(shape)
        .cardEdge(shape, brand: true)
        .scaleEffect(pressed ? 0.985 : 1)
        .animation(DS.Motion.press, value: pressed)
        .accessibilityElement(children: .contain)
    }
}

/// A card's press, reported so the card can dip as a whole: its face is drawn
/// outside the button's label.
private struct ReceiveCardPress: ButtonStyle {
    @Binding var pressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, now in pressed = now }
    }
}

/// A small key on a Receive card: a word, or a symbol. White is the one that
/// waits on you, and the tick of an address copied; `bare` is the symbol with
/// no key under it, down a list of several.
private struct ReceiveKey: View {
    var word: String? = nil
    var glyph: String? = nil
    var white = false
    var bare = false
    @Environment(\.keyDown) private var down

    static let size = CGSize(width: 42, height: 35)
    /// How far a key's touch runs past its sides.
    static let past = DS.Space.s1

    var body: some View {
        let face = Group {
            if let word {
                Text(verbatim: word)
                    .dsText(.body20).fontWeight(.semibold)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, DS.Space.s3)
            } else if let glyph {
                Image(systemName: glyph)
                    .dsGlyph(.body, weight: .semibold)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Self.size.width)
            }
        }
        .foregroundStyle(white ? DS.page : DS.textPrimary)
        .frame(minHeight: Self.size.height)
        // At the largest type the name keeps the room, and a symbol its key.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        Group {
            if bare {
                face.opacity(down ? 0.5 : 1).animation(DS.Motion.press, value: down)
            } else if white {
                face.keyInside(fill: DS.textPrimary)
            } else {
                face.keyInside()
            }
        }
        .padding(.horizontal, glyph == nil ? 0 : Self.past)
        .frame(minHeight: DS.Hit.min)
        .contentShape(Rectangle())
    }
}

/// **SHARE IS A MESSAGE.** What whoever pays will read, in a bubble, as it
/// will be sent: what to send, where, the least, and the address. An amount is
/// asked only here, and never has to be given: most people are owed a sum,
/// and some are topping up. Under what the address takes, the least says so in
/// Share's own place, since less is never moved in.
private struct ReceiveShare: View {
    let id: String
    let door: ReceiveAsk.Door
    let token: String?
    let terms: ReceiveWords.Terms
    /// The demo's address is no one's, so nothing is sent.
    let later: (() -> Void)?
    let read: () async -> String?
    let failed: () -> Void
    let sent: () -> Void
    @State private var typed = ""
    @State private var address: String?
    /// The .wei name that points at your Tacit ID, once read.
    @State private var wei: String?
    @FocusState private var typing: Bool

    /// Tacit's own request link, for TAC: whoever pays opens it on Tacit's
    /// site, or pastes it into Send here.
    private var link: URL? {
        guard door.from == .tacit, token == "TAC", let address else { return nil }
        return TacitPayLink.link(to: address, tac: ReceiveWords.amount(typed).flatMap(TacitPayLink.amountText))
    }

    private func message(to address: String) -> String {
        ReceiveWords.message(id, door, token: token, typed: typed, to: address, named: wei, terms)
    }

    var body: some View {
        let under = ReceiveWords.under(typed, id, door, token: token, terms)
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: message(to: link.map { "\($0.host() ?? "")/\(AddressTail.short($0.absoluteString))" } ?? address.map { AddressTail.short($0) } ?? " "))
                .dsText(.subhead15)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(4).minimumScaleFactor(0.7)
                .padding(.horizontal, DS.Space.s3).padding(.vertical, DS.Space.s2)
                .background(DSBubble.quiet, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                .allowsHitTesting(false)
            Spacer(minLength: DS.Space.s1)
            HStack(spacing: DS.Space.s2) {
                amount
                Spacer(minLength: 0)
                if let under {
                    Text("At least \(under)").dsText(.label15).foregroundStyle(DS.attentionInk).lineLimit(1)
                } else {
                    send
                }
            }
            .frame(height: DS.Hit.min)
        }
        .task {
            let read = await read()
            // Shut while it was read: nothing failed.
            guard !Task.isCancelled else { return }
            address = read
            if read == nil { failed() }
            if door.from == .tacit, !DemoMode.isActive, let whole = TacitAccount.shared.reading, let tacitID = whole.tacitAddress {
                wei = await WeiNamesSource.tacitName(owner: whole.coSigner, pointingAt: tacitID)
            }
        }
    }

    private var amount: some View {
        HStack(spacing: 0) {
            // With no token asked, the amount is dollars.
            if token == nil, !typed.isEmpty { Text(verbatim: "$").dsText(.body20).foregroundStyle(DS.textPrimary) }
            TextField(text: $typed, prompt: Text("Any amount").foregroundStyle(DS.textTertiary)) { Text("Amount") }
                .keyboardType(.decimalPad)
                .focused($typing)
                .dsText(.body20).monospacedDigit()
                .foregroundStyle(DS.textPrimary)
                .tint(DS.moveInk)
                .frame(height: DS.Hit.min)
        }
        .padding(.horizontal, DS.Space.s3)
        .frame(width: 140)
        .background {
            RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous)
                .fill(DS.surfaceWell).frame(height: ReceiveKey.size.height)
        }
    }

    @ViewBuilder private var send: some View {
        let key = ReceiveKey(word: String(localized: "Share"))
        if let later {
            Button { typing = false; later() } label: { key }.buttonStyle(PressKeyInside())
        } else if let address {
            ShareLink(item: message(to: link?.absoluteString ?? address)) { key }
                .buttonStyle(PressKeyInside())
                .simultaneousGesture(TapGesture().onEnded { typing = false; DSHaptic.tap(); sent() })
        }
    }
}

/// The token on its way down, on Core Animation: what lands it is a reading,
/// and a reading holds the main thread as the fall would play.
private struct ReceiveDrop: UIViewRepresentable {
    static let side: CGFloat = 44
    private static let fall: Double = 0.43

    let image: UIImage
    /// Where its top comes to, from the top of the cards.
    let to: CGFloat
    let landed: () -> Void

    /// The token's own mark, as the cards draw it.
    @MainActor static func image(_ token: String) -> UIImage? {
        let renderer = ImageRenderer(content: AssetMark(name: token, size: side))
        renderer.scale = UITraitCollection.current.displayScale
        return renderer.uiImage
    }

    func makeUIView(context: Context) -> Fall { Fall(image: image, to: to, landed: landed) }
    func updateUIView(_ view: Fall, context: Context) {}

    final class Fall: UIView {
        private let token = CALayer()
        private let to: CGFloat
        private let landed: () -> Void
        private var played = false

        init(image: UIImage, to: CGFloat, landed: @escaping () -> Void) {
            self.to = to
            self.landed = landed
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            clipsToBounds = false
            token.contents = image.cgImage
            token.bounds = CGRect(x: 0, y: 0, width: ReceiveDrop.side, height: ReceiveDrop.side)
            layer.addSublayer(token)
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard !played, bounds.width > 0, window != nil else { return }
            played = true
            // Right of the middle, clear of the card's own name.
            let x = bounds.width * 0.79, end = to + ReceiveDrop.side / 2
            let start = -convert(CGPoint.zero, to: nil).y - ReceiveDrop.side
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            CATransaction.setCompletionBlock { [landed, token] in
                token.removeFromSuperlayer()
                landed()
            }
            token.position = CGPoint(x: x, y: end)
            let down = CABasicAnimation(keyPath: "position.y")
            down.fromValue = start
            down.toValue = end
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = -16 * Double.pi / 180
            turn.toValue = 5 * Double.pi / 180
            let both = CAAnimationGroup()
            both.animations = [down, turn]
            both.duration = ReceiveDrop.fall
            // It gathers speed, as a thing let go does.
            both.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0.05, 0.9, 0.55)
            token.add(both, forKey: "fall")
            CATransaction.commit()
        }
    }
}

/// A place's logo on Receive: a disc.
struct ReceiveMark: View {
    let image: String
    let side: CGFloat

    var body: some View {
        Image(image)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// **RECEIVE WITH NO ACCOUNT YET:** the Private card alone, which gives
/// Privacy Pools' address: that one never needs your account. Nothing pays
/// its gas for you there, since no account of yours can.
struct ReceiveWithoutAccount: View {
    var inTray = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Receive")
                    .dsText(.heading34)
                    .foregroundStyle(DS.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, DS.Space.s4)
                ReceiveCards(account: nil, networks: [], lines: HomeHeadShape.lines)
                    .padding(.horizontal, -MovePlaceCards.out)
            }
            .padding(.horizontal, MoveSentence.sideInset(inTray))
            .padding(.top, inTray ? MoveDeck.slipAir : DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollContentBackground(.hidden)
        .onDisappear { HomeReceive.shared.clear() }
    }
}

/// **RECEIVE'S OWN PAGE,** which a few doors off Home open: Home's cards,
/// where Home's stand, with Token and Network in the air over them. A
/// picker's list takes the cards' place.
struct ReceivePage: View {
    let account: String
    let networks: [String]
    let payGas: (_ address: String, _ eth: String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let receive = HomeReceive.shared
        let places = ReceivePlaces.all(publicOn: networks)
        let asks = places.count > 1
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if asks {
                    ReceivePickers(ask: receive.ask, picking: receive.picking) { side in
                        withAnimation(DS.Motion.standard) { receive.pick(side) }
                    } clear: { side in
                        withAnimation(DS.Motion.standard) { receive.asked(receive.ask.without(side == .token)) }
                    }
                }
            }
            // The bubbles and the first card stand where Home's do.
            .padding(.top, DS.Space.hair + DS.Space.s1)
            .frame(height: ReceivePlaces.seat, alignment: .topLeading)
            Group {
                if asks, let pick = receive.picking {
                    ReceivePickList(pick: pick, places: receive.offering(places), any: !receive.getting,
                                    held: ReceivePlaces.heldPrivately, ask: receive.ask) { next in
                        withAnimation(reduceMotion ? nil : DS.Motion.standard) { receive.chose(next) }
                    }
                    .transition(.opacity)
                } else {
                    ReceiveCards(account: account, networks: networks, lines: HomeHeadShape.lines, payGas: payGas)
                }
            }
            .padding(.horizontal, -MovePlaceCards.out)
        }
        .modifier(ReceiveTravelSpace())
        // It opens on what was last asked, as Home's does.
        .onAppear { receive.clear(); receive.ask = HomeReceive.last(places.map(\.doors)) }
        .onDisappear { receive.ask = ReceiveAsk(); receive.clear() }
    }
}
