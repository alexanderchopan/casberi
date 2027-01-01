import SwiftUI

/// TAKE OUT OF STARFISH, TO YOUR ACCOUNT (2026-12-16; user: "so we have a
/// full loop").
///
/// From a Starfish token's page: From Starfish, To your account, the token
/// fixed, the amount on Move's keys. Review asks your co-signer for
/// Starfish's signature and reads Tacit's fee; Hold to take out proves the
/// exit here and hands it to Starfish's leader, and the block that takes it
/// pays your account. Your account sends nothing, so there is no Face ID.
///
/// **OR TO SOMEONE ELSE'S STARFISH (2026-12-17):** To also takes a pasted
/// `tacit2:` address or a .wei, .gwei or .eth name; then it is a private send that never
/// leaves Starfish, and the page is Send.
///
/// **OR TO ANYONE'S ETHEREUM ADDRESS, AS ANOTHER TOKEN:** To takes a pasted
/// 0x address, an exit to them. Token then offers what it can arrive as:
/// ETH, TAC, DAI and wstETH are traded on their way out by Tacit's relay, held to
/// a least this phone set, and what was held goes instead if the price runs.
struct StarfishTakeOutSheet: View {
    let symbol: String
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    @State private var amount = ""
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var open: Open? = .amount
    private enum Open { case to, token, amount }
    /// A Starfish account to pay privately; nil is your public account.
    @State private var payee: String?
    /// Someone's Ethereum address: it leaves Starfish for them.
    @State private var address: String?
    /// The token it arrives as; nil is the one held.
    @State private var asToken: TacitStarfish.OutToken?
    /// Paid to a claim link instead: whoever opens it claims it.
    @State private var byLink = false
    private var isSend: Bool { payee != nil || byLink || address != nil }
    /// It stays inside Starfish, so there is no other token to become.
    private var inside: Bool { payee != nil || byLink }
    private var asChoices: [TacitStarfish.OutToken] { inside ? [] : TacitStarfish.takesOutAs(symbol) }
    @State private var pasteWords: String?
    /// Saving who you paid (as Tacit's own send).
    @State private var saving: String?
    @State private var savingName = ""

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var typed: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }
    private var held: Double { starfish.reading?.held.first { $0.symbol == symbol }?.amount ?? 0 }
    private var price: Double? { starfish.usd(TacitStarfish.Coin(symbol: symbol, amount: 1)) }
    private var combining: TacitStarfish.Deposit { starfish.combining(symbol) }
    private var busy: Bool { starfish.takeOutBusy || starfish.combineBusy }
    private var tooMuch: Bool { (typed ?? 0) > held }
    /// A name, not a `tacit2:` address: shown whole, never by its tail.
    private static func isName(_ s: String) -> Bool { !s.lowercased().hasPrefix("tacit2:") }
    /// What Max means: what you hold, as Tacit's take-back's keys say it.
    private var most: Double { held }

    var body: some View {
        MoveReceiptDeck(title: isSend ? String(localized: "Send") : String(localized: "Withdraw"), inTray: true, backDisabled: busy,
                        paper: open == nil && !amount.isEmpty,
                        stamp: starfish.takeOut != .sent ? nil : isSend ? String(localized: "Sent") : String(localized: "Withdrawn"), back: {
            withAnimation(DS.Motion.standard) {
                if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
            }
        }, lines: {
            MoveReceiptSteps(steps: deckSteps, disabled: busy)
        }, content: {
            Group {
                if open == .to, !busy {
                    MoveDeckScroll { toList }.padding(.horizontal, MovePad.inset)
                } else if open == .token, !busy {
                    MoveDeckScroll { asList }
                } else if open == .amount, !busy {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = TacitShieldSheet.maxText(most * Double(p) / 100)
                            return .share(p, on: most > 0 && amount == text) { inDollars = false; amount = text; withAnimation(DS.Motion.standard) { open = nil } }
                        }, disabled: most <= 0)
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                                       dollars = $0
                                       amount = MoveDollars.units(fromUSD: $0, price: price, places: 8)
                                   }) : $amount,
                                   places: inDollars ? 2 : 8, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        // Opens whole, as every private send: its deck clips in the short sheet.
        .onAppear {
            chrome.moveTall = true
            starfish.onAway = { chrome.moveTray = false }
        }
        .onChange(of: amount) { starfish.dropQuotes() }
        .onChange(of: payee) { starfish.dropQuotes() }
        .onChange(of: address) { starfish.dropQuotes() }
        .onChange(of: asToken) { starfish.dropQuotes() }
        .onChange(of: byLink) { starfish.dropQuotes() }
        .task { await starfish.readTerms() }
        #if DEBUG || TESTS
        .task {
            guard let f = PhoneTests.take() else { return }
            byLink = f.link
            switch f.to {
            case "name": payee = AddressBook.shared.starfishAccounts.first { Self.isName($0.address) }?.address.lowercased()
            case "other": address = PhoneTests.shared.other?.lowercased()
            case .some: payee = AddressBook.shared.starfishAccounts.first?.address.lowercased()
            case nil: break
            }
            if let t = f.token { asToken = TacitStarfish.takesOutAs(symbol).first { $0.symbol == t } }
            if let a = f.amount { amount = a; open = nil }
        }
        #endif
        .dsNameAlert("Save this Starfish address", isPresented: Binding(holding: $saving), text: $savingName,
                     message: Text(verbatim: saving.map { Self.isName($0) ? $0 : AddressTail.short($0) } ?? ""),
                     save: {
            if let address = saving, !savingName.trimmingCharacters(in: .whitespaces).isEmpty {
                AddressBook.shared.setName(savingName, for: address, networks: ["starfish"])
            }
            saving = nil
        }, cancel: { saving = nil })
        #if DEBUG
        .task {
            // `-starfishAmount 0.05`: filled and quoted on the demo, for a reel.
            guard DemoMode.isActive, let v = UserDefaults.standard.string(forKey: "starfishAmount"), let n = Double(v) else { return }
            // `-starfishAs USDC`: arriving as another token; `-starfishTo 0x…`:
            // at someone's Ethereum address; `-starfishPick token|to`: a list open.
            if let t = UserDefaults.standard.string(forKey: "starfishAs") { asToken = TacitStarfish.takesOutAs(symbol).first { $0.symbol == t } }
            if let a = UserDefaults.standard.string(forKey: "starfishTo"), TacitPermit.isAddress(a.lowercased()) { address = a.lowercased() }
            amount = v
            open = nil
            try? await Task.sleep(for: .milliseconds(400))
            if let pick = UserDefaults.standard.string(forKey: "starfishPick") { open = pick == "to" ? .to : .token; return }
            starfish.sampleQuote(takeOut: symbol, amount: n, out: asToken)
            if let how = UserDefaults.standard.string(forKey: "starfishCombineSample") { starfish.sampleCombine(symbol, quoted: how == "quoted") }
        }
        #endif
        .onDisappear {
            starfish.onAway = nil
            starfish.endTakeOut()
        }
    }

    /// The amount's digits scramble while the proof is made.
    private var provingCover: MovePrivateCover {
        let proven = switch starfish.takeOut { case .sending, .sent: true; default: false }
        return MovePrivateCover(from: true, to: inside, working: starfish.takeOut == .proving, proven: proven)
    }

    private var deckSteps: [MoveDeckStep] {
        var steps: [MoveDeckStep] = [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Starfish", glyph: "lock.fill") {
                if let leave { leave() }
            },
            byLink ? MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .to, answered: true,
                                  value: String(localized: "Anyone, with a link"), glyph: "link") {
                toggle(.to)
            } : payee.map { p in
                MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .to, answered: true,
                             value: AddressBook.shared.name(for: p) ?? (Self.isName(p) ? p : "Starfish · " + AddressTail.short(p)), glyph: "lock.fill") {
                    toggle(.to)
                }
            } ?? address.map { a in
                MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .to, answered: true,
                             value: AddressBook.shared.name(for: a) ?? AddressTail.short(a), face: a) {
                    toggle(.to)
                }
            } ?? MoveDeckStep(id: "to", word: String(localized: "To"), on: open == .to, answered: true,
                              value: String(localized: "Your public account"), face: YourAccountDemo.shownAddress) {
                toggle(.to)
            },
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true,
                         value: "\(symbol) · Ethereum", mark: MoveRowMark(token: symbol), fixed: true) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) \(symbol)"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: symbol, dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText(held), symbol: symbol),
                         warn: tooMuch,
                         cover: provingCover, slip: .tokens(amount, symbol, price: price)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { open = open == .amount ? nil : .amount }
            },
        ]
        // What it arrives as, where it can be traded on its way out: its own
        // line, so From still names the token that leaves.
        if !asChoices.isEmpty {
            let name = asToken?.symbol ?? symbol
            steps.insert(MoveDeckStep(id: "as", word: String(localized: "Receive as"), on: open == .token, answered: true,
                                      value: name, mark: MoveRowMark(token: name)) { toggle(.token) }, at: 3)
        }
        return steps
    }

    private func toggle(_ o: Open) {
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { open = open == o ? nil : o }
    }

    /// What it arrives as: the token held first, then the tokens Tacit's
    /// relay trades it for on its way out.
    private var asList: some View {
        MoveTokenGrid(places: [MoveTokenPlace(id: "ethereum", choices: [MoveTokenChoice(id: symbol, symbol: symbol, network: "Ethereum", badge: nil, line: "", picked: asToken == nil) {
            withAnimation(DS.Motion.standard) { asToken = nil; open = amount.isEmpty ? .amount : nil }
        }] + asChoices.map { t in
            MoveTokenChoice(id: t.symbol, symbol: t.symbol, network: "Ethereum", badge: nil, line: "", picked: t == asToken) {
                withAnimation(DS.Motion.standard) { asToken = t; open = amount.isEmpty ? .amount : nil }
            }
        })])
    }

    /// Your public account, or a Starfish account pasted: a `tacit2:`
    /// address or a .wei, .gwei or .eth name.
    @ViewBuilder private var toList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { payee = nil; address = nil; byLink = false; pasteWords = nil; open = .amount }
            } label: {
                toRow(String(localized: "Your public account"), sub: String(localized: "Back to public"), glyph: "person.crop.circle")
            }
            .buttonStyle(RowPress())
            Button {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { payee = nil; address = nil; asToken = nil; byLink = true; pasteWords = nil; open = .amount }
            } label: {
                toRow(String(localized: "Anyone, with a link"), sub: String(localized: "They claim it at tacit.finance, no app needed"), glyph: "link")
            }
            .buttonStyle(RowPress())
            Button {
                DSHaptic.selection()
                let text = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if TacitStarfish.isStarfishAddress(text) {
                    withAnimation(DS.Motion.standard) { payee = text.lowercased(); address = nil; asToken = nil; byLink = false; pasteWords = nil; open = .amount }
                } else {
                    pasteWords = String(localized: "Copy a tacit2: address or a .wei, .gwei or .eth name first")
                }
            } label: {
                toRow(String(localized: "Paste a Starfish address"), sub: String(localized: "A tacit2: address or a .wei, .gwei or .eth name, privately"), glyph: "doc.on.clipboard")
            }
            .buttonStyle(RowPress())
            Button {
                DSHaptic.selection()
                let text = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if TacitPermit.isAddress(text), text != YourAccountKey.address?.lowercased() {
                    withAnimation(DS.Motion.standard) { address = text; payee = nil; byLink = false; pasteWords = nil; open = .amount }
                } else {
                    pasteWords = String(localized: "Copy an Ethereum address first")
                }
            } label: {
                toRow(String(localized: "Paste an Ethereum address"), sub: String(localized: "It leaves Starfish for their address"), glyph: "doc.on.clipboard")
            }
            .buttonStyle(RowPress())
            // **PEOPLE ON STARFISH (2026-12-17):** the Starfish addresses and
            // .wei names you saved after paying them, by name.
            ForEach(AddressBook.shared.starfishAccounts, id: \.address) { e in
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { payee = e.address.lowercased(); address = nil; asToken = nil; byLink = false; pasteWords = nil; open = .amount }
                } label: {
                    toRow(e.name, sub: Self.isName(e.address) ? e.address : "Starfish · " + AddressTail.short(e.address), glyph: "person.fill")
                }
                .buttonStyle(RowPress())
            }
            if let pasteWords {
                Text(verbatim: pasteWords).dsText(.label15).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DS.Space.s2)
            }
        }
    }

    private func toRow(_ name: String, sub: String, glyph: String) -> some View {
        HStack(spacing: DSRoomChassis.headGap) {
            Image(systemName: glyph).dsGlyph(.body, weight: .regular).foregroundStyle(DS.textSecondary)
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary)
                Text(verbatim: sub).dsText(.label15).foregroundStyle(DS.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: DSFeed.headHeight)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            if combining != .idle { combineFacts } else {
                MoveDeckFacts(facts: quotedFacts + [
                    MoveDeckFacts.Fact(name: String(localized: "Arrives"), value: starfish.arrives, lead: .symbol("clock.fill")),
                ])
            }
            if case .failed(let why) = combining == .idle ? starfish.takeOut : combining {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if starfish.canCombine, combining == .idle {
                DSDoorRow(icon: "plus", title: Text("Combine it first")) { combine() }
                    .disabled(coSigner == nil)
            }
            // Paid: the link, to give. Its row under Tacit has it again.
            if case .sent = starfish.takeOut, let url = starfish.giftLink {
                ClaimLinkGive(url: url, figure: "\(amount) \(symbol)")
            }
            // Sent to someone not in your book: save them, one field.
            if case .sent = starfish.takeOut, let payee, AddressBook.shared.name(for: payee) == nil {
                Button {
                    savingName = Self.isName(payee) ? String(payee.split(separator: ".").first ?? "") : ""
                    saving = payee
                } label: {
                    HStack(spacing: DS.Space.s2) {
                        Text("Save \(Self.isName(payee) ? payee : AddressTail.short(payee))").dsText(.heading20).foregroundStyle(DS.moveInk)
                        Spacer(minLength: DS.Space.s2)
                    }
                    .frame(minHeight: DSFeed.headHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
    }

    /// Starfish sends two amounts of a token at once, so the two largest are
    /// made one. It stays yours, in Starfish; only the fee leaves.
    @ViewBuilder private var combineFacts: some View {
        MoveDeckFacts(title: String(localized: "Combine your \(symbol)"), facts: {
            guard let (makes, fee) = starfish.combineQuote else { return [] }
            return [
                .init(name: String(localized: "Two largest become"), value: text(makes), lead: .token(symbol)),
                .init(name: String(localized: "Fee"), value: text(fee), lead: .symbol("dollarsign")),
            ]
        }() + [.init(name: String(localized: "Ready"), value: starfish.arrives, lead: .symbol("clock.fill"))])
    }

    private func combine() {
        guard let coSigner else { return }
        Task { await starfish.quoteCombine(symbol: symbol, coSigner: coSigner) }
    }

    private var quotedFacts: [MoveDeckFacts.Fact] {
        guard case .quoted(let arrives, let fee, _) = starfish.takeOut else { return [] }
        if let q = starfish.takeOutAs {
            var out: [MoveDeckFacts.Fact] = [
                .init(name: String(localized: "You get"), value: "≈ " + TacitStarfish.amountText(q.gets, q.symbol), lead: .token(q.symbol)),
                .init(name: String(localized: "At least"), value: TacitStarfish.amountText(q.atLeast, q.symbol), lead: .token(q.symbol)),
                .init(name: String(localized: "Tacit's relay"), value: text(q.runs), lead: .symbol("bolt.fill")),
                .init(name: String(localized: "Starfish's fee"), value: String(localized: "Up to \(price.map { WalletValue.exactMoney(fee * $0) } ?? text(fee))"), lead: .symbol("dollarsign")),
            ]
            if let under = q.under {
                if under > SwapPriceCheck.warnsPast {
                    out.append(.init(name: String(localized: "Under the market"), value: under.formatted(.percent.precision(.fractionLength(0...1))),
                                     ink: DS.attentionInk, lead: .symbol("chart.line.downtrend.xyaxis")))
                }
            } else {
                out.append(.init(name: String(localized: "Price"), value: String(localized: "Not checked"), lead: .none))
            }
            return out
        }
        return [
            MoveDeckFacts.Fact(name: byLink ? String(localized: "Link holds") : String(localized: "You get"), value: text(arrives), lead: .token(symbol)),
            MoveDeckFacts.Fact(name: String(localized: "Fee"), value: text(fee), lead: .symbol("dollarsign")),
        ]
    }

    private func text(_ v: Double) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) \(symbol)"
    }

    @ViewBuilder private var foot: some View {
        if combining != .idle { combineFoot } else { takeOutFoot }
    }

    @ViewBuilder private var combineFoot: some View {
        switch combining {
        case .idle: EmptyView()
        case .signing:
            MoveFootWord(word: starfish.holdsKey ? String(localized: "Reading the fee…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the fee…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: String(localized: "Hold to combine"), enabled: true) { Task { await starfish.sendCombine() } }
        case .proving, .sending:
            MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .sent:
            MoveFootWord(word: String(localized: "Done")) {
                if let leave { leave() } else { dismiss() }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { combine() }
        }
    }

    @ViewBuilder private var takeOutFoot: some View {
        switch starfish.takeOut {
        case .idle:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if tooMuch {
                MoveFootWord(word: String(localized: "More than you have"), ink: DS.attentionInk)
            } else if let typed, typed > 0, let coSigner {
                MoveFootWord(word: String(localized: "Review")) {
                    withAnimation(DS.Motion.standard) { open = nil }
                    Task { await starfish.quoteTakeOut(symbol: symbol, amount: typed, to: payee, address: address, out: asToken, gift: byLink, coSigner: coSigner) }
                }
            } else {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            }
        case .signing:
            MoveFootWord(word: starfish.holdsKey ? String(localized: "Reading the fee…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the fee…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: isSend ? String(localized: "Hold to send") : String(localized: "Hold to withdraw"), enabled: true) {
                Task { await starfish.sendTakeOut(symbol: symbol) }
            }
        case .proving, .sending:
            MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .sent:
            MoveFootWord(word: String(localized: "Done")) {
                if let leave { leave() } else { dismiss() }
            }
        case .failed where starfish.takeOutFits != nil:
            // Max took the fee's room: the most that goes with it, one tap.
            let fits = starfish.takeOutFits ?? 0
            MoveFootWord(word: String(localized: "Withdraw \(TacitStarfish.amountText(fits, symbol))")) {
                guard let coSigner else { return }
                amount = TacitShieldSheet.maxText(fits)
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    await starfish.quoteTakeOut(symbol: symbol, amount: fits, to: payee, address: address, out: asToken, gift: byLink, coSigner: coSigner)
                }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                guard let typed, let coSigner else { return }
                Task { await starfish.quoteTakeOut(symbol: symbol, amount: typed, to: payee, address: address, out: asToken, gift: byLink, coSigner: coSigner) }
            }
        }
    }
}
