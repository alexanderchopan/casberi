import SwiftUI

/// **THE CHECK ROW — an item on a checklist (2026-12-18, owner: "no hand
/// rolls").**
///
/// A note's task line was drawn by hand in `NoteSheetViews`; this is that
/// anatomy, owned here:
///
///     mark      `checkmark.circle.fill` in the pick ink when done, an empty
///               circle in tertiary when not; the symbol swaps, never snaps
///     title     the caller's rung (a note's tier), wraps: never cut ·
///               struck and tertiary when done
///     trailing  anything at the end of the line (`DSCheckRowTime`: when it
///               rings)
///
/// **A tap toggles, a hold asks.** With `onToggle` the row is one `Button`
/// (`RowPress`, a selection tick, the toggle animated); with `onHold` a long
/// press lifts and calls it, and VoiceOver gets the same verb as a named
/// action. Without `onToggle` it is a fact: a list someone else ticked.
///
/// It draws NO padding and NO background; it holds the feed's head
/// (`DSFeed.headHeight`), so a one-line item is a finger tall.
struct DSCheckRow<Trailing: View>: View {
    let done: Bool
    let title: Text
    var rung: DSTextStyle = .body20
    /// nil leaves the row a fact: no button, no toggle.
    var onToggle: (() -> Void)? = nil
    /// A hold on the item (a note's Remind me). nil adds none.
    var onHold: (() -> Void)? = nil
    /// The hold's name for VoiceOver.
    var holdName: Text = Text("Remind me")
    @ViewBuilder var trailing: () -> Trailing

    init(done: Bool, title: Text, rung: DSTextStyle = .body20,
         onToggle: (() -> Void)? = nil, onHold: (() -> Void)? = nil,
         holdName: Text = Text("Remind me"),
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.done = done
        self.title = title
        self.rung = rung
        self.onToggle = onToggle
        self.onHold = onHold
        self.holdName = holdName
        self.trailing = trailing
    }

    var body: some View {
        if let onToggle {
            Button {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { onToggle() }
            } label: { line }
                .buttonStyle(RowPress())
                .dsHover()
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    guard let onHold else { return }
                    DSHaptic.lift()
                    onHold()
                })
                .accessibilityAddTraits(done ? [.isSelected] : [])
                .accessibilityValue(done ? Text("Done") : Text("Not done"))
                .accessibilityActions {
                    if let onHold {
                        Button(action: onHold) { holdName }
                    }
                }
        } else {
            line
        }
    }

    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .dsGlyph(.body, weight: .regular)
                .foregroundStyle(done ? DS.pickInk : DS.textTertiary)
                .dsSymbolSwap(done)
                .accessibilityHidden(true)
            title
                .dsText(rung)
                .strikethrough(done, color: DS.textTertiary)
                .foregroundStyle(done ? DS.textTertiary : DS.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DS.Space.s2)
            trailing()
        }
        .frame(maxWidth: .infinity, minHeight: DSFeed.headHeight, alignment: .leading)
        .contentShape(Rectangle())
    }
}

extension DSCheckRow where Trailing == EmptyView {
    init(done: Bool, title: Text, rung: DSTextStyle = .body20,
         onToggle: (() -> Void)? = nil, onHold: (() -> Void)? = nil,
         holdName: Text = Text("Remind me")) {
        self.init(done: done, title: title, rung: rung, onToggle: onToggle,
                  onHold: onHold, holdName: holdName) { EmptyView() }
    }
}

/// A check row's trailing time: the bell and when the item rings, one line,
/// never cut.
struct DSCheckRowTime: View {
    let time: String

    var body: some View {
        HStack(spacing: DS.Space.s1) {
            Image(systemName: "bell")
                .dsGlyph(.tick, weight: .regular)
            Text(verbatim: time)
                .dsText(.subhead15)
        }
        .foregroundStyle(DS.textTertiary)
        .lineLimit(1)
        .fixedSize()
    }
}
