import WidgetKit
import SwiftUI

/// Today's transactions on the Home Screen: a mark, a name and the money, as
/// the Transactions page lists them. Rows, not bubbles: bubbles are for what is
/// said, and this is a list. A small tile only: one tap opens Transactions.
///
/// It draws `WidgetFeedTile.published()`, which the app writes on every
/// foreground (`WidgetPublish.transactions`) and when Home's money changes. The rows are for one day: past
/// midnight the tile stops showing them and asks you to open the app, since
/// yesterday's money drawn as today's is wrong.
struct FeedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetFeedTile.kind, provider: FeedProvider()) { entry in
            FeedWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetField() }
        }
        .configurationDisplayName("Transactions")
        .description("Your money in and out today.")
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

    /// Today's rows, or nil once the day they were for has passed.
    private var feed: WidgetFeed? {
        guard let feed = entry.feed, feed.isCurrent(now: entry.date) else { return nil }
        return feed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                WidgetLabel(text: String(localized: "Transactions"))
                Spacer(minLength: 0)
                if feed?.rows.isEmpty == false {
                    Text("Today")
                        .dsText(.widgetSubline11)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            if let feed {
                if feed.hidden {
                    line(String(localized: "Balances are hidden"))
                } else if feed.rows.isEmpty {
                    line(String(localized: "Nothing yet today"))
                } else {
                    ForEach(feed.rows, id: \.id) { row($0) }
                    if feed.more > 0 {
                        Text("\(feed.more) more today")
                            .dsText(.widgetSubline11)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.leading, 25)
                    }
                }
            } else {
                line(String(localized: "Open Casberi to see today"))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "casberi://transactions"))
    }

    private func row(_ row: WidgetFeed.Row) -> some View {
        HStack(spacing: 5) {
            WidgetMark(name: row.mark)
            Text(verbatim: row.name)
                .dsText(.widgetLabel12)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            // The money is read first: a long name gives way to it.
            Text(verbatim: row.money)
                .dsText(.widgetLabel12)
                .foregroundStyle(row.into ? WidgetChrome.gain : Color.primary)
                .monospacedDigit()
                .lineLimit(1)
                .layoutPriority(1)
        }
        .privacySensitive() // hidden in StandBy on a locked phone
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .dsText(.widgetSubline12)
            .foregroundStyle(.secondary)
            .lineLimit(3)
    }
}
