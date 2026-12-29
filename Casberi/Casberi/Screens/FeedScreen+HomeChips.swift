import SwiftUI

// **HOME'S FEED IS FILTERED IN PLACE (owner, 2026-12-16: "i'm not sure the
// glass pill really works, and think the chips may be better … maybe it
// should filter instead of jump").** Feed is lit and the whole feed scrolls; a
// category shows that one alone, under the chips. Once you scroll past them
// they stay at the top, under the clock, so the way to another is always in
// reach. The glass pill on the bar that named and listed the same sections
// left with them back: the bar is Move alone.

extension FeedScreen {
    static let homeChipsAnchor = "home.chips"

    /// The chips over the feed they filter: the categories with something in
    /// them. One category is the whole feed, with nothing to narrow.
    @ViewBuilder
    func homeChips(_ names: [String]) -> some View {
        if homeHeadShown, names.count > 1 {
            // **THE CHIPS ARE NOT IN THE PAGE (owner, 2026-12-17, idea 1:
            // "do it").** The thread runs on from your money into the feed;
            // the chips drop in under the clock as the feed reaches it
            // (`HomePinnedChips`). Where their row stood is air over the
            // first section, and the mark the pinned copy and a pick measure
            // from, taken as the chips' own height.
            Color.clear
                .frame(height: HomeChipStrip.restAir)
                .accessibilityHidden(true)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    HomeChipsPlace.shared.stands(at: frame.minY, height: HomeChipsPlace.shared.tall)
                }
                .onAppear { HomeChipsPlace.shared.names = names }
                .onChange(of: names) { _, now in HomeChipsPlace.shared.names = now }
                .onDisappear { HomeChipsPlace.shared.left() }
                .id(Self.homeChipsAnchor)
                .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin,
                                     bottom: 0, trailing: HomeSlipPaper.margin))
                .feedRowBackground()
                .listRowSeparator(.hidden)
        }
    }

    /// The category Home is narrowed to, nil for the whole feed. A pick whose
    /// category has left the page narrows nothing.
    func homePicked(_ names: [String]) -> String? {
        guard names.count > 1, let homeCategory, names.contains(homeCategory) else { return nil }
        return homeCategory
    }

    /// A chip pressed: nil is Feed, and the lit one again is Feed too. The chip
    /// lights at once; the rows follow under `HomeChipsVeil`.
    func homePick(_ name: String?) {
        let place = HomeChipsPlace.shared
        let now = place.going.map(\.name) ?? homeCategory
        let next = now == name ? nil : name
        guard next != now else { return }
        place.going = .init(name: next)
    }

    /// The chips again, held at the top once their row has scrolled past it.
    @ViewBuilder
    var homePinnedChips: some View {
        if homeHeadShown {
            HomePinnedChips(picked: homePicked(HomeChipsPlace.shared.names), top: Self.pinLine, pick: homePick)
            // The balance, small, once the large one has scrolled away.
            HomeFigureFollows(words: { homeFollowingWords }, top: Self.pinLine)
        }
    }

    /// What the small figure at the top repeats: the balance as Home's head
    /// works it out (`homeMoneyStack`), so the two never disagree.
    var homeFollowingWords: String? {
        guard let shown = portfolioShown, shown.totalUSD > 0 else { return nil }
        if BalancePrivacy.shared.withheld { return BalancePrivacy.mask }
        let checking = homeSendNote.flatMap { OwnSendPending.shown(read: homeBalanceUSD(shown), note: $0, now: .now) }
        return WalletValue.exactMoney(homeSideUSD ?? checking ?? homeBalanceUSD(shown))
    }

    /// Its own layer: it fills the screen, and the held chips beside it would
    /// be centred in the room it takes.
    @ViewBuilder
    var homeChipsVeil: some View {
        if homeHeadShown { HomeChipsVeil() }
    }

    /// Under the rows, the air that lets the chips reach the top: none where
    /// the rows already fill the screen, and none until a chip is pressed.
    /// Under the whole feed too: without it, Feed pressed over a short one
    /// had nowhere to stand and the page dropped.
    @ViewBuilder
    func homeChipsRoom(_ names: [String]) -> some View {
        if homeHeadShown, names.count > 1 {
            HomeChipsRoom(window: Self.windowSize.height, top: Self.pinLine)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
    }
}

extension View {
    /// A pick swaps the rows where the chips stand, and Home left behind
    /// comes back whole: the chips on Feed, the holdings card shut.
    func homeChipHooks(_ screen: FeedScreen, _ proxy: ScrollViewProxy) -> some View {
        self
            .modifier(HomeChipsSwap(screen: screen, proxy: proxy))
            .onChange(of: screen.isActive) { _, active in
                // The holdings card is always shut when you come back.
                if !active, screen.homeHeadShown {
                    HoldingsFold.shared.land()
                    HomeChipsPlace.shared.settle()
                }
            }
    }
}

/// **A PICK CHANGES THE ROWS AND MOVES NOTHING (owner, 2026-12-16: "it jerks
/// around a bit not smoothly").** The rows went at once, then the page
/// scrolled, then scrolled again to settle, under bubbles still landing. Then
/// the rows faded to the bare page first, and on every tap the screen blinked
/// black while the list was built (same day: "the screen bounces around").
/// Now a picture of the old rows stands still over the list until the new
/// ones are in their place, and fades off them. The chips never leave the finger, so the next one is
/// a tap away; where they are held at the top, the rows start under them.
private struct HomeChipsSwap: ViewModifier {
    let screen: FeedScreen
    let proxy: ScrollViewProxy

    func body(content: Content) -> some View {
        content.task(id: HomeChipsPlace.shared.going) { await swap() }
    }

    private func swap() async {
        let place = HomeChipsPlace.shared
        guard let going = place.going else { return }
        // Another page kept beside Home answers nothing.
        guard screen.isActive, screen.homeHeadShown else { return }
        place.cover()
        let held = place.pinned
        // The chip lights before the list is built, which holds every frame.
        // One pressed meanwhile takes over, the picture still up.
        guard (try? await Task.sleep(for: .milliseconds(120))) != nil else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { place.remeasure(); screen.homeCategory = going.name }
        guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
        // Held at the top, the rows start under the chips: asked until they do.
        var tries = 0
        while held, tries < 8 {
            withTransaction(instant) { proxy.scrollTo(FeedScreen.homeChipsAnchor, anchor: .top) }
            guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
            tries += 1
            if tries > 1, abs(place.y - FeedScreen.pinLine) < 1 { break }
        }
        place.going = nil
        place.uncover()
    }
}

/// Feed and the categories on one line. Feed is the whole of it, named for
/// what it is: "All" stood over your money too, and two rows led by the same
/// white chip read as one control twice (owner, 2026-12-16). Where they do not fit, the line
/// scrolls sideways, never onto a second one the feed would pay for.
struct HomeChipStrip: View {
    let names: [String]
    let picked: String?
    let pick: (String?) -> Void
    /// The air over and under the chips, at rest and at the top alike.
    static let air: CGFloat = DS.Space.s2
    /// The air their row leaves in the page, under your money.
    static let restAir: CGFloat = DS.Space.s8 - DS.Space.s1

    /// The chip pressed, lit before its rows have come.
    private var lit: String? {
        if let going = HomeChipsPlace.shared.going { going.name } else { picked }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            chips
            ScrollView(.horizontal) { chips }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Show"))
    }

    private var chips: some View {
        HStack(spacing: DS.Space.s1) {
            DSBubbleChip(words: String(localized: "Feed"), on: lit == nil, small: true) { pick(nil) }
                .fixedSize()
            ForEach(names, id: \.self) { name in
                DSBubbleChip(words: name, on: lit == name, small: true) { pick(name) }
                    .fixedSize()
            }
        }
    }
}

/// Where the chips' row stands on screen, read by the pinned copy alone so a
/// scroll never redraws the page.
@MainActor @Observable
final class HomeChipsPlace {
    static let shared = HomeChipsPlace()
    /// The chips the row draws, for its copy at the top.
    var names: [String] = []
    /// The row has gone past the line its copy stands on.
    private(set) var pinned = false
    /// A pick on its way: its chip is lit, its rows are not in yet.
    struct Going: Equatable {
        let id = UUID()
        let name: String?
    }
    var going: Going?
    /// The old rows, pictured over the list while it changes.
    private(set) var picture: UIView?
    /// The picture is up; it fades off once the new rows stand.
    private(set) var veiled = false
    /// The chips' foot when they were pressed, where the picture starts.
    private(set) var veilTop: CGFloat = 0
    /// A chip was pressed on this visit, so the room under the rows stands.
    private(set) var pressed = false
    /// How far a picked category's rows run under the chips' top.
    private(set) var span: CGFloat = 0
    /// The pinned chips' height, air included, measured where they stand.
    @ObservationIgnored var tall: CGFloat = 62
    /// How far the pinned chips reach past the air their row leaves: what a
    /// picked category's rows start under.
    var overRest: CGFloat { max(0, tall - HomeChipStrip.restAir) }
    @ObservationIgnored private(set) var y: CGFloat = .infinity
    @ObservationIgnored private(set) var height: CGFloat = 0
    @ObservationIgnored private(set) var foot: CGFloat = 0
    @ObservationIgnored private var reading = false

    func stands(at y: CGFloat, height: CGFloat) {
        self.y = y
        self.height = height
        read()
        // At the line too: a pick rests there, under the page's own top fade.
        note(pinned: y < FeedScreen.pinLine + 1)
    }

    /// No pick under way, and nothing over the rows.
    func settle() { going = nil; veiled = false; picture = nil; pressed = false }

    /// The screen as it stands, over the rows alone. A second chip pressed
    /// before the first one's rows are in keeps the first picture.
    func cover() {
        pressed = true
        guard !veiled else { return }
        veilTop = max(0, pinned ? FeedScreen.pinLine : y) + height
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            picture = window?.snapshotView(afterScreenUpdates: false)
            veiled = true
        }
    }

    func uncover() {
        withAnimation(DS.Motion.swap) { veiled = false } completion: {
            if !self.veiled { self.picture = nil }
        }
        // The held copy stayed put while its row moved under it.
        if y.isFinite { note(pinned: y < FeedScreen.pinLine + 1) }
    }

    /// A new list's length is not known: all the room there is, until its
    /// own foot reports. The old one's foot took the room away mid-change.
    func remeasure() { foot = 0; span = 0 }

    func ends(at y: CGFloat) { foot = y; read() }

    /// Recycled off the top, it is past the line; off the foot it is not.
    func left() {
        if y < FeedScreen.windowSize.height / 3 { note(pinned: true) }
        y = .infinity
        read()
    }

    /// The chips and the foot report one after the other for one move of the
    /// page. Read between the two, the span was off by that move, the room
    /// changed, and that moved the page again: it shook as it landed. So both
    /// are in before it is read.
    private func read() {
        guard !reading else { return }
        reading = true
        DispatchQueue.main.async { [self] in
            reading = false
            measure()
        }
    }

    private func measure() {
        // Recycled off the top, the rows run past a screen and need no room.
        guard y.isFinite || (pinned && !veiled) else { return }
        let now = y.isFinite ? max(0, foot - y) : FeedScreen.windowSize.height
        if abs(span - now) >= 1 { span = now }
    }

    private func note(pinned now: Bool) {
        // While the rows change under the picture the chips stay where the
        // finger found them: their row moves, and its copy blinked away.
        guard !veiled, pinned != now else { return }
        pinned = now
    }
}

/// The old rows over the new ones, under the chips, while they change.
private struct HomeChipsVeil: View {
    var body: some View {
        let place = HomeChipsPlace.shared
        ZStack {
            if let picture = place.picture {
                HomeChipsPicture(view: picture)
                    .mask { Rectangle().padding(.top, place.veilTop) }
                    .id(ObjectIdentifier(picture))
                    .transition(.identity)
            }
        }
            .opacity(place.veiled ? 1 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct HomeChipsPicture: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.isUserInteractionEnabled = false
        host.addSubview(view)
        return host
    }
    func updateUIView(_ host: UIView, context: Context) {}
}

private struct HomePinnedChips: View {
    let picked: String?
    let top: CGFloat
    let pick: (String?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let place = HomeChipsPlace.shared
        ZStack(alignment: .top) {
            if place.pinned, place.names.count > 1 { chips(place) }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        // They drop in as the feed reaches the clock, and rise away when you
        // go back up to your money; Reduce Motion fades them.
        .animation(reduceMotion ? DS.Motion.fade : DS.Motion.glide, value: place.pinned)
    }

    private func chips(_ place: HomeChipsPlace) -> some View {
            HomeChipStrip(names: place.names, picked: picked, pick: pick)
                .padding(.horizontal, HomeSlipPaper.margin)
                .padding(.vertical, HomeChipStrip.air)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { place.tall = $0 }
                .padding(.top, top)
                .background {
                    // The page's own ground, up under the clock, fading out
                    // over the rows that pass beneath.
                    VStack(spacing: 0) {
                        DS.page
                        LinearGradient(colors: [DS.page, DS.page.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: DS.Space.s3)
                    }
                    .padding(.bottom, -DS.Space.s3)
                }
                .ignoresSafeArea(edges: .top)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }
}

private struct HomeChipsRoom: View {
    let window: CGFloat
    let top: CGFloat

    var body: some View {
        let place = HomeChipsPlace.shared
        Color.clear
            .frame(height: 1)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { place.ends(at: $0) }
            .padding(.bottom, !place.pressed ? 0 : max(0, window - top - place.span - DSDock.seatClearance))
            .accessibilityHidden(true)
    }
}
