import SwiftUI

/// **HOW YOUR ACCOUNTS WORK (prd §1948).** Account's door opens this tray:
/// the intro, then each account on Account's plate fill, closed to its name
/// and Public or Private; a tap opens its Receive, Send (Swap for
/// Railgun) and Earns in place, the chevron turning. Every account starts
/// closed (user: "yes closed"); more than one may be open.
///
/// **THREE SIZES, ONE JOB EACH (prd §2051, user: "different sized fonts and
/// all the text kind of bleeds together"):** 24 says the page, 20 names an
/// account, 17 is everything read. A note is its own voice, a glyph and grey
/// words hung in from the edge, never a bold label run into a smaller line;
/// space divides the parts (`partGap` between them, `noteGap` before a note).
struct AccountsGuideTray: View {
    @State private var open: Set<String> = []
    /// Human Passport's page, from Aztec's foot (prd §1962).
    @State private var passport = false
    /// Tacit's site, from Tacit's foot: where an account is made.
    @State private var tacitSite = false

    /// Between Receive, Send and Earns: twice what parts a paragraph from its
    /// note, so a part reads as one thing.
    private static let partGap: CGFloat = DS.Space.s8
    private static let noteGap: CGFloat = DS.Space.s3

    var body: some View {
        DSTray(title: AccountsGuide.title, height: 720, detents: [.large]) {
            // Its own scroll: DSTray adds none on the phone, and four
            // accounts opened run well past the sheet.
            ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text(verbatim: AccountsGuide.intro)
                        .dsText(.heading24)
                        .foregroundStyle(DS.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: AccountsGuide.lede)
                        .dsText(.body20)
                        .foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The intro stands in the plates' words column, not at their
                // edge (design pass D38), as a page's words do.
                .padding(.horizontal, AccountPlate<EmptyView>.bleed)
                .padding(.bottom, DS.Space.s2)
                ForEach(AccountsGuide.accounts(pools: .current)) { account in
                    plate(account)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DS.Space.s3)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $passport) {
            AztecBrowserView(url: HumanPassport.site, ethereum: true, throughTor: true, above: nil)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $tacitSite) {
            // With a co-signer the page can connect it, and only it.
            if let coSigner = YourAccountFacts.coSigners.first, !DemoMode.isActive {
                AztecBrowserView(url: TacitSite.url, ethereum: true, throughTor: true, onlyCoSigner: coSigner)
                    .presentationDragIndicator(.visible)
            } else {
                DSWebSheet(url: TacitSite.url) { tacitSite = false }
            }
        }
        #if DEBUG
        .onAppear {
            // `-accountsGuide <account id>`: that account open at mount.
            if let id = UserDefaults.standard.string(forKey: "accountsGuide") {
                NSLog("[Casberi] accountsGuide: %@", id)
                open.insert(id)
            }
        }
        #endif
        .task {
            // Privacy Pools' minimum, rates and fee, as Receive reads them.
            if PrivateMove.available, !DemoMode.isActive {
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
            }
        }
    }

    private func plate(_ account: AccountsGuide.Account) -> some View {
        let isOpen = open.contains(account.id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    if isOpen { open.remove(account.id) } else { open.insert(account.id) }
                }
            } label: {
                HStack(alignment: .center, spacing: DS.Space.s3) {
                    // The name and its kind alone (user, 2026-11-23: a one-line
                    // summary left out what made it true, "kind of misleading").
                    // The kind is the line's fact, at the trailing edge where
                    // Account's lines keep theirs (prd §2051).
                    ReceiveMark(image: account.mark)
                    Text(verbatim: account.name)
                        .dsText(.heading20)
                        .foregroundStyle(account.aztec ? DS.aztecInk : DS.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: AccountsGuide.kindWord(account.kind))
                        .dsText(.body20)
                        .foregroundStyle(DS.textSecondary)
                    Image(systemName: "chevron.down")
                        .dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(DS.textSecondary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: DSFeed.headHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityAddTraits(isOpen ? [.isSelected] : [])
            .accessibilityHint(Text(isOpen ? "Closes how it works" : "Opens how it works"))
            if isOpen {
                VStack(alignment: .leading, spacing: Self.partGap) {
                    ForEach(account.parts) { part in
                        partView(part)
                    }
                    // Once, at the bottom of Aztec (prd §1962, user: "just put
                    // human passport once at the bottom").
                    if account.aztec { HumanPassportDoor { passport = true } }
                    if account.id == "tacit" { TacitDoor { tacitSite = true } }
                }
                .padding(.top, DS.Space.s2)
                .padding(.bottom, DS.Space.s6)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, AccountPlate<EmptyView>.bleed)
        .background(SectionPanel.said, in: DSBubble.told())
    }

    private func partView(_ part: AccountsGuide.Part) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: part.title)
                .dsText(.heading20)
                .fontWeight(.bold)
                .foregroundStyle(DS.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, DS.Space.s1)
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                ForEach(part.paragraphs, id: \.self) { words in
                    Text(verbatim: words)
                        .dsText(.body20)
                        .foregroundStyle(DS.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let note = part.noteSentence {
                noteView(note, label: part.namedLabel, says: part.noteLabel)
                    .padding(.top, Self.noteGap)
            }
        }
    }

    /// A note: the glyph says "Good to know", the words are a sentence of
    /// their own in grey, hung in from the part's edge. A label that carries
    /// a fact stands on its own line.
    private func noteView(_ note: String, label: String?, says: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Image(systemName: "info.circle")
                .dsGlyph(.body, weight: .regular)
                .foregroundStyle(DS.brandInk)
                .accessibilityLabel(Text(verbatim: says))
            VStack(alignment: .leading, spacing: 0) {
                if let label {
                    Text(verbatim: label)
                        .dsText(.heading20)
                        .foregroundStyle(DS.textPrimary)
                }
                Text(verbatim: note)
                    .dsText(.body20)
                    .foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Tacit's own site, where an account is made (Casberi only opens one).
enum TacitSite {
    static let url = URL(string: "https://tacit.finance")!
}

/// "Get a Tacit account ›", a row at the foot of Tacit's plate.
private struct TacitDoor: View {
    let act: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text("Get a Tacit account").dsText(.heading20).foregroundStyle(DS.textPrimary)
                Spacer(minLength: DS.Space.s2)
                Image(systemName: "chevron.right").dsGlyph(.caption, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Opens tacit.finance"))
    }
}
