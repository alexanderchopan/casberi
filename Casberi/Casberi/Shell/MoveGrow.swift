import SwiftUI
import UIKit

/// **A VERB'S KEY SWAPS ITS PAGE IN, WHERE YOU STAND.** The screen you pressed
/// is held as a picture (`MoveStage`), the page is put in under it with no
/// slide of its own, and the picture lets go once the page is drawn: what
/// stands on the same points in both never moves. Back does the same.
///
/// The key used to grow into the page as a black slab. It covered the cards,
/// then stood empty while the page was built, and it stayed on Buy after the
/// other verbs had dropped it.
@MainActor @Observable final class MoveGrow {
    static let shared = MoveGrow()

    /// The page up now rose from its key on Home, so its back goes there.
    /// Cleared when the page is gone, however it went (`left`).
    @ObservationIgnored private var fromKey = false
    /// Back was pressed and Home is not yet clear.
    @ObservationIgnored private var leaving = false

    /// A key tapped, or Make private under the keys, which carries what it
    /// starts from.
    func open(_ v: MoveMenu.Verb, _ chrome: ShellChrome, draft: MoveSentence.Draft? = nil) {
        open(v, chrome, start: draft.map(HomePick.Start.sentence))
    }

    /// The same, from what stands open on Home (`HomePick`).
    func open(_ v: MoveMenu.Verb, _ chrome: ShellChrome, start: HomePick.Start?) {
        guard !chrome.moveTray, !leaving else { return }
        var page: WalletHolding.Verb?
        switch start {
        case .sentence(let draft): chrome.moveDraft = draft
        case .page(let verb): page = verb
        case nil: break
        }
        guard MoveMenu.ready else { MoveMenu.pick(v, chrome); return }
        MoveWarm.start()
        // A key went down, as Receive's does beside it.
        DSHaptic.key()
        fromKey = true
        // What Buy lists is not your money: the wallet steps aside for it.
        MoveStage.shared.hold(way: v == .buy ? .aside : .across)
        // A place's own page says which it is; the verb would raise the sentence.
        if let page { page.name(chrome) } else { chrome.moveAsk = v.rawValue }
        chrome.moveTall = true
        Self.still { chrome.moveTray = true }
    }

    /// Back from a verb's page at full height. False for a short sheet or a
    /// page some other door raised: it goes down as a sheet does.
    func close(_ chrome: ShellChrome, buying: Bool = false) -> Bool {
        guard fromKey, chrome.moveTall, !leaving else { return false }
        MoveStage.shared.hold(leaving: true, way: buying ? .back : .across)
        leaving = true
        Self.still { chrome.moveTray = false }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            MoveStage.shared.release()
            leaving = false
        }
        return true
    }

    #if DEBUG
    /// A sample page a launch argument raised goes back as a key's page does.
    func sampled() { fromKey = true }
    #endif

    /// Move's page is gone.
    func left() {
        fromKey = false
        WalletAside.shared.clear()
    }

    /// A presentation change with no motion of its own, SwiftUI's or
    /// UIKit's: the sheet is shown or taken away behind the picture.
    private static func still(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        UIView.setAnimationsEnabled(false)
        withTransaction(t, change)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            UIView.setAnimationsEnabled(true)
        }
    }

    /// Whether a page of Move is one a verb's key opens.
    static func hasKey(_ page: String) -> Bool {
        ["buy", "deposit", "lend", "send", "swap", "sweep"].contains(page)
    }
}
