import Foundation

/// Where a voice note's audio is kept. Nothing records any more: the files
/// here are the ones made while Casberi still took voice notes, and the
/// player, the store mirror and the account page's cleanup read them.
enum VoiceCapture {

    /// One file per thing, named by its id. A pure filesystem path, read
    /// from main and background alike.
    static var folder: URL {
        let url = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("voice", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func audioURL(for ref: String) -> URL? {
        guard ref.hasPrefix("voice:") else { return nil }
        return folder.appendingPathComponent(String(ref.dropFirst(6)))
    }
}
