import SwiftUI

/// **EACH PLACE STANDS IN ITS OWN BUBBLE (owner, 2026-12-14, of Send's From:
/// "its 'From' has the networks and stuff in their own bubbles so do we do
/// that on holdings too").** The bubble is drawn behind the list's own rows,
/// a part a row, as Home's slip is (`HomeSlipPaper`): every row keeps its
/// door, its menu and its laziness, and reads where it stands from the
/// environment (`walletListRow()`).
enum WalletBubble: Equatable {
    /// The first row: the round top.
    case head
    /// A row between.
    case line
    /// A token stepped in under its place's name; its fact stands on a
    /// second line.
    case nested
    /// The row that closes it, and the air to the next bubble.
    case foot
    /// A bubble of one row.
    case lone

    /// From the bubble's edge to its rows.
    static let pad: CGFloat = DS.Space.s4
    /// The closing row's share of the bubble.
    static let footHeight: CGFloat = DS.Space.s3

    var insets: EdgeInsets {
        let side = HomeSlipPaper.margin + Self.pad
        let step = self == .nested ? DSRoomChassis.headGlyph + DSRoomChassis.headGap : 0
        return EdgeInsets(top: FeedScreen.rowAir, leading: side + step,
                          bottom: self == .lone ? FeedScreen.rowAir + DSBubble.gap : FeedScreen.rowAir, trailing: side)
    }
}

private struct WalletBubbleGround: View {
    let part: WalletBubble
    /// How far a shape runs past its row, so the clip takes its other end.
    private static let over: CGFloat = DS.Space.s8

    var body: some View {
        // Home's bubbles' edge, so its rows' marks stand in the page's own
        // column, under the figure.
        shape.padding(.horizontal, HomeSlipPaper.margin)
    }

    @ViewBuilder private var shape: some View {
        switch part {
        case .head:
            UnevenRoundedRectangle(topLeadingRadius: DSBubble.radius, topTrailingRadius: DSBubble.radius, style: .continuous)
                .fill(SectionPanel.fill)
                .padding(.bottom, -Self.over)
                .clipped()
        case .line, .nested:
            Rectangle().fill(SectionPanel.fill)
        case .lone:
            DSBubble.told().fill(SectionPanel.fill).padding(.bottom, DSBubble.gap)
        case .foot:
            WalletBubbleFoot().fill(SectionPanel.fill).padding(.bottom, DSBubble.gap)
        }
    }
}

/// A told bubble's foot in a row shorter than its corner: the corner keeps
/// its width and takes the row's height, so it meets the row above with no
/// step (`HomeSlipPaper.foot`'s lesson).
private struct WalletBubbleFoot: Shape {
    func path(in r: CGRect) -> Path {
        let wide = min(DSBubble.radius, r.width / 2), point = min(DSBubble.radius / 4, r.height)
        let k: CGFloat = 0.5523
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX - wide, y: r.maxY),
                   control1: CGPoint(x: r.maxX, y: r.minY + r.height * k),
                   control2: CGPoint(x: r.maxX - wide * (1 - k), y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + point, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - point), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

extension EnvironmentValues {
    /// Where this Wallet row stands in its bubble; nil on the page.
    @Entry var walletBubble: WalletBubble? = nil
}

/// A Wallet list row: the one insets, bare, no separator; in a bubble, the
/// bubble's.
struct WalletListRowShape: ViewModifier {
    @Environment(\.walletBubble) private var bubble

    @ViewBuilder
    func body(content: Content) -> some View {
        if let bubble {
            content
                .listRowInsets(bubble.insets)
                .listRowBackground(WalletBubbleGround(part: bubble))
                .listRowSeparator(.hidden)
        } else {
            content
                .listRowInsets(WalletCardStyle.rowInsets)
                .feedRowBackground()
                .listRowSeparator(.hidden)
        }
    }
}

extension View {
    /// Where these rows stand in a place's bubble.
    func walletBubble(_ part: WalletBubble?) -> some View { environment(\.walletBubble, part) }
}

/// The row that closes a bubble.
struct WalletBubbleEnd: View {
    var body: some View {
        Color.clear
            .frame(height: WalletBubble.footHeight + DSBubble.gap)
            .listRowInsets(EdgeInsets())
            .listRowBackground(WalletBubbleGround(part: .foot))
            .listRowSeparator(.hidden)
            .accessibilityHidden(true)
    }
}
