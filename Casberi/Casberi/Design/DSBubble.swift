import SwiftUI

/// **MOVE SPEAKS IN BUBBLES (owner, 2026-12-10, of the canvas's B1: "b1 is
/// awesome", "lets continue with b1").** The Move menu became a thread: what
/// you are told stands left, what you say stands right. Its pages follow:
/// each field is a bubble, and each list is one bubble, so a page is a few
/// objects with edges, never a dozen loose rows, and a list can grow inside
/// its own bubble while the page scrolls as one stack.
///
/// **A WRITTEN EXCEPTION to "no plates" and "two pills" (prd §746, §782),
/// for Move alone:** Home, Activity and every room keep their bare rows.
enum DSBubble {
    /// A bubble you are told, or one at rest: a step up from the page.
    static let quiet = Color.adaptive(dark: "#1c1c1e", light: "#f2f2f7")
    /// The open field, and a grey reply: the Move button's own grey.
    static let lifted = Color.adaptive(dark: "#2c2c2e", light: "#e5e5ea")
    /// A field's and a list's corner.
    static let radius: CGFloat = 22
    /// The air between two bubbles on a page.
    static let gap: CGFloat = DS.Space.s3
    /// How far a bubble's fill reaches past its content on each side, so
    /// marks and words keep the title's edge.
    static let outset: CGFloat = DS.Space.s3

    /// What you say: every corner round but the one nearest the thumb.
    static func reply(_ r: CGFloat = radius) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r,
                               bottomTrailingRadius: r / 4, topTrailingRadius: r, style: .continuous)
    }
    /// What you are told, and what you are asked.
    static func told(_ r: CGFloat = radius) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r / 4,
                               bottomTrailingRadius: r, topTrailingRadius: r, style: .continuous)
    }
    /// A list: round all the way.
    static func list(_ r: CGFloat = radius) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: r, style: .continuous)
    }
}

extension ContainerValues {
    /// This row heads a group: a new bubble starts at it (`DSBubbleStack`).
    @Entry var bubbleHead = false
    /// This row stands on the page, outside any bubble (a paste row, a strip).
    @Entry var bubbleLoose = false
}

private struct DSInBubbleKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The row stands inside a list's bubble: its head needs no air above.
    var dsInBubble: Bool {
        get { self[DSInBubbleKey.self] }
        set { self[DSInBubbleKey.self] = newValue }
    }
}

/// **A LIST AS BUBBLES, WITH NO CHANGE TO HOW THE LIST IS WRITTEN.** Move's
/// lists are flat runs of heads and rows behind conditions. This reads the
/// rows it is given and starts a bubble at each head (`bubbleHead`); rows
/// before the first head share one; a row marked `bubbleLoose` stands on the
/// page between them.
struct DSBubbleStack<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Group(subviews: content()) { rows in
            VStack(alignment: .leading, spacing: DSBubble.gap) {
                ForEach(Self.runs(rows)) { run in
                    if run.loose {
                        VStack(alignment: .leading, spacing: 0) { ForEach(run.rows) { $0 } }
                    } else {
                        VStack(alignment: .leading, spacing: 0) { ForEach(run.rows) { $0 } }
                            .environment(\.dsInBubble, true)
                            // Inside the column: a scroll view clips what
                            // reaches past it, corners included.
                            .padding(.horizontal, DSBubble.outset)
                            .padding(.vertical, DS.Space.s2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(DSBubble.quiet, in: DSBubble.list())
                    }
                }
            }
        }
    }

    struct Run: Identifiable {
        let id: AnyHashable
        let loose: Bool
        var rows: [Subview]
    }

    static func runs(_ rows: SubviewsCollection) -> [Run] {
        var out: [Run] = []
        for row in rows {
            let loose = row.containerValues.bubbleLoose
            let head = row.containerValues.bubbleHead
            if let last = out.last, last.loose == loose, !head {
                out[out.count - 1].rows.append(row)
            } else {
                out.append(Run(id: AnyHashable(row.id), loose: loose, rows: [row]))
            }
        }
        return out
    }
}
