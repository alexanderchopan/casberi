import SwiftUI

/// **ONE FILTER BUBBLE (2026-12-12, user, of Send's From: "dude that is so
/// cool"; 2026-12-14, of Holdings and Home: "making those chips so its more
/// cohesive").** A word, or a mark and a word, in a reply bubble; the pick is
/// white. It narrows the list under it and never leaves the page: "the list
/// always shows, the chips are just a filter". Send, Swap, Holdings and Home
/// draw this one.
struct DSBubbleChip: View {
    let words: String
    var mark: String? = nil
    /// What the pick comes to, grey after its word (Home's Private, Public).
    var figure: String? = nil
    let on: Bool
    /// Closer sides, where a whole row of them stands on one line.
    var tight = false
    /// A step smaller too, so All and the five categories fit one line
    /// (Home's feed).
    var small = false
    let act: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { act() }
        } label: {
            HStack(spacing: DS.Space.s2) {
                if let mark { DSPlaceMark(mark: mark) }
                Text(verbatim: words).dsText(small ? .fact15 : .heading17)
                    .foregroundStyle(on ? DS.page : DS.textPrimary)
                    .lineLimit(1)
                if let figure {
                    Text(verbatim: figure).dsText(.body17).monospacedDigit()
                        .foregroundStyle(on ? DS.page.opacity(0.65) : DS.textSecondary)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, small ? DS.Space.s2 + 2 : tight ? DS.Space.s3 : DS.Space.s4)
            // 46 either way, a mark's row or a word's.
            .padding(.vertical, mark == nil ? DS.Space.s3 : DS.Space.s2)
            .background(on ? DS.textPrimary : DSBubble.lifted, in: DSBubble.reply())
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// A place's bundled mark (a network's, a private place's) at a row's size.
struct DSPlaceMark: View {
    let mark: String
    var body: some View {
        Image(mark).resizable().scaledToFill()
            .frame(width: DS.Mark.row, height: DS.Mark.row)
            .clipShape(Circle())
    }
}
