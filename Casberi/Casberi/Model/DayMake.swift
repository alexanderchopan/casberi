import Foundation

/// What Day's + can make (the section's header carries it, since
/// Day has no New tile and no page), each in the app that makes it:
/// Calendar's `calshow:`, Reminders' scheme, the mail seat's compose; and
/// Track a subscription, which Day says the day of: the
/// Wallet's own tray, the verb Track, never Add.
enum DayMake: String, CaseIterable, Identifiable, Sendable {
    case event, reminder, email, subscription

    var id: String { rawValue }

    var label: String {
        switch self {
        case .event:        return String(localized: "Event")
        case .reminder:     return String(localized: "Reminder")
        case .email:        return String(localized: "Email")
        case .subscription: return SubscriptionWords.track
        }
    }
}
