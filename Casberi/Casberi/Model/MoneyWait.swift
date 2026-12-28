import Foundation

/// A wait money is held to, counted by the network's time and never the
/// phone's: both ends of it come from the latest block
/// (`YourAccountChain.latestBlockTime`). Foundation alone, so
/// `money-wait-selftest.sh` compiles it as it ships.
enum MoneyWait {
    enum Step: Equatable {
        /// It starts now: keep `clock` as its start.
        case starts(until: Date)
        case holds(until: Date)
        case over
    }

    /// Where a wait that started at `started` stands at `clock`. One that was
    /// never started, or whose start is still ahead (an earlier build kept the
    /// phone's own time), starts now. `lapses`: a start older than this is no
    /// start, for a wait that opens a door which must not stay open.
    static func step(started: Date?, clock: Date, wait: TimeInterval, lapses: TimeInterval? = nil) -> Step {
        guard let started, started <= clock,
              lapses.map({ clock.timeIntervalSince(started) < $0 }) != false else {
            return .starts(until: clock.addingTimeInterval(wait))
        }
        let until = started.addingTimeInterval(wait)
        return until > clock ? .holds(until: until) : .over
    }

    /// A kept start, or nil for none and for one not dated yet.
    static func start(_ raw: String?) -> Date? {
        guard let raw, let t = Double(raw), t > 0, t.isFinite else { return nil }
        return Date(timeIntervalSince1970: t)
    }

    static func raw(_ date: Date) -> String { String(date.timeIntervalSince1970) }

    /// `Aug 3 at 14:20`, as the waits say when they open.
    static func said(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .shortened) }
}
