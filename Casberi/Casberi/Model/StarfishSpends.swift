import Foundation

/// **THE PROVEN SPEND OF EACH STARFISH MOVE STILL WAITING (2026-12-21).** A
/// take-out or send goes to Starfish's leader as one proof, and only that
/// proof can go round a leader that does not land it (`TacitStarfish.force`).
/// The engine's page forgets it when the app closes, so it is kept here: one
/// file a move, 122 to 125 KB as text twice that, gone once the move is. It
/// holds no key. It does say which notes were yours, so it is protected and
/// never backed up.
enum StarfishSpends {
    static var folder: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("StarfishSpends", isDirectory: true)

    /// A move's id as a file name: a leader's hex id, or `local:<uuid>`.
    static func name(_ id: String) -> String? {
        let kept = id.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        return kept.isEmpty ? nil : kept
    }

    private static func file(_ id: String) -> URL? {
        guard let folder, let name = name(id) else { return nil }
        return folder.appendingPathComponent(name)
    }

    /// 0x-hex of whole bytes, no longer than Starfish's contract queues.
    static func isWhole(_ payload: String) -> Bool {
        let hex = payload.hasPrefix("0x") ? payload.dropFirst(2) : payload[...]
        return hex.count > 130 && hex.count.isMultiple(of: 2) && hex.count / 2 <= 126_976 && hex.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0) || (65...70).contains($0)
        }
    }

    /// True once it is on disk.
    @discardableResult
    static func keep(_ payload: String, id: String) -> Bool {
        guard isWhole(payload), var folder, let file = file(id) else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            var writing: Data.WritingOptions = [.atomic]
            #if os(iOS)
            writing.insert(.completeFileProtectionUntilFirstUserAuthentication)
            #endif
            try Data(payload.utf8).write(to: file, options: writing)
            return true
        } catch {
            NSLog("tacitEngine| starfish | spend not kept: %@", String(describing: error))
            return false
        }
    }

    static func has(_ id: String) -> Bool {
        file(id).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    static func read(_ id: String) -> String? {
        guard let file = file(id), let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8),
              isWhole(text) else { return nil }
        return text
    }

    /// Drops the spends of moves that are gone, but never one just kept: a
    /// proof is written before its move is.
    static func keepOnly(_ ids: [String], now: Date = .now) {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let names = Set(ids.compactMap(name))
        for f in files where !names.contains(f.lastPathComponent) {
            let made = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(made) > 60 { try? FileManager.default.removeItem(at: f) }
        }
    }
}
