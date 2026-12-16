import SwiftUI

// **HOME SAYS WHICH SECTION YOU ARE IN (owner, 2026-12-15, canvas "Home feed,
// more native": "i like all your changes").** Home is long and its names
// scroll away, so once you are down among its sections the bar's leading end
// names the one you are in, on the same glass and in the same place as a
// page's own title (`BandTitleView`). A tap lists them all and takes you
// there. It bends "the bar is Move alone" as a page's title already does: it
// is where you are, never a place to go to, and it leaves at the top.
//
// **THE PILL ALONE (owner, 2026-12-16: "is there redundancy with the glass
// pill and the chips").** A row of filter chips named the same sections over
// the feed (2026-12-14); it read as a second All, Private, Public and stood
// on the headings it repeated, so it left.

/// What the pill draws: the section you are in, and every one on the page.
struct HomeSections: Equatable {
    struct Section: Equatable, Identifiable {
        let name: String
        /// How many are new in it; nothing to say at none.
        let new: Int
        /// Needs you counts what waits, not what is new.
        var asks = false
        var id: String { name }
    }
    let owner: UUID
    let current: String
    let sections: [Section]

    /// The section you are in: the last whose name has come up past the line,
    /// given where each name last stood. Nil above the first.
    static func current(_ names: [String], tops: [String: CGFloat], line: CGFloat) -> String? {
        names.last { (tops[$0] ?? .infinity) <= line }
    }

    /// Where every name stands once one has reported. A list only reports the
    /// rows it has built, so a name further down can still hold the place it
    /// had before a jump up; one that claims to stand over a name above it
    /// cannot, and is forgotten. A name over it that never reported (a jump
    /// passed it) has gone by.
    static func noting(_ name: String, at y: CGFloat, in tops: [String: CGFloat], names: [String]) -> [String: CGFloat] {
        var tops = tops
        tops[name] = y
        guard let place = names.firstIndex(of: name) else { return tops }
        for below in names.dropFirst(place + 1) where (tops[below] ?? .infinity) < y { tops[below] = nil }
        for above in names.prefix(place) where (tops[above] ?? .infinity) > y { tops[above] = -.infinity }
        return tops
    }
}

extension FeedScreen {
    /// How far down the screen a name has come when its section is the one
    /// you are in: about half way up, so its rows are what you are reading
    /// and a jump lands inside its own.
    static var homeSectionLine: CGFloat { max(windowSize.height, 1) * 0.55 }

    /// Every name on Home's page, in order.
    private var homeSectionNames: [String] {
        (memo.homeAsks > 0 ? [WalletSection.needsYou.label] : []) + memo.homeDrawn
    }

    func noteHomeSection(_ name: String, _ y: CGFloat) {
        guard homeHeadShown else { return }
        memo.homeTops = HomeSections.noting(name, at: y, in: memo.homeTops, names: homeSectionNames)
        publishHomeSections()
    }

    /// Written to the bar only when what it draws changes, so a scroll costs
    /// a comparison and a section crossed costs the pill alone.
    func publishHomeSections() {
        let next = homeSectionsNow
        guard chrome.homeSections != next, next != nil || chrome.homeSections?.owner == bandTitleOwner else { return }
        withAnimation(DS.Motion.standard) { chrome.homeSections = next }
    }

    private var homeSectionsNow: HomeSections? {
        guard homeHeadShown, isActive, !inSheet else { return nil }
        let names = homeSectionNames
        guard names.count > 1,
              let current = HomeSections.current(names, tops: memo.homeTops, line: Self.homeSectionLine) else { return nil }
        return HomeSections(owner: bandTitleOwner, current: current, sections: names.map {
            $0 == WalletSection.needsYou.label ? .init(name: $0, new: memo.homeAsks, asks: true)
                : .init(name: $0, new: memo.sectionNews[$0] ?? 0)
        })
    }
}

extension View {
    func homeSectionHooks(_ screen: FeedScreen) -> some View {
        self
            .onChange(of: screen.isActive) { _, active in
                screen.publishHomeSections()
                // The holdings card is always shut when you come back.
                if !active, screen.homeHeadShown { HoldingsFold.shared.land() }
            }
            .onDisappear {
                if screen.chrome.homeSections?.owner == screen.bandTitleOwner { screen.chrome.homeSections = nil }
            }
    }
}

/// The pill: the section's name and the two chevrons a menu wears.
struct HomeSectionPill: View {
    let sections: HomeSections
    /// Move's circle's diameter, so the two stand as one band.
    let height: CGFloat
    let jump: (String) -> Void

    var body: some View {
        Menu {
            ForEach(sections.sections) { section in
                // A toggle, so the one you are in takes the menu's own check
                // and every name keeps one column.
                Toggle(isOn: Binding(get: { section.name == sections.current }, set: { _ in
                    DSHaptic.selection()
                    jump(section.name)
                })) {
                    Text(verbatim: section.name)
                    if section.new > 0 {
                        section.asks ? Text(verbatim: "\(section.new)") : Text("\(section.new) new")
                    }
                }
            }
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: sections.current)
                    .dsText(DSRoomTitleRow.rung)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                Image(systemName: "chevron.up.chevron.down")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
            }
            .padding(.horizontal, DS.Space.s4)
            .frame(height: height)
            .contentShape(Capsule())
        }
        // The page's own order: a menu rising from the foot would flip it.
        .menuOrder(.fixed)
        .buttonStyle(PressSpring())
        .dsGlass(cornerRadius: height / 2, tint: PlaceTabBar.lens)
        .accessibilityLabel(Text(verbatim: sections.current))
        .accessibilityHint(Text("Shows Home's sections"))
    }
}
