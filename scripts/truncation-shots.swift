// Truncation shots (2026-12-16, owner: "we CANNOT have truncation").
//
// Reads screenshots with Vision's text recognizer and prints every line that
// holds an ellipsis, so a sweep's shots can be searched for cut text. It
// judges nothing on its own: a line the app WROTE with "…" (a loading word,
// a quoted excerpt) shows too, and a person reads the list.
//
// Usage: swift scripts/truncation-shots.swift <png or folder> [...]
// Output: one line per hit: <file>\t<the line as read>
import Foundation
import Vision
import AppKit

func pngs(_ path: String) -> [URL] {
    let url = URL(fileURLWithPath: path)
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return [] }
    if !isDir.boolValue { return url.pathExtension.lowercased() == "png" ? [url] : [] }
    let walk = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
    var out: [URL] = []
    while let u = walk?.nextObject() as? URL {
        if u.pathExtension.lowercased() == "png" { out.append(u) }
    }
    return out.sorted { $0.path < $1.path }
}

func lines(of url: URL) -> [String] {
    guard let image = NSImage(contentsOf: url),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    try? VNImageRequestHandler(cgImage: cg).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
}

let cut = try! NSRegularExpression(pattern: "(…|\\.{2,})")
var hits = 0
for arg in CommandLine.arguments.dropFirst() {
    for url in pngs(arg) {
        for line in lines(of: url) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let range = NSRange(trimmed.startIndex..., in: trimmed)
            if cut.firstMatch(in: trimmed, range: range) != nil {
                print("\(url.path)\t\(trimmed)")
                hits += 1
            }
        }
    }
}
FileHandle.standardError.write("truncation-shots: \(hits) line(s) hold an ellipsis\n".data(using: .utf8)!)
