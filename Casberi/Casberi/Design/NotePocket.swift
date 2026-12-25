import SwiftUI

/// **NOTES ARE SLIPS IN THE WALLET (owner, 2026-12-23, canvas "Notes, aligned
/// with the wallet and the thread": "The pocket", then "dark probably looks
/// nicer. the paper looks good but would be too bright in dark mode").** The
/// Notes page was a bar over bubbles and "doesn't really look like anything".
/// It is Home's money card now: Text, Voice and Folders are the cards behind
/// one another (`HomeLensStack`'s strips), the picked one in front, and each
/// note is a slip in it at Home's row height, one line, the slip over it
/// showing in its corners as a place's card does (`HomePlaceBand`). The foot
/// is the card's own grey and holds the page's act. The + shows the newest
/// three in the same pocket, and its foot opens them all.
enum NotePocket {
    /// A slip's height: its title's one line and Home's air round it.
    static let pitch: CGFloat = 48
    /// The front card's head: its name's line over the first slip.
    static let head: CGFloat = 46
    /// The card the slips stand in.
    static var card: Color { HomeLensStack.front }
    /// Two greys a step apart, turn about, so a slip's edge shows.
    private static let tones = [Color.adaptive(dark: DSGrey.lifted, light: "#f2f2f7"),
                                Color.adaptive(dark: DSGrey.raised, light: "#e8e8ed")]
    static func tone(_ index: Int) -> Color { tones[abs(index) % 2] }
    /// The strips behind the front card, farthest first; four picks at most.
    static func behind(_ slot: Int, of count: Int) -> Color {
        let all = [Color.adaptive(dark: DSGrey.base, light: "#dcdce1")] + HomeLensStack.behind
        return all[max(0, min(all.count - 1, all.count - count + slot))]
    }
    static var top: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: HomeSlipPaper.corner, topTrailingRadius: HomeSlipPaper.corner,
                               style: .continuous)
    }
    static var bottom: UnevenRoundedRectangle {
        UnevenRoundedRectangle(bottomLeadingRadius: HomeSlipPaper.corner, bottomTrailingRadius: HomeSlipPaper.corner,
                               style: .continuous)
    }
    /// A pocket row in a `List`: margin to margin, touching its neighbours.
    static var insets: EdgeInsets {
        EdgeInsets(top: 0, leading: HomeSlipPaper.margin, bottom: 0, trailing: HomeSlipPaper.margin)
    }
}

/// The picks as cards: the others behind, each a strip with its name, the
/// picked one in front over the slips.
struct NotePocketHead: View {
    let scopes: [NotesScope]
    let active: NotesScope
    let pick: (NotesScope) -> Void

    var body: some View {
        // The first pick stands nearest the front, so Text's neighbours read
        // Folders, Voice from the top, as the mock drew them.
        let behind = Array(scopes.filter { $0 != active }.reversed())
        let peek = HomeLensStack.peek
        let whole = CGFloat(behind.count) * peek + NotePocket.head
        ZStack(alignment: .top) {
            ForEach(Array(behind.enumerated()), id: \.element) { slot, one in
                Button {
                    DSHaptic.card()
                    pick(one)
                } label: {
                    name(one)
                        .padding(.top, (peek - 20) / 2)
                        .padding(.horizontal, DS.Space.s4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(NotePocket.behind(slot, of: behind.count), in: NotePocket.top)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .frame(height: whole - CGFloat(slot) * peek)
                .offset(y: CGFloat(slot) * peek)
            }
            name(active)
                .padding(.top, HomeLensStack.headAir)
                .padding(.horizontal, DS.Space.s4)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: NotePocket.head, alignment: .top)
                .background(NotePocket.card, in: NotePocket.top)
                .offset(y: CGFloat(behind.count) * peek)
                .accessibilityAddTraits([.isSelected, .isHeader])
        }
        .frame(height: whole, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Notes by"))
    }

    private func name(_ one: NotesScope) -> some View {
        Text(one.label)
            .dsText(.widgetChrome15)
            .foregroundStyle(DS.textPrimary)
    }
}

/// One slip: what it says on one line, on its grey, the slip over it in its
/// corners.
struct NoteSlip<Content: View>: View {
    let index: Int
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            content
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Space.s4)
        .frame(minHeight: NotePocket.pitch)
        .background(NotePocket.tone(index), in: HomePlaceBand.shape)
        // A slip has an edge, as Home's cards do (`CardThickness`).
        .cardEdge(HomePlaceBand.shape)
        .background(index == 0 ? NotePocket.card : NotePocket.tone(index - 1))
        .padding(.horizontal, HomePlaceBand.inset)
        .background(NotePocket.card)
        .contentShape(Rectangle())
    }
}

/// A note of your own as a slip: its title, a voice note led by its wave.
/// No day and no age, as the bubbles had none.
struct NoteSlipRow: View {
    let thing: Thing
    let index: Int

    var body: some View {
        if thing.isLive {
            NoteSlip(index: index) {
                if thing.kind == .voice {
                    Image(systemName: "waveform")
                        .dsGlyph(.body, weight: .medium)
                        .foregroundStyle(DS.textSecondary)
                        .accessibilityHidden(true)
                }
                Text(verbatim: StoredTitle.said(thing.title))
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The card's foot: the last slip runs on into it and ends square, then the
/// card's own grey with what the page can do, in pink as what is new is.
struct NotePocketFoot<Acts: View>: View {
    /// How many slips stand over it; none leaves the run out.
    let slips: Int
    @ViewBuilder let acts: Acts

    var body: some View {
        VStack(spacing: 0) {
            if slips > 0 {
                NotePocket.tone(slips - 1)
                    .frame(height: HomePlaceBand.run)
                    .padding(.horizontal, HomePlaceBand.inset)
            }
            HStack(spacing: DS.Space.s6) {
                acts
                Spacer(minLength: 0)
            }
            .padding(.horizontal, HomePlaceBand.inset + DS.Space.s4)
            .frame(minHeight: HomePlaceBand.foot)
            // The pocket's lip over the last slip, where there is one.
            .background { if slips > 0 { CardPocketLip(fill: NotePocket.card) } }
        }
        .background(NotePocket.card, in: NotePocket.bottom)
    }
}

/// A word on the pocket's foot.
struct NotePocketAct: View {
    let word: String
    var ink: Color = DS.newInk
    var opens = false
    let act: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: word)
                    .dsText(.body20)
                    .foregroundStyle(ink)
                if opens {
                    Spacer(minLength: 0)
                    HomeOpens()
                }
            }
            .frame(minHeight: HomePlaceBand.foot)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }
}

extension View {
    /// A plain row that stands inside the pocket (a folder, an empty pick's
    /// line): the card's grey behind it, margin to margin.
    func notePocketRow() -> some View {
        listRowBackground(NotePocket.card.padding(.horizontal, HomeSlipPaper.margin))
    }
}
