import WidgetKit
import SwiftUI

/// The Wallet tile is the top of Home: the balance bare, and under it Home's
/// own cards, each in its token's colour. Small tile only.
///
/// It draws `WidgetWalletHome`, which Home itself publishes from the figures it
/// prints, so the tile and Home can never state two totals (the tile drew the
/// followed addresses' line before, a different sum from Home's).
struct WalletWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetWallet.kind, provider: WalletProvider()) { entry in
            WalletWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetField() }
        }
        .configurationDisplayName("Wallet")
        .description("Your balance and what you hold most of.")
        .supportedFamilies([.systemSmall])
        // The cards stand nearer the edge than words may.
        .contentMarginsDisabled()
    }
}

struct WalletEntry: TimelineEntry {
    let date: Date
    let home: WidgetWalletHome?

    /// Smart Stack ranking: a fresh balance is worth surfacing, a stamped
    /// one less so, none not at all.
    var relevance: TimelineEntryRelevance? {
        guard let home else { return TimelineEntryRelevance(score: 0) }
        let stale = date.timeIntervalSince(home.asOf) > WidgetWallet.stampAfter
        return TimelineEntryRelevance(score: stale ? 15 : 40)
    }
}

struct WalletProvider: TimelineProvider {
    func placeholder(in context: Context) -> WalletEntry {
        WalletEntry(date: .now, home: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WalletEntry) -> Void) {
        completion(WalletEntry(date: .now, home: WidgetWallet.published()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WalletEntry>) -> Void) {
        // The app reloads this kind whenever Home's figures change; the hourly
        // ask is only so the stamp moves on and a stale reading retires.
        let now = Date.now
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now
        completion(Timeline(entries: [WalletEntry(date: now, home: WidgetWallet.published(now: now))],
                            policy: .after(next)))
    }
}

struct WalletWidgetView: View {
    let entry: WalletEntry
    /// The cards' distance from the tile's edge, and the words' inside that.
    private static let edge: CGFloat = 8
    private static let lead: CGFloat = 9

    var body: some View {
        Group {
            if let home = entry.home {
                let cards = home.cards ?? []
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: home.total.map(MoneyFormat.wholeUSD) ?? WidgetMask.figure)
                            .dsText(.widgetFigure28)
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .privacySensitive()
                            .widgetAccentable()
                        line(home)
                    }
                    .padding(.horizontal, Self.lead)
                    Spacer(minLength: 6)
                    if !cards.isEmpty {
                        // As many as the tile has room for; the rest join the last.
                        ViewThatFits(in: .vertical) {
                            stack(cards, room: 4, tall: 25)
                            stack(cards, room: 3, tall: 28)
                            stack(cards, room: 3, tall: 23)
                            stack(cards, room: 2, tall: 26)
                        }
                        .layoutPriority(-1)
                    }
                }
                .padding(.top, 13)
                .padding([.horizontal, .bottom], Self.edge)
            } else {
                Text("Open Casberi to see your balance")
                    .dsText(.widgetSubline12)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .padding(16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "casberi://home"))
    }

    /// When an old reading was taken, or the day's move.
    @ViewBuilder private func line(_ home: WidgetWalletHome) -> some View {
        if let stamp = WidgetStamp.text(for: home.asOf, now: entry.date, after: WidgetWallet.stampAfter) {
            Text(stamp)
                .dsText(.widgetSubline12)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else if let pct = home.dayPct {
            Text("\(MoneyFormat.percentLabel(pct)) today")
                .dsText(.widgetSubline12)
                .foregroundStyle(ink(pct))
                .monospacedDigit()
                .lineLimit(1)
                .privacySensitive()
        }
    }

    private func stack(_ cards: [WidgetWalletHome.Card], room: Int, tall: CGFloat) -> some View {
        // Home's own grey for what is left over (`HomePlaceBand.rest`).
        let drawn = WidgetWalletHome.fit(cards, room: room,
                                         rest: .init(usd: 0, mark: nil, dark: "#1c1c1e", light: "#e6e6ea"))
        return VStack(spacing: 0) {
            ForEach(Array(drawn.enumerated()), id: \.offset) { n, card in
                WalletTileCard(card: card, tall: tall, lead: Self.lead, first: n == 0, last: n == drawn.count - 1)
                    .zIndex(Double(n))
            }
        }
    }

    /// A change that rounds to zero has no colour.
    private func ink(_ pct: Double) -> Color {
        if MoneyFormat.isFlatPercent(pct) { return .secondary }
        return pct > 0 ? WidgetChrome.gain : WidgetChrome.loss
    }
}

/// One of Home's cards at a tile's size: its mark, its name, its money, and
/// its foot under the next card's top.
private struct WalletTileCard: View {
    let card: WidgetWalletHome.Card
    let tall: CGFloat
    let lead: CGFloat
    let first: Bool
    let last: Bool
    private static let corner: CGFloat = 13
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        HStack(spacing: 6) {
            if card.mark != nil { WidgetMark(name: card.mark, size: 16, group: card.name == nil || card.mark == "linked") }
            Group {
                if let name = card.name { Text(verbatim: name) } else { Text("\(card.count) more") }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            Text(verbatim: MoneyFormat.wholeUSD(card.usd))
                .monospacedDigit()
                .lineLimit(1)
                .privacySensitive()
        }
        .dsText(.widgetLabel12)
        .minimumScaleFactor(0.8)
        .foregroundStyle(ink)
        .padding(.horizontal, lead)
        .frame(height: tall)
        .padding(.bottom, last ? 2 : Self.corner)
        .modifier(WidgetCardFace(fill: WidgetChrome.hex(card.dark, card.light), corner: Self.corner, last: last,
                                 light: card.darkInk == nil ? 0.32 : 0.45, shades: !first,
                                 under: last ? 0 : Self.corner))
        .padding(.bottom, last ? 0 : -Self.corner)
        .accessibilityElement(children: .combine)
    }

    private var ink: Color {
        guard mode == .fullColor, let dark = card.darkInk else { return .primary }
        return dark ? WidgetChrome.darkInk : .white
    }
}
