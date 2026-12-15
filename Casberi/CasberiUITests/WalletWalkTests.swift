import XCTest

/// THE WALLET WALK (owner, 2026-12-14: "walk every wallet step and button") —
/// every button on every wallet page, pressed from a clean launch, with what
/// changed on the screen written down. It decides nothing: a press that
/// changed nothing is flagged, and the screenshots are read by a person.
///
/// The pages are `scripts/wallet-walk.json`: `id`, `launch`, and `path`, the
/// labels pressed to get there. Run through `scripts/wallet-walk.sh`.
/// One test per page, so a page that fails leaves the rest.
final class WalletWalkTests: XCTestCase {
    private var page: [String: Any]?
    private let app = XCUIApplication()

    private static var pages: [[String: Any]] {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["WALK_PAGES"], let data = FileManager.default.contents(atPath: path),
              let all = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        let only = Set((env["WALK_IDS"] ?? "").split(separator: ",").map(String.init))
        return all.filter { only.isEmpty || only.contains($0["id"] as? String ?? "") }
    }

    override class var defaultTestSuite: XCTestSuite {
        guard !pages.isEmpty else { return super.defaultTestSuite }
        let suite = XCTestSuite(name: "WalletWalkTests")
        for p in pages {
            let t = WalletWalkTests(selector: #selector(walkPage))
            t.page = p
            suite.addTest(t)
        }
        return suite
    }

    @MainActor func testWalk() throws { throw XCTSkip("no pages (run through wallet-walk.sh)") }

    private struct Item: Hashable {
        let type: UInt, label: String, value: String
    }
    private struct Seen { let item: Item; let frame: CGRect; let enabled: Bool; let on: Bool }

    /// Everything named and on screen, in one pull of the tree.
    @MainActor private func look() -> [Seen] {
        guard let root = try? app.snapshot() else { return [] }
        let window = root.frame
        var out: [Seen] = []
        func visit(_ e: XCUIElementSnapshot) {
            let label = e.label
            if !label.isEmpty, !e.frame.isEmpty, e.elementType != .application, e.elementType != .window,
               window.contains(CGPoint(x: e.frame.midX, y: e.frame.midY)) {
                out.append(Seen(item: Item(type: e.elementType.rawValue, label: label, value: e.value as? String ?? ""),
                                frame: e.frame, enabled: e.isEnabled, on: e.isSelected))
            }
            e.children.forEach(visit)
        }
        visit(root)
        return out
    }

    private static let pressable: Set<UInt> = [XCUIElement.ElementType.button, .switch, .link, .menuItem, .textField, .textView, .segmentedControl]
        .reduce(into: []) { $0.insert($1.rawValue) }

    private func signature(_ s: [Seen]) -> Set<String> {
        // Positions are rounded so a running animation is not a change.
        Set(s.map { "\($0.item.type)|\($0.item.label)|\($0.item.value)|\($0.on)|\(Int($0.frame.midY / 24))" })
    }

    @MainActor private func pause(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    /// Nil when the page was reached, else the label that was not there.
    @MainActor private func reach(_ p: [String: Any]) -> String? {
        app.terminate()
        app.launchArguments = (p["launch"] as? [String] ?? []).flatMap { $0 == "demo" ? JourneyTests.Walk.demo : [$0] }
        app.launch()
        pause(p["wait"] as? Double ?? 5)
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.exists { alert.buttons.firstMatch.tap(); pause(1) }
        for label in p["path"] as? [String] ?? [] {
            guard let hit = find(prefix: label) else { return label }
            press(hit.frame)
            pause(p["settle"] as? Double ?? 1.8)
        }
        return nil
    }

    @MainActor private func find(prefix: String) -> Seen? {
        for i in 0..<8 {
            if let hit = look().last(where: { Self.pressable.contains($0.item.type) && $0.item.label.hasPrefix(prefix) && clear($0.frame) }) { return hit }
            if i > 1 { scroll() } else { pause(1) }
        }
        return nil
    }

    private var screen = CGRect(x: 0, y: 0, width: 402, height: 874)
    private func clear(_ f: CGRect) -> Bool { f.midY > 56 && f.midY < screen.height - 24 }

    @MainActor private func press(_ f: CGRect) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY)).tap()
    }

    /// Half a screen, with no fling, so every scroll lands in the same place.
    @MainActor private func scroll() {
        let o = app.coordinate(withNormalizedOffset: .zero)
        o.withOffset(CGVector(dx: 30, dy: screen.height * 0.75))
            .press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: 30, dy: screen.height * 0.3)),
                   withVelocity: 600, thenHoldForDuration: 0.2)
        pause(0.5)
    }

    @MainActor @objc func walkPage() {
        continueAfterFailure = true
        guard let p = page, let id = p["id"] as? String else { return }
        let out = ProcessInfo.processInfo.environment["WALK_OUT"] ?? NSTemporaryDirectory()
        func shoot(_ name: String) {
            let safe = name.map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(40)
            try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.5)?
                .write(to: URL(fileURLWithPath: "\(out)/\(id)-\(String(safe)).jpg"))
        }
        func log(_ line: String) {
            let url = URL(fileURLWithPath: "\(out)/walk.tsv")
            let data = Data((line.replacingOccurrences(of: "\n", with: " ") + "\n").utf8)
            if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
            else { try? data.write(to: url) }
        }
        app.launch()
        screen = app.windows.firstMatch.frame
        if let missing = reach(p) { shoot("UNREACHED"); log("\(id)\tUNREACHED\t\(missing)"); return }

        // Every pressable thing on the page, with how many scrolls down it is.
        var items: [(Item, Int)] = [], known = Set<String>()
        let cap = p["cap"] as? Int ?? 45
        let skip = p["skip"] as? [String] ?? []
        for n in 0..<(p["scrolls"] as? Int ?? 8) {
            let now = look()
            shoot("page\(n)")
            log("\(id)\tTEXT\(n)\t" + now.filter { $0.item.type == XCUIElement.ElementType.staticText.rawValue }
                .map(\.item.label).joined(separator: " ¦ "))
            for s in now where Self.pressable.contains(s.item.type) && clear(s.frame) {
                if known.insert("\(s.item.type)\(s.item.label)").inserted, !skip.contains(where: { s.item.label.hasPrefix($0) }) {
                    items.append((s.item, n))
                    log("\(id)\tITEM\t\(s.item.label)\t\(s.enabled ? "on" : "disabled")\t\(Int(s.frame.width))x\(Int(s.frame.height))")
                }
            }
            let before = signature(now)
            scroll()
            if signature(look()) == before { break }
        }

        // Where the screen stands: nil when it is not this page, else how
        // many scrolls down it is. Going back the way a person does is
        // quicker than a relaunch and walks the way back too.
        var at: Int?
        for (k, (item, depth)) in items.prefix(cap).enumerated() {
            if at == nil || at! > depth {
                if reach(p) != nil { log("\(id)\t\(item.label)\tLOST-PAGE"); at = nil; continue }
                at = 0
            }
            while at! < depth { scroll(); at! += 1 }
            var hit: Seen?
            for _ in 0..<4 {
                hit = look().last { $0.item.type == item.type && $0.item.label == item.label && clear($0.frame) }
                if hit != nil { break }
                pause(0.8)
            }
            guard let hit else { log("\(id)\t\(item.label)\tGONE"); at = nil; continue }
            let before = look()
            press(hit.frame)
            pause(2)
            let after = look()
            let alive = app.state
            let changed = signature(before).symmetricDifference(signature(after)).count
            shoot("\(String(format: "%02d", k))-\(item.label)")
            let verdict = alive == .notRunning ? "CRASHED" : alive != .runningForeground ? "LEFT-APP"
                : !hit.enabled ? "DISABLED" : changed == 0 ? "NOTHING" : "changed \(changed)"
            let words = after.filter { $0.item.type == XCUIElement.ElementType.staticText.rawValue }.map(\.item.label).prefix(14)
            let acts = after.filter { $0.item.type == XCUIElement.ElementType.button.rawValue }.map(\.item.label).prefix(24)
            log("\(id)\t\(item.label)\t\(verdict)\t\(words.joined(separator: " ¦ "))\t\(acts.joined(separator: " ¦ "))")
            if changed > 0 {
                let was = Set(before.map(\.item))
                func back() -> Bool {
                    let now = Set(look().map(\.item))
                    return was.symmetricDifference(now).count <= max(2, was.count / 20)
                }
                let o = app.coordinate(withNormalizedOffset: .zero)
                if after.contains(where: { $0.item.label == "Sheet Grabber" }) {
                    o.withOffset(CGVector(dx: screen.midX, dy: 90))
                        .press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: screen.midX, dy: screen.height - 10)),
                               withVelocity: .fast, thenHoldForDuration: 0)
                    pause(1.2)
                    if !back() { at = nil; log("\(id)\t\(item.label)\tNO-WAY-BACK sheet"); shoot("stuck-\(item.label)") }
                } else {
                    o.withOffset(CGVector(dx: 8, dy: screen.midY))
                        .press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: screen.width - 20, dy: screen.midY)),
                               withVelocity: .fast, thenHoldForDuration: 0)
                    pause(1.2)
                    if !back() { at = nil }
                }
            }
        }
        app.terminate()
    }
}
