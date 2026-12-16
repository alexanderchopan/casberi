import SwiftUI

// THE TITLE STAYS WITH YOU (prd §2070, user: "is it possible to make it so
// when user scrolls up the home. and holdings stay in the header on all
// pages?", then "i like B a lot. lets do it").
//
// A page's path ("Home · Holdings") stands first in its list and scrolls away
// with the rows (§767). Once it has gone under the top edge the bar draws it
// to Move's left, at the bottom, where the thumb is: nothing stands at the top
// edge (§752). Its grey names go back as the title's do; the last name returns
// the page to its top, where the title takes its place again. One title on
// screen at a time.

/// One name in the bar's title, and what pressing it does.
struct BandTitle: Equatable {
    struct Part {
        let word: String
        let action: (() -> Void)?
    }
    let owner: UUID
    let parts: [Part]

    static func == (a: BandTitle, b: BandTitle) -> Bool {
        a.owner == b.owner && a.parts.map(\.word) == b.parts.map(\.word)
    }
}

extension FeedScreen {
    /// The path the bar draws once the title has scrolled off, or nil where
    /// the page has none (Home names nothing, §1843; a room with no pick is
    /// one word, which the bar has no need to repeat).
    var bandTitleNow: BandTitle? {
        guard !homeHeadShown, !inSheet, let pick = roomPick else { return nil }
        var parts: [BandTitle.Part] = []
        if let root = titleRoot { parts.append(.init(word: root.word, action: root.action)) }
        parts.append(.init(word: roomName, action: clearRoomPick))
        parts.append(.init(word: pick, action: { [chrome] in
            DSHaptic.selection()
            chrome.bandTitleTop &+= 1
        }))
        return BandTitle(owner: bandTitleOwner, parts: parts)
    }

    /// Publish or withdraw the bar's title as this page scrolls, is
    /// covered, or leaves.
    func publishBandTitle() {
        let next = isActive && titleScrolledOff ? bandTitleNow : nil
        if let next {
            if chrome.bandTitle != next {
                withAnimation(DS.Motion.standard) { chrome.bandTitle = next }
            }
        } else if chrome.bandTitle?.owner == bandTitleOwner {
            withAnimation(DS.Motion.standard) { chrome.bandTitle = nil }
        }
    }

    /// What changes the bar's title: the page in front, the scroll, the words.
    var bandTitleKey: [String] {
        [isActive ? "1" : "0", titleScrolledOff ? "1" : "0"]
            + (bandTitleNow?.parts.map(\.word) ?? [])
    }
}

extension View {
    /// The scroll read that decides when the title has gone, and the bar's
    /// press that brings it back.
    func bandTitleHooks(_ screen: FeedScreen, _ proxy: ScrollViewProxy) -> some View {
        self
            .onScrollGeometryChange(for: Bool.self) { geo in
                // Past the title row's own line, it is under the top edge.
                geo.contentOffset.y + geo.contentInsets.top > DSRoomTitleRow.height + DS.Space.s3
            } action: { _, off in
                guard screen.isActive else { return }
                screen.titleScrolledOff = off
            }
            .onChange(of: screen.bandTitleKey, initial: true) { _, _ in
                screen.publishBandTitle()
            }
            .onChange(of: screen.chrome.bandTitleTop) { _, _ in
                guard screen.isActive, screen.chrome.bandTitle?.owner == screen.bandTitleOwner else { return }
                screen.returnToRoomTop(proxy)
            }
            .onDisappear {
                if screen.chrome.bandTitle?.owner == screen.bandTitleOwner {
                    screen.chrome.bandTitle = nil
                }
            }
    }
}

/// The bar's title, to Move's left (prd §2070): the names before the last
/// grey and pressable back, the last in the primary ink, pressing it returns
/// the page to its top. One line; the last name is cut at its tail (§1842).
struct BandTitleView: View {
    let title: BandTitle
    /// Move's circle's diameter, so the two stand as one band.
    let height: CGFloat

    var body: some View {
        // **THE PAGE'S OWN NAME IS THE LAST TO GO (2026-12-15).** At a large
        // text size "Home · Accou…" kept the way back and cut where you are.
        // A path too long for the bar drops its first names, each a swipe
        // right away; the last name is cut only when it stands alone.
        ViewThatFits(in: .horizontal) {
            path(title.parts).fixedSize()
            path(title.parts.suffix(2)).fixedSize()
            path(title.parts.suffix(1))
        }
        .dsText(DSRoomTitleRow.rung)
        // ON MOVE'S GLASS, at Move's height (§2070): the rows pass under the
        // band, and bare words over them read as one more row. Glass is the
        // floating layer's, and this is on it.
        .padding(.horizontal, DS.Space.s4)
        .frame(height: height)
        .dsGlass(cornerRadius: height / 2, tint: PlaceTabBar.lens)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    private func path(_ names: some Collection<BandTitle.Part>) -> some View {
        let parts = Array(names)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                let last = i == parts.count - 1
                if i > 0 {
                    Text(verbatim: " · ").foregroundStyle(DS.textTertiary).fixedSize()
                }
                if let action = part.action {
                    Button(action: action) {
                        Text(verbatim: part.word)
                            .foregroundStyle(last ? DS.textPrimary : DS.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .modifier(FixedUnlessLast(last: last))
                    .accessibilityHint(last ? Text("Scrolls to the top") : Text("Opens \(part.word)"))
                } else {
                    Text(verbatim: part.word)
                        .foregroundStyle(last ? DS.textPrimary : DS.textTertiary)
                        .lineLimit(1)
                        .modifier(FixedUnlessLast(last: last))
                }
            }
        }
    }

    /// The names before the last are the way back and are never cut.
    private struct FixedUnlessLast: ViewModifier {
        let last: Bool
        func body(content: Content) -> some View {
            if last { content } else { content.fixedSize() }
        }
    }
}
