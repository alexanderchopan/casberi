import SwiftUI

// **HOME'S FEED IS FILTERED IN PLACE (owner, 2026-12-16: "i'm not sure the
// glass pill really works, and think the chips may be better … maybe it
// should filter instead of jump").** All is lit and the whole feed scrolls; a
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
            // Its own row, so the chips come to rest at the top exactly where
            // their copy stands.
            Color.clear.frame(height: ActivityWord.sectionAir - DS.Space.s4)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .accessibilityHidden(true)
            HomeChipRow(names: names, picked: homePicked(names), pick: homePick)
                .padding(.vertical, HomeChipRow.air)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { y in
                    HomeChipsPlace.shared.stands(at: y)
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

    /// A chip pressed: nil is All, and the lit one again is All too.
    func homePick(_ name: String?) {
        homeCategory = homeCategory == name ? nil : name
        // A new list's length is not known yet: all the room there is, until
        // its foot reports.
        HomeChipsPlace.shared.span = 0
        homePickedAt = .now
    }

    /// The chips again, held at the top once their row has scrolled past it.
    @ViewBuilder
    var homePinnedChips: some View {
        if homeHeadShown {
            HomePinnedChips(picked: homePicked(HomeChipsPlace.shared.names), top: Self.pinLine, pick: homePick)
        }
    }

    /// Under a picked category, the air that lets its chips reach the top:
    /// none where its rows already fill the screen.
    @ViewBuilder
    func homeChipsRoom(_ picked: String?) -> some View {
        if picked != nil {
            HomeChipsRoom(window: Self.windowSize.height, top: Self.pinLine)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
    }
}

extension View {
    /// A pick brings its category up under the chips, and Home left behind
    /// comes back whole: every chip on All, the holdings card shut.
    func homeChipHooks(_ screen: FeedScreen, _ proxy: ScrollViewProxy) -> some View {
        self
            .onChange(of: screen.homePickedAt) { _, at in
                // All from where the page rests moves nothing.
                guard at != nil, screen.isActive, screen.homeCategory != nil || HomeChipsPlace.shared.pinned else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(60))
                    withAnimation(DS.Motion.standard) { proxy.scrollTo(FeedScreen.homeChipsAnchor, anchor: .top) }
                    // The list met its new rows on the way: settle exactly.
                    try? await Task.sleep(for: .milliseconds(420))
                    guard screen.homePickedAt == at, !GestureGate.scrolling else { return }
                    withAnimation(DS.Motion.standard) { proxy.scrollTo(FeedScreen.homeChipsAnchor, anchor: .top) }
                }
            }
            .onChange(of: screen.isActive) { _, active in
                // The holdings card is always shut when you come back.
                if !active, screen.homeHeadShown { HoldingsFold.shared.land() }
            }
    }
}

/// All and the categories on one line; where they do not fit, the line
/// scrolls sideways, never onto a second one the feed would pay for.
struct HomeChipRow: View {
    let names: [String]
    let picked: String?
    let pick: (String?) -> Void
    /// The air over and under the chips, at rest and at the top alike.
    static let air: CGFloat = DS.Space.s2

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
            DSBubbleChip(words: String(localized: "All"), on: picked == nil, small: true) { pick(nil) }
                .fixedSize()
            ForEach(names, id: \.self) { name in
                DSBubbleChip(words: name, on: picked == name, small: true) { pick(name) }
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
    /// How far a picked category's rows run under the chips' top.
    var span: CGFloat = 0
    @ObservationIgnored private(set) var y: CGFloat = .infinity
    @ObservationIgnored private(set) var foot: CGFloat = 0

    func stands(at y: CGFloat) {
        self.y = y
        read()
        // At the line too: a pick rests there, under the page's own top fade.
        note(pinned: y < FeedScreen.pinLine + 1)
    }

    func ends(at y: CGFloat) { foot = y; read() }

    /// Recycled off the top, it is past the line; off the foot it is not.
    func left() {
        if y < FeedScreen.windowSize.height / 3 { note(pinned: true) }
        y = .infinity
    }

    private func read() {
        guard y.isFinite else { return }
        let now = max(0, foot - y)
        if abs(span - now) >= 1 { span = now }
    }

    private func note(pinned now: Bool) { if pinned != now { pinned = now } }
}

private struct HomePinnedChips: View {
    let picked: String?
    let top: CGFloat
    let pick: (String?) -> Void

    var body: some View {
        let place = HomeChipsPlace.shared
        if place.pinned, place.names.count > 1 {
            HomeChipRow(names: place.names, picked: picked, pick: pick)
                .padding(.horizontal, HomeSlipPaper.margin)
                .padding(.vertical, HomeChipRow.air)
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
                // It stands exactly over the row it copies: a fade would draw
                // the two apart.
                .transition(.identity)
        }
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
            .padding(.bottom, max(0, window - top - place.span - DSDock.seatClearance))
            .accessibilityHidden(true)
    }
}
