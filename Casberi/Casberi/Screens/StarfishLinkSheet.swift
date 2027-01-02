import SwiftUI

/// ONE STARFISH CLAIM LINK (2026-12-21): from its row under Tacit, given
/// again or taken back. The link is never kept: your co-signer's signature,
/// once a sitting, makes it again (`TacitStarfish.showGift`).
struct StarfishLinkSheet: View {
    let n: Int
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    /// As the page opened: a link claimed meanwhile leaves the list.
    @State private var gift: TacitStarfish.Gift?
    @State private var confirming = false
    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var figure: String { gift.map { TacitStarfish.amountText($0.amount, $0.symbol) } ?? "" }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Claim link"), inTray: true, backDisabled: starfish.giftBusy,
                        paper: true, back: close, lines: {
            MoveReceiptSteps(steps: steps, disabled: starfish.giftBusy)
        }, content: {
            MoveDeckScroll { receipt }
        }, word: { foot })
        .onAppear {
            chrome.moveTall = true
            gift = starfish.myGifts.first { $0.n == n }
        }
        .onDisappear { starfish.endGift() }
        #if DEBUG && targetEnvironment(simulator)
        // The confirmation is the system's: a rehearsal answers it here.
        .task {
            guard MoneyRehearsal.isOn, PhoneTests.takeHold(), let gift, let coSigner else { return }
            await starfish.takeGiftBack(gift, coSigner: coSigner)
        }
        #endif
        .confirmationDialog(String(localized: "Take back \(figure)?"), isPresented: $confirming, titleVisibility: .visible) {
            Button(String(localized: "Take it back")) {
                if let gift, let coSigner { Task { await starfish.takeGiftBack(gift, coSigner: coSigner) } }
            }
        } message: {
            Text("Returns to Starfish less its fee. The link stops.")
        }
    }

    private func close() {
        withAnimation(DS.Motion.standard) {
            if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
        }
    }

    private var steps: [MoveDeckStep] {
        guard let gift else { return [] }
        return [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Starfish", glyph: "lock.fill", fixed: true) {},
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: String(localized: "Anyone, with a link"), glyph: "link", fixed: true) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), answered: true, value: figure, mark: MoveRowMark(token: gift.symbol), fixed: true) {},
        ]
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            if let gift {
                MoveDeckFacts(title: String(localized: "This link"), facts: [
                    .init(name: String(localized: "Sent"), value: gift.at.formatted(.relative(presentation: .named)), lead: .symbol("clock.fill")),
                ])
            }
            if case .failed(let why) = starfish.giftWork {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .link(let url) = starfish.giftWork { ClaimLinkGive(url: url, figure: figure) }
            if gift?.back != true, !starfish.giftBusy, starfish.giftWork != .back {
                DSDoorRow(icon: "arrow.uturn.backward", title: Text("Take it back")) { confirming = true }
                    .disabled(coSigner == nil)
            }
        }
    }

    @ViewBuilder private var foot: some View {
        switch starfish.giftWork {
        case .idle, .failed:
            if gift?.back == true {
                MoveFootWord(word: String(localized: "Coming back"), ink: DS.textSecondary)
            } else if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if let coSigner {
                MoveFootWord(word: String(localized: "Show the link")) { Task { await starfish.showGift(n, coSigner: coSigner) } }
            }
        case .signing:
            MoveFootWord(word: starfish.holdsKey ? String(localized: "Creating the link…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .reading:
            MoveFootWord(word: String(localized: "Creating the link…"), ink: DS.textSecondary)
        case .taking:
            MoveFootWord(word: String(localized: "Taking it back…"), ink: DS.textSecondary)
        case .link, .back:
            MoveFootWord(word: String(localized: "Done")) { close() }
        }
    }
}
