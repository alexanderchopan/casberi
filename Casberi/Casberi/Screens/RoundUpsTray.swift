import SwiftUI

/// Round-ups' own page: the switch, $1 or $5, and where the change goes. Raised
/// from your account (`MoveSecurity`). The + asks it as two replies
/// (`HomeAddChat`, 2026-12-22).
struct RoundUpsTray: View {
    let account: String?
    @Binding var roundUps: RoundUps.Setting

    /// Aave's USDC rate on Base; read as this opens, nil until then or unread.
    @State private var baseRate: Double?

    var body: some View {
        // **THE SWITCH, THEN THE SUM, THEN ONE LINE (prd §1803, user: "no
        // pill buttons; amounts as the large rows Move uses for sums; on/off
        // before the amount; far less text").**
        DSTray(title: String(localized: "Round-ups"), height: 620, detents: [.height(620), .large]) {
            fields.padding(.vertical, DS.Space.s4)
        }
        .task {
            if baseRate == nil {
                baseRate = await MoneyPlate.baseUSDCRate(demo: DemoMode.isActive || account.map(YourAccountDemo.isDemo) ?? false)
            }
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Under the tray's own name the switch says only what rounds up:
            // the whole sentence broke over two lines beside the switch
            // (2026-12-23). VoiceOver still hears it whole.
            DSToggleRow(title: Text("Every buy, send and swap"),
                        isOn: Binding(get: { roundUps.on }, set: { on in save { $0 = $0.simple; $0.on = on } }))
                .accessibilityLabel(Text("Round up every buy, send and swap"))
                .walletRowPitch()
            if roundUps.on {
                // $1 or $5 (prd §1741): the walk's pick, changed here after.
                MoveSecurity.RoundUpStepPick(setting: Binding(get: { roundUps },
                                                 set: { picked in save { $0 = picked } }))
                    .padding(.top, DS.Space.s2)
                    .transition(.opacity)
            }
            // Off with money in it: where it is, and the way out.
            if !roundUps.on, DustSweep.isPositive(RoundUpsPot.shownPot) {
                Text("\(BalancePrivacy.shared.value(RoundUpsPot.figure(RoundUpsPot.shownPot))) is still in Aave on Base. Withdraw it in Earn.")
                    .dsText(.body20).foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DS.Space.s4)
            }
            // What the change earns and when it turns private, each rate
            // read live (`MoneyPlate.roundUps`).
            Text(verbatim: MoneyPlate.roundUps(
                baseRate: baseRate,
                privateRate: DemoMode.isActive ? 0.0379 : PrivateMoneyStore.shared.yieldRate(symbol: "USDC"),
                privateFee: DemoMode.isActive ? "20" : PrivateMoneyStore.shared.yieldFeePercent(symbol: "USDC")))
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DS.Space.s4)
            Spacer(minLength: 0)
        }
    }

    private func save(_ change: (inout RoundUps.Setting) -> Void) {
        withAnimation(DS.Motion.standard) { change(&roundUps) }
        let was = RoundUps.setting.on
        RoundUps.setting = roundUps
        // Off, what is set aside reads as lent, so Withdraw offers it.
        if was != roundUps.on, let account, !YourAccountDemo.isDemo(account) {
            Task { await LendMove.holdings.read(account: account) }
        }
    }
}
