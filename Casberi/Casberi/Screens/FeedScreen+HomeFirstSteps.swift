import SwiftUI

/// **A NEW ACCOUNT'S THREE STEPS: ADD, MAKE PRIVATE, EARN (owner,
/// 2026-12-22: "journey we would want is for them to add money, then make it
/// private"; "we could still have it as 3 steps so it's like a loop").** An
/// empty Home said the account was not backed up, that no money had moved and
/// that there were risks, and nothing about how money gets in. Now it says one
/// thing at a time, each under a centred header as Settings' thread has them:
/// where to send money, then the ask to make it private that Home already
/// made, then that private money can earn.
///
/// Nothing here is a new flow (owner: "we shouldn't be hand rolling or
/// creating new"): Buy and Earn raise Move's own pages, Make private is
/// `homeAskPrivateRow` as it was. Linking an account is not a step: linked
/// money is only read, so it starts nothing (owner, same day).
@MainActor @Observable
final class HomeFirstSteps {
    static let shared = HomeFirstSteps()
    private static let addKey = "home.firstSteps.add.done"
    private static let earnKey = "home.firstSteps.earn.done"

    /// Put away, or money has been here: the Add step never returns.
    var addDone = UserDefaults.standard.bool(forKey: addKey) {
        didSet { UserDefaults.standard.set(addDone, forKey: Self.addKey) }
    }
    /// Answered or put away: said once.
    var earnDone = UserDefaults.standard.bool(forKey: earnKey) {
        didSet { UserDefaults.standard.set(earnDone, forKey: Self.earnKey) }
    }
    /// The address was just copied: the word says so for a moment.
    var copied = false
}

extension FeedScreen {
    /// A step's name, centred over its bubble as a chat's date is.
    func homeStepHeader(_ word: String) -> some View {
        Text(verbatim: word).dsText(.label15).foregroundStyle(DS.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.bottom, DS.Space.s1)
            .accessibilityAddTraits(.isHeader)
    }

    /// Where the address is good: money sent on any other network is lost.
    static var homeAddNetworks: String {
        YourAccountOp.networks.map(\.name).sorted().formatted(.list(type: .and))
    }

    /// The account made here that has never held money, once its first read
    /// is in: a read still out says nothing, so nobody with money is asked.
    func homeAddStepStands(_ visible: [Thing]) -> Bool {
        #if DEBUG
        // `-homeAddStep YES`: the step, whatever the account holds.
        if UserDefaults.standard.bool(forKey: "homeAddStep") { return YourAccountDemo.shownAddress != nil }
        #endif
        if UserDefaults.standard.bool(forKey: "homeAddStepWhy") {
            let y = YourAccountDemo.shownAddress
            NSLog("homeAddStep: done=%d demo=%d bare=%d reading=%d yours=%d made=%d pub=%.0f priv=%.0f rows=%d",
                  HomeFirstSteps.shared.addDone ? 1 : 0, DemoMode.isActive ? 1 : 0, homeBare ? 1 : 0,
                  homeReadingHead ? 1 : 0, y == nil ? 0 : 1, y.map { YourAccountFirstOpen.madeHere($0) ? 1 : 0 } ?? -1,
                  homeSides.publicUSD, homeSides.privateUSD, activityMoneyRows(visible).count)
        }
        guard !HomeFirstSteps.shared.addDone, !DemoMode.isActive, !homeBare, !homeReadingHead,
              let yours = YourAccountDemo.shownAddress, YourAccountFirstOpen.madeHere(yours) else { return false }
        let sides = homeSides
        return sides.publicUSD + sides.privateUSD < 1 && activityMoneyRows(visible).isEmpty
    }

    @ViewBuilder
    func homeAddStepRow(_ visible: [Thing]) -> some View {
        if homeAddStepStands(visible), let yours = YourAccountDemo.shownAddress {
            let steps = HomeFirstSteps.shared
            VStack(spacing: HomeThread.close) {
                homeStepHeader(String(localized: "Add"))
                HomeAskThread(later: { steps.addDone = true }) {
                    HStack(alignment: .bottom, spacing: HomeThread.faceGap) {
                        CasberiSeal(size: DS.Mark.row).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: DS.Space.s2) {
                            Text("Add money to your public account")
                                .lineSpacing(DSThreadBubble.leading)
                                .dsText(.body20).foregroundStyle(DS.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                DSPasteboard.copy(yours)
                                DSHaptic.tap()
                                withAnimation(DS.Motion.standard) { steps.copied = true }
                                Task { @MainActor in
                                    try? await Task.sleep(for: .seconds(2))
                                    withAnimation(DS.Motion.standard) { steps.copied = false }
                                }
                            } label: {
                                HStack(spacing: DS.Space.s3) {
                                    Text(verbatim: AddressTail.short(yours)).dsText(.mono20)
                                        .foregroundStyle(DS.textPrimary)
                                    Text(steps.copied ? "Copied" : "Copy").dsText(.heading20)
                                        .foregroundStyle(steps.copied ? DS.confirmInk : DS.textPrimary)
                                }
                                // Past its words, so a finger finds it and
                                // the bubble keeps its height.
                                .contentShape(Rectangle().inset(by: -DS.Space.s2))
                            }
                            // A word in a row, so it wears the row's press.
                            .buttonStyle(RowPress())
                            .accessibilityLabel(Text("Copy your account's address"))
                            Text("On \(Self.homeAddNetworks)")
                                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .dsSaid()
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, HomeThread.lead)
                } reply: {
                    DSAskButton(word: String(localized: "Buy with a card")) { MoveMenu.pick(.buy, chrome) }
                }
            }
            .listRowInsets(.init(top: 0, leading: HomeThread.edge,
                                 bottom: HomeThread.gap, trailing: HomeThread.edge))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
    }

}
