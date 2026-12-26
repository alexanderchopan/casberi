import Foundation

/// The Media room's tiles (Reading folded in): All,
/// Play — what you watch, play and listen to, the one square grid — and
/// Read — what you read and save, as rows. A–Z after All.
/// Foundation-only, its conformance beside every other in
/// `ScopeTileGlyphs.swift`.
enum MediaScope: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all, play, read

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all:           return String(localized: "All")
        case .play:          return String(localized: "Play")
        case .read:          return String(localized: "Read")
        }
    }

    var summary: String {
        switch self {
        case .all:           return String(localized: "Everything you read, watch and listen to")
        case .play:          return String(localized: "What you watch, play and listen to")
        case .read:          return String(localized: "What you read and save")
        }
    }

    var isVerb: Bool { false }
}
