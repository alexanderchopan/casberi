import SwiftUI

/// **THE BALANCE FOLLOWS YOU.** Home is two screens, and on the second one
/// the balance was gone: under the lists there was no saying what all of it
/// came to. Once the figure has gone up under the clock it stands there
/// small, at the page's own margin, and leaves again as the large one comes
/// back. It is the same figure and nothing new: it rolls as the large one
/// does, hides when balances are hidden, and is not a door.
@MainActor @Observable
final class HomeFigurePlace {
    static let shared = HomeFigurePlace()
    /// The large figure has gone up past the line its copy stands on.
    var gone = false
}

extension View {
    /// On Home's balance: says when it has gone past `line`.
    func homeFigureReports(line: CGFloat) -> some View {
        onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < line } action: { gone in
            HomeFigurePlace.shared.gone = gone
        }
    }
}

/// The balance again, small, at the top of Home once the large one has left.
struct HomeFigureFollows: View {
    /// The figure as Home reads it now; none where Home shows no balance.
    /// Asked only while the small figure stands: adding the balance up is
    /// work, and the page above it is drawn far more often than this is seen.
    let words: @MainActor () -> String?
    /// The line it stands under: the clock's foot.
    let top: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let place = HomeFigurePlace.shared
        let chips = HomeChipsPlace.shared
        // The chips hold the same place while a feed is pinned there.
        let shown = place.gone && !(chips.pinned && chips.names.count > 1)
        ZStack(alignment: .topLeading) {
            if shown, let words = words() { figure(words) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // It comes down as the large one leaves and goes back up as it
        // returns; Reduce Motion fades it.
        .animation(reduceMotion ? DS.Motion.fade : DS.Motion.glide, value: shown)
        // The large figure is the one a reader and a hand find.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func figure(_ words: String) -> some View {
        DSMoneyText(words: words, style: .price28)
            .foregroundStyle(DS.balanceInk)
            .monospacedDigit()
            .lineLimit(1)
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .animation(DS.Motion.standard, value: words)
            // The large figure's own left edge.
            .padding(.horizontal, HomeSlipPaper.margin + DS.Space.s4)
            .padding(.bottom, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, top)
            .background {
                // The page's own ground, up under the clock, fading out over
                // the rows that pass beneath.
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
