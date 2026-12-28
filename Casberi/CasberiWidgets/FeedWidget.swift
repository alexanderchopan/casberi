import WidgetKit
import SwiftUI

/// The Feed's contents in Feed order, on the Home Screen: each
/// category with something today, in the order Settings › Feed order sets,
/// and how many came today. A small tile only: one tap, and it opens the Feed.
///
/// It draws `WidgetFeedTile.published()`, which the app writes on every
/// foreground (`WidgetPublish.feed`). The counts are for one day: past
/// midnight the tile stops showing them and asks you to open the app, since
/// a count of yesterday drawn as today's is a wrong number.
struct FeedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetFeedTile.kind, provider: FeedProvider()) { entry in
            FeedWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetField() }
        }
        .configurationDisplayName("Feed")
        .description("The newest from your apps today.")
        .supportedFamilies([.systemSmall])
    }
}

struct FeedEntry: TimelineEntry {
    let date: Date
    /// nil when the app has published nothing (yet, or for two days).
    let feed: WidgetFeed?
}

struct FeedProvider: TimelineProvider {
    func placeholder(in context: Context) -> FeedEntry {
        FeedEntry(date: .now, feed: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (FeedEntry) -> Void) {
        completion(FeedEntry(date: .now, feed: WidgetFeedTile.published()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FeedEntry>) -> Void) {
        // Two entries: now, and midnight, where the rows stop being today's.
        // The app reloads this kind whenever the rows change, which a new
        // day always does.
        let now = Date.now
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let feed = WidgetFeedTile.published(now: now)
        completion(Timeline(entries: [FeedEntry(date: now, feed: feed),
                                      FeedEntry(date: midnight, feed: WidgetFeedTile.published(now: midnight))],
                            policy: .never))
    }
}

struct FeedWidgetView: View {
    let entry: FeedEntry
    @Environment(\.widgetRenderingMode) private var mode

    /// Today's rows, or nil once the day they were for has passed.
    private var feed: WidgetFeed? {
        guard let feed = entry.feed, feed.isCurrent(now: entry.date) else { return nil }
        return feed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetLabel(text: String(localized: "Feed"))
            if let feed {
                if feed.rows.isEmpty {
                    line(String(localized: "Nothing yet today"))
                } else {
                    // Said as Home's thread says it: a mark, and a bubble
                    // that hugs its words. Fewer where the words run long.
                    ViewThatFits(in: .vertical) {
                        thread(feed, WidgetFeedTile.rowCap)
                        thread(feed, 2)
                        thread(feed, 2, lines: 1)
                        thread(feed, 1)
                    }
                }
            } else {
                line(String(localized: "Open Casberi to see today"))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "casberi://feed"))
    }

    private func thread(_ feed: WidgetFeed, _ cap: Int, lines: Int = 2) -> some View {
        let rows = feed.rows.prefix(cap)
        let more = feed.more + feed.rows.count - rows.count
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(rows), id: \.id) { row in
                HStack(alignment: .bottom, spacing: 5) {
                    WidgetMark(name: row.source)
                    Text(verbatim: row.title)
                        .dsText(.widgetSubline12)
                        .privacySensitive() // hidden in StandBy on a locked phone
                        .foregroundStyle(.primary)
                        .lineLimit(lines)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(mode == .fullColor ? WidgetChrome.card : Color.primary.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            if more > 0 {
                Text("\(more) more today")
                    .dsText(.widgetSubline11)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.leading, 25)
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .dsText(.widgetSubline12)
            .foregroundStyle(.secondary)
            .lineLimit(3)
    }
}
