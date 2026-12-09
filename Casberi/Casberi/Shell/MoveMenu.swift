import SwiftUI

/// **MOVE'S MENU RISES FROM ITS BUTTON (prd §1852, user: "it's a lot of
/// verbs"; "have them on the right and above the fab").** On the phone the
/// Move button no longer raises a sheet to ask what you want: Home dims and
/// five verbs stand in a stack over the button, at the thumb, the button
/// itself the way out. A verb picked raises Move's sheet on that verb; its
/// back returns here.
///
/// **FOUR VERBS, AND RECEIVE IS THE HOLD (2026-12-08, amending prd §1852's
/// five).** Buy holds gift cards (Spend was the same act, buying), Swap holds
/// Sweep, and Lend reads Earn; each of the two picks its kind on its own
/// page. Receive has nothing to fill in, so a hold on the button raises its
/// page and the menu is the four verbs that ask you something.
enum MoveMenu {
    enum Verb: String, CaseIterable {
        case buy, earn, receive, send, swap

        var label: String {
            switch self {
            case .buy: String(localized: "Buy")
            case .earn: String(localized: "Earn")
            case .receive: String(localized: "Receive")
            case .send: String(localized: "Send")
            case .swap: String(localized: "Swap")
            }
        }
    }

    /// The verbs offered, A–Z in the reader's language (§1547's order).
    static var offered: [Verb] {
        // Receive is the button's hold (2026-12-08), never a row here.
        Verb.allCases.filter { $0 != .receive && ($0 != .earn || AaveLend.on) }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    /// The menu stands over the page only on the phone, and only once an
    /// account of yours exists: before that the button raises the walk that
    /// makes one, as it did.
    @MainActor static var rises: Bool { PhoneHome.isOn && YourAccountDemo.shownAddress != nil }

    @MainActor static func pick(_ verb: Verb, _ chrome: ShellChrome) {
        DSHaptic.selection()
        chrome.moveAsk = verb.rawValue
        // A verb's page is whole (prd §1869): the sheet rises to its full
        // height at once, never short and then tall once the page mounts.
        chrome.moveTall = true
        withAnimation(DS.Motion.standard) { chrome.moveMenu = false }
        chrome.moveTray = true
    }

    /// One target width for every verb: the widest word's, with air.
    static let rowWidth: CGFloat = 200
    /// One row's height, the verbs' and the ground's under them.
    static let rowHeight: CGFloat = 56

    @MainActor static func close(_ chrome: ShellChrome) {
        withAnimation(DS.Motion.standard) { chrome.moveMenu = false }
    }
}

/// **THE MENU'S OWN VIEWS READ ITS FLAG (prd §2007; user, 2026-11-27: "when
/// i press move sometimes there is a delay before the verbs show or a
/// jitter").** `RootShell` read `chrome.moveMenu` in its own body, so every
/// press of Move re-evaluated the root of the app, the feed under it
/// included, in the frame the verbs were meant to rise in. These two read
/// it instead: a press now invalidates the dim and the verbs, nothing else.
struct MoveMenuDimLayer: View {
    @Environment(ShellChrome.self) private var chrome
    var body: some View { if chrome.moveMenu { MoveMenuDim() } }
}

struct MoveMenuVerbsLayer: View {
    @Environment(ShellChrome.self) private var chrome
    var body: some View { if chrome.moveMenu { MoveMenuVerbs() } }
}

/// The page under the menu, dimmed: a tap on it puts the menu away, and so
/// does a pull down, as it would a sheet (the nightly's sheet sweep pulled
/// and the menu stood; nothing scrolls under the dim, so the drag is free).
///
/// **THE WORDS STAND ON THE PAGE'S OWN COLOUR (prd §2071, user, 2026-12-05:
/// "one thing i think that bothers me is seeing the move words over the
/// blurry background", "it sometimes look like an error").** The dim was one
/// 88% wash, so a ghost of the page showed through every verb and read as
/// something half drawn. It is a fade now: the head of the page stays, a
/// step back, and the ground is whole by the time it reaches the words.
/// The whole ground is measured from the foot (the verbs' rows and the
/// band), never as a share of the screen, so a short phone's first verb is
/// on it too.
struct MoveMenuDim: View {
    @Environment(ShellChrome.self) private var chrome

    /// How far the page's head steps back. It was 0.3, and Home's balance
    /// and doors still read at near full strength over the verbs (user,
    /// 2026-12-08: "the eye isn't competing"); at this the page is a trace
    /// that says where you are, and the verbs are the only thing to read.
    static let headDim = 0.78
    /// The band under the verbs, and the air over the first of them.
    static let foot: CGFloat = 160
    /// The fade's own length, above the whole ground.
    static let fade: CGFloat = 240

    /// Where the fade starts and where the ground is whole, as shares of a
    /// screen `height` tall holding `rows` verbs.
    static func stops(height: CGFloat, rows: Int) -> (clear: CGFloat, whole: CGFloat) {
        guard height > 0 else { return (0, 0) }
        let whole = max(0, height - foot - CGFloat(rows) * MoveMenu.rowHeight)
        return (max(0, whole - fade) / height, whole / height)
    }

    var body: some View {
        GeometryReader { geo in
            let stops = Self.stops(height: geo.size.height, rows: MoveMenu.offered.count)
            LinearGradient(stops: [
                .init(color: DS.page.opacity(Self.headDim), location: 0),
                .init(color: DS.page.opacity(Self.headDim), location: stops.clear),
                .init(color: DS.page, location: stops.whole),
            ], startPoint: .top, endPoint: .bottom)
        }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { MoveMenu.close(chrome) }
            .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
                if drag.translation.height > 60 { MoveMenu.close(chrome) }
            })
            .accessibilityLabel(Text("Close"))
            .accessibilityAddTraits(.isButton)
            .transition(.opacity)
    }
}

/// The verbs, right-aligned over the Move button.
struct MoveMenuVerbs: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(MoveMenu.offered, id: \.self) { verb in
                Button { MoveMenu.pick(verb, chrome) } label: {
                    // **AN ACT'S RUNG (prd §1912, user, 2026-11-19: "should
                    // the Move menu words be larger? do you think they are
                    // tappable enough?", "they are the same size as our
                    // section titles but not as big as the words in the
                    // sentence"; amends §1889's heading24):** `heading34`,
                    // Add's and the foot's acts' size (§1616), a step under
                    // the sentence. Every row is one width, so "Buy" is
                    // as easy to hit as "Receive".
                    Text(verbatim: verb.label)
                        .dsText(.heading34)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                        .frame(minWidth: MoveMenu.rowWidth, minHeight: MoveMenu.rowHeight, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
        .padding(.trailing, DS.Space.s2)
        .padding(.bottom, DS.Space.s2)
        .transition(.opacity.combined(with: .offset(y: 16)))
    }
}
