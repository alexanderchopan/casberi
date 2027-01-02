import SwiftData
import SwiftUI
import UIKit

/// **MOVE: your account's page** — the Apple pass of the
/// 2026-10-18 canvas (docs/specs/safe-wallet-spec.md, section 2a). Centred head: your
/// account's face, its name, its address. Then the modules, bare on the page,
/// a 32pt seam between them.
///
/// **Move is the acts alone**, and now one sentence you
/// fill in (`MoveSentence`): Swap · Send · Receive. Security's rows went to
/// the Wallet's Security tile (`MoveSecurity`). The head stands only
/// before the account exists.
/// **MOVE IS A TRAY**, raised from its tab over wherever you
/// are (user, 2026-10-20: "why not make the move button be a tray or sheet
/// or whatever and not a page?"): an act, not a place. It is one height,
/// the full sheet, and never changes shape (user: "it is very
/// jittery. needs to be stable"): the sentence stands at its foot and rises
/// as a blank's choices open under it. Untitled, because the verb is its
/// sentence's first word.
///
/// **TWO HEIGHTS:** short when Move opens, so the
/// sentence stands in reach of the thumb; the first word's choices or the
/// keys make it the whole sheet, and it stays whole until dragged short or
/// closed (`ShellChrome.moveTall`). The sentence is pinned to the
/// sheet's top and never moves inside it; the sheet grows. The short height
/// is fixed, never fitted to the sentence, so a change of verb moves
/// nothing. Making an account, and its walk, take the whole sheet.
struct MoveTray: View {
    @Environment(ShellChrome.self) private var chrome
    static let short: PresentationDetent = .fraction(0.6)

    /// **THE SHEET RISES AT THE TAP, THE FIRST TIME TOO (user,
    /// 2026-11-27: "sometimes when i click a verb there is a delay").**
    /// Measured: the first Move page after a launch takes 1.4 s to mount (a
    /// Debug simulator; 0.05 s every time after), three quarters of it the
    /// Swift runtime building the page's types on first use, all of it
    /// before the sheet moved. So the first open presents an empty sheet and
    /// mounts the page a frame later: the rise is the system's animation and
    /// runs while the page is built. Once per launch; after that the page
    /// mounts with the sheet, as it did.
    @MainActor private static var mountedOnce = false
    @State private var ready = MoveTray.mountedOnce

    var body: some View {
        DSTray(title: "Move", height: 600, detents: [Self.short, .large], titled: false,
               selection: Binding(get: { chrome.moveTall ? .large : Self.short },
                                  set: { chrome.moveTall = $0 == .large }),
               flushBottom: true, solid: true) {
            if ready {
                // The tray's own redraws (its two heights) stop here.
                MoveScreen(inTray: true).equatable()
            } else {
                Color.clear
                    .task {
                        try? await Task.sleep(for: .milliseconds(30))
                        Self.mountedOnce = true
                        ready = true
                    }
            }
        }
        // Over the page until it is drawn (`MoveStage`).
        .overlay { MoveStageHeld().ignoresSafeArea() }
    }
}

/// Raises `MoveTray` when the Move tab asks (`ShellChrome.moveTray`), with
/// the shell's environment re-injected: a sheet is built in its own host and
/// inherits none of it (the 2.1(a) crash `rootPresented` exists for).
struct MoveTrayPresenter: ViewModifier {
    let chrome: ShellChrome
    let route: HomeRoute
    let bridges: BridgeStore
    let context: ModelContext

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { WalletHere.isOn && chrome.moveTray }, set: { chrome.moveTray = $0 }),
                      onDismiss: {
                          MoveGrow.shared.left()
                          // A walk put away is a walk seen: the door is Your
                          // account again, or its page (keys, Tor, export)
                          // stays shut behind a walk you declined.
                          if chrome.moveWalk, let yours = YourAccountKey.address {
                              YourAccountFirstOpen.walked(yours)
                              chrome.walkClosed += 1
                          }
                          chrome.movePrivately = nil; chrome.moveAztec = nil; chrome.moveRailgun = nil; chrome.moveTacitOut = false; chrome.moveTacitIn = false; chrome.moveStarfish = nil; PrivateCompare.shared.starfish = false; PrivateCompare.shared.back = nil; chrome.moveStarfishMove = false; chrome.moveStarfishReceive = nil; chrome.moveStarfishForce = nil; chrome.moveStarfishLink = nil; chrome.moveStarfishOut = nil; chrome.moveStarfishSwap = nil; chrome.moveTideIn = nil; chrome.moveTideOut = nil; chrome.moveTacitFarm = nil; chrome.moveTacitClaim = false; chrome.earnOnly = nil; chrome.movePoolsSwap = nil; chrome.moveLend = nil; chrome.moveTall = false; chrome.moveWalk = false; chrome.moveArrived = false; chrome.moveAsk = nil }) {
            MoveTray()
                .environment(chrome)
                .environment(route)
                .environment(bridges)
                .environment(\.modelContext, context)
                .environment(\.locale, LanguageStore.shared.locale)
                .padSheet()
        }
        #if DEBUG
        // `-openMove YES`: raise Move at mount, no tap, so a
        // drafted sentence can be photographed on a simctl-booted simulator.
        .task {
            guard UserDefaults.standard.bool(forKey: "openMove") else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] openMove: raised")
            // A Tacit sample opens on Send, past the phone's menu.
            if let reel = UserDefaults.standard.string(forKey: "tacitReelSample"), !reel.isEmpty {
                chrome.moveAsk = reel == "receive" ? "receive" : reel == "earn" || reel == "join" ? "earn" : reel == "swap" ? "swap" : "send"
            }
            // A drafted send opens on Send too (`move-deck-sweep.sh`).
            if UserDefaults.standard.string(forKey: "moveSendDraft")?.isEmpty == false || UserDefaults.standard.string(forKey: "peerSendTo")?.isEmpty == false { chrome.moveAsk = "send" }
            // A drafted swap opens on Swap: the menu stood over it (2026-12-04).
            else if UserDefaults.standard.string(forKey: "moveSwapDraft")?.isEmpty == false { chrome.moveAsk = "swap" }
            else if UserDefaults.standard.string(forKey: "moveSweepDraft")?.isEmpty == false { chrome.moveAsk = "swap" }
            else if UserDefaults.standard.string(forKey: "moveBuyDraft")?.isEmpty == false { chrome.moveAsk = "buy" }
            // Buy by card and Receive open on their pages too (spec C, 2026-12-09).
            else if UserDefaults.standard.string(forKey: "moveDepositDraft")?.isEmpty == false { chrome.moveAsk = "buy" }
            // `-openMoveVerb <verb>`: open on that verb's page (the sweep's Receive).
            else if let v = UserDefaults.standard.string(forKey: "openMoveVerb"), !v.isEmpty { chrome.moveAsk = v }
            #if DEBUG
            // `-starfishOpen add|add:wstETH|swap:ETH|move|receive|ETH|TAC|DAI`: Add to Starfish,
            // move TAC into it, or Take out of it, with `-tacitSample starfish`
            // (nothing sent on the demo).
            // `-tideOpen in|out`: the Tide Pool's pages, TAC/ETH's.
            if let t = UserDefaults.standard.string(forKey: "tideOpen"), !t.isEmpty {
                if t == "in" { chrome.moveTideIn = 4 } else { chrome.moveTideOut = 4 }
            }
            if let sf = UserDefaults.standard.string(forKey: "starfishOpen"), !sf.isEmpty {
                if sf == "add" { chrome.moveStarfish = "ETH" }
                else if sf.hasPrefix("add:") { chrome.moveStarfish = String(sf.dropFirst(4)) }
                else if sf == "move" { chrome.moveStarfishMove = true }
                else if sf == "receive" { chrome.moveStarfishReceive = UserDefaults.standard.string(forKey: "starfishReceivePool") ?? "ETH" }
                else if sf.hasPrefix("swap:") { chrome.moveStarfishSwap = String(sf.dropFirst(5)) }
                else if sf == "link" { chrome.moveStarfishLink = 7 }
                else if sf == "force" { chrome.moveStarfishForce = "s-stuck" }
                else { chrome.moveStarfishOut = sf }
            }
            #endif
            chrome.moveTray = true
        }
        // `-tacitAfterSwapSample <TAC>`: the offer a swap that bought TAC
        // makes once it lands, with no swap.
        .task {
            guard let tac = UserDefaults.standard.string(forKey: "tacitAfterSwapSample"), !tac.isEmpty else { return }
            try? await Task.sleep(for: .seconds(2))
            NSLog("[Casberi] tacitAfterSwapSample: %@", tac)
            TacitAfterSwap.offer(tac, after: 0, in: chrome)
        }
        // `-tacitFarmOpen YES` raises Withdraw on the demo's Tacit farm;
        // pair with `-tacitFarmSample done|failed` for its ends.
        .task {
            guard UserDefaults.standard.bool(forKey: "tacitFarmOpen"),
                  let lp = TacitAccount.shared.reading?.farmed?.first?.lpAsset else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] tacitFarmOpen: %@", lp)
            chrome.moveTacitFarm = lp
            chrome.moveTray = true
        }
        // `-poolsSwapOpen ETH` raises the swap inside Privacy Pools
        // (2026-12-14); `-poolsSwapDraft "USDC:0.1"` fills To and Amount.
        .task {
            guard let from = UserDefaults.standard.string(forKey: "poolsSwapOpen"), PoolsSwap.offers(from) else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] poolsSwapOpen: %@", from)
            chrome.movePoolsSwap = from
            chrome.moveTray = true
        }
        // `-ollaOpen lend|back` raises Earn on Olla's AZTEC, Deposit or
        // Withdraw; pair with `-ollaSample YES|waiting|ready`.
        .task {
            guard let raw = UserDefaults.standard.string(forKey: "ollaOpen") else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] ollaOpen: %@", raw)
            LendMove.opening = (1, "AZTEC")
            chrome.moveLend = raw == "back" ? .takeBack : .lend
            chrome.moveTray = true
        }
        // `-moveToPrivate YES` raises Send to your private balance, as
        // Holdings' Private header does; `-movePrivateSend YES` raises Send
        // with the Private switch on, as a private row does.
        .task {
            let mode: PrivateMove.Mode? = UserDefaults.standard.bool(forKey: "movePrivateSend") ? .send
                : UserDefaults.standard.bool(forKey: "moveToPrivate") ? .deposit : nil
            guard let mode else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] movePrivately: raised %@", mode == .send ? "send" : "deposit")
            chrome.movePrivately = mode
            chrome.moveTray = true
        }
        // `-makePrivate YES|<SYMBOL>[:<network>]` opens Make private's thread,
        // asking or with that token answered, as Home's ask does.
        .task {
            guard let raw = UserDefaults.standard.string(forKey: "makePrivate"), !raw.isEmpty else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] makePrivate: raised %@", raw)
            let parts = raw.split(separator: ":").map(String.init)
            chrome.moveDraft = raw.uppercased() == "YES" || raw == "1" ? MoveSentence.makePrivateDraft()
                : MoveSentence.arrivalDraft(MoneyArrival(symbol: parts[0], usd: 0, newest: .now, first: false,
                                                                      from: nil, network: parts.count > 1 ? parts[1] : "Ethereum"))
            MoveMenu.pick(.send, chrome)
        }
        // `-earnFor <SYMBOL>` opens Earn with that token picked, as its key
        // does over a card held on Home.
        .task {
            guard let raw = UserDefaults.standard.string(forKey: "earnFor"), !raw.isEmpty,
                  let net = YourAccountOp.networks.first(where: { $0.chainId == 1 }) else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] earnFor: raised %@", raw)
            chrome.moveDraft = MoveSentence.earnDraft(raw, near: net)
            MoveMenu.pick(.earn, chrome)
        }
        // `-routeIt <SYMBOL>[:<network>]` opens Make private, asking how much each place gets, with that token
        // answered.
        .task {
            guard let raw = UserDefaults.standard.string(forKey: "routeIt"), !raw.isEmpty else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] routeIt: raised %@", raw)
            let parts = raw.split(separator: ":").map(String.init)
            var draft = MoveSentence.arrivalDraft(MoneyArrival(symbol: parts[0], usd: 0, newest: .now, first: false,
                                                               from: nil, network: parts.count > 1 ? parts[1] : "Ethereum"))
            draft.routes = true
            chrome.moveDraft = draft
            MoveMenu.pick(.send, chrome)
        }
        // `-moveRailgun in|back` raises Railgun's sentence: `in`
        // as a non-ETH/USDC token sent to your private balance on Ethereum,
        // `back` as a Railgun row in Holdings, `swap` as a private token
        // picked in Swap.
        .task {
            guard let how = UserDefaults.standard.string(forKey: "moveRailgun"), ["in", "back", "send", "swap", "private"].contains(how) else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] moveRailgun: raised %@", how)
            // `send`: out to someone else, a broadcaster's send.
            chrome.moveRailgun = .init(contract: nil, takeBack: how != "in",
                                       recipient: how == "send" ? "0x8ba1f109551bd432803012645ac136ddd64dba72"
                                           : how == "private" ? "0zk1qyqrw8a5h9mc0tk3n6fz2l4s7vxj9uq8e5pd3rjkm6g2wa0tyz4h7cxs9ld3unv8kq2fe6mrx5pa4w0jg7t3yhs9cvz2lm8dq6rkue0xan5tw3pfy8hg4jv7f3a" : nil,
                                       swap: how == "swap")
            chrome.moveTray = true
        }
        // `-moveToAztec YES` raises Send onto your private account on Aztec,
        // as Holdings' Aztec placeholder does.
        .task {
            // `-moveToAztec send` raises Send from Aztec instead.
            guard let raw = UserDefaults.standard.string(forKey: "moveToAztec"), raw != "NO" else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] moveAztec: raised %@", raw == "send" ? "send" : "deposit")
            chrome.moveAztec = raw == "send" ? .send : .deposit
            chrome.moveTray = true
        }
        // `-moveLend lend|takeBack` raises Lend, as a lent row in Holdings
        // does.
        .task {
            guard let raw = UserDefaults.standard.string(forKey: "moveLend") else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] moveLend: raised %@", raw)
            // `-moveLend home`: Earn's own first page, as its key opens it.
            if raw == "home" { chrome.moveAsk = MoveMenu.Verb.earn.rawValue } else { chrome.moveLend = raw == "takeBack" ? .takeBack : .lend }
            chrome.moveTray = true
        }
        // `-moveFreshReceive YES` raises Receive, where Privacy Pools' one-time
        // address and what reached it stand.
        .task {
            guard UserDefaults.standard.bool(forKey: "moveFreshReceive") else { return }
            try? await Task.sleep(for: .seconds(1))
            NSLog("[Casberi] moveFreshReceive: raised")
            MoveMenu.pick(.receive, chrome)
        }
        #endif
    }
}

struct MoveScreen: View, Equatable {
    /// Its one input: its state and the shell's flags redraw it themselves.
    nonisolated static func == (a: MoveScreen, b: MoveScreen) -> Bool { a.inTray == b.inTray }

    /// Drawn in `MoveTray` rather than as a page.
    var inTray = false
    @Environment(ShellChrome.self) private var chrome
    /// The demo's own account in the demo, else this phone's.
    @State private var address: String? = YourAccountDemo.shownAddress
    @State private var creating = false
    /// What setting up said, under its verb: a toast draws under the tray,
    /// so the page says it in place.
    @State private var note: (text: String, failure: Bool)?
    /// An account whose recovery key this phone's iCloud Keychain holds,
    /// when this phone has none of its own yet.
    @State private var recoverable: (address: String, origin: String)?
    /// Brought here in this tray: the sentence finishes itself ("Your
    /// account" → "Ready …3416"). A made account ends on the walk's
    /// own Created page instead.
    @State private var arrival: MoveSentence.Arrival?
    /// The walk ended on Receive: Move opens there.
    @State private var opening: MoveSentence.Verb?
    /// Just created: the walk, which ends on Created.
    @State private var walking = false
    #if DEBUG
    /// `-keysWalk YES` (DEBUG): the walk again for this phone's account, at
    /// `-keysStep`, keeping what it chose — for a step a relaunch cut off.
    private static var walkAgain: Bool { UserDefaults.standard.bool(forKey: "keysWalk") }
    #endif
    /// Several accounts in iCloud Keychain: the one that can come here is
    /// still being picked, and the verb waits for it.
    @State private var choosing = false
    /// Recovering: the networks the recovery key can bring it to.
    @State private var recoverableOn: [YourAccountOp.Network]?
    /// To private with no account on this phone: the test
    /// sender sends it, so the sentence stands without one.
    @State private var privateMove = PrivateMove(mode: .deposit)

    #if DEBUG
    /// `-movePreview create|recover|keys|ready` (DEBUG): draw a screen
    /// of the create flow over a phone that already has an account, without touching
    /// its key — create and recover are inert here, so the preview can never
    /// make or move an account.
    private var preview: String? { UserDefaults.standard.string(forKey: "movePreview") }
    #endif

    var body: some View {
        Group {
            #if DEBUG
            if let preview, preview == "create" || preview == "recover" {
                before
                    .task {
                        if preview == "recover" {
                            recoverable = (address ?? "0xb91a38aA11C903bf5A465326b9c0cf8680F43416", "preview")
                        }
                        NSLog("movePreview: %@", preview)
                    }
            } else if let raw = UserDefaults.standard.string(forKey: "makePrivateSample"), !raw.isEmpty {
                MakePrivateSample(raw: raw)
            } else if let preview, let address, preview == "keys" {
                // `-keysStep 1…4` opens on a step; inert, nothing is kept.
                let n = UserDefaults.standard.integer(forKey: "keysStep")
                MoveKeysWalk(account: address, inTray: inTray, inert: true,
                             step: MoveKeysWalk.Step(rawValue: n) ?? .recovery) { ending in
                    NSLog("movePreview: keys done, %@", ending == .close ? "close" : "receive")
                }
            } else if let preview, let address, preview == "ready" {
                MoveSentence(account: address, inTray: inTray, arrival: .broughtHere)
            } else {
                shown
            }
            #else
            shown
            #endif
        }
        .background { if !inTray { DSPageBackground() } }
        // **MOVE STOPS GROWING AT THE FIRST ACCESSIBILITY SIZE (user,
        // 2026-12-09, "A: cap it").** Past it every deck cut its words
        // ("F…", "Simu…", "Hold to s…"); here each fits whole. One lever,
        // every Move page and the tray, sheets raised from them included.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .task {
            if YourAccountDemo.isOn { return }
            if address == nil {
                let accounts = YourAccountRecovery.accounts()
                recoverable = accounts.first
                // Every account made here keeps a recovery key, so a
                // first run's empty one can stand beside yours.
                if accounts.count > 1 {
                    choosing = true
                    if let best = await YourAccountArrived.best(of: accounts) { recoverable = best }
                    choosing = false
                }
            } else {
                YourAccountKey.ensureRecord()
            }
        }
        .task(id: recoverable?.address) {
            guard let found = recoverable?.address else { return }
            recoverableOn = nil
            recoverableOn = await YourAccountReach.recoverable(found)
        }
    }

    @ViewBuilder private var shown: some View {
        Group {
            // The walk: just created, or raised by Home's "Finish setup" for
            // an account made on the Wallet's first open.
            if arriving {
                before
                    .onAppear {
                        recoverable = YourAccountArrived.shared.found.map { ($0.address, $0.origin) }
                        chrome.moveTall = true
                    }
            } else if let address, walking || walkAgainNow || chrome.moveWalk {
                MoveKeysWalk(account: address, inTray: inTray, step: walkStep) { ending in
                    // **DONE LEAVES, IT DOES NOT OPEN THE MENU.**
                    // Ending the walk swapped this page for the sentence a
                    // beat before the tray left, and a sentence with no verb
                    // raises Move's menu: Done landed on Buy · Earn · Receive.
                    // The tray leaves with the walk still drawn; its dismiss
                    // clears `moveWalk`. Home re-reads the door at once.
                    if ending == .close, inTray {
                        YourAccountFirstOpen.walked(address)
                        chrome.walkClosed += 1
                        chrome.moveTray = false
                        return
                    }
                    walkAgainDone = true
                    chrome.moveWalk = false
                    YourAccountFirstOpen.walked(address)
                    // Done closes Move — it rose over wherever you were —
                    // and Receive opens it there.
                    opening = ending == .receive ? .receive : nil
                    withAnimation(DS.Motion.standard) { walking = false }
                    if ending == .close, inTray { chrome.moveTray = false }
                }
                .transition(.opacity)
                .onAppear { chrome.moveTall = true }
            } else if address != nil, let symbol = chrome.moveStarfishOut {
                // Take a Starfish token out to your account.
                StarfishTakeOutSheet(symbol: symbol, leave: { chrome.moveTray = false })
                    .transition(.opacity)
            } else if address != nil, let symbol = chrome.moveStarfishSwap, StarfishSwap.offers(symbol) {
                // One Starfish token for another, both private.
                StarfishSwapSheet(from: symbol, leave: { chrome.moveTray = false })
                    .transition(.opacity)
            } else if address != nil, let slot = chrome.moveTideIn {
                // A share of a Tide Pool pair, from Earn's Deposit.
                TacitTideJoinSheet(slot: slot, leave: { chrome.moveTray = false }).transition(.opacity)
            } else if address != nil, let slot = chrome.moveTideOut {
                TacitTideLeaveSheet(slot: slot, leave: { chrome.moveTray = false }).transition(.opacity)
            } else if address != nil, let symbol = chrome.moveStarfish {
                // Add to Starfish: from its rows, Send's To, or Earn.
                StarfishDepositSheet(symbol: symbol, leave: { chrome.moveTray = false })
                    // From Send's table, Back is the table.
                    .environment(\.moveBack, PrivateCompare.shared.back.map { draft in
                        {
                            var draft = draft
                            draft.at = Date()
                            PrivateCompare.shared.back = nil
                            PrivateCompare.shared.starfish = false
                            chrome.moveDraft = draft
                            chrome.moveStarfish = nil
                        }
                    })
                    .transition(.opacity)
            } else if address != nil, let n = chrome.moveStarfishLink {
                // A Starfish claim link: give it again, or take it back.
                StarfishLinkSheet(n: n, leave: { chrome.moveTray = false })
                    .transition(.opacity)
            } else if address != nil, let id = chrome.moveStarfishForce {
                // A Starfish spend its leader has not landed, round it.
                StarfishForceSheet(id: id, leave: { chrome.moveTray = false })
                    .transition(.opacity)
            } else if address != nil, let symbol = chrome.moveStarfishReceive {
                // An address any wallet can pay, and finishing what it got.
                StarfishReceiveSheet(symbol: symbol, leave: { chrome.moveTray = false })
                    .transition(.opacity)
            } else if address != nil, chrome.moveStarfishMove {
                // TAC from Tacit's first chain into Starfish.
                StarfishMoveSheet(leave: { chrome.moveTray = false })
                    .transition(.opacity)
            } else if let address {
                // The account exists: the page is the sentence,
                // no head — it is this phone's account, there is no other.
                MoveSentence(account: address, inTray: inTray, arrival: arrival, opening: opening,
                             asked: MoveSentence.asked(chrome.moveAsk), privately: chrome.movePrivately,
                             lending: chrome.moveLend, aztecPrivately: chrome.moveAztec,
                             railgunPrivately: chrome.moveRailgun, tacitOut: chrome.moveTacitOut, tacitIn: chrome.moveTacitIn, tacitFarm: chrome.moveTacitFarm, poolsSwap: chrome.movePoolsSwap)
                    // This page redrawing (the ask cleared, a flag put
                    // away) never redraws the sentence: what it was opened
                    // with only seeds its state (`MoveSentence.==`).
                    .equatable()
                    .transition(.opacity)
            } else if let mode = chrome.movePrivately, PrivateMove.available {
                // No account yet, so no other verb can be tapped: Send's
                // private sentence under its one word. With no public send
                // here, the switch off is the deposit, and picking someone
                // else is the switch on.
                MovePrivateSentence(move: privateMove, inTray: inTray, leave: { why in
                    privateMove.mode = why == .switchOff ? .deposit : .send
                }) {
                    // The sentence's first word, not a choice.
                    MoveWord(String(localized: "Send"), ink: DS.textPrimary)
                }
                .onAppear { privateMove.mode = mode }
            } else if chrome.moveAsk == MoveMenu.Verb.receive.rawValue, PrivateMove.freshAvailable {
                // No account yet: Receive is Privacy Pools alone, which never
                // needs your account.
                ReceiveWithoutAccount(inTray: inTray)
            } else {
                before
                    .onAppear { chrome.moveTall = true }
            }
        }
    }

    /// Your account came through iCloud Keychain after this phone had made
    /// another: Needs you opened the page that takes it.
    private var arriving: Bool { chrome.moveArrived && (YourAccountArrived.shown || declined) }
    /// The tray leaves with this page still drawn: the sentence under it
    /// raises Move's menu.
    @State private var declined = false

    @State private var walkAgainDone = false
    private var walkAgainNow: Bool {
        #if DEBUG
        return Self.walkAgain && !walkAgainDone
        #else
        return false
        #endif
    }
    private var walkStep: MoveKeysWalk.Step {
        #if DEBUG
        if walkAgainNow { return MoveKeysWalk.Step(rawValue: UserDefaults.standard.integer(forKey: "keysStep")) ?? .recovery }
        #endif
        // The walk opens on what the wallet holds.
        return .intro
    }

    // MARK: Before the account exists

    /// **CREATE AND RECOVER IN THE SENTENCE (user: "should we look at
    /// the account create recover etc flows now"; "build it").** One shape
    /// for both: "Your account [ …3416 ] / on <the networks>." No verbs yet,
    /// because none can be tapped; one line of small print; one act at the
    /// foot, where Swap, Send and Share stand.
    private var before: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // The sentence as one flow of clauses: the account,
                // then "on" the networks, wrapping between them.
                MoveFlow {
                    MoveClause {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                            MoveWord(String(localized: "Your account"))
                            if let recoverable {
                                MoveWord(YourAccount.short(recoverable.address), ink: DS.moveInk)
                            }
                        }
                    }
                    // Creating, every network; recovering, only where the
                    // recovery key can bring it.
                    // A found account whose networks read back empty names
                    // none: "on ." was drawn (user, 2026-11-13).
                    if recoverable == nil || recoverableOn?.isEmpty != true {
                        MovePhrase(recoverable == nil
                                   ? YourAccountReach.words(YourAccountOp.networks.filter { !$0.isTest })
                                   : recoverableOn.map(YourAccountReach.words) ?? "…",
                                   glue: String(localized: "on"),
                                   ink: recoverable != nil && recoverableOn == nil ? DS.textTertiary : DS.textPrimary)
                    }
                }
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    if let recoverable {
                        Text(verbatim: recoverable.address)
                            .dsText(.mono15)
                            .foregroundStyle(DS.textSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        // What a person needs: it is theirs, it is
                        // here, and the one real consequence.
                        (arriving
                         ? Text("From iCloud Keychain. Replaces the empty account; your other \(ThisDevice.name) stops sending.")
                         : Text("From iCloud Keychain. Your other \(ThisDevice.name) stops sending."))
                            .dsText(.body20).foregroundStyle(DS.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        // The one fact that decides the tap; the rest
                        // is said once the account exists. "Approves every
                        // move", not "signs": signing is crypto's word, and a
                        // move is the app's — swap, send, buy, a key or a
                        // limit changed.
                        Text("Face ID approves every move.")
                            .dsText(.body20).foregroundStyle(DS.textSecondary)
                        // What Create makes, drawn before it exists:
                        // each network at the picker's row.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(YourAccountOp.networks.filter { !$0.isTest }, id: \.chainId) { network in
                                HStack(spacing: DS.Space.s3) {
                                    if let mark = MoveSentence.networkMark(chainId: network.chainId) {
                                        Image(mark)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: MoveSentence.listMark, height: MoveSentence.listMark)
                                            .clipShape(Circle())
                                            .accessibilityHidden(true)
                                    }
                                    Text(verbatim: network.name)
                                        .dsText(MoveSentence.choiceRung)
                                        .foregroundStyle(DS.textPrimary)
                                }
                                .frame(minHeight: MoveSentence.listRowHeight)
                            }
                        }
                        // The sentence already says them aloud.
                        .accessibilityHidden(true)
                    }
                    if let note {
                        Text(verbatim: note.text)
                            .dsText(.body20)
                            .foregroundStyle(note.failure ? DS.attentionInk : DS.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, DS.Space.s4)
            }
            .padding(.horizontal, inTray ? DSRoomChassis.leadInset - DS.Space.s4 : DSRoomChassis.leadInset)
            .padding(.top, inTray ? DS.Space.s8 : DS.Space.s6 + DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { beforeFoot }
    }

    /// The one act, at the trailing edge; recovering, a quiet choice beside it.
    private var beforeFoot: some View {
        HStack(alignment: .firstTextBaseline) {
            if recoverable != nil, arriving || !YourAccountKey.holdsRecord {
                Button {
                    if arriving {
                        declined = true
                        YourAccountArrived.keep()
                        chrome.moveTray = false
                    } else {
                        create()
                    }
                } label: {
                    (arriving ? Text("Not this one") : Text("New account"))
                        .dsText(.heading20)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minHeight: 48)
                }
                .buttonStyle(RowPress())
                .disabled(creating)
            }
            Spacer(minLength: DS.Space.s3)
            Button {
                if let recoverable { recover(recoverable) } else { create() }
            } label: {
                Text(verbatim: creating
                     ? (recoverable == nil ? String(localized: "Creating…") : String(localized: "Setting up…"))
                     : (recoverable == nil ? String(localized: "Create") : ThisDevice.use))
                    .dsText(.heading34)
                    .foregroundStyle(creating || choosing ? DS.textTertiary : DS.moveInk)
                    // One line, as every foot verb is.
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(minHeight: 48, alignment: .trailing)
            }
            .buttonStyle(RowPress())
            .disabled(creating || choosing)
        }
        .padding(.horizontal, inTray ? DSRoomChassis.leadInset - DS.Space.s4 : DSRoomChassis.leadInset)
        .modifier(MoveFootClearance(inTray: inTray))
        .background { if inTray { DS.surfaceSheet } else { DSPageBackground() } }
    }

    /// Take the account onto this phone: a new key here, then the recovery
    /// key moves each network the account is on to it.
    private func recover(_ found: (address: String, origin: String)) {
        #if DEBUG
        if preview != nil || found.origin == "sample" { NSLog("movePreview: recover is inert"); return }
        #endif
        guard !creating else { return }
        creating = true
        let leaving = arriving ? address : nil
        Task {
            // Read again at the tap: money may have come in since it was
            // offered, and the key to it would leave with the account.
            if let leaving, await !YourAccountArrived.isEmpty(leaving) {
                note = (String(localized: "This account isn't empty any more. Send its money out first."), true)
                creating = false
                return
            }
            do {
                // This phone's own account, reinstalled: its keys already sign.
                guard let index = try YourAccountKey.adopt(address: found.address, origin: found.origin) else {
                    arrival = .broughtHere
                    withAnimation(DS.Motion.standard) { address = found.address }
                    note = (ThisDevice.ready, false)
                    creating = false
                    return
                }
                // Every network asked at once, kept in their order.
                var answers: [Int: Bool?] = [:]
                await withTaskGroup(of: (Int, Bool?).self) { group in
                    for net in YourAccountOp.networks {
                        group.addTask { (net.chainId, try? await YourAccountChain.isDeployed(net, found.address)) }
                    }
                    for await (id, deployed) in group { answers[id] = deployed }
                }
                var targets: [YourAccountOp.Network] = []
                var failed: [String] = []
                for net in YourAccountOp.networks {
                    switch answers[net.chainId] ?? nil {
                    case true?: targets.append(net)
                    case false?: break
                    case nil: failed.append(String(localized: "\(net.name) did not answer"))
                    }
                }
                failed += await MoveRecovery.move(targets, to: index)
                if let leaving { YourAccountArrived.took(leaving: leaving) }
                WalletStore.shared.add(found.address, label: WalletStore.yourAccountName)
                arrival = .broughtHere
                    withAnimation(DS.Motion.standard) { address = found.address }
                if failed.isEmpty {
                    note = (ThisDevice.ready, false)
                    // Brought back is felt, as made is.
                    DSHaptic.success()
                } else {
                    note = (failed.joined(separator: " · "), true)
                }
            } catch {
                note = (String(localized: "Couldn't make a key on this device"), true)
            }
            creating = false
        }
    }

    private func create() {
        #if DEBUG
        if preview != nil { NSLog("movePreview: create is inert"); return }
        #endif
        creating = true
        do {
            let made = try YourAccountKey.create()
            // Followed in the Wallet from the start, so its balance and moves
            // land where every account's do.
            WalletStore.shared.add(made, label: WalletStore.yourAccountName)
            walking = true
            withAnimation(DS.Motion.standard) { address = made }
            DSHaptic.success()
        } catch {
            #if DEBUG
            NSLog("moveCreate| failed: %@", String(describing: error))
            #endif
            note = (String(localized: "Couldn't create the account on this device"), true)
        }
        creating = false
    }
}
