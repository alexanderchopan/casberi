import SwiftUI

/// One send's change as a coin: a white disc, its cents on it. It has an
/// edge and casts a shade, since it falls and lands as a thing does and a
/// flat disc was a dot that happened to move. The face and its edge fill the
/// box the pile packed for it, so no coin stands on another.
struct RoundUpCoin: View {
    let change: Double
    let size: CGFloat
    var labelled = true

    /// How thick a coin is: a small key's travel.
    static let edge = KeyFace.inside

    var body: some View {
        let face = max(1, size - Self.edge)
        Circle()
            .fill(DS.textPrimary)
            .frame(width: face, height: face)
            .overlay {
                if labelled, size >= 22 {
                    // Cents on a coin, with their sign (best-wallet spec 35: a bare
                    // 55 read as a count); a dollar or more (Earlier) says its dollars.
                    Text(verbatim: change >= 1 ? "$\(Int(change.rounded(.down)))"
                                                : "\(Int((min(0.99, max(0, change)) * 100).rounded()))¢")
                        .dsText(.badgeInitial12)
                        .monospacedDigit()
                        .foregroundStyle(DS.page)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .padding(.horizontal, 3)
                        // The coin is drawn at its cents' size, not the
                        // text's: at the largest text "55¢" read "5…". The
                        // amounts are in the rows under it, at any size.
                        .dynamicTypeSize(.large)
                }
            }
            // Its edge, in shade under the face.
            .background { Circle().fill(DS.textSecondary).offset(y: Self.edge) }
            .frame(width: size, height: size, alignment: .top)
            .compositingGroup()
            .wireShade()
            .accessibilityHidden(true)
    }
}

/// **THE HEAP (user, 2026-12-07).** Round-ups' change since it last moved,
/// a coin a send (`CoinHeap`), dropped in once when the page arrives. With
/// Reduce Motion the pile is simply there.
struct RoundUpsHeap: View {
    let changes: [Double]
    var labelled = true
    let reduceMotion: Bool

    /// The box a pile of `count` coins drops into: a row of them, two, or
    /// the whole heap.
    static func height(_ count: Int) -> CGFloat {
        count <= 6 ? 56 : count <= 16 ? 92 : 132
    }

    @State private var dropped = false

    var body: some View {
        GeometryReader { geo in
            let coins = CoinHeap.pack(changes, width: geo.size.width, height: geo.size.height)
            ZStack(alignment: .topLeading) {
                ForEach(coins, id: \.index) { coin in
                    RoundUpCoin(change: changes[coin.index], size: coin.radius * 2, labelled: labelled)
                        .offset(x: coin.x - coin.radius,
                                y: coin.y - coin.radius - (dropped || reduceMotion ? 0 : geo.size.height + coin.radius * 2))
                        .opacity(dropped || reduceMotion ? 1 : 0)
                        // The first to land is the last in the list: the
                        // ledger is newest first, and the oldest fell first.
                        .animation(reduceMotion ? nil
                                   : .spring(response: 0.55, dampingFraction: 0.72)
                                       .delay(ChartEntrance.lead + Double(coins.count - 1 - (coins.firstIndex(of: coin) ?? 0)) * 0.035),
                                   value: dropped)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .onAppear { dropped = true }
        .accessibilityHidden(true)
    }
}
