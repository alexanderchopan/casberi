import Observation

/// Which line of the month's card has its list out: Places, Subscriptions
/// or Fees, one at a time. It lives off the page, so a door elsewhere (an
/// ask on Home, a link) can land on the month with its line already open.
@MainActor @Observable
final class MonthRows {
    static let shared = MonthRows()

    private(set) var open: WalletSection?

    /// The lines that fold out, and so have no page of their own.
    nonisolated static func folds(_ section: WalletSection) -> Bool {
        section == .places || section == .subscriptions || section == .fees
    }

    func toggle(_ section: WalletSection) { open = open == section ? nil : section }

    /// Open `section`'s line, or shut every one for a section that has none.
    func show(_ section: WalletSection?) { open = section.flatMap { Self.folds($0) ? $0 : nil } }
}
