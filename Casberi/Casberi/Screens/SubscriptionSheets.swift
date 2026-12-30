import SwiftUI
import SwiftData

/// ONE SUBSCRIPTION: what it costs and what changed, the facts,
/// and the door to the provider's own billing page. Casberi cancels nothing
/// and changes no plan (acts-by-seat are declined); a hand-added one can be
/// removed from the list, which is the only write here.
///
/// It composes `SubscriptionPage`, the anatomy `FollowingSheet` composes too,
/// and its first doors are this service's other pages when it has them
/// (`ServiceLinks`): the app's feed, and where you follow it.
struct SubscriptionSheet: View {
    /// Inside a sheet's stack the next step pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
    let id: String
    /// What it costs: the Wallet's sheet says it; Settings' never does,
    /// so it shows when it renews and where it is from.
    var showsMoney = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store
    @Environment(ShellChrome.self) private var chrome
    @State private var confirmingRemove = false
    /// What you added, opened in the Track tray to change (user: "need a way
    /// to edit subscriptions in the thing sheet").
    @State private var editing: Subscriptions.Manual?

    private var item: Subscriptions.Item? {
        SubscriptionsReading.shared.items.first { $0.id == id }
    }

    var body: some View {
        ScrollView {
            if let item {
                content(item)
            }
        }
        // Solid, and as tall as its page (no see-through sheets).
        .subscriptionSheet()
        // The other pages this service has, read once the sheet is up.
        .task(id: id) {
            await ServiceLinks.shared.refresh(modelContext, seats: store.bridges.map(\.name))
        }
        .confirmationDialog(Text("Stop tracking \(item?.name ?? "")?"), isPresented: $confirmingRemove,
                            titleVisibility: .visible) {
            Button("Stop tracking", role: .destructive) {
                if let manualID = item?.manualID { SubscriptionStore.shared.remove(manualID) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
        // Renamed in the editor, the plan is under another id: this page has
        // nothing left to show, so it closes onto the list that holds it.
        .onChange(of: item == nil) { _, gone in if gone { dismiss() } }
        .dsOneSheet(item: $editing, pushes: { _ in inSheetStack }) { manual in
            SubscriptionAddTray(editing: manual)
                // A Catalyst sheet does not inherit the presenter's
                // environment.
                .environment(chrome)
                .environment(store)
                .environment(\.modelContext, modelContext)
        }
    }

    private func money(_ amount: Double, _ code: String, _ mask: String?) -> String {
        mask ?? CardSpendRoom.money(amount, code: code)
    }

    private func content(_ item: Subscriptions.Item) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        return SubscriptionPage(name: item.name,
                                statement: showsMoney ? statement(item, mask: mask) : nil,
                                facts: facts(item, mask: mask),
                                doors: doors(item))
    }

    private func statement(_ item: Subscriptions.Item, mask: String?) -> SubscriptionStatement? {
        guard let amount = item.amount else { return nil }
        if amount == 0 { return SubscriptionStatement(figure: SubscriptionWords.free) }
        return SubscriptionStatement(figure: money(amount, item.currency, mask),
                                     word: cadenceWord(item),
                                     note: item.was.map { Text("Up from \(money($0, item.currency, mask))") })
    }

    /// When · since · so far · who · found in, in that order.
    private func facts(_ item: Subscriptions.Item, mask: String?) -> [SubscriptionFact] {
        var out: [SubscriptionFact] = []
        if let next = item.next {
            out.append(.init(item.cadenceDays == nil ? String(localized: "Next charge") : String(localized: "Renews"),
                             next.formatted(.dateTime.month(.wide).day().year())))
        }
        if showsMoney, let monthly = item.monthly, monthly > 0, item.isYearly {
            out.append(.init(String(localized: "A month"), money(monthly, item.currency, mask)))
        }
        if let since = item.since {
            out.append(.init(String(localized: "Since"), since.formatted(.dateTime.month(.wide).year())))
        }
        if showsMoney, let paid = item.paid {
            out.append(.init(String(localized: "Paid so far"), money(paid, item.currency, mask)))
        }
        if let pays = item.paysWith { out.append(.init(String(localized: "Pays with"), pays)) }
        return out
    }

    /// This service's other pages, then the way out, then the one write.
    /// Each is drawn only while its destination exists.
    private func doors(_ item: Subscriptions.Item) -> [SubscriptionDoor] {
        var out: [SubscriptionDoor] = []
        let link = ServiceLinks.shared.byPlan[item.id]
        if let app = link?.app {
            out.append(.init(id: "app", icon: SubscriptionWords.appGlyph, title: String(localized: "Open \(app)")) {
                dismiss()
                chrome.openApp(app)
            })
        }
        if let site = item.site, let url = URL(string: "https://\(site)") {
            out.append(.init(id: "manage", icon: SubscriptionWords.wayOutGlyph,
                             title: String(localized: "Manage on \(site)")) { openURL(url) })
        }
        if let manualID = item.manualID,
           let manual = SubscriptionStore.shared.entries[manualID] {
            out.append(.init(id: "edit", icon: "pencil", title: String(localized: "Edit")) { editing = manual })
        }
        if item.manualID != nil {
            out.append(.init(id: "stop", icon: "minus.circle", title: String(localized: "Stop tracking"), role: .destructive) {
                confirmingRemove = true
            })
        }
        return out
    }

    private func cadenceWord(_ item: Subscriptions.Item) -> String? {
        guard let days = item.cadenceDays else { return nil }
        if item.isYearly { return String(localized: "a year") }
        if (25...35).contains(days) { return String(localized: "a month") }
        if (6...8).contains(days) { return String(localized: "a week") }
        return String(localized: "every \(days) days")
    }
}

/// TRACK A SUBSCRIPTION (the verb; made one tap,
/// a list you can fill without a card). Day's tray in money:
/// rows over a search field at the bottom.
///   1. FROM YOUR CARDS — charges that look like a plan and are not tracked
///      yet (`SubscriptionsReading.suggestions`). A tap tracks one.
///   2. YOUR APPS — connected apps you can hold a plan with
///      (`SubscriptionPlans.apps`), then POPULAR, the services most people
///      hold one with. Neither needs a card or a connected app.
///   3. Typed, the catalogue's apps and the popular services that match,
///      then the words themselves.
///   4. A pick asks only the price, Free included, and Month or Year; the
///      renewal, what pays it and the website sit under More.
/// Opened from a list, tracking returns to it, the row ticked, so six plans
/// are six taps and six prices; opened on one app (`prefill`, its account
/// page or its first connect), tracking closes. When the same name later
/// shows up as a charge a card names, the two merge by name
/// (`Subscriptions.compose`) and are counted once.
struct SubscriptionAddTray: View {
    /// Opens on this pick's price instead of the list.
    let prefill: Pick?
    /// A subscription you added, opened on its form to change: Save replaces
    /// it, under its new name if you gave one.
    let editing: Subscriptions.Manual?

    init(prefill: Pick? = nil) {
        self.prefill = prefill
        self.editing = nil
        // On the price from the first frame, never the list for one.
        _picked = State(initialValue: prefill)
        _site = State(initialValue: prefill?.site ?? "")
        _price = State(initialValue: prefill?.price.map(Self.typed) ?? "")
        _yearly = State(initialValue: prefill?.yearly ?? false)
        _renews = State(initialValue: Self.firstRenewal(yearly: prefill?.yearly ?? false))
    }

    init(editing manual: Subscriptions.Manual) {
        let pick = Pick(name: manual.name, site: manual.site)
        self.prefill = pick
        self.editing = manual
        _picked = State(initialValue: pick)
        _site = State(initialValue: manual.site ?? "")
        _price = State(initialValue: Self.typed(manual.amount))
        _yearly = State(initialValue: manual.yearly)
        _renews = State(initialValue: manual.anchor)
        _renewsTouched = State(initialValue: true)
        _paysWith = State(initialValue: manual.paysWith)
        _more = State(initialValue: true)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome
    @Environment(BridgeStore.self) private var store

    @State private var query = ""
    @State private var picked: Pick?
    /// Tracked on this visit, so a row ticks before the reading catches up.
    @State private var trackedHere: [String] = []
    @State private var price = ""
    @State private var yearly = false
    @State private var renews = SubscriptionAddTray.firstRenewal(yearly: false)
    @State private var renewsTouched = false
    @State private var paysWith: String? = nil
    @State private var site = ""
    @State private var more = false
    @FocusState private var searchFocused: Bool
    @FocusState private var focus: Field?

    private enum Field { case price, site }

    /// A name to track, and the app's website when the catalogue knows it.
    struct Pick: Equatable {
        var name: String
        var site: String?
        /// What a charge you opened this from cost, in dollars, and how often
        /// it comes: the form starts on them.
        var price: Double? = nil
        var yearly = false
    }

    /// A price as the field holds it: "12", "11.99", never "9.5".
    private static func typed(_ amount: Double) -> String {
        let whole = amount.rounded() == amount
        return amount.formatted(.number.grouping(.never).precision(.fractionLength(whole ? 0 : 2)))
    }

    /// Standing in the Add thread rather than a tray of its own.
    var embedded = false
    /// What was said before it, scrolling with the list.
    private var head: AnyView?
    /// A name chosen: the thread asks its price. And one tracked whole, from a card.
    private var named: ((Pick) -> Void)?
    private var added: ((Subscriptions.Manual) -> Void)?
    /// One you track already, tapped in the thread: Subscriptions.
    private var opensTracked: (() -> Void)?
    func opening(_ act: @escaping () -> Void) -> Self {
        var copy = self
        copy.opensTracked = act
        return copy
    }
    func inThread(_ head: AnyView, pick: @escaping (Pick) -> Void,
                  added: @escaping (Subscriptions.Manual) -> Void) -> Self {
        var copy = self
        copy.embedded = true
        copy.head = head
        copy.named = pick
        copy.added = added
        return copy
    }

    var body: some View {
        Group {
            if embedded, let picked {
                HomeAddPage(head: head, act: (String(localized: "Track \(picked.name)"), amount != nil, { act(picked) })) {
                    form(picked)
                }
            } else if embedded { list } else {
                DSTray(title: editing == nil ? SubscriptionWords.track : String(localized: "Edit"),
                       height: 640, detents: [.large], scrollsItself: true) {
                    if let picked {
                        ScrollView { form(picked).padding(.bottom, DS.Space.s6) }
                            .scrollDismissesKeyboard(.interactively)
                    } else {
                        // The rows and the field bring their own margin.
                        list.padding(.horizontal, -DS.Space.s4)
                    }
                }
            }
        }
        .task {
            // A price already there leaves the keyboard down, Track in view.
            if prefill != nil, picked != nil, editing == nil, price.isEmpty { focus = .price }
            await SubscriptionsReading.shared.refresh(modelContext)
        }
    }

    /// Every name tracked: what the Wallet reads, what was added by hand, and
    /// what this visit tracked.
    private var tracked: [String] {
        SubscriptionsReading.shared.items.map(\.name) + SubscriptionStore.shared.all.map(\.name) + trackedHere
    }

    /// Connected apps you can hold a plan with, not tracked yet, A–Z.
    private var yourApps: [String] {
        let tracked = tracked
        return Set(store.bridges.filter { $0.status != .paused }.map(\.name))
            .filter { SubscriptionPlans.sells($0) && !SubscriptionPlans.isTracked($0, among: tracked) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: - 1 · 2 The list

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var list: some View {
        let typed = trimmedQuery
        let tracked = tracked
        let suggestions = Self.matching(SubscriptionsReading.shared.suggestions, query: typed)
            .filter { !SubscriptionPlans.isTracked($0.name, among: trackedHere) }
        let mine = typed.isEmpty ? yourApps : []
        // A name already offered above is not offered twice.
        let above = suggestions.map(\.name) + mine
        let apps = Self.apps(matching: typed).filter { !SubscriptionPlans.isTracked($0.name, among: above) }
        // **YOURS STAND UNDER THE QUESTION (owner, 2026-12-22):** the plans
        // you track, ticked, a tap from Subscriptions.
        let yours: [String] = opensTracked == nil || !typed.isEmpty ? [] : Array(
            SubscriptionStore.shared.all.map(\.name).reduce(into: [String]()) { out, name in
                if !out.contains(name) { out.append(name) }
            }.prefix(DSTrayFew.yours))
        // Under eight rows it is one list: each line says which it is.
        let few = yours.count + suggestions.count + mine.count + apps.count < DSTrayFew.rows
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let head { head }
                if !yours.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(yours, id: \.self) { name in
                            pickRow(name, tracked: true, opens: opensTracked) {}
                        }
                    }
                    .threadPlate()
                    .padding(.horizontal, DSTrayFew.inset)
                }
                // ONE IN YOUR HEAD (user: "need a way here to add a new
                // subscription. like if one is in my head"): what you typed
                // leads, so a name no list holds is the first row, not the
                // last under five apps.
                if !typed.isEmpty, !apps.contains(where: { $0.name.caseInsensitiveCompare(typed) == .orderedSame }) {
                    let done = SubscriptionPlans.isTracked(typed, among: tracked)
                    pickRow(typed, title: done ? nil : String(localized: "Track \u{201C}\(typed)\u{201D}"),
                            tracked: done) {
                        choose(Pick(name: typed, site: nil))
                    }
                    .threadPlate()
                    .padding(.horizontal, DSTrayFew.inset)
                }
                if !suggestions.isEmpty {
                    DSTrayGroup(String(localized: "From your cards"), glyph: "creditcard") {
                        ForEach(suggestions) { suggestionRow($0) }
                    }
                    .bare(few)
                }
                if !mine.isEmpty {
                    DSTrayGroup(String(localized: "Your apps"), glyph: "square.grid.2x2") {
                        ForEach(mine, id: \.self) { name in
                            let site = Self.siteByOffer[name]
                            pickRow(name) {
                                choose(Pick(name: name, site: site))
                            }
                        }
                    }
                    .bare(few)
                }
                if !apps.isEmpty {
                    DSTrayGroup(typed.isEmpty ? String(localized: "Popular") : String(localized: "Apps"), glyph: "star") {
                        ForEach(apps, id: \.name) { app in
                            pickRow(app.name,
                                    tracked: SubscriptionPlans.isTracked(app.name, among: tracked)) {
                                choose(Pick(name: app.name, site: app.site))
                            }
                        }
                    }
                    .bare(few)
                }
            }
            .trayFindColumn(!embedded)
            .padding(.bottom, DS.Space.trayFoot)
        }
        .scrollDismissesKeyboard(.interactively)
        .dsFindField {
            DSTraySearchField(placeholder: String(localized: "Any name"), text: $query,
                              focus: $searchFocused, capitalization: .words, submitLabel: .next,
                              onSubmit: {
                                  guard !trimmedQuery.isEmpty else { return }
                                  let app = Self.apps(matching: trimmedQuery).first {
                                      $0.name.caseInsensitiveCompare(trimmedQuery) == .orderedSame
                                  }
                                  choose(Pick(name: app?.name ?? trimmedQuery, site: app?.site))
                              }) { EmptyView() }
        }
    }

    /// "Apple Card · Sep 14, Oct 14", and what it costs at the trailing edge.
    private func suggestionRow(_ s: Subscriptions.Suggestion) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let line = ([s.paysWith] + [s.dates.map(WalletSubscriptionRow.day).joined(separator: ", ")])
            .joined(separator: " · ")
        return Button { track(s) } label: {
            SubscriptionRow(name: s.name, line: Text(verbatim: line)) {
                HStack(spacing: DS.Space.s3) {
                    Text(verbatim: mask ?? CardSpendRoom.money(s.amount, code: s.currency))
                        .dsText(.price20).monospacedDigit().foregroundStyle(DS.textPrimary)
                    Image(systemName: "plus").dsGlyph(.body).foregroundStyle(DS.newInk)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .padding(.horizontal, DS.Space.s4)
        .accessibilityLabel(Text("Track \(s.name)"))
    }

    /// A tracked row stays where it was, ticked, and opens nothing: the
    /// list is the record of what this visit did.
    /// A name and its mark: a domain or "Wallet" under it only repeated it.
    private func pickRow(_ name: String, title: String? = nil, line: Text? = nil, tracked: Bool = false,
                         opens: (() -> Void)? = nil, action: @escaping () -> Void) -> some View {
        Button(action: opens ?? action) {
            DSFeedRow(name: title ?? name, line: line) {
                SubscriptionFace(name: name)
            } trailing: {
                Image(systemName: tracked ? "checkmark" : "plus")
                    .dsGlyph(.body)
                    .foregroundStyle(tracked ? DS.textTertiary : DS.newInk)
                    .dsSymbolSwap(tracked)
            }
            .frame(minHeight: DSFeed.headHeight)
            .padding(.vertical, FeedScreen.rowAir)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .disabled(tracked && opens == nil)
        .dsHover()
        .padding(.horizontal, DS.Space.s4)
        .accessibilityLabel(tracked ? Text("Tracking \(name)") : Text(verbatim: title ?? name))
    }

    // MARK: - 3 The price

    private func form(_ pick: Pick) -> some View {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                // The name is the way back to the list: a wrong pick is one
                // tap, never a dismissed tray.
                // In the thread your answer above is the name, and the way back.
                if !embedded {
                Button {
                    DSHaptic.selection()
                    picked = nil
                    searchFocused = true
                } label: {
                    HStack(spacing: DS.Space.s3) {
                        SubscriptionFace(name: pick.name, size: DS.Face.rowCircle)
                        Text(verbatim: pick.name)
                            .dsText(.heading24).foregroundStyle(DS.textPrimary)
                            .lineLimit(2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text("Change name"))
                }
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        // Typed in dollars, as the store keeps a hand-added price.
                        // Its own width, always: the field beside it is
                        // fixed-size, and the squeeze clipped the "$" to a sliver.
                        Text(verbatim: "$").dsText(.price40).foregroundStyle(DS.textPrimary)
                            .fixedSize()
                        TextField(String(localized: "0"), text: $price)
                            .keyboardType(.decimalPad)
                            .dsText(.price40).monospacedDigit()
                            .foregroundStyle(DS.textPrimary)
                            .focused($focus, equals: .price)
                            .fixedSize()
                    }
                    Text(yearly ? String(localized: "a year") : String(localized: "a month"))
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                    Spacer(minLength: DS.Space.s2)
                    // A plan you hold for nothing is still a plan.
                    Button {
                        DSHaptic.selection()
                        price = "0"
                        focus = nil
                    } label: {
                        Chip(text: String(localized: "Free"), selected: amount == 0)
                    }
                    .buttonStyle(PressSpring())
                }
                row(String(localized: "Every")) {
                    // The bar every pick wears (`DSRangeChips`, 2026-12-22).
                    DSSectionSwitcher(sections: SubscriptionCadence.allCases,
                                      active: yearly ? .year : .month, scrolls: false) { setYearly($0 == .year) }
                        .frame(width: SubscriptionCadence.barWidth)
                }
                if more {
                    row(String(localized: "Next renewal")) {
                        DatePicker("", selection: Binding(get: { renews },
                                                          set: { renews = $0; renewsTouched = true }),
                                   displayedComponents: .date)
                            .labelsHidden()
                    }
                    row(String(localized: "Pays with")) {
                        Menu {
                            Button(String(localized: "Not set")) { paysWith = nil }
                            ForEach(payers, id: \.self) { payer in
                                Button(payer) { paysWith = payer }
                            }
                        } label: {
                            HStack(spacing: DS.Space.s1) {
                                Text(paysWith ?? String(localized: "Not set"))
                                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                                Image(systemName: "chevron.up.chevron.down")
                                    .dsGlyph(.caption).foregroundStyle(DS.textTertiary)
                            }
                        }
                    }
                    TextField(String(localized: "Website, for the billing page"), text: $site)
                        .dsText(.body20)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .site)
                        .padding(.horizontal, DS.Space.s3)
                        .frame(minHeight: DS.Hit.min)
                        .dsWell(cornerRadius: DS.Radius.inner, recessed: true)
                } else {
                    DSMoreLink(title: Text("More")) {
                        withAnimation(DS.Motion.standard) { more = true }
                    }
                    .padding(.vertical, DS.Space.s2)
                }
                if !embedded, amount != nil {
                    DSAskButton(word: editing == nil ? String(localized: "Track \(pick.name)") : String(localized: "Save")) { act(pick) }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .transition(.opacity)
                }
            }
    }

    // MARK: - Acts

    /// The form's own act: tracked, or saved over what was there.
    private func act(_ pick: Pick) {
        guard let amount else { return }
        if let editing {
            save(over: editing, name: pick.name, amount: amount)
            return
        }
        add(name: pick.name, amount: amount, currency: "USD", yearly: yearly,
            anchor: renews, paysWith: paysWith, site: site)
    }

    private func choose(_ pick: Pick) {
        DSHaptic.selection()
        if let named { searchFocused = false; named(pick); return }
        site = pick.site ?? ""
        picked = pick
        focus = .price
    }

    /// One tap: the card's own price, cadence, next charge and card.
    private func track(_ s: Subscriptions.Suggestion) {
        let site = ServiceIdentity.offer(forPlan: s.name, in: ServiceLinks.catalogue)
            .flatMap { Self.siteByOffer[$0] }
        add(name: s.name, amount: s.amount, currency: s.currency, yearly: s.yearly,
            anchor: s.next, paysWith: s.paysWith, site: site ?? "")
    }

    private func add(name: String, amount: Double, currency: String, yearly: Bool,
                     anchor: Date, paysWith: String?, site: String) {
        // Inside an animation, so the list behind the tray opens a place for
        // the row and the total rolls.
        let kept = withAnimation(DS.Motion.standard) {
            SubscriptionStore.shared.add(name: name, amount: amount, currency: currency, yearly: yearly,
                                         anchor: anchor, paysWith: paysWith, site: site)
        }
        guard let kept else { return }
        if let added { searchFocused = false; added(kept); return }
        // One success: the list behind the tray shows the row.
        chrome.flash(String(localized: "Tracking \(name)"), tone: .success)
        // One app's tray is done; a list goes back to the list, ticked.
        guard prefill == nil else { dismiss(); return }
        // The search stays as typed, so the row you just ticked is still in
        // view; clearing it dropped you at the top with the tick below the fold.
        withAnimation(DS.Motion.standard) {
            trackedHere.append(name)
            picked = nil
        }
        self.price = ""
        self.yearly = false
        self.renews = Self.firstRenewal(yearly: false)
        self.renewsTouched = false
        self.paysWith = nil
        self.site = ""
        self.more = false
        self.focus = nil
    }

    /// Replaces what you added: a new name keeps one record, not two.
    private func save(over old: Subscriptions.Manual, name: String, amount: Double) {
        if Subscriptions.key(name) != old.id { SubscriptionStore.shared.remove(old.id) }
        guard SubscriptionStore.shared.add(name: name, amount: amount, currency: old.currency, yearly: yearly,
                                           anchor: renews, paysWith: paysWith, site: site) != nil else { return }
        DSHaptic.selection()
        chrome.flash(String(localized: "Saved \(name)"))
        Task { await SubscriptionsReading.shared.refresh(modelContext) }
        dismiss()
    }

    /// Month or Year, and the renewal follows it until the person sets one.
    private func setYearly(_ on: Bool) {
        yearly = on
        if !renewsTouched { renews = Self.firstRenewal(yearly: on) }
    }

    static func firstRenewal(yearly: Bool, now: Date = .now) -> Date {
        Calendar.current.date(byAdding: yearly ? .year : .month, value: 1, to: now) ?? now
    }

    private var amount: Double? {
        let cleaned = price.replacingOccurrences(of: ",", with: ".")
            .filter { $0.isNumber || $0 == "." }
        // Zero is a price (a free plan); an empty field is none.
        guard let value = Double(cleaned), value >= 0 else { return nil }
        return value
    }

    /// What already pays a subscription here — the cards and accounts the
    /// Wallet read, never a list typed for the occasion.
    private var payers: [String] {
        var seen: [String] = []
        let reading = SubscriptionsReading.shared
        for p in reading.items.compactMap(\.paysWith) + reading.suggestions.map(\.paysWith)
        where !seen.contains(p) { seen.append(p) }
        return seen
    }

    // MARK: - Lookups

    /// Suggestions whose name holds what was typed; all of them untyped.
    static func matching(_ all: [Subscriptions.Suggestion], query: String) -> [Subscriptions.Suggestion] {
        guard !query.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    /// With nothing typed, the popular services. Typed, the
    /// catalogue's apps whose name, or a word in it, starts with it (five at
    /// most) and the popular services that do, one row a name, A–Z; each
    /// with its own website when one is known, else its category.
    static func apps(matching query: String) -> [(name: String, site: String?, line: String)] {
        let popular = SubscriptionPlans.popular(matching: query)
            .map { (name: $0.name, site: Optional($0.site), line: $0.site) }
        guard !query.isEmpty else { return popular }
        let q = query.lowercased()
        var seen: Set<String> = []
        let catalogue = BridgeCatalog.allOffers
            .filter { offer in
                let name = offer.name.lowercased()
                return name.hasPrefix(q) || name.split(separator: " ").contains { $0.hasPrefix(q) }
            }
            .filter { seen.insert($0.name).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .prefix(5)
            .map { offer in
                let site = siteByOffer[offer.name]
                return (name: offer.name, site: site, line: site ?? BridgeCatalog.category(of: offer))
            }
        return (catalogue + popular.filter { seen.insert($0.name).inserted })
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Each catalogue app's own domain, the shortest when it has several.
    static let siteByOffer: [String: String] = {
        var out: [String: String] = [:]
        for (domain, offer) in ServiceLinks.catalogue.offerByDomain {
            if let standing = out[offer], standing.count <= domain.count { continue }
            out[offer] = domain
        }
        return out
    }()

    private func row<Trailing: View>(_ label: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: DS.Space.s3) {
            Text(verbatim: label).dsText(.body20).foregroundStyle(DS.textPrimary)
            Spacer(minLength: DS.Space.s2)
            trailing()
        }
        .frame(minHeight: DSFeed.headHeight)
    }

}

/// How often a subscription renews, as the bar's two words.
enum SubscriptionCadence: String, CaseIterable, DSSectionScope {
    case month, year
    var id: String { rawValue }
    var label: String {
        switch self {
        case .month: String(localized: "Month")
        case .year: String(localized: "Year")
        }
    }
    /// Two short words beside the row's label.
    static let barWidth: CGFloat = 176
}
