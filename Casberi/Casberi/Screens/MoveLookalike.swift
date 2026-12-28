import SwiftUI

/// **THE WARNING COMES TO THE ACT (round 2 of the Move canvas, user
/// 2026-12-08: "yes").** A pasted address that imitates one you know said
/// "They differ in the middle. Check it." and showed neither address in
/// full; both were on the address card, a page away. Now both stand under
/// To, whole, in groups of four, the characters that differ marked: the
/// pasted one in amber, the known one in grey with why it is known. One row
/// sends to the known one instead. The foot still says "Hold to send anyway".
struct MoveLookalikePair: View {
    /// The address in To.
    let pasted: String
    /// The address it imitates.
    let known: String
    /// Why the known one is known: "You paid it on Oct 3", a name, "Yours".
    let knownWords: String
    let sendKnown: () -> Void

    static func words(name: String?, paid: Date?) -> String {
        name.map { String(localized: "\($0), in your contacts") }
            ?? paid.map { String(localized: "You paid it on \($0.formatted(.dateTime.month(.abbreviated).day()))") }
            ?? String(localized: "Yours")
    }

    var body: some View {
        let a = EIP55.checksum(pasted)
        let b = EIP55.checksum(known)
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            block(String(localized: "The one you pasted, a lookalike"), a, against: b, ink: DS.attentionInk, mark: DS.attentionInk)
            block(knownWords, b, against: a, ink: DS.textSecondary, mark: DS.textPrimary)
            // A verb, so a reply on your side.
            DSReplyActs(acts: [.init(String(localized: "Send to \(AddressTail.short(b)) instead"), id: "sendKnown", act: sendKnown)],
                        largest: 1)
        }
        .accessibilityElement(children: .contain)
    }

    private func block(_ label: String, _ address: String, against other: String, ink: Color, mark: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: label).dsText(.body20).foregroundStyle(DS.textSecondary)
            Self.marked(address, against: other, ink: ink, mark: mark)
                .dsText(.body20)
                .monospaced()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text(verbatim: "\(label), \(address)"))
        }
    }

    /// The address as "0x71c7 656e …", in fours, each character that is not
    /// the other's at the same place drawn heavy and underlined.
    static func marked(_ address: String, against other: String, ink: Color, mark: Color) -> Text {
        var out = AttributedString()
        for (i, piece) in pieces(address, against: other).enumerated() {
            if i > 0 { out += AttributedString(" ") }
            for (ch, differs) in piece {
                var s = AttributedString(String(ch))
                s.foregroundColor = differs ? mark : ink
                if differs {
                    s.inlinePresentationIntent = .stronglyEmphasized
                    s.underlineStyle = .single
                }
                out += s
            }
        }
        return Text(out)
    }

    /// "0x" and its first four, then fours, each character with whether it
    /// differs from `other` at the same place (case aside: a checksum's case
    /// is no difference a person should be shown).
    static func pieces(_ address: String, against other: String) -> [[(Character, Bool)]] {
        let a = Array(address), b = Array(other.lowercased())
        let flagged: [(Character, Bool)] = a.enumerated().map { i, c in
            (c, i >= 2 && (i >= b.count || Character(c.lowercased()) != b[i]))
        }
        var out: [[(Character, Bool)]] = [Array(flagged.prefix(6))]
        var rest = Array(flagged.dropFirst(6))
        while !rest.isEmpty { out.append(Array(rest.prefix(4))); rest = Array(rest.dropFirst(4)) }
        return out
    }
}
