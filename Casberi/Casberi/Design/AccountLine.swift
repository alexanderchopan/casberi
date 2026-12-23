import SwiftUI

/// **ACCOUNT IS LINES ON PLATES (prd §1937), EACH LINE SAYING WHAT A TAP DOES
/// (prd §1944, user: "you can't tell which things are tappable and which
/// aren't").** A line is the app's row: the setting's name white at the left
/// edge, its value grey at the trailing edge (a state in its own ink), 44pt
/// tall as every row is. Its END is the one thing that says what it does,
/// and there are four ends, never a fifth:
///
/// - **opens** (a page, a sheet, a tray): the grey chevron (§1815, extended
///   by §1944 to sheets on this page);
/// - **acts** (a verb run in place): the verb in the pick's ink, and the
///   whole line is the verb;
/// - **switches**: `AccountSwitch`, two words on one track;
/// - **states** (nothing to do): no mark, and no tap.
///
/// A value never wears the pick's ink: pink is a verb's, at the end.
enum AccountLines {
    /// A line's height: the app's row and the tap minimum (§1482), never
    /// §1937's 32.
    static let pitch: CGFloat = DS.Hit.min
}

/// What a line's end says it does (prd §1944).
enum AccountLineEnd {
    /// A fact: no mark, no tap.
    case states
    /// A page, a sheet or a tray: the chevron.
    case opens
    /// Out of the app (Mail, iOS Settings): the arrow.
    case leaves
    /// A verb run in place, in the pick's ink; `busy` draws its word grey
    /// and takes no tap ("Setting up…").
    case acts(String, busy: Bool = false)
}

struct AccountLine<Trailing: View>: View {
    let label: String
    var value: String?
    var ink: Color = DS.textSecondary
    /// Said instead of `value` when that is wider than the line.
    var short: String? = nil
    var end: AccountLineEnd = .states
    var action: (() -> Void)? = nil
    var labelInk: Color = DS.textPrimary
    /// A slip's total (Statement's Spent): label and value in semibold, as a
    /// receipt sets what the lines above add up to.
    var strong = false
    /// A line that states, among lines that open, keeps its value in their
    /// column: an unseen chevron's width at its end (Statement's Spent and
    /// Came in, 2026-12-07).
    var aligns = false
    @ViewBuilder var trailing: () -> Trailing

    private var busy: Bool {
        if case .acts(_, let busy) = end { return busy }
        return false
    }

    var body: some View {
        if let action, !busy {
            Button {
                DSHaptic.selection()
                action()
            } label: {
                content.contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
        } else {
            content
        }
    }

    /// **ONE LINE, OR THE LABEL OVER ITS END (the page pass, 2026-12-09):**
    /// in Spanish on an iPhone SE "Confirmar una acción" read "Confirmar…"
    /// beside its switch, and at the largest text every label was cut. Where
    /// the line cannot hold both, the label stands whole and its end under it.
    private var content: some View {
        ViewThatFits(in: .horizontal) {
            oneLine(short: false)
            // A value too wide says its short form, on one line.
            if short != nil { oneLine(short: true) }
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                labelText.lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Space.s2) {
                    valueAndEnd(short: false, aligned: false)
                    Spacer(minLength: 0)
                }
            }
            .padding(.vertical, DS.Space.s2)
            // Never wider than the page: a switch wider than the screen
            // at the largest text pushed the whole list off its left edge.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: AccountLines.pitch, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
    }

    private var labelText: some View {
        Text(verbatim: label)
            .dsText(.body20)
            .fontWeight(strong ? .semibold : nil)
            .foregroundStyle(labelInk)
    }

    private func oneLine(short useShort: Bool) -> some View {
        HStack(spacing: DS.Space.s2) {
            labelText
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(2)
            Spacer(minLength: DS.Space.s2)
            valueAndEnd(short: useShort, aligned: true)
        }
        .frame(minHeight: AccountLines.pitch)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func valueAndEnd(short useShort: Bool, aligned: Bool) -> some View {
            if let value {
                Text(verbatim: useShort ? (short ?? value) : value)
                .lineLimit(aligned ? 1 : nil)
                .fixedSize(horizontal: aligned, vertical: !aligned)
                .dsText(.body20)
                .fontWeight(strong ? .semibold : nil)
                .foregroundStyle(ink)
                .layoutPriority(1)
            }
            trailing()
            endMark
            if aligns && aligned { Self.chevron.hidden() }
    }

    static var chevron: some View {
        Image(systemName: "chevron.right")
            .dsGlyph(.tick, weight: .bold)
            .foregroundStyle(DS.textSecondary)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var endMark: some View {
        switch end {
        case .states:
            EmptyView()
        case .opens:
            Self.chevron
        case .leaves:
            Image(systemName: "arrow.up.right")
                .dsGlyph(.tick, weight: .bold)
                .foregroundStyle(DS.textSecondary)
                .accessibilityHidden(true)
        case .acts(let word, let busy):
            Text(verbatim: word)
                .dsText(.body20)
                .foregroundStyle(busy ? DS.textTertiary : DS.pickInk)
                .lineLimit(1)
                .fixedSize()
                // The verb keeps its width ("Setting up…" is longer than
                // "Finish"); the value beside it gives way instead.
                .layoutPriority(3)
        }
    }
}

extension AccountLine where Trailing == EmptyView {
    init(label: String, value: String? = nil, ink: Color = DS.textSecondary, short: String? = nil,
         end: AccountLineEnd = .states, labelInk: Color = DS.textPrimary,
         strong: Bool = false, aligns: Bool = false,
         action: (() -> Void)? = nil) {
        self.init(label: label, value: value, ink: ink, short: short, end: end, action: action,
                  labelInk: labelInk, strong: strong, aligns: aligns) { EmptyView() }
    }
}

/// A group's part on its plate: Public, Private, Following (prd §1947).
struct AccountSubhead: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .dsText(.heading20)
            .fontWeight(.bold)
            .foregroundStyle(DS.textPrimary)
            .frame(minHeight: 32, alignment: .bottomLeading)
            .padding(.top, DS.Space.s2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// **A GROUP ON ITS PLATE (prd §1937, amending §782 for Account's three
/// groups only):** Home's section panel, its name at the section rung,
/// the lines on it. The plate reaches past the lines' column by `bleed`, so
/// the words stand where they would without it.
struct AccountPlate<Content: View>: View {
    let name: String
    var glyph: String = ""
    @ViewBuilder let content: () -> Content

    /// To the Wallet's bubbles' edge (`HomeSlipPaper.margin`).
    static var bleed: CGFloat { DSRoomChassis.rowInset - HomeSlipPaper.margin }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionPanelName(name: name, glyph: glyph, inset: 0)
            content()
        }
        .padding(.horizontal, Self.bleed)
        .padding(.top, DS.Space.s1)
        .padding(.bottom, DS.Space.s3)
        .background(SectionPanel.fill, in: DSBubble.told())
        .padding(.horizontal, -Self.bleed)
    }
}

/// **ONE GROUP, ONE BUBBLE (owner, 2026-12-10: a page is not a wall of
/// stacked grey cards).** Your accounts' groups (Private, Public, Safes you
/// sign for, Following) each stand on a short plate of their own, under a
/// name and door that stand on the page; `AccountPlate`'s fill, bleed and
/// corner, with no section name: the group's subhead leads it.
struct AccountBubble<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AccountPlate<EmptyView>.bleed)
        .padding(.top, DS.Space.s1)
        .padding(.bottom, DS.Space.s3)
        .background(SectionPanel.fill, in: DSBubble.told())
        .padding(.horizontal, -AccountPlate<EmptyView>.bleed)
    }
}

/// **A SWITCH IS TWO WORDS ON ONE TRACK (prd §1937, §1944):** Off | On,
/// Dark | Light, Wallet | Activity; the lit one is the setting. A tap on the
/// other word asks. Move's $ | token switch in a setting's place.
struct AccountSwitch: View {
    let words: (String, String)
    /// True lights the second word.
    let second: Bool
    var disabled = false
    let pick: (Bool) -> Void
    @Namespace private var track

    var body: some View {
        HStack(spacing: 0) {
            segment(words.0, lit: !second) { pick(false) }
            segment(words.1, lit: second) { pick(true) }
        }
        .padding(3)
        .frame(height: 32)
        .background(DS.fillFaint, in: Capsule())
        .fixedSize()
        .disabled(disabled)
        .animation(DS.Motion.standard, value: second)
    }

    private func segment(_ word: String, lit: Bool, _ act: @escaping () -> Void) -> some View {
        Button {
            guard !lit else { return }
            act()
            DSHaptic.selection()
        } label: {
            Text(verbatim: word)
                .dsText(.label15)
                .lineLimit(1)
                // The bar's own pick at a row's size (2026-12-22, after "one
                // bar for every pick"): the white pick slides, its word in
                // the pick's ink. It was a grey pill of its own.
                .foregroundStyle(lit ? DS.onPickInk : DS.textSecondary)
                .padding(.horizontal, 10)
                .frame(minWidth: 40, minHeight: 26)
                .background {
                    if lit { Capsule().fill(DS.pickInk).matchedGeometryEffect(id: "pick", in: track) }
                }
                .dsTapTarget()
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityAddTraits(lit ? [.isSelected] : [])
    }
}

/// Off | On, the switch most lines take.
struct AccountOnOff: View {
    let on: Bool
    var disabled = false
    let pick: (Bool) -> Void

    var body: some View {
        AccountSwitch(words: (String(localized: "Off"), String(localized: "On")), second: on,
                      disabled: disabled, pick: pick)
    }
}

/// **AN ACCOUNT OF YOURS, ON ACCOUNT (prd §1947).** Its name, the one line
/// under it that says where it is ("On Base, Ethereum and Robinhood"), and
/// the copy glyph at the end, which copies its address and turns to a tick
/// for a moment (§867). The name and line take no tap: the glyph is the one
/// act, and "How your accounts work" over the accounts is the door.
struct AccountCopyRow: View {
    let name: String
    /// Its networks; nil where the name is the network (owner, 2026-12-16).
    var line: String? = nil
    /// Aztec's whole line wears its ink (prd §1779).
    var ink: Color = DS.textPrimary
    /// **ITS RECEIVE MARK (design pass D34, owner, 2026-12-10):** Receive
    /// and the guide name each account with its mark, so Account does too,
    /// beside the name, the line under the name. Nil draws none.
    var mark: String? = nil
    /// Nil draws no glyph: an address not read yet is never a dead copy (§83).
    var copy: (() -> Void)?

    @State private var copied = false

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            // The mark leads the row at the list's size, centred on the name
            // and its line, as every list's does (cohesion pass,
            // 2026-12-22): it stood 22pt beside the name alone.
            if let mark { ReceiveMark(image: mark, side: DS.Face.row).padding(.trailing, DS.Space.s1) }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .dsText(.body20)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                if let line {
                    Text(verbatim: line)
                        .dsText(.label15)
                        .foregroundStyle(ink == DS.textPrimary ? DS.textSecondary : ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let copy {
                Button {
                    copy()
                    DSHaptic.tap()
                    withAnimation(DS.Motion.standard) { copied = true }
                    Task {
                        try? await Task.sleep(for: .milliseconds(1200))
                        withAnimation(DS.Motion.standard) { copied = false }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .dsGlyph(.body, weight: .regular)
                        .foregroundStyle(copied ? DS.confirm : ink == DS.textPrimary ? DS.pickInk : ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: DS.Hit.min, height: DS.Hit.min, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Copy the \(name) address"))
            }
        }
        .padding(.vertical, DS.Space.s1)
    }
}

/// "On Base, Ethereum and Robinhood": said through `NetworkList` (D32).
enum AccountNetworks {
    static func on(_ names: [String]) -> String { NetworkList.on(names) }
}
