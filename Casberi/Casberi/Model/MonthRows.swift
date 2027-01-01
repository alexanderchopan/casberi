import Observation

/// Which line of the month's card has its list out: Places, Subscriptions
/// or Fees, one at a time. It lives off the page, so a door elsewhere (an
/// ask on Home, a link) can land on the month with its line already open.
@MainActor @Observable
final class MonthRows {
    static let shared = MonthRows()

    private(set) var open: WalletDoor?

    func toggle(_ line: WalletDoor) { open = open == line ? nil : line }

    /// Open `line`, or shut every one for a door that is no line of the month.
    func show(_ line: WalletDoor?) { open = line.flatMap { $0.folds ? $0 : nil } }
}
