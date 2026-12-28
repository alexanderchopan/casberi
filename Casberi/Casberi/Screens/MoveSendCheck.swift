import SwiftData
import SwiftUI

/// **A PRIVATE SEND WARNS AS PUBLIC SEND DOES.** Privacy Pools, Aztec,
/// Railgun and Tacit pay an Ethereum address too, and a payment nobody can
/// trace is the hardest one to get back: a lookalike, an address on the
/// sanctions list and a first send are said over the receipt, and the hold
/// says "anyway" in the warning's colour.
///
/// Read on this phone alone (`MoveChecks.onPhone`).
struct MoveSendCheck: Equatable {
    /// The address looked at, lowercased; "" where none is.
    private(set) var address = ""
    private(set) var findings: [MoveWarnings.Finding] = []

    @MainActor
    static func read(_ to: String?, context: ModelContext) -> MoveSendCheck {
        guard let to else { return MoveSendCheck() }
        return MoveSendCheck(address: to.lowercased(), findings: MoveWarnings.ordered(MoveChecks.onPhone(to, context: context)))
    }

    /// Whether `to` is what was looked at: the hold waits for it.
    func covers(_ to: String?) -> Bool { address == (to?.lowercased() ?? "") }

    var warned: Bool { MoveWarnings.arms(findings) }

    /// The hold's words and colour, and an identity that starts a hold again
    /// when a warning lands under the thumb.
    var holdWord: String { warned ? String(localized: "Hold to send anyway") : String(localized: "Hold to send") }
    func holdInk(_ rest: Color) -> Color {
        guard warned else { return rest }
        return findings.first?.red == true ? DS.destructiveInk : DS.attentionInk
    }
    var holdID: String { holdWord + (findings.first.map(Self.words) ?? "") }

    static func words(_ f: MoveWarnings.Finding) -> String {
        MoveWarnings.line(f, short: { YourAccountPreview.short(EIP55.checksum($0)) },
                          day: { $0.formatted(.dateTime.month(.abbreviated).day()) })
    }

    var imitates: (real: String, name: String?, paid: Date?)? {
        for case .lookalike(let real, let name, let paid) in findings { return (real, name, paid) }
        return nil
    }
}

/// The findings over a private send's receipt, drawn as public Send's: a
/// lookalike as the pair, everything else a row in its ink.
struct MoveSendWarnings: View {
    let check: MoveSendCheck
    /// The lookalike's way out: To becomes the address it imitated.
    let sendKnown: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let found = check.imitates {
                MoveLookalikePair(pasted: check.address, known: found.real,
                                  knownWords: MoveLookalikePair.words(name: found.name, paid: found.paid)) {
                    sendKnown(EIP55.checksum(found.real))
                }
                .padding(.bottom, DS.Space.s4)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, f in
                MoveReceiptRow(title: MoveSendCheck.words(f), ink: f.red ? DS.destructiveInk : DS.attentionInk) {
                    MoveReceiptGlyph(symbol: "exclamationmark.circle.fill", ink: f.red ? DS.destructive : DS.attention)
                }
            }
        }
    }

    private var rows: [MoveWarnings.Finding] {
        check.findings.filter { if case .lookalike = $0 { false } else { true } }
    }
}

extension View {
    /// Looks `to` up whenever it changes; nil is nobody to look up (yours, a
    /// claim link, an account inside a private place).
    func moveSendCheck(_ to: String?, into check: Binding<MoveSendCheck>) -> some View {
        modifier(MoveSendCheckReader(to: to, check: check))
    }
}

private struct MoveSendCheckReader: ViewModifier {
    let to: String?
    @Binding var check: MoveSendCheck
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.task(id: to?.lowercased() ?? "") {
            let now = MoveSendCheck.read(to, context: context)
            guard now != check else { return }
            if now.imitates != nil, now.address != check.address { DSHaptic.failure() }
            withAnimation(DS.Motion.standard) { check = now }
        }
    }
}
