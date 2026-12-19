import Foundation

// Lived in BlueskyIngest.swift until that bridge left (money only,
// 2026-12-19); the wallet screens and Peer read it too.
extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
