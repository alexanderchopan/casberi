import SwiftUI

/// What Home's + can add, in the order the tray lists them: what people add
/// most first, Tacit (the rarest) last (owner, 2026-12-20).
enum HomeAddItem: String, CaseIterable, Identifiable {
    case follow, link, subscription, watch, goal, roundUps, tacit
    var id: String { rawValue }

    /// **NOUNS FIRST, THE VERB LAST (owner, 2026-12-20: "focus on the nouns,
    /// not the verbs … like Make private").** What you answer with.
    var noun: String {
        switch self {
        case .tacit: String(localized: "Tacit account")
        case .follow: String(localized: "Wallet")
        case .watch: String(localized: "Watchlist token")
        case .subscription: String(localized: "Subscription")
        case .goal: String(localized: "Savings goal")
        case .roundUps: String(localized: "Round-ups")
        case .link: String(localized: "Account")
        }
    }

    /// What Casberi asks once the noun is answered, for those that stay in the thread.
    var ask: String {
        switch self {
        case .follow: String(localized: "Whose wallet?")
        case .watch: String(localized: "Which token?")
        case .subscription: String(localized: "What do you pay for?")
        default: ""
        }
    }

    /// **WHAT IT GIVES YOU, ONE SMALL LINE (owner, 2026-12-20: "say something
    /// about earn on aave in privacy pools").** The follow-up question that
    /// used to say it is gone, so the row does. A goal already set is changed,
    /// never added twice.
    func line(goalSet: Bool) -> String {
        switch self {
        case .follow: String(localized: "Follow any address")
        case .link: String(localized: "An app or a bank")
        case .subscription: String(localized: "Track what renews")
        case .watch: String(localized: "Follow a price")
        case .goal: goalSet ? String(localized: "Change your goal") : String(localized: "A target for your private balance")
        case .roundUps: String(localized: "Earn on Aave in Privacy Pools")
        case .tacit: String(localized: "Read your private balance")
        }
    }
}

/// The +'s tray, as a chat like Make private's: Casberi asks, your answer is a
/// noun, and what comes next stands in the thread (owner, 2026-12-20: "make
/// add work like make private"). A savings goal is asked here, in the same
/// thread, with its amount typed under your answer and Save as the reply; the
/// other nouns open their page, as before ("it should just bring me to the
/// link account page"). Tacit until yours is added; the savings goal and
/// Round-ups are the account's, so only once you have one.
struct HomeAddTray: View {
    let items: [HomeAddItem]
    /// What your account holds, for the Watchlist step.
    var held: [WatchTokenSheet.Held] = []
    let pick: (HomeAddItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    /// The noun answered in this thread; only the goal stays here.
    @State private var chosen: HomeAddItem?
    @State private var typed = ""
    @State private var dated = false
    @State private var by: Date = Calendar.current.date(byAdding: .month, value: 3, to: .now) ?? .now
    @State private var step = 1
    @FocusState private var focused: Bool

    /// The nouns whose search stands in the thread under your answer.
    private var inThread: Bool { chosen == .watch || chosen == .follow || chosen == .subscription }

    private var dollars: Double? { SavingsGoal.dollars(typed: typed) }
    private var goalSet: Bool { SavingsGoalStore.shared.goal != nil }

    var body: some View {
        // **FULL HEIGHT (owner, 2026-12-20; prd §657):** a sheet with a field
        // that is shorter than the screen is pushed up by the keyboard, and
        // Home is laid out again on every frame of it.
        DSTray(title: String(localized: "Add"), height: 640, detents: [.large], scrollsItself: inThread) {
            if let inline = chosen, inThread {
                VStack(alignment: .leading, spacing: DSBubble.gap) {
                    VStack(alignment: .leading, spacing: DSBubble.gap) {
                        told(String(localized: "What do you want to add?"))
                        answer(inline)
                        told(inline.ask)
                    }
                    .padding(.bottom, DS.Space.s2)
                    switch inline {
                    case .watch: WatchTokenSheet(held: held).inThread()
                    case .follow: WalletFollowSheet().inThread()
                    default: SubscriptionAddTray().inThread()
                    }
                }
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: DSBubble.gap) {
                    told(String(localized: "What do you want to add?"))
                    if chosen == .goal {
                        goalThread
                    } else if chosen == .roundUps {
                        roundUpsThread
                    } else {
                        list
                    }
                }
                .padding(.bottom, DS.Space.trayFoot)
            }
            .scrollDismissesKeyboard(.interactively)
            }
        }
        .animation(reduceMotion ? nil : DS.Motion.standard, value: chosen)
        .animation(reduceMotion ? nil : DS.Motion.standard, value: dated)
    }

    // MARK: - The list

    /// One card of rows, as Send's tokens are.
    private var list: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                Button {
                    DSHaptic.selection()
                    if item == .goal {
                        let goal = SavingsGoalStore.shared.goal
                        typed = goal.map { $0.dollars == $0.dollars.rounded() ? String(Int($0.dollars)) : String(format: "%.2f", $0.dollars) } ?? ""
                        dated = goal?.by != nil
                        if let day = goal?.by { by = day }
                        chosen = .goal
                        focused = true
                    } else if item == .watch || item == .follow || item == .subscription {
                        chosen = item
                    } else if item == .roundUps {
                        step = RoundUps.setting.step == 5 ? 5 : 1
                        chosen = .roundUps
                    } else {
                        pick(item)
                    }
                } label: {
                    HStack(spacing: DS.Space.s3) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.noun).dsText(.heading20).foregroundStyle(DS.textPrimary)
                            Text(verbatim: item.line(goalSet: goalSet))
                                .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        // It opens a page: a chevron says so, grey (owner: no glyphs).
                        Image(systemName: "chevron.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                    }
                    .padding(.horizontal, DSThreadBubble.padH)
                    .padding(.vertical, DS.Space.s2)
                    .frame(minHeight: 72)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
        .padding(.vertical, DS.Space.s1)
        .background(DSBubble.news, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
    }

    // MARK: - The goal, in the thread

    @ViewBuilder private var goalThread: some View {
        // Your answer, on your side; a tap on it brings the list back.
        Button {
            DSHaptic.selection()
            focused = false
            chosen = nil
        } label: {
            Text(verbatim: HomeAddItem.goal.noun)
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.quiet, in: DSBubble.reply(DSThreadBubble.radius))
        }
        .buttonStyle(RowPress())
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHint(Text("Choose something else"))
        told(goalSet ? String(localized: "What should it be now?") : String(localized: "How much do you want to save?"))
            .padding(.top, DS.Space.s2)
        VStack(spacing: 0) {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: "$").dsText(.heading24).foregroundStyle(typed.isEmpty ? DS.textSecondary : DS.textPrimary)
                TextField(String(localized: "0"), text: $typed)
                    .keyboardType(.decimalPad)
                    .dsText(.heading24).monospacedDigit()
                    .foregroundStyle(DS.textPrimary)
                    .tint(DS.pickInk)
                    .focused($focused)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            DSToggleRow(title: Text("By a date"), isOn: $dated.animation(DS.Motion.standard))
                .padding(.horizontal, DSThreadBubble.padH)
                .frame(minHeight: 52)
            if dated {
                HStack(spacing: DS.Space.s2) {
                    Text("Date").dsText(.body20).foregroundStyle(DS.textSecondary)
                    Spacer(minLength: DS.Space.s2)
                    DatePicker("", selection: $by, in: Date.now..., displayedComponents: .date)
                        .labelsHidden().tint(DS.pickInk)
                }
                .padding(.horizontal, DSThreadBubble.padH)
                .frame(minHeight: 52)
                .transition(.opacity)
                if let dollars, let weekly = SavingsGoalTray.weekly(goal: dollars, saved: SavingsGoal.savedNow(), by: by, now: .now) {
                    Text(verbatim: weekly).dsText(.subhead15).foregroundStyle(DS.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DSThreadBubble.padH)
                        .padding(.bottom, DS.Space.s2)
                }
            }
        }
        .padding(.vertical, DS.Space.s1)
        .background(DSBubble.news, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
        // The reply: Save, with the sum it saves.
        Button {
            guard let dollars else { return }
            withAnimation(DS.Motion.standard) {
                SavingsGoalStore.shared.set(.init(dollars: dollars, by: dated ? by : nil))
            }
            DSHaptic.success()
            dismiss()
        } label: {
            MoveSentence.actCard(dollars.map { String(localized: "Save \(WalletValue.money($0))") } ?? String(localized: "Save"),
                                 on: dollars != nil)
        }
        .buttonStyle(PressSpring())
        .disabled(dollars == nil)
        if goalSet {
            DSDoorRow(icon: "trash", label: "Remove goal", role: .destructive) {
                withAnimation(DS.Motion.standard) { SavingsGoalStore.shared.set(nil) }
                dismiss()
            }
        }
    }

    // MARK: - Round-ups, in the thread

    /// Your answer, the question with what it earns, the step as two rows and
    /// the reply. On, it says so and the reply keeps or changes the step.
    @ViewBuilder private var roundUpsThread: some View {
        let on = RoundUps.setting.on
        Button {
            DSHaptic.selection()
            chosen = nil
        } label: {
            Text(verbatim: HomeAddItem.roundUps.noun)
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.quiet, in: DSBubble.reply(DSThreadBubble.radius))
        }
        .buttonStyle(RowPress())
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHint(Text("Choose something else"))
        told(on ? String(localized: "Round-ups are on. Change the amount?")
                : String(localized: "Round up each payment and earn on Aave in Privacy Pools?"))
            .padding(.top, DS.Space.s2)
        VStack(spacing: 0) {
            ForEach([1, 5], id: \.self) { value in
                Button {
                    DSHaptic.selection()
                    step = value
                } label: {
                    HStack {
                        Text(verbatim: String(localized: "Next $\(value)")).dsText(.heading20).foregroundStyle(DS.textPrimary)
                        Spacer(minLength: 0)
                        if step == value {
                            Image(systemName: "checkmark").dsGlyph(.body).foregroundStyle(DS.pickInk)
                        }
                    }
                    .padding(.horizontal, DSThreadBubble.padH)
                    .frame(minHeight: 60)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
        .padding(.vertical, DS.Space.s1)
        .background(DSBubble.news, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
        Button {
            var setting = RoundUps.setting.simple
            setting.on = true
            setting.step = step
            RoundUps.setting = setting
            DSHaptic.success()
            dismiss()
        } label: {
            MoveSentence.actCard(on ? String(localized: "Save") : String(localized: "Turn on"), on: true)
        }
        .buttonStyle(PressSpring())
        if on {
            DSDoorRow(icon: "xmark", label: "Turn off", role: .destructive) {
                var setting = RoundUps.setting
                setting.on = false
                RoundUps.setting = setting
                dismiss()
            }
        }
    }

    /// Your answer on your side; a tap brings the list back.
    private func answer(_ item: HomeAddItem) -> some View {
        Button {
            DSHaptic.selection()
            chosen = nil
        } label: {
            Text(verbatim: item.noun)
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.quiet, in: DSBubble.reply(DSThreadBubble.radius))
        }
        .buttonStyle(RowPress())
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHint(Text("Choose something else"))
    }

    private func told(_ words: String) -> some View {
        Text(verbatim: words)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.told(DSThreadBubble.radius))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
