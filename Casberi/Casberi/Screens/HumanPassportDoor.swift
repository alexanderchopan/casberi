import SwiftUI

/// **HUMAN PASSPORT, WHEREVER ITS SCORE IS NAMED (prd §1962, user: "telling a
/// user they need a passport score without giving them the link seems bad").**
/// One link for every door to it, so a move of Passport's site is one change
/// (`live-integrations.sh` asks it nightly).
enum HumanPassport {
    static let site = URL(string: "https://app.passport.xyz")!
}

/// The door: "Human Passport ›" in Aztec's ink, a row under the line that
/// names the score. Never "Raise your score": a score of 20 is rarely quick.
struct HumanPassportDoor: View {
    let act: () -> Void

    var body: some View {
        DSNamedDoor(title: Text(verbatim: "Human Passport"), ink: DS.aztecInk, chevronInk: DS.aztecInk,
                  hint: Text("Opens Human Passport"), act: act)
    }
}
