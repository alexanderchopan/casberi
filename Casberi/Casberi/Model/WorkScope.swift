import Foundation

/// The Work room's tiles: All and Coming up, every
/// deadline from every seat, soonest first.
/// Foundation-only, its conformance beside every other in
/// `ScopeTileGlyphs.swift`.
enum WorkScope: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all, comingUp

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all:      return String(localized: "All")
        case .comingUp: return String(localized: "Coming up")
        }
    }

    var summary: String {
        switch self {
        case .all:      return String(localized: "Everything about what you build")
        case .comingUp: return String(localized: "Deadlines, soonest first")
        }
    }

    var isVerb: Bool { false }
}
