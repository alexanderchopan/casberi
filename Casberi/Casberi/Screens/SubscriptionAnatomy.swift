import SwiftUI

/// **ONE ANATOMY FOR WHAT YOU PAY FOR AND WHAT YOU FOLLOW.** The Wallet lists
/// what charges you, Media and Work what you follow:
/// one row and one sheet, composed by each.
///
/// The sheet, top to bottom:
///   1. the face and the name (`heading24`);
///   2. ONE statement — the Wallet's price and its cadence word, a follow's
///      how often it posts — with a note under it when something changed;
///   3. the facts, in one order;
///   4. the doors: this service's other pages first (`ServiceLinks`), then
///      the way out, which reads "<Verb> on <host>";
///   5. whatever only one room has (a follow's recent rows).

/// One fact line: a label, and its value at the trailing edge.
struct SubscriptionFact: Identifiable {
    let label: String
    let value: String
    var id: String { label }

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }
}

/// One door under the facts, drawn as a `DSDoorRow`.
struct SubscriptionDoor: Identifiable {
    let id: String
    let icon: String
    let title: String
    var role: ButtonRole? = nil
    let act: () -> Void
}

/// The sheet's one statement: a figure, the word that follows it on its
/// baseline, and a note under both in the attention ink.
struct SubscriptionStatement {
    let figure: String
    var word: String? = nil
    var note: Text? = nil
}

/// The page both sheets compose. The caller owns the scroll and the sheet's
/// ground, so "no such subscription any more" still draws a solid sheet.
struct SubscriptionPage<Tail: View>: View {
    let name: String
    /// Its own picture, where it has one (a followed feed's mark).
    var face: String? = nil
    let statement: SubscriptionStatement?
    let facts: [SubscriptionFact]
    let doors: [SubscriptionDoor]
    @ViewBuilder var tail: Tail
    var body: some View {
        // The held token's sheet, for a thing you pay for: its mark and name
        // on one line from the left, what it costs, the facts, then what you
        // can do as your replies. The centred art, its shadow and the door
        // rows went, so every sheet about one thing reads the same way.
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: DS.Space.s3) {
                    SubscriptionFace(name: name, size: DS.Face.shelf, url: face)
                        .accessibilityHidden(true)
                    Text(verbatim: name)
                        .dsText(.heading24).foregroundStyle(DS.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                if let statement {
                    Text(verbatim: statement.figure)
                        .dsText(.price64).monospacedDigit().foregroundStyle(DS.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.top, DS.Space.s3)
                    if let word = statement.word {
                        Text(verbatim: word).dsText(.body20).foregroundStyle(DS.textSecondary)
                    }
                    if let note = statement.note {
                        note.dsText(.body20).fontWeight(.medium).foregroundStyle(DS.attentionInk)
                    }
                }
                if !facts.isEmpty {
                    DSSpecTable {
                        ForEach(facts) { fact in
                            DSSpecRow(label: Text(verbatim: fact.label), value: Text(verbatim: fact.value))
                        }
                    }
                    .padding(.top, DS.Space.s6)
                }
            }
            .padding(.horizontal, DSRoomChassis.leadInset)
            if !doors.isEmpty {
                // The likeliest last and largest; the way out of tracking is
                // the quiet one, furthest from the thumb.
                DSReplyActs(acts: doors.reversed().map { door in
                    .init(door.title, id: door.id, quiet: door.role == .destructive) { door.act() }
                }, largest: 1)
                    .padding(.horizontal, DSRoomChassis.inset)
                    .padding(.top, DS.Space.s6)
            }
            tail
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, DS.Space.s8)
        .padding(.bottom, DS.Space.s6)
    }
}

extension SubscriptionPage where Tail == EmptyView {
    init(name: String, face: String? = nil, statement: SubscriptionStatement?, facts: [SubscriptionFact],
         doors: [SubscriptionDoor]) {
        self.init(name: name, face: face, statement: statement, facts: facts, doors: doors) {
            EmptyView()
        }
    }
}

/// One row in either list: its face, its name, one line, and a figure at the
/// trailing edge where the room has one (the Wallet's cost a month).
struct SubscriptionRow<Figure: View>: View {
    let name: String
    let line: Text?
    /// Its own picture, where it has one (a followed feed's mark).
    var face: String? = nil
    @ViewBuilder var figure: Figure

    var body: some View {
        DSFeedRow(name: name, line: line) {
            SubscriptionFace(name: name, url: face)
        } trailing: {
            figure
        }
    }
}

/// The words the two sheets share.
enum SubscriptionWords {
    /// The verb that starts one: Casberi tracks what you pay for;
    /// it never subscribes you to anything, so the verb is never "Add" or
    /// "Subscribe". It pairs with Stop tracking.
    static var track: String { String(localized: "Track a subscription") }

    /// A plan held for nothing says so: "Free", never "$0.00",
    /// and never masked, because no balance is behind it.
    static var free: String { String(localized: "Free") }

    /// A host as a door names it: no scheme, no path, no leading `www.`.
    static func host(_ raw: String) -> String {
        var host = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let scheme = host.range(of: "://") { host = String(host[scheme.upperBound...]) }
        if let slash = host.firstIndex(of: "/") { host = String(host[..<slash]) }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// The glyph of a door that leaves the app, in both rooms.
    static let wayOutGlyph = "arrow.up.right"
    /// The glyph of a door into a connected app's feed.
    static let appGlyph = "arrow.right"
    /// The Subscriptions tiles' glyph (`WalletSection.subscriptions`), for a
    /// door to a paid plan.
    static let planGlyph = "arrow.triangle.2.circlepath"
}

/// Both Subscriptions sheets open at their page's own height (the
/// fit, as a thing's sheet does), so the last door never sits under the
/// sheet's edge at the half detent. It follows the page while the person has
/// not moved the sheet, never overrides a drag to full height, and ignores a
/// change under 8pt. Applied to the sheet's `ScrollView`, solid ground included.
struct SubscriptionSheetFit: ViewModifier {
    @State private var detent: PresentationDetent = .medium
    @State private var fitted: CGFloat?
    /// The page's ground, handed up by `SubscriptionPage`.
    @State private var ground: Color?

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                geo.contentSize.height + geo.contentInsets.top + geo.contentInsets.bottom
            } action: { _, height in
                fit(height)
            }
            .onPreferenceChange(ArtGroundPreference.self) { ground = $0 }
            .artGround($ground, resetOn: 0)
            .dsInk()
            .dsReadSheet(detent: $detent, fit: fitted)
    }

    private func fit(_ height: CGFloat) {
        guard height > 0 else { return }
        let fit = height.rounded(.up)
        if let old = fitted, abs(old - fit) < 8 { return }
        let stillFitted = fitted.map { detent == .height($0) } ?? true
        fitted = fit
        if stillFitted { detent = .height(fit) }
    }
}

extension View {
    /// A Subscriptions sheet: solid, and as tall as its page.
    func subscriptionSheet() -> some View { modifier(SubscriptionSheetFit()) }
}
