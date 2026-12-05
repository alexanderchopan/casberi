import SwiftUI
import SwiftData

/// One connect path, shared by the catalog, the app detail page, and the Apps
/// list. Connect ends in proof — the wired bridges (Photos/Calendar/Reminders)
/// run their real system-framework path and the permission ask arrives in
/// context; everything else isn't wired yet and says so.
@MainActor
enum BridgeConnect {
    /// The one connect-success toast, shared by the Apps store and the product
    /// page so the copy can't drift — the proof itself arrives in the feed;
    /// this names what's now happening.
    /// Says WHERE the things land, because no one-tap seat gets a dock chip
    /// of its own: each folds into its category's (Apple Music under Media,
    /// Contacts under Life). "Your Contacts things are landing" sent a beta
    /// tester looking for a Contacts tab and a Music tab (2026-09-18).
    static func landingMessage(_ offer: BridgeCatalog.Offer) -> String {
        // Contacts has no room since prd §916's amendment: the cards land in
        // the Addresses list under the face, and the toast names that door.
        if offer.name == "Contacts" {
            return String(localized: "Connected — your contacts land under Addresses.")
        }
        let room = BridgeCatalog.category(of: offer)
        return String(localized: "Connected — \(offer.name) lands under \(room).")
    }

    static func connect(_ offer: BridgeCatalog.Offer, store: BridgeStore,
                        context: ModelContext,
                        completion: ((Bool) -> Void)? = nil) {
        Task {
            let result: (n: Int, id: String, noun: String, can: String, proof: String?)?
            switch offer.name {
            case "Photos":
                result = await ScreenshotIngest.connectAndIngest(context: context)
                    .map { ($0, "pho", "screenshots", "Reads screenshots you take.", nil) }
            case "Calendar":
                result = await ScheduleIngest.connectCalendar(context: context)
                    .map { ($0, "cal", "events", "Reads your events; adds one when you ask.", nil) }
            case "Reminders":
                result = await ScheduleIngest.connectReminders(context: context)
                    .map { ($0, "rem", "reminders", "Reads your lists; adds one when you ask.", nil) }
            case "Apple Music":
                result = await AppleMusicIngest.connectAndIngest(context: context)
                    .map { ($0, "music", "songs", "Reads what you've played.", nil) }
            case "Contacts":
                result = await ContactsIngest.connectAndIngest(context: context)
                    .map { ($0, "contacts", "contacts", "Reads your contacts — their own room, never in All.", nil) }
            default:
                result = nil
            }
            guard let result else { completion?(false); return }
            let proof = result.proof ?? (result.n > 0
                ? String(localized: "\(result.n) \(result.noun) in")
                : result.id == "music"
                    ? String(localized: "Nothing played recently yet")
                    : String(localized: "Synced just now"))
            store.registerConnected(id: result.id, name: offer.name,
                                    proof: proof, can: [result.can])
            // No haptic here — the caller's landing toast carries it
            // (`chrome.flash(_, tone: .success)`), so a connect never buzzes
            // twice.
            completion?(true)
        }
    }
}
