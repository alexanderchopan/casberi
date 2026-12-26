import Foundation

/// The one ceiling a stored body is cut to, shared by every bridge that keeps
/// words a service handed it (Stripe, Polar, Dodo, Bitrefill, Safe).
enum BodyClamp {
    static let cap = 4000

    static func clamp(_ text: String) -> String {
        text.count > cap ? String(text.prefix(cap)) + "…" : text
    }
}
