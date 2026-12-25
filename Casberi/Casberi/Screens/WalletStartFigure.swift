import SwiftUI

/// **AN EMPTY HOME LEADS WITH YOUR ACCOUNT (amending
/// "Start with any address").** Nobody is shown the demo any more, so this
/// is the first screen every new person sees, and it led with following
/// someone else's wallet. Casberi is a wallet: the lead is yours. With no
/// account, making one; with one and nothing in it, putting money in. Either
/// is one row into Move, where both are done. Watching an address is still
/// here, second, in the one field that watches.
///
/// No sentence under the statement: the row says the act and the field says
/// what it takes. The dotted line is the balance's, waiting.
struct WalletStartFigure: View {
    @Environment(ShellChrome.self) private var chrome
    /// Your account exists and holds nothing yet.
    var made = false
    /// Your account was made for you and its setup walk has not been taken:
    /// still the start, and the row opens the walk.
    var walk = false
    /// The phone's first run: the statement and its one row,
    /// at their own height. No field to follow someone else, no Peek and no
    /// dotted line (user, of all of it on one card: "that looks terrible").
    var bare = false

    var body: some View {
        if bare {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // An account made at first open exists before its walk is
                // taken: the card says so, as the first page did, and never
                // offers to create what is already there.
                Text(walk ? "Your account is ready" : "Set up your wallet")
                    .dsText(.heading24)
                    .foregroundStyle(DS.textPrimary)
                // A verb, so a reply on your side; the reply gives the tick.
                DSReplyActs(acts: [.init(walk ? String(localized: "Add money") : String(localized: "Create account"), id: "start") {
                    if walk { chrome.moveWalk = true }
                    chrome.moveTray = true
                }], largest: 1)
            }
            .padding(.vertical, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        } else {
            full
        }
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // "Set up your wallet" (user: "for make your account
            // it should say set up your wallet … and then create account
            // below it").
            Text(made ? "Your account is ready" : "Set up your wallet")
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
            // A verb, so a reply on your side; the reply gives the tick.
            DSReplyActs(acts: [.init(made ? String(localized: "Add money") : String(localized: "Create account"), id: "start") {
                if walk { chrome.moveWalk = true }
                // **ADD MONEY IS RECEIVE (spec 2026-12-10 item 35):** Move's
                // menu has no Receive (it is the button's hold), so at $0 it
                // offered every verb but the one that adds money.
                if made, !walk {
                    chrome.moveAsk = MoveMenu.Verb.receive.rawValue
                    chrome.moveTall = true
                }
                chrome.moveTray = true
            }], largest: 1)
            WalletWatchField(onWatched: {}, showsPeekChip: true, showsConnect: false,
                             onConnectFound: { _ in })
                .padding(.top, DS.Space.s2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .bottom) {
            StartLine()
                .stroke(DS.brandInk.opacity(0.35),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 7]))
                .frame(height: 100)
                .accessibilityHidden(true)
        }
    }
}

/// The skeleton's curve (`DSSkeleton.Figure.line`), flattened into the box's
/// foot so the field above stands clear of it.
private struct StartLine: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x / 300 * r.width, y: r.minY + y / 100 * r.height)
        }
        var path = Path()
        path.move(to: p(0, 78))
        path.addCurve(to: p(95, 64), control1: p(40, 72), control2: p(60, 58))
        path.addCurve(to: p(185, 46), control1: p(130, 70), control2: p(150, 40))
        path.addCurve(to: p(300, 22), control1: p(220, 52), control2: p(245, 18))
        return path
    }
}
