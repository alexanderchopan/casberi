import SwiftUI
import Observation

/// Shell chrome state — scrolling down minimizes the bottom bar (labels fold,
/// the glass tightens); scrolling up blooms it back. Chrome yields to content;
/// the glass visibly reforms (iOS 26 grammar).
@Observable
final class ShellChrome {
    /// Read by `AgentBar` (its words fold, the glass hugs its two controls) and
    /// by `SourceChips` + the strip's top padding (56→48 chips, s6→s2 of air).
    ///
    /// This was written by every feed page and read by NOBODY from the day the
    /// tab bar it was built for was dropped (2026-07-13) until 2026-07-30 — the
    /// doc comment above described a behaviour the app hadn't had in months,
    /// while each page still paid for the scroll observer that computed it.
    var minimized = false
    /// The dock's fold as a CONTINUOUS value (2026-09-05): 0 at rest, 1
    /// folded, and anything between while a finger is on the feed.
    ///
    /// **The fold tracks the scroll; it no longer flips on its direction.**
    /// `minimized` was a boolean written the moment the offset moved four
    /// points either way, then animated over a quarter second — so the dock
    /// could never sit half-folded under a slow drag, and a scroll that
    /// reversed within that window blinked the chrome twice. This is the
    /// distance scrolled since the fold last rested, divided by one chip's
    /// height (`foldTravel`), and the leaf views that draw the dock — the
    /// strip's mark sizes, the bar's own size, the slab's air — read it
    /// directly, so a finger moving 20pt moves the dock a third of the way.
    /// `settleFold` snaps to whichever end is nearer when the scroll goes
    /// idle, on the standard spring.
    ///
    /// `minimized` survives as the boolean the fold implies, with hysteresis
    /// (`foldOn`/`foldOff`), for the readers that are on or off by nature —
    /// the bar's teaching words, a face rail's compact step, the keyboard
    /// walk. It is written only when it changes, so those readers are not
    /// invalidated on every tick the way the fold's own readers are.
    ///
    /// Read from the LEAF that draws, never from a shell body: `RootShell`
    /// and `MainSurface` are the two most expensive bodies in the app, and a
    /// value written on every scroll frame must not be a dependency of
    /// either. `DSDock.SeatInset` exists for exactly
    /// that — a padding that follows the fold, evaluated in a modifier of its
    /// own.
    var fold: CGFloat = 0
    /// Whether the visible room's scroll is moving — a finger on it, or a
    /// deceleration still running (PERF 2026-09-08). Written by the phase
    /// observer below, twice per scroll rather than per frame. Read from a
    /// TASK, never a body: the one reader is `MainSurface.releaseSwipeBudget`,
    /// which holds a room's full materialisation until the finger is still.
    /// Observation-ignored so that rule is mechanical — a body reading it
    /// would simply never update.
    ///
    /// **RESET ON EVERY ROOM CHANGE AND WHEN ITS SCREEN LEAVES (2026-09-09,
    /// user: "the nav bar is now very laggy").** The observer only ever saw
    /// its own screen's phases, and a screen swapped out mid-deceleration —
    /// a chip tapped while the feed was still settling, Settings popped
    /// while it was still moving — never delivers its `.idle`. So the flag
    /// stuck at `true`, and from then on EVERY room reached from the dock
    /// waited the full `stillnessCapMs` with its head declined and its rows
    /// bounded, then paid its unbounded build three seconds after arriving,
    /// at whatever the finger was doing by then. It stayed stuck until a
    /// feed scroll ran to idle, which a person flicking through rooms never
    /// does. `MainSurface.land` clears it for the arriving room, and
    /// `minimizesChrome` clears it on `onDisappear`.
    @ObservationIgnored var scrolling = false
    /// Whether the DOCK is in hand — a finger on the strip, or its flick still
    /// running (2026-09-09). Written by the strip's finger tracker and its
    /// own scroll-phase observer, only when the value changes; read from the
    /// same task as `scrolling` and nowhere else. The budget's lift is the
    /// room's biggest single build, and a person who has just landed in a
    /// room is very often already sliding the dock to the next one: landing
    /// that build under the strip's motion is precisely the nav-bar hitch it
    /// reads as. Bounded by the same cap, so a hand that never leaves the
    /// dock still gets its head.
    @ObservationIgnored var dockBusy = false

    /// **Whether a real SOFTWARE keyboard is over the bottom edge** (prd §865
    /// amendment, 2026-09-21 — measured on the simulator, which §865 was
    /// written without).
    ///
    /// §865 ruled that one `ignoresSafeArea(.keyboard, edges: .bottom)` on
    /// each of the dock's two layers replaced the flag this is. **On the
    /// SEAT it does** — that half is a layer of `RootShell`'s ZStack, and
    /// pinning it to the true bottom (`dsStaysUnderKeyboard`) needs nothing
    /// else. **On the BAND it cannot**, and the reason is structural rather
    /// than a spelling:
    ///
    ///   * The band is the content of a `.safeAreaInset(edge: .bottom)`. That
    ///     inset both RESERVES its height on the content and POSITIONS it, so
    ///     an opt-out applied inside the content cannot move it — the mount
    ///     has already been compressed by the keyboard. That is why the
    ///     shipped §865 changed nothing at all: the band rose onto the entry
    ///     field exactly as reported, on all four fields.
    ///   * Applied at the MOUNT instead, it strips the keyboard inset from the
    ///     whole surface — the scroll view included. Measured: the agent
    ///     room's chat entry then came to rest at the true bottom edge with
    ///     its baseline UNDER the keyboard. That is §865's own "THE EDGE
    ///     WIDENS" failure, reached from the other side.
    ///
    /// So the band's height is what has to yield: while a keyboard is up the
    /// band reserves NOTHING and draws nothing, which is indistinguishable
    /// from being covered and is what makes the field sit directly on the
    /// keyboard rather than a dock's height above it.
    ///
    /// **The height floor is load-bearing, not a precaution.** An iPad
    /// hardware keyboard posts the same notices for its shortcut bar, which is
    /// a strip ~55pt tall over the bottom edge; without the floor that strip
    /// would fold the dock away on every tap into a field. `keyboardFloor` is
    /// deliberately above it and well below any software keyboard.
    ///
    /// **Not written on Mac**, which posts no keyboard notices at all — the
    /// rail replaces the dock there and nothing in this reaches it.
    var keyboardUp = false

    /// Above an iPad shortcut bar, below any software keyboard (see
    /// `keyboardUp`).
    static let keyboardFloor: CGFloat = 120
    /// One chip's height: the scroll distance that folds the dock completely.
    static let foldTravel: CGFloat = 56
    /// Under this offset the dock is always open — the top of a room keeps
    /// its chrome, as it always has.
    static let foldFloor: CGFloat = 60
    /// The boolean's hysteresis, so it cannot chatter around the midpoint.
    static let foldOn: CGFloat = 0.6
    static let foldOff: CGFloat = 0.4

    /// When `minimized` last flipped. Observation-ignored on purpose: it is
    /// written from a scroll callback, and an observable write there would
    /// invalidate every reader of this object on every fold.
    @ObservationIgnored var chromeSettledAt: TimeInterval = 0

    /// One scroll sample from the active room — see `minimizesChrome`.
    func trackFold(offset new: CGFloat, from old: CGFloat, remaining: CGFloat) {
        let delta = new - old
        guard abs(delta) > 0.5 else { return }
        if new <= Self.foldFloor {
            applyFold(0, animated: true)
            return
        }
        // The inset clamp, not the finger: folding shrinks the dock, which
        // lowers the scroll view's maximum offset, and at the very end of the
        // content UIKit moves the offset UP to meet it — which arrives here as
        // an upward scroll. A fold that unfolded on its own consequence would
        // oscillate at the bottom of every room; that is what the old settle
        // window guarded, made continuous.
        if remaining < 2 && delta < 0 { return }
        applyFold(min(1, max(0, fold + delta / Self.foldTravel)), animated: false)
    }

    /// The scroll went idle: rest at whichever end is nearer.
    func settleFold() {
        guard fold > 0, fold < 1 else { return }
        chromeSettledAt = Date.timeIntervalSinceReferenceDate
        withAnimation(DS.Motion.standard) { applyFold(fold >= 0.5 ? 1 : 0, animated: false) }
    }

    private func applyFold(_ value: CGFloat, animated: Bool) {
        if fold != value {
            if animated { withAnimation(DS.Motion.standard) { fold = value } } else { fold = value }
        }
        let down = minimized ? value > Self.foldOff : value >= Self.foldOn
        if minimized != down {
            chromeSettledAt = Date.timeIntervalSinceReferenceDate
            withAnimation(DS.Motion.standard) { minimized = down }
            // The fold reached an end (2026-09-06, the haptic grammar): the
            // hysteresis crossing is the one moment the dock is felt to
            // land, in either direction, and once per crossing by
            // construction.
            DSHaptic.snap()
        }
    }

    /// The pager's LIVE drag (2026-09-05): the finger's horizontal travel
    /// while a page turn is in progress, in points, and the same travel as a
    /// share of one chip's pitch, signed toward the neighbour it is heading
    /// for (+1 = the next chip along). The room follows `pageDragX`
    /// (`MainSurface.PagerDrag`) and the strip's selection follows
    /// `pageDragProgress`, so the ring is seen leaving for the chip the swipe
    /// will land on before the finger lets go. Both are written on every
    /// touch move and read only by the leaf views that draw them — never by
    /// a shell body (see `fold`). `go(to:)` resets both in the transaction
    /// that commits the turn; a swipe that stops short springs them home.
    var pageDragX: CGFloat = 0
    var pageDragProgress: CGFloat = 0
    /// The chip the swipe is heading for, while a drag is in progress — the
    /// CARD underneath (`MainSurface.PagerCover`) wears its mark and word, so
    /// the next room is seen before the finger lets go (2026-09-06, the
    /// carousel: user "if you swiped on the screen the rooms change like
    /// swiping tinder cards … so the feed feels more like a carousel").
    var pageDragTarget: String? = nil
    /// **EVERY PAGE SWIPES RIGHT TO ITS PARENT (prd §1814).** The word the
    /// page on screen goes back to inside its own room, the grey name its
    /// title leads with ("Home" over Positions, the app over one of its
    /// lists); nil where the page has no parent or its parent is another
    /// place, which the pager walks to itself. The phone's active
    /// `FeedScreen` publishes it.
    var pageBackWord: String? = nil
    /// Bumped by a swipe right that goes back inside a room: the active
    /// screen takes its title's own way back (`FeedScreen.clearRoomPick`).
    var swipeBack = 0
    /// The swipe's target while it heads for `pageBackWord`: no room's name.
    static let backTarget = "you:back"
    /// True for the beat that commits a swipe: the card underneath slides
    /// the rest of the way to rest instead of tracking a finger that is gone.
    var pageDragCommitted = false
    /// The pager's frame in window space — where a room's last look is
    /// measured for the cover's travel (`RoomSnapshots`, its other reader,
    /// is deleted since prd §898). Layout, not state: written on
    /// geometry change, never a reason to re-render.
    @ObservationIgnored var pagerFrame: CGRect = .zero

    // `scrub: DockScrub?` — the chip under a scrubbing finger, published for
    // the caption above the slab — is DELETED with `DockScrubCaption` (prd
    // §662b, 2026-09-09). The scrub is the strip's own state again
    // (`SourceChips.scrubbing`), which is also one fewer shell-wide write per
    // chip the finger crosses.

    /// The centre, in window space, of the chip whose folder is open
    /// (2026-09-05, the Mac-dock folder): `DockSpringRow` grows out of this
    /// point and points its tail at it. Written by the strip on the tap that
    /// opens a folder, before `openFolder` is set.
    var folderAnchorX: CGFloat = 0

    /// A category's folder asked to spring from somewhere that is not its own
    /// chip — the capsule's lead seat (prd §754). The STRIP answers it, and it
    /// has to: the tail lands on the category's chip, and the chip's centre is
    /// the strip's geometry (`SourceChips.anchorX(for:)`), which nothing above
    /// it can compute. Same hop, same reason, as `sourceRequest` — cleared by
    /// the reader.
    var folderRequest: String?

    /// The rooms tray is up (prd §930): the phone's one navigation surface,
    /// opened and closed by the face in the dock's seat. A layer of
    /// `RootShell`'s stack (`RoomsTray`), so the seat stays above it and the
    /// same tap that opened it closes it (§705's toggle, one size up).
    /// Search is Library's field (prd §1715): bumped, Library focuses it —
    /// the Mac's ⌘F, the Feed's "an app" way in.
    var librarySearch = 0
    /// Move, raised as a tray from its tab (prd §1442): an act, not a place.
    var moveTray = false {
        didSet { if moveTray, !oldValue { moveRaisedAt = Date() } }
    }
    /// When Move was last raised, for "tap → page drawn" (`PerfReadings`,
    /// prd §2007); taken by the page that draws.
    @ObservationIgnored var moveRaisedAt: Date?
    /// Move's verbs stand over the page, above its button (prd §1852): the
    /// phone's menu, in place of the tray's first page.
    /// Raising it starts what Move will read (`MoveWarm`), so the reads run
    /// while a verb is picked rather than from the page's first frame.
    var moveMenu = false {
        didSet { if moveMenu, !oldValue { Task { @MainActor in MoveWarm.start() } } }
    }
    /// The verb the menu asked Move's tray to open on (`MoveMenu.Verb`'s raw
    /// value). Read once by the tray, cleared when it leaves.
    var moveAsk: String?
    /// Move's sheet is whole (prd §1681): a word's choices or the keys are
    /// open, or an account is being made. Short at rest.
    var moveTall = false
    /// Move raised onto the setup walk (prd §1741): Home's "Finish setup",
    /// for an account made on the Wallet's first open. Cleared when the walk
    /// ends or the tray leaves.
    var moveWalk = false
    /// Move raised onto your account as iCloud Keychain brought it (prd
    /// §2042, `YourAccountArrived`). Cleared when the tray leaves.
    var moveArrived = false
    /// Bumped when the setup walk closes, so Home's Account door re-reads
    /// `YourAccountFirstOpen.setupPending` (a defaults key no view observes).
    var walkClosed = 0
    /// Move opens on Send, privately (prd §1554): Holdings' Private header
    /// sends to your private balance, a private row sends from it with the
    /// switch on. Cleared when the tray closes.
    var movePrivately: PrivateMove.Mode?
    /// Move raised onto your private account on Aztec (prd §1718): Holdings'
    /// Aztec placeholder opens the deposit, as `movePrivately` opens
    /// Privacy Pools'. Cleared when the tray leaves.
    var moveAztec: AztecMove.Mode?
    /// Move raised onto a Railgun token (prd §1721): a Holdings row takes it
    /// back to your account. Cleared when the tray leaves.
    var moveRailgun: RailgunMove.Opening?
    /// Move raised onto a swap inside Privacy Pools, by the token it sells
    /// (2026-12-14): Holdings' private row, or a failed one's capsule.
    /// Cleared when the tray leaves.
    var movePoolsSwap: String?
    /// Move raised onto Tacit's Send: Holdings' private TAC row's page
    /// (back to public, or to another Tacit account). Cleared when the tray leaves.
    var moveTacitOut = false
    /// Move raised onto Withdraw from a Tacit farm (prd §2006), by its pool's
    /// LP-share asset id: a farm row in Holdings, or its capsule. Cleared
    /// when the tray leaves.
    var moveTacitFarm: String?
    /// Move raised onto Tacit's Make private: a failed one's capsule (prd
    /// §2005). Cleared when the tray leaves.
    var moveTacitIn = false
    /// Add to Starfish, Tacit's second chain (2026-12-16), by the token
    /// added: ETH, or TAC, DAI or wstETH bought with ETH (2026-12-17).
    var moveStarfish: String?
    /// Move TAC from Tacit's first chain into Starfish (2026-12-17).
    var moveStarfishMove = false
    /// Take a Starfish token out to your account, by its symbol.
    var moveStarfishOut: String?
    /// Move opens on Lend (prd §1674): a lent row in Holdings takes it back.
    /// Cleared when the tray closes.
    var moveLend: LendMove.Mode?
    /// The sentence Move was holding when the tray closed (prd §1586): a
    /// swipe down is not a cancel, so the next open picks it up. Memory
    /// only, and only for a few minutes.
    var moveDraft: MoveSentence.Draft?
    /// Which face of the Settings screen a You tile asked for (prd §1207
    /// item 9): Sources or Casberi's own options. Read and cleared there.
    var settingsPick: SettingsFace?
    /// Which face the Sources page opens on: the master list, or Casberi's
    /// own options (its first row, prd §1231).
    enum SettingsFace { case sources }
    /// THE FEED IS ONE SCROLL (prd §1208): a category the tray, a widget or
    /// a link asked for, which the Feed scrolls to and clears.
    var feedJump: String?
    /// The last request the phone routed into the Feed or a sheet, so a door
    /// that retries (`casberi://room`) knows it landed.
    var routedRequest: String?
    /// A page composed from search words (prd §1209), risen as a sheet.
    var pivot: PivotQuery?
    /// The face pressed on the Feed (prd §1280): the Feed returns to its top.
    var feedTop = 0
    /// **THE PAGE'S TITLE RIDES THE BAR ONCE IT SCROLLS AWAY (prd §2070,
    /// user: "i like B a lot").** Set by the page in front whose title row
    /// has left the top edge; drawn to Move's left (`BandTitleView`).
    var bandTitle: BandTitle?
    /// The bar's title's last name pressed: the page returns to its top.
    var bandTitleTop = 0

    /// The one transient message surface — the glass toast above the bar.
    /// Any screen can flash an outcome ("On your list", "Copied", a denial);
    /// the shell renders it, so feedback looks the same everywhere.
    var toast: String?
    /// An optional action riding the toast ("Undo" on a drop-capture). Cleared
    /// with the toast.
    var toastAction: ToastAction?

    struct ToastAction {
        let label: String
        let run: () -> Void
    }

    /// The capture flight (§1 polish): a proxy card flies from the capture
    /// point to the Feed tab. RootShell renders it; saves set it.
    struct Flight: Identifiable {
        let id = UUID()
        let kind: ThingKind
        let title: String
    }
    var flight: Flight?

    /// The "All" chip's frame in global space, reported by SourceChips so the
    /// flight knows where to land.
    var feedTabFrame: CGRect = .zero

    /// Bumped when the active chip is tapped again — the surface pops
    /// everything (pushed screens, sheets) back to its root (the tab era's
    /// "re-tap to pop" habit, now the "re-tap the active chip" habit).
    /// **WHICH FOLDER IS OPEN (prd §591 amendment, 2026-09-03, user: "maybe
    /// you should be able to tap the active category chip to make the second
    /// row go away, so that it really behaves like a dock" — "with folders").**
    ///
    /// A chip in the dock is a folder and the row above the strip is what is
    /// inside it: a category's venue switcher and face rail, or — for the
    /// octopus, which is the dock's first chip — the four doors that are not a
    /// feed. One row, one folder, so the two can never stack.
    ///
    /// **A FOLDER TAP DOES NOT CHANGE THE ROOM (user, 2026-09-03: "if you tap
    /// a folder on mac dock for example it doesn't switch what is on your
    /// screen").** Tapping a category chip opens its sources above the strip
    /// and leaves the feed exactly where it was; tapping it again closes them;
    /// only picking one of those sources moves you. "All" is not a folder and
    /// still switches on its own tap, because there is nothing inside it to
    /// open.
    ///
    /// I argued for the opposite first — that a category chip is a room you
    /// have been in and the app already knows which venue (§351's landing
    /// rule), so making you re-pick costs a tap and throws that knowledge away.
    /// The user's answer is the one recorded above, twice, and it is the
    /// stronger reading of the metaphor the whole dock is built on: a folder
    /// that launches something when you open it is not a folder.
    ///
    /// **The room's own folder OPENS ON ARRIVAL and closes on a re-tap.** The first cut
    /// defaulted closed, reasoning that a folded chip already wears its active
    /// venue's mark (§351) so the row was a picker rather than a label. A
    /// second session's user read the missing switcher as the app being broken,
    /// and the user's own correction settled it: *"you can't get to kalshi
    /// without first tapping markets anyways"* — the tap that takes you into a
    /// category is the tap that shows its contents, so nobody reaches a venue
    /// without having seen the row it lives in. `MainSurface` resets this to
    /// `.room` on every source change; only a deliberate re-tap on the chip you
    /// are standing on closes it, and only until you leave.
    ///
    /// **§357 is NOT overturned** — it is enforced one level up, in
    /// the room's face rail (prd §750: shown whenever there is more than one to pick); a live person scope keeps the room's
    /// row open whatever this says, because a filter you are standing in must
    /// show you that you are in it and must show its own exit.
    enum OpenFolder: Equatable {
        /// A category's own sources, by category name. The row shows THAT
        /// category's venues whether or not you are standing in it, which is
        /// what makes a folder a folder: you can look inside Social from
        /// GitHub without leaving GitHub.
        case category(String)
        // `.doors` — the octopus's folder — is DELETED (prd §697,
        // 2026-09-11). With the ask deprecated it held Settings and
        // Accounts, which stand in the dock's leading seat now
        // (`DockDoors`), so there is no second kind of folder any more: a
        // folder is a category's sources, full stop.
    }

    var openFolder: OpenFolder? = nil

    var popHome = 0


    /// Which watched wallet the Wallet CATEGORY is scoped to — nil = all of
    /// them (prd §356, 2026-08-11). Holds the RESOLVED-or-watched spelling the
    /// user's own list carries; matched through `WalletStore.scopeMatches`,
    /// never a raw compare (things are stamped with resolved hex while the
    /// scope is the watched spelling).
    ///
    /// **It lives here rather than on `FeedScreen` because it has to survive a
    /// room change.** `MainSurface` renders one `FeedScreen(source:)` carrying
    /// `.id(filter.source)`, so every move between Wallets / Peer / Privacy
    /// Pools / Railgun DESTROYS the screen and its `@State` with
    /// it — which is exactly why scoping used to be possible in the balance
    /// room alone and evaporated the moment you left it. A scope is a property
    /// of the category, not of one room in it.
    ///
    /// Cleared when the watched list can no longer honour it (a scoped wallet
    /// removed, or the list falling back to one) — a scope pointing at a gone
    /// wallet is a feed with no rows and no way to explain itself.
    var walletScope: String? {
        didSet {
            // An app with no pick is never a scope (prd §1738): a hook or an
            // old door that names it reads as All, or the Wallet stood on a
            // pick no menu row and no rows could honour (seen: an empty box).
            if let seat = RoomAccounts.seat(walletScope, in: CategoryFold.walletRoom), !seat.picks {
                walletScope = nil
                return
            }
            if walletScope != oldValue {
                walletPickLanding = walletScope != nil
                walletScopeChangedAt = .now
            }
        }
    }

    /// When the pick last changed, so a count settling after it is no beat
    /// (prd §1618 item 8).
    @ObservationIgnored var walletScopeChangedAt = Date.distantPast

    /// A Wallet pick not yet landed: Home turns to Activity once if the
    /// pick has nothing on Home (prd §1615 item 6). Never observed; Home reads it.
    @ObservationIgnored var walletPickLanding = false

    /// The app picked in every other merged room (prd §1050k), keyed by room
    /// and held as a `RoomAccounts` scope id — the Wallet keeps `walletScope`,
    /// which also holds addresses. Here for `walletScope`'s reason: the room
    /// remounts when its pick changes the screen it shows.
    var mergedScope: [String: String] = [:]

    /// The pick a merged room's menu holds: an address or an app in the
    /// Wallet, an app anywhere else.
    func roomScope(_ room: String) -> String? {
        room == CategoryFold.walletRoom ? walletScope : mergedScope[room]
    }

    /// A door that named a folded app lands in its merged room, scoped to it.
    /// An app with no pick (prd §1738) lands on the Wallet section that
    /// already holds its money, on All.
    func pickSeat(_ seat: RoomAccounts.Seat, in room: String) {
        switch seat.landing {
        case .pick: break
        case .privateHoldings:
            walletScope = nil
            landWallet(on: .home)
            MainActor.assumeIsolated { HoldingsFold.shared.show(.privately) }
            return
        case .yourAccount:
            walletScope = nil
            // Your account's page where there is one; else the Wallet's Home,
            // whose Needs you holds a watched Safe's queue.
            landWallet(on: YourAccountDemo.shownAddress == nil ? .home : .yourAccount)
            return
        case .activity:
            walletScope = nil
            landWallet(on: .activity)
            return
        }
        let id = RoomAccounts.scopeID(seat)
        if room == CategoryFold.walletRoom {
            walletScope = id
        } else if mergedScope[room] != id {
            mergedScope[room] = id
        }
    }

    /// THE ACCOUNT RAIL, PUBLISHED TO THE SHELL (prd §750, 2026-09-15, user:
    /// "should we put the wallets row of accounts on a third row above the tab
    /// bar like we do for socials? … like on farcaster and bluesky").
    ///
    /// A wallet-family room (`DSRoomScopeChrome`) publishes its accounts here
    /// and `MainSurface.roomControls` draws them as a `FaceScopeRail` above the
    /// dock, exactly where the social rail sits — §357's rule: a control that
    /// persists across a room change mounts on the shell, never inside the
    /// `.id()` subtree it commands. Keyed by SOURCE so a room being torn down
    /// cannot clear the room being built: a swipe fires the old room's
    /// `onDisappear` after the new room's `onAppear`, and an unkeyed clear
    /// there would blank the rail one swipe in two.
    var accountRail: AccountRail?

    /// Follow a wallet, asked for by the rooms tray's Wallet folder (prd
    /// §1133) from whatever room was showing; the Wallet raises its tray
    /// once it stands, and clears this.
    var walletFollowPending = false
    /// The watched token the Wallet's token page shows (prd §1632).
    var watchedTokenID: String?

    /// Words the tray's search hands to the sheet it opens (Watch a wallet),
    /// typed into its field on appear and cleared there.
    var searchDraft: String?

    struct AccountRail: Equatable {
        let source: String
        let slots: [DSAccountSlot]
        let scope: String?
        /// The room's own pick — each room writes a different scope, so the
        /// rail carries the room's handler rather than the shell learning five
        /// key paths.
        let onPick: (String?) -> Void
        /// An act the pill's list leads with (prd §1107: the Wallet's "Watch
        /// a wallet"). Compared by its word: the closure has no identity.
        var action: DSRoomAction? = nil

        static func == (a: AccountRail, b: AccountRail) -> Bool {
            a.source == b.source && a.slots == b.slots && a.scope == b.scope
                && a.action?.title == b.action?.title
        }
    }

    /// Which READING of the wallet room is on screen (prd §483, 2026-08-26) —
    /// nil until the room resolves one, then whatever was last picked.
    ///
    /// **Here rather than on `FeedScreen` for `walletScope`'s reason exactly**:
    /// the screen carries `.id(filter.source)`, so its `@State` dies on every
    /// room change, and the control that sets this is shell-mounted (§357) so
    /// it would outlive the state it drives. The two properties are separate
    /// because they answer different questions — `walletScope` is WHOSE money,
    /// this is WHICH reading of it — and either can change without the other.
    ///
    /// **It is NOT persisted across launches, unlike `CategoryFold.landing`.**
    /// That room remembers because its venues are separate watchlists and
    /// reopening on Tokens for somebody who lives in Stocktwits costs a tap on the
    /// very first tap. These are facets of ONE subject and `activity` is the
    /// room's front door — every other room in this app opens on its feed, and
    /// a wallet that reopened on Permissions three days after you last looked
    /// at an approval would be answering a question nobody asked.
    ///
    /// Not cleared on a room change on purpose: the wallet CATEGORY spans
    /// several rooms (§356) and a reading survives moving between them, the
    /// same span `walletScope` keeps. `WalletSection.resolve` handles the case
    /// where the remembered scope's content has since gone.
    var walletSection: WalletSection? {
        didSet { traceWalletPage(from: oldValue) }
    }

    /// **A WALLET PAGE GOES BACK TO WHERE YOU OPENED IT (prd §1827, user:
    /// "if i am on needs you and i swipe right it takes me to home not to
    /// activity. for all pages").** `WalletSection.parent` is a fixed map
    /// drawn for §1480's tiles, and since §1807 the pages open from other
    /// places: Needs you and Money from Activity, Following from Account.
    /// So the room keeps the pages you walked through: `walletTrail` holds
    /// the pages under the one on screen, oldest first, and `walletTrailRoot`
    /// says where the first came from. The title's grey word and the swipe
    /// right both read `walletBackStep`; the fixed map answers only for a
    /// page opened from outside the Wallet (`landWallet`: a search hit,
    /// Move, a link, a hook).
    enum WalletRoot: Equatable {
        case home
        /// Opened from Activity: back lands there, on the named section.
        case activity(anchor: String?)
    }

    /// Where the page on screen goes back to.
    enum WalletBack: Equatable {
        case page(WalletSection)
        case activity
    }

    private(set) var walletTrail: [WalletSection] = []
    private(set) var walletTrailRoot: WalletRoot = .home
    /// The Wallet room is the one on screen, so a section change is a step
    /// inside it. Published by `MainSurface` on every room change.
    @ObservationIgnored var walletStanding = false
    /// Set while a section change is not a visit: a step back, or a page
    /// opened from outside the Wallet.
    @ObservationIgnored private var walletTraceOff = false

    private func traceWalletPage(from old: WalletSection?) {
        guard walletSection != old else { return }
        let home = walletSection == nil || walletSection == .home
        guard home || !walletTraceOff else { return }
        guard let new = walletSection, !home, walletStanding, let old else {
            // Home, or a page opened with the Wallet off screen: a new trail.
            resetWalletTrail()
            return
        }
        // A door to a page already under this one is the way back to it.
        if let i = walletTrail.lastIndex(of: new) {
            walletTrail.removeSubrange(i...)
        } else {
            walletTrail.append(old)
        }
    }

    private func resetWalletTrail() {
        if !walletTrail.isEmpty { walletTrail = [] }
        if walletTrailRoot != .home { walletTrailRoot = .home }
    }

    /// Open a Wallet page from a door outside the Wallet's own (a search
    /// hit, Move, a link, a hook): a new trail, whatever room is on screen.
    func landWallet(on section: WalletSection) {
        MainActor.assumeIsolated { SpendingReading.shared.show(month: nil) }
        walletTraceOff = true
        walletSection = section
        walletTraceOff = false
        resetWalletTrail()
    }

    /// Open a Wallet page from Activity: it goes back to Activity, on the
    /// section `anchor` names.
    private func landWallet(on section: WalletSection, fromActivity anchor: String?) {
        landWallet(on: section)
        walletTrailRoot = .activity(anchor: anchor)
    }

    /// Where `section` goes back to, `walletSection` being on screen.
    func walletBackStep(_ section: WalletSection) -> WalletBack {
        if let under = walletTrail.last { return .page(under) }
        if case .activity = walletTrailRoot { return .activity }
        return .page(section.parent ?? .home)
    }

    /// The word for where the page on screen goes back to: "Home",
    /// "Activity" or the page's own name.
    func walletBackWord(_ section: WalletSection) -> String {
        if section == .spending, MainActor.assumeIsolated({ SpendingReading.shared.month != nil }) {
            return section.label
        }
        switch walletBackStep(section) {
        case .activity: return PhoneHome.isOn ? PlaceTab.wallet.label : PlaceTab.feed.label
        case .page(.home): return PlaceTab.wallet.label
        case .page(let page): return page.label
        }
    }

    /// The Wallet on screen goes back to Activity: a page, or an app's
    /// pick on Home, that Activity opened, with no page under it.
    var walletBacksToActivity: Bool {
        guard walletTrail.isEmpty, case .activity = walletTrailRoot else { return false }
        return (walletSection ?? .home) != .home || walletScope != nil
    }

    /// The Wallet is leaving for Activity on its way back: Activity lands on
    /// the section the page was opened from.
    func walletNamesActivityReturn() {
        guard walletBacksToActivity, case .activity(let anchor) = walletTrailRoot,
              let anchor else { return }
        activityReturn = anchor
    }

    /// Landed on Activity from the Wallet. A page or a pick Activity opened
    /// is done with; on the phone the Wallet stands on Home again, so
    /// Activity's swipe right lands there and not on the page you left
    /// (prd §1809). The rail's layouts keep the page you were on.
    func walletReturned(phone: Bool) {
        if case .activity = walletTrailRoot {
            walletScope = nil
            resetWalletTrail()
        }
        if phone, walletSection != .home { landWallet(on: .home) }
    }

    /// One step back from the Wallet page on screen: the title's grey word
    /// and the swipe right (prd §1814, §1827).
    func walletGoBack() {
        // A past month goes back to this one, on the same page (2026-12-07).
        if walletSection == .spending, MainActor.assumeIsolated({ SpendingReading.shared.month != nil }) {
            MainActor.assumeIsolated { SpendingReading.shared.show(month: nil) }
            return
        }
        if walletBacksToActivity {
            walletNamesActivityReturn()
            sourceRequest = "All"
            return
        }
        guard let section = walletSection, section != .home,
              case .page(let page) = walletBackStep(section) else { return }
        if !walletTrail.isEmpty { walletTrail.removeLast() }
        // Back off a wallet you follow lets its pick go (prd §1969): the
        // page under it reads your money again.
        if section == .followedWallet, let scope = walletScope, !RoomAccounts.isSeat(scope) {
            // Read, its row glides from New to Quiet on the page behind
            // (delight pass, 2026-12-07).
            Task { @MainActor in withAnimation(DS.Motion.standard) { FollowedNews.shared.markSeen(scope) } }
            walletScope = nil
        }
        walletTraceOff = true
        walletSection = page
        walletTraceOff = false
    }

    /// **A WALLET YOU FOLLOW IS A PAGE (prd §1969)** over the list that
    /// opened it (Following, or Accounts): the Wallet's pick is its address
    /// while the page stands, so its money and its moves are read alone.
    func openFollowedWallet(_ address: String) {
        guard WalletHere.isOn else { return }
        walletScope = address
        walletSection = .followedWallet
    }

    /// The same page from outside the Wallet (the Follow tray, Apps' search).
    /// **NEVER THE WALLET'S HOME PICKED TO IT (2026-12-16, seen on the
    /// owner's phone):** they landed there, and the phone drew the six-card
    /// Home the feed's page replaced. Your own account is Home.
    func landOnAccount(_ address: String) {
        guard WalletHere.isOn else { return }
        if MainActor.assumeIsolated({ YourAccountDemo.isYours(address) }) { openWallet(); return }
        walletScope = address
        landWallet(on: .followedWallet)
        sourceRequest = CategoryFold.walletRoom
    }

    /// Which scopes the wallet room currently HAS something for, published by
    /// that room and read by the shell-mounted switcher (prd §483).
    ///
    /// **The shell cannot compute this and must not try.** Presence is decided
    /// by `GenStream` contents, `WalletLiveState` and the NFT shelf — all of
    /// them `FeedScreen`'s, none of them reachable from here. So the room
    /// publishes and the control consumes, exactly the way `marketVenues`
    /// carries the Markets fold's membership up to the same inset.
    ///
    /// It doubles as the switcher's own GATE: only the wallet room ever writes
    /// it and it is cleared on the way out, so the toggle cannot appear over a
    /// devnet- or Social-scoped room by mistake — a rule that holds by
    /// construction rather than by a source-name test in two files that could
    /// drift apart.
    var walletSections: [WalletSection] = []


    /// Which half of an AGENT room is standing (prd §840) — the conversations
    /// you have had, or the one you are having.
    ///
    /// Here rather than in `FeedScreen.@State` for `personScope`'s reason: the
    /// screen is destroyed on every room change (`.id(filter.source)`), so a
    /// pick held inside it cannot survive the shell-mounted tiles that set it.
    /// Cleared on every source change, because All is where a room opens —
    /// arriving in a keyboard because you were last chatting to a different
    /// agent is not a room you looked something up in.
    var agentScope: AgentRoomScope = .all

    /// Which of the Notes room's tiles is standing (prd §969, §1127) — All,
    /// Folders or Voice; never New or Search, which are verbs. Here for `agentScope`'s
    /// reason, and cleared on every source change like it.
    var notesScope: NotesScope = .all

    /// The folder standing open under the Folders tile (prd §980), by name;
    /// nil is the folder list. Only ever set while `notesScope == .folders`,
    /// and cleared with it on every source change and every tile pick — the
    /// Folders tile tapped again is the way back to the list. A note made
    /// while a folder is open is filed in it.
    var notesFolder: String? = nil

    /// Which of the Tokens room's tiles is standing — the Watchlist, or one
    /// catalogue category's company pack (`CompanyPacks`). Cleared on every
    /// source change.
    var tokensScope: TokensScope = .watchlist

    /// The Notes room's New tile, pressed (prd §969) — a counter `RootShell`
    /// answers by raising the note sheet, the way `pinPulse` is felt. Bumped
    /// only; whoever raises the sheet reads it.
    var newNote = 0
    /// The note page stands (prd §969). On the chrome, not `RootShell`'s
    /// state, because a sheet raises the page over itself (`NoteHost`).
    var noteOpen = false
    /// Hold the Notes room's New tile → the note sheet rises with the mic
    /// already live (prd §970) — §384's hold-to-speak, on the one tile that
    /// makes a note. The same verb the sheet's own mic key starts, reached in
    /// one gesture. Consumed on read by the sheet, like `voiceOnOpen`, so a
    /// later tap of New never inherits a live microphone.
    var noteVoiceOnOpen = false
    func newNoteByVoice() {
        noteVoiceOnOpen = true
        newNote += 1
    }
    /// The note the sheet opens ON, for the Edit disc (prd §981): its id,
    /// consumed on read by the sheet like `noteVoiceOnOpen`, so the next New
    /// arrives empty.
    var noteToEdit: UUID? = nil
    /// Whether that note opens TYPING (the long press's Edit) or READ (a
    /// row's tap, prd §1099: the note is its page, and the keyboard waits
    /// for a tap on the words). Consumed on read, back to typing.
    var noteFocusOnOpen = true
    /// A Fileverse doc open on its read-only page (prd §1346), drawn as a
    /// layer over the shell as the note page is.
    var docToRead: UUID? = nil
    func editNote(_ id: UUID, typing: Bool = true) {
        noteVoiceOnOpen = false
        noteToEdit = id
        noteFocusOnOpen = typing
        newNote += 1
    }

    /// A question asked from inside an agent's room, for `RootShell` to answer
    /// (prd §840). The room cannot call the ask path itself: `answerDocument`
    /// and `keyedAnswerDocument` are private to `RootShell` and injected into
    /// the composer as closures, so a screen reaching them directly would be a
    /// second door into the one funnel every ask goes through.
    ///
    /// **The room does not wait for the answer, and that is the design.** The
    /// answer lands as a `Thing` (`AgentConversationLanding`), so the chat
    /// surface renders from the corpus like every other room and needs no
    /// answer state of its own — it re-renders when the row updates. `id`
    /// makes two identical questions two separate asks.
    var roomAsk: RoomAsk?

    struct RoomAsk: Equatable {
        let question: String
        let provider: AgentProvider
        /// The room that asked, so the pending state can be keyed to it.
        let source: String
        let id = UUID()
    }

    /// WHICH ROOM has a question in flight, so only that room says so
    /// (prd §841). §840 had a plain `Bool`, which every agent room read: send
    /// in Bankr's room, swipe to Claude's, and Claude drew "Asking Claude…"
    /// with its send button disabled for a request Bankr was serving, then
    /// cleared when Bankr's answer landed. A state that names the room cannot
    /// be read by a room it is not about (§83).
    var roomAskSource: String?

    /// The room whose last ask FAILED, so its entry can hand the question back
    /// (prd §841). Cleared by the entry that consumes it. §840 discarded the
    /// `Result` entirely, so a question asked with no network was eaten in
    /// silence — the surface snapped back to the turns it already had, with
    /// nothing said and nothing to retry.
    var roomAskFailed: String?

    /// A room asking to START A FRESH CONVERSATION (prd §841) — bumped by the
    /// chat surface, served by `RootShell`, which is where the history and the
    /// conversation id live.
    ///
    /// §840 cited a `newConversation` in a doc comment and never wrote one, so
    /// a person who only ever chats from a room could not end a conversation
    /// at all: every ask upserted onto one ever-growing row, and the whole
    /// transcript went back as `history` on every turn. The composer's own
    /// door (`onLowerAgent`) was the only way, and §697b took the composer
    /// off every surface but this one.
    var roomNewConversation = 0

    /// When New was last tapped for each agent in the Agents room (prd
    /// §1054): its thread shows only conversations begun since, so New opens
    /// on an empty thread, never on the last one.
    var agentNewAt: [String: Date] = [:]

    /// The Work room's standing tile (prd §1057), All or Coming up; cleared
    /// on every source change like `notesScope`.
    var workScope: WorkScope = .all
    /// The Media room's picked tile (prd §1118, §1204): All, Play, Read or
    /// Subscriptions. Reading's own tile went with the room it folded into.
    var mediaScope: MediaScope = .all
    /// Media's tile waiting for its room to arrive (prd §1204): a door that
    /// still names Reading (a widget, a link) lands on Read.
    var landingMediaScope: MediaScope?
    /// The Social room's picked tile (prd §1086).
    var socialScope: SocialScope = .all

    /// Start a new conversation with `agent`, from the Agents room's New.
    func beginConversation(with agent: String) {
        roomNewConversation += 1
        agentNewAt[agent] = .now
    }

    /// Which watched account a SOCIAL room is scoped to — nil = all of them
    /// (prd §362, 2026-08-11). The handle as the account's own store spells it
    /// (`SocialAccount.key`), matched against `Thing.authorHandle`.
    ///
    /// **It lives here for the same reason `walletScope` does and clears for the
    /// opposite one.** Here because `FeedScreen` is destroyed on every room
    /// change (`.id(filter.source)`), so a scope held in its `@State` cannot
    /// survive the shell-mounted rail that sets it. Cleared on every source
    /// change — unlike the wallet scope, which spans its whole category —
    /// because a person belongs to ONE network: a Farcaster handle carried into
    /// the Bluesky room matches no row there, and the room would render empty
    /// with nothing on screen able to explain why. Your wallets are the same
    /// wallets in every Wallet room; @dwr is not on Bluesky.
    var personScope: String?

    /// Who has posted in the room you're looking at since you last opened it —
    /// the face rail's attention ring (prd §362).
    ///
    /// Published BY `FeedScreen` and read by the shell, which is the inverse of
    /// how the rail's membership flows (the shell reads the social stores
    /// directly). The split is deliberate: membership must be on screen in the
    /// first frame, so it comes from a synchronous store read, while the ring is
    /// a fact about the CORPUS measured against this room's own last-visit stamp
    /// — both of which live in the feed. A ring that is one frame late is a ring
    /// that is late; a rail that is one frame late is a rail that blinks.
    var freshHandles: Set<String> = []
    /// The room's authors, newest post first — which faces a long social rail
    /// keeps before `+N` (prd §824). Written on landing, beside `freshHandles`.
    var recentHandles: [String] = []

    /// A person's own room, asked for from outside the feed (prd §362). Set by
    /// re-tapping the lit face in the social rail — which lives on the shell,
    /// while the destination it wants lives on `FeedScreen`.
    ///
    /// It takes this hop rather than the rail pushing for itself, and NOT for
    /// the usual "the shell owns the stack" reason: `RootShell` can already
    /// present a person, but it presents `SocialProfileCard` — the quick-glance
    /// tray — where the roster has always pushed the fuller `PersonRoomScreen`.
    /// Routing through the nearest available presenter would have silently
    /// downgraded the one door this change had to keep intact, so the request
    /// goes to the screen that owns the right destination.
    var personRequest: SocialProfile?

    /// The crown pour's hue override (prd §159, 2026-07-21). nil = Casberi's
    /// own tint, the permanent field; the Wallet feed sets a scoped wallet's
    /// face tint here while you stand in that wallet, so the whole crown —
    /// chips included — re-tints to the identity you're inside. Written by
    /// the active feed page, rendered by MainSurface; always reset by the
    /// next page's landing, so a stale hue can't outlive its room.
    var pourHue: Color?

    /// How much of the crown pour this room actually gets (prd §297,
    /// 2026-08-03, user: "would the app also be better without the crown pour
    /// on the source feeds? i want it to look sleek").
    ///
    /// The pour is ONE owned colour everywhere (§159, §204), which is exactly
    /// what makes it identity on the rooms that are yours — All, and a wallet
    /// you're standing inside, where it re-tints to that wallet's own face. On
    /// a SOURCE room it is the one thing on screen saying nothing: the room
    /// belongs to Bluesky or Photos or Files, its identity already lives in the
    /// chip and the icon (the 2026-07-18 full-ink ruling that killed the
    /// per-source wash), and a permanent 500pt field over it is the borrowed
    /// decoration that ruling removed, wearing our colour instead of theirs.
    ///
    /// So it drains to nothing there and comes back when you return — which
    /// also gives the pager something it never had: the crown breathing out as
    /// you leave home and back in as you arrive. Written by the active feed
    /// page's landing beside `pourHue`, so the two can never disagree.
    var pourDose: Double = 1

    /// Which rooms keep the pour — the rule, next to the reasoning above.
    ///
    /// It lives here rather than at the write site in `FeedScreen.land()`
    /// because the doc IS the rule: a predicate one file away from the fifteen
    /// lines explaining it is a predicate the next person edits without ever
    /// reading them. Deliberately NOT derived from `FeedScreen.Shape`, which
    /// looks like the same question and isn't — that's a row-RENDERING
    /// taxonomy (it folds Cal.com and Calendly together, Farcaster and
    /// Bluesky together), and hanging the crown off it would mean a future
    /// rendering merge silently moved the pour.
    ///
    /// "You" — your own notes and voice — is a source room and takes the
    /// drain, on purpose. It reads as an exception to "the rooms that are
    /// yours", but it wears its own chip in the strip exactly like Photos or
    /// Files, and the pour is the HOME field: All is where it belongs.
    static func pourDose(for source: String) -> Double {
        source == "All" || source == "Wallet" ? 1 : 0
    }

    /// A surface asked the composer to run an ask (the weekend cover's week
    /// synthesis, prd 54) — RootShell opens the bubble on set; the composer
    /// consumes the query and sends it through the real answer path.
    var askRequest: String?
    /// The requested ask should run on the person's own key, not just on
    /// device (2026-08-06). Consumed by the composer alongside `askRequest`,
    /// which sets its existing `pendingKeyedFollowUp` — so the free on-device
    /// answer still runs first and the keyed one follows it, exactly as a tap
    /// on "Ask <agent>" already behaves. A surface asking for a keyed answer
    /// is asking for the same arc, not a different one.
    ///
    /// Reset by the composer on consumption so a later plain `ask` can never
    /// inherit somebody else's request to spend money.
    var askWithKey = false
    /// Prior turns to CARRY IN before the keyed answer runs (2026-08-20) — an
    /// imported conversation being picked back up, so a follow-up lands in the
    /// chat it belongs to rather than in an empty one.
    ///
    /// Consumed by `RootShell.keyedAnswerDocument`, which is the only place a
    /// keyed answer is composed and therefore the only place `keyedHistory` can
    /// be seeded exactly once. Emptied on consumption for the same reason
    /// `askWithKey` is: one surface's request to spend must never be inherited
    /// by the next question somebody types.
    var askSeedHistory: [AgentTurn] = []
    /// What to tell the model about the conversation it is joining — that it is
    /// mid-conversation, and (when true) that the transcript is clamped. Kept
    /// beside the turns rather than derived from them, because the fact that
    /// turns are MISSING cannot be recovered from the turns that survived.
    var askSeedSystem: String?
    func ask(_ query: String, withKey: Bool = false,
             seedHistory: [AgentTurn] = [], seedSystem: String? = nil) {
        askRequest = query
        askWithKey = withKey
        askSeedHistory = seedHistory
        askSeedSystem = seedSystem
    }

    /// The agent rose to be TYPED IN, not to deliver something (2026-07-30) —
    /// set by the bar's magnifier, consumed by the composer, which focuses the
    /// field on open instead of landing on the day brief. Deliberately not an
    /// `askRequest` of its own: there is no query yet, and the whole point of
    /// the Find door is that nothing runs until the person says what they want.
    var focusDraftOnOpen = false

    /// The FAB lives on MainSurface's root now (it belongs to Home/Feed, not
    /// to pushed rooms or forms) — bumping this asks RootShell, which still
    /// owns the sheet, to open the composer.
    var composerRequest = 0
    func openComposer() { composerRequest += 1 }

    /// A Find the rooms tray's search hands on (prd §1133e): the words typed
    /// there, searched through your things the moment the composer opens.
    /// Read once and cleared by the composer.
    var findRequest: String?
    func openFind(_ query: String) {
        findRequest = query
        openComposer()
    }

    // `sourcesRequest` / `openSources()` are DELETED (prd §697) — the tray
    // they raised became the octopus's folder, and the folder is gone.

    /// Find — the composer raised straight into a typed search, nothing
    /// running until the person types (§215). One verb because three doors now
    /// reach it: the bar's magnifier, the bar's right-click menu, and Mac's
    /// ⌘F. The two-statement spelling was already drifting into copies.
    func openFind() {
        focusDraftOnOpen = true
        openComposer()
    }

    /// Hold the bar's magnifier → the composer rises with the mic already
    /// live (prd §384) — one gesture from anywhere to speaking, the most
    /// physical form of the app's existing voice verb. Deliberately the SAME
    /// verb the composer's own mic button starts, never a new one: what
    /// speaking means (a capture, stop-and-keep) is unchanged, only the
    /// distance to it. Consumed on read like `focusDraftOnOpen`, so an
    /// ordinary later open never inherits a live microphone — a mic that
    /// starts itself unasked is the one thing this flag must never cause.
    var voiceOnOpen = false
    func openVoice() {
        voiceOnOpen = true
        openComposer()
    }

    /// Bumped by every pull-to-refresh on the main surface (Home board or
    /// feed alike — the per-tab distinction died with the tabs). MainSurface
    /// hangs the refresh delight off it: the avatar door's spin (TopDoors,
    /// restored 2026-07-14 — the tab-drop rewire had orphaned it) and the
    /// berry rain (TileRain, user ask same day).
    var refreshPulse = 0

    /// **When a finger last chose a room from the strip (prd §674).** The
    /// strip re-centres the active chip on every room change, which is right
    /// for a swipe or a deep link — the chip you land on may be off screen —
    /// and wrong for a TAP, where the chip is provably on screen because you
    /// just touched it, so the scroll is an animation nobody asked for over a
    /// control that is already where it should be.
    ///
    /// It lives here rather than in `SourceChips` because the routes that
    /// must set it do not all live there: a chip's own button does, and so
    /// does a venue picked inside an OPEN FOLDER, which reaches the room
    /// through `sourceRequest` and never touches the strip. The label
    /// comparison this replaces (`tapped == now`) could not see that route at
    /// all, and also missed a category chip whose landing source is not
    /// folded under it — there the new active label is the source's, not the
    /// one the finger touched.
    ///
    /// A MOMENT, not a flag, and deliberately so: a flag set by a tap that
    /// then changes nothing (re-tapping the chip you are standing on only
    /// toggles its folder) would never be consumed and would swallow the next
    /// honest re-centre. This cannot wedge.
    ///
    /// `@ObservationIgnored`: nothing draws from it, and a per-touch write
    /// that invalidated the shell would cost more than the scroll it saves.
    @ObservationIgnored var lastChipTouch: TimeInterval = 0

    /// How long after a touch a room change still counts as that touch's
    /// doing. One `DS.Motion.standard` spring plus a frame — long enough for
    /// the landing and the folder's own settle, far short of a human's next
    /// deliberate gesture.
    static let chipTouchWindow: TimeInterval = 0.5

    /// True when the room change being handled right now was started by a
    /// finger on the strip.
    var roomChangeCameFromAChipTouch: Bool {
        Date.timeIntervalSinceReferenceDate - lastChipTouch < Self.chipTouchWindow
    }

    /// Bumped by `FeedScreen` the first time a room's body has run (its
    /// `.task(id: headKey)` mount arm, prd §671) — the signal a category tap
    /// waits on before springing its folder, now that the room lands on the
    /// tap's own frame and there is no flight to wait past.
    var roomMounts = 0

    /// True for the half-second between tapping Exit in the demo and the rows
    /// actually going. The shell fades its content on this, so leaving reads
    /// as the app LETTING GO rather than as a hard cut to somewhere else.
    ///
    /// It is a single opacity on one container, deliberately — the obvious
    /// version of this effect animates the rows out individually, and that
    /// means deleting ~400 `Thing`s while a live `@Query` feed re-renders
    /// between each batch, which is precisely the crash class CLAUDE.md's six
    /// liveness corollaries document. The fade is indistinguishable to the
    /// eye and touches no model at all: the delete still happens once, in one
    /// transaction, after the content is already invisible.
    var demoLeaving = false
    /// LIVE overscroll (points past the top) while a pull is in progress —
    /// written by FeedScreen's own scroll observer, read by the avatar door,
    /// which WINDS UP proportionally before the release spin fires
    /// (microanimation pass 2026-08-04): the pull gets tension instead of a
    /// silent threshold. Value-driven, no animation — it follows the finger.
    /// Zero whenever the list is at rest, and never written under Reduce
    /// Motion (the writer gates, so the door simply never winds).
    var pullTension: CGFloat = 0
    /// The sources the NEXT `refreshPulse` bump stands for — one tile falls
    /// per name, in this order (prd §619, 2026-09-05: the rain is the apps
    /// the pull is asking, not confetti). Written only through `rain` below.
    /// EMPTY deals nothing at all, which is reachable only with no source
    /// connected: `refreshHue` and the berry drops it coloured are deleted
    /// (prd §655, 2026-09-08) — every shower in the app is tiles, so a hue
    /// nothing renders would be a stored value pretending to be a setting.
    private(set) var refreshRoster: [String] = []

    /// **ONE DOOR FOR A SHOWER, AND IT NAMES WHAT FALLS (prd §655,
    /// 2026-09-08).** Every writer used to set the hue and the pulse by hand
    /// and simply not mention the roster — which does not mean "no tiles",
    /// it means "whatever the last pull left". So a Hegotá top up, tapped
    /// after a pull on All, rained Photos and Gmail and Strava: the roster is
    /// stored state and a bump is not a reset. Naming the sources is now the
    /// only way to bump (`refreshRoster` is `private(set)`), so the shower
    /// can never stand for a set nobody asked about.
    ///
    /// **`rain`, not `pour`** — `pourHue`/`pourDose` next door are §524's
    /// PAGE pour, a wash at the top of a surface, and the two have nothing
    /// to do with each other.
    ///
    /// `sources` are seat names (`Bridge.name` / `Thing.source`) — the same
    /// strings `BridgeRefresh.roster` returns and `BridgeIcon` resolves. Pass
    /// the ONE seat a moment belongs to; the pull passes its whole sweep.
    @MainActor
    func rain(sources: [String]) {
        refreshRoster = sources
        roomRevision &+= 1
        refreshPulse &+= 1
    }

    /// **A LIST CHANGED, AND THAT IS NOT A SHOWER (prd §655 amendment,
    /// 2026-09-08).** `refreshPulse` was doing two jobs: it deals the rain AND
    /// it is the term `FeedScreen`'s memoised room head recomputes on. Six
    /// sites bumped it for the second reason only — a devnet room's unwatch,
    /// key revoke, watch sheets and example watch — and each therefore dealt a
    /// shower nobody asked for. The unwatch bumped TWICE (a local trim, then
    /// the chain read), so removing an address rained twice, seconds apart: the
    /// exact stutter "one gesture, one
    /// shower" (2026-07-28) was written against, arriving by a route that
    /// ruling did not cover, and celebrating a REMOVAL while it did.
    ///
    /// So the two jobs are two counters. This one moves the head and draws
    /// nothing. `rain` bumps it too, because a pull is both.
    ///
    /// **The rule for choosing**: rain when sources were really ASKED (the
    /// pull) or when something ARRIVED — money, a key, a faucet claim, a send
    /// landing (§553's "the pour IS the confirmation"). Call this instead when
    /// a LIST changed. Watching an address is not an arrival, and unwatching
    /// one is the opposite of a celebration.
    @MainActor
    func refreshRooms() { roomRevision &+= 1 }

    /// The term a memoised room head recomputes on — bumped by `rain` and by
    /// `refreshRooms`, never written directly. Ethrex Hegotá is why this
    /// cannot simply be the corpus revision: it lands NO row, ever, so its
    /// revision is frozen at zero and its head would be computed once and
    /// memoised forever (a black room, reported from a device three times).
    private(set) var roomRevision = 0

    /// Mac's ⌘R (Mac polish, 2026-07-28): a trackpad's overscroll gesture is
    /// the only trigger `.refreshable` gives Catalyst, and unlike a real
    /// finger pull it isn't reliably discoverable with a mouse — this is the
    /// guaranteed-reachable twin. FeedScreen observes it and runs the exact
    /// same refresh `.refreshable` runs (not just the delight half of it).
    var refreshRequest = 0
    func requestRefresh() { refreshRequest += 1 }

    /// Library's tab pressed (user, 2026-10-19): the pull's other door.
    /// `MainSurface` asks every connected app through the foreground sweep,
    /// which keeps each seat's own throttle and the holdings cache (a held
    /// finger is not a deliberate pull, and Zerion's day is shared), and
    /// rains what it asked.
    var libraryPull = 0

    /// The chip strip's CURRENT order, mirrored here so Mac's ⌘1–⌘9 can read
    /// it (2026-07-28) — `MainSurface.chipLabels` depends on the live corpus
    /// (`@Query`) and `ChipMemory`'s tap-learning, neither of which the
    /// Commands layer (outside the view hierarchy) can reach directly.
    /// Position-based like Safari/Chrome's numbered tabs, not identity-based:
    /// ⌘3 is "whatever's third right now", so a re-sort doesn't strand the
    /// shortcut on a chip that moved. "All" is always first, so ⌘1 is always
    /// valid; MainSurface keeps this in sync via `.onChange(of: chipLabels)`.
    var chipOrder: [String] = ["All"]

    /// Bumped when the person rearranges the category chips in Settings
    /// (prd §533) — `MainSurface` re-freezes the strip on it.
    ///
    /// A pulse rather than the order itself, and rather than reading
    /// `CategoryOrder.current` per body pass: the strip's order is frozen for
    /// the session on purpose (see `MainSurface.chipLabels` — a strip that
    /// re-sorts under a thumb is the thing the freeze exists to prevent), and
    /// a rearrangement is the one change to it the person made deliberately
    /// and is waiting to see. Settings is PUSHED inside the same scene, so no
    /// foreground fires on the way back and without this the new order would
    /// not appear until the app was next backgrounded — which reads exactly
    /// like a control that did nothing (§83).
    var chipOrderPulse = 0
    // `sourceOrder` (the UNFOLDED chip order) was DELETED in §591. It existed
    // for exactly one reader — the sources tray, the screen that claimed to
    // show every source and therefore could not be handed the folded list. The
    // tray is gone (`DoorsPanel`), the strip at the bottom edge is the only
    // enumeration of sources left, and it is `chipOrder`'s by definition. A
    // published property with a writer and no reader is state that looks
    // load-bearing to the next person to read this file.

    /// Every FOLDED category's present member seats this session, in learned
    /// order, keyed by category name (prd §351, 2026-08-11 — generalizes what
    /// was `marketVenues`, a single array only Markets ever filled).
    ///
    /// Published here rather than recomputed in a room because the answer is
    /// the STRIP's: "which seats are present" is exactly what
    /// `MainSurface.computedChipLabels` walks the corpus and the bridge list to
    /// decide, and it is deliberately frozen for the session (see `chipLabels`).
    /// A second derivation in a room would pay that cost again per page and
    /// could disagree with the strip about which venues exist — which, since the
    /// fold hides the individual chips, would leave a venue with no door at all.
    ///
    /// A category missing from this dictionary means it isn't folded (no
    /// members present) — which cannot happen for a real member, since the fold
    /// is now unconditional the moment ≥1 member is present. (`MarketsRoom`,
    /// which once read `categoryVenues["Markets"]` for its own switcher gate,
    /// was deleted with the Markets category on 2026-09-06, prd §638; every
    /// reader now goes through `CategoryFold.switcherFloor`.)
    var categoryVenues: [String: [String]] = [:]

    /// Every source with at least one row, from the same walk as
    /// `categoryVenues` (prd §1064). The demo's menus and tray read it so a
    /// seat the demo connects but pours nothing for is never a pick that
    /// opens an empty room. Empty until the first walk lands, and an empty
    /// set filters nothing.
    var landedSources: Set<String> = []

    /// Whether a folded app has anything to show — always, outside the demo:
    /// a real app you just connected is a pick even before its first row,
    /// and its room says it is waiting. In the demo nothing is waiting, so a
    /// seat with no rows is left out (prd §1064, user: "in the demo i
    /// shouldn't be able to pick something and it go to empty").
    func seatShows(_ seat: RoomAccounts.Seat) -> Bool {
        // A source that never surfaces a row (Contacts, §916) is no pick in
        // any mode: it opened "Nothing here yet" (prd §1073).
        guard Corpus.earnsRoom(seat.source ?? seat.name) else { return false }
        // A seat with money in the total (an exchange) draws its balance,
        // which is all it lands (prd §1065).
        guard DemoMode.isActive, !landedSources.isEmpty, seat.holder == nil
        else { return true }
        return landedSources.contains { seat.owns($0) }
    }

    /// A room switch asked for from INSIDE a room — first the folded Markets
    /// room's venue switcher (2026-08-10), now any open folder's venue row.
    ///
    /// Routed through `MainSurface.go(to:)` rather than letting the switcher
    /// write `FeedFilter.source` itself, because `go` is the one door every
    /// chip tap and swipe already walks through (§265) and it does three things
    /// a direct write would silently skip: it clears a kind filter that would
    /// otherwise empty the room you land in, it decides which edge the incoming
    /// room slides from, and it is where the fold resolves a label to a seat.
    /// A second writer would drift from all three the first time one changed.
    ///
    /// Cleared by the reader, so a repeat request for the same venue still
    /// fires rather than being swallowed as "no change".
    var sourceRequest: String?

    /// The room a CONNECT just landed in (prd §1029, §1030) — set by
    /// `AccountPage` beside its `sourceRequest`, never by a tap on the
    /// Activity row. A room that has a next step after connecting (GitHub's
    /// watch tray) reads it once and clears it, so the step is offered on
    /// the arrival a connect made and on no visit after.
    var connectLanding: String?

    /// **A door from one of a service's pages to another** (`ServiceLinks`):
    /// a paid plan's sheet lives in the Wallet and a follow's where you read it,
    /// and a screen holds one `.sheet`, so a row that opens the OTHER page
    /// cannot raise it where it stands. It asks here; the request lands in
    /// the other room's Subscriptions tile, and that room raises the sheet
    /// once it is the active page and its reading holds the id
    /// (`FeedScreen.landServiceDoor`), then clears this.
    ///
    /// Stamped, because a request for a room that is not there (every Wallet
    /// app disconnected since the reading) would otherwise wait and fire on
    /// some later visit: a door answers in `serviceDoorLife` or not at all.
    struct ServiceDoor: Equatable {
        enum Target: Equatable {
            case plan(String)
            /// Something followed, in the room that lists it (prd §1118).
            case followed(String, Following.Room)
        }
        let target: Target
        let at: Date
    }
    var serviceDoor: ServiceDoor?
    /// The tray's search found something Settings holds (prd §1136 item 3,
    /// §1171): Settings lands on it, then clears this.
    var settingsLanding: SettingsLanding?
    static let serviceDoorLife: TimeInterval = 8

    /// Take a service door: the caller has already closed its own sheet, so
    /// this waits out that dismissal, then lands in the room and its tile,
    /// on All (a pick made earlier would hide the row the sheet stands on).
    ///
    /// **AN APP SHEET STEPS DOWN FIRST (prd §1372).** A door taken from an
    /// app risen over the Feed (X's "What you pay") landed the Wallet BEHIND
    /// that sheet, and the Wallet raised the plan's sheet over it: a sheet
    /// owned by a page under another sheet. Its "Open X" then asked for the
    /// app still standing beneath, and the shell trapped on a missing
    /// environment object (build 839, twice). The same wait covers both
    /// dismissals.
    func open(_ target: ServiceDoor.Target) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            serviceDoor = ServiceDoor(target: target, at: .now)
            switch target {
            case .plan:
                walletScope = nil
                landWallet(on: .subscriptions)
                sourceRequest = CategoryFold.walletRoom
            case .followed(_, let room):
                landOnFollowing(room)
            }
        }
    }

    /// Land on a room's list of what you follow, on All (prd §1118). A room
    /// change resets these rooms' tiles to All (`MainSurface`), so the pick
    /// waits there as `landingFollowing` and is applied after the reset.
    func landOnFollowing(_ room: Following.Room) {
        let name = Self.roomName(room)
        mergedScope[name] = nil
        pickFollowing(room)
        landingFollowing = room
        sourceRequest = name
    }

    /// A room's follow list waiting for its room to arrive.
    var landingFollowing: Following.Room?

    func pickFollowing(_ room: Following.Room) {
        switch room {
        // Reading's follows are listed in Media's Subscriptions (prd §1204).
        case .reading, .media: mediaScope = .subscriptions
        case .work:    workScope = .watch
        }
    }

    /// The room that lists what you follow there (prd §1118).
    static func roomName(_ room: Following.Room) -> String {
        switch room {
        case .reading, .media: RoomAccounts.mediaRoom
        case .work:    RoomAccounts.workRoom
        }
    }

    /// The face on the phone (prd §1280): the Feed from anywhere, the tray
    /// closed if it was up; on the Feed itself, back to its top.
    func goToFeed() {
        feedTop += 1
        sourceRequest = "All"
    }

    /// The band's Wallet button (prd §1278): the Wallet on Home, on All, from
    /// any page; on the Wallet itself it returns to Home.
    func openWallet() {
        guard WalletHere.isOn else { return }
        WalletPerf.openBegan()
        Task { @MainActor in MoveWarm.start() }
        walletScope = nil
        landWallet(on: .home)
        sourceRequest = CategoryFold.walletRoom
    }

    /// What you hold, from any door: Home, its card on the view, and the
    /// place open, asked for (2026-12-16: there is no Holdings page).
    func openHoldings(_ lens: HoldingsLens = .all, place: String? = nil) {
        openWallet()
        MainActor.assumeIsolated { HoldingsFold.shared.show(lens, place: place) }
    }

    /// The Wallet's Activity, from a finished move's receipt (prd §1805).
    func openWalletActivity() {
        guard WalletHere.isOn else { return }
        walletScope = nil
        landWallet(on: .activity)
        sourceRequest = CategoryFold.walletRoom
    }

    /// The Wallet's Activity from Activity: it goes back there, on the
    /// section `anchor` names (prd §1827).
    func openWalletActivity(fromActivity anchor: String?) {
        guard WalletHere.isOn else { return }
        walletScope = nil
        landWallet(on: .activity, fromActivity: anchor)
        sourceRequest = CategoryFold.walletRoom
    }

    /// **A CATEGORY OR AN APP IS A PAGE AT ACTIVITY'S PLACE (prd §1809, user:
    /// "a thing should open one way only just like it does in wallet").**
    /// The room standing there on the phone, so the routing that makes a
    /// category a section of Activity and an app a risen sheet lets it land:
    /// a page's rows raise their things as sheets, as the Wallet's do, and
    /// nothing that holds things is itself a sheet. Nil on Home and Activity.
    var pageRoom: String?
    /// The category of Activity a page was opened from, so coming back
    /// lands there and not at the top (prd §1809): read and cleared when
    /// Activity returns.
    var activityReturn: String?

    /// A category asked for on the phone.
    ///
    /// **A CATEGORY HAS NO PAGE (prd §1813, user: "what if there were no
    /// category pages. the only place categories show is on activity").**
    /// The hierarchy is Home, Activity, an app. Asking for a category lands
    /// on its section of Activity, the scroll `routeIntoFeed` makes of a
    /// category with no `pageRoom`. The Wallet's is its Money page and
    /// Notes' is your notes, as before: neither is a category's page.
    func openCategoryPage(_ category: String) {
        // Asked for on Activity: Money goes back there (prd §1827).
        if category == CategoryFold.walletRoom { openWalletActivity(fromActivity: activityReturn); return }
        if category == HomeScope.notesSection { mergedScope[Pinboard.room] = nil; sourceRequest = Pinboard.room; return }
        mergedScope[category] = nil
        resetPageDoors()
        pageRoom = nil
        sourceRequest = category
    }

    /// A page opens whole (prd §1812): a door taken on the last visit (To
    /// you, Coming up, Following) is not where it lands.
    func resetPageDoors() {
        socialScope = .all
        workScope = .all
        mediaScope = .all
    }

    /// Open one app's page: its category's, narrowed to it.
    /// Its callers stand on Activity (prd §1813), so a Wallet page it opens
    /// goes back there, to the section `activityReturn` names (prd §1827).
    func openAppPage(_ source: String) {
        if BridgeCatalog.category(forSource: source) == CategoryFold.walletCategory {
            openWalletActivity(fromActivity: activityReturn)
            return
        }
        if Pinboard.isWritten(source) || source == Pinboard.room { sourceRequest = source; return }
        guard let host = RoomAccounts.host(ofSource: source) else { sourceRequest = source; return }
        // An app the Wallet holds lands on Home picked to it, or on the page
        // that holds its money, and goes back to Activity (prd §1827).
        let wallet = host.room == CategoryFold.walletRoom
        if wallet { landWallet(on: .home) }
        pickSeat(host.seat, in: host.room)
        if wallet { walletTrailRoot = .activity(anchor: activityReturn) }
        resetPageDoors()
        pageRoom = host.room
        sourceRequest = host.room
    }

    /// One of the Wallet's pages, from Activity's rows (prd §1807): it goes
    /// back to Activity, on the section `anchor` names (prd §1827).
    func openWalletPage(_ section: WalletSection, fromActivity anchor: String?, keepingScope: Bool = false) {
        guard WalletHere.isOn else { return }
        // From Home's head the page reads whose money Home showed (§1843).
        if !keepingScope { walletScope = nil }
        landWallet(on: section, fromActivity: anchor)
        sourceRequest = CategoryFold.walletRoom
    }

    /// The Wallet's Your account page (prd §1480 item 10, was Security's
    /// card under §1436): the recovery and Signer nudges land on its keys.
    /// The section's card reads `walletScrollRequest` as it appears.
    var walletScrollRequest: String?
    /// A held token a door named (Apps' search): Home raises its sheet.
    var tokenPending: String?
    /// Settings' card on the Account page, as a scroll request.
    static let settingsAnchor = "account.settings"

    /// **A DOOR TO SETTINGS LANDS ON SETTINGS (prd §1809).** They are the
    /// last card of the Account page since §1808, so the doors that named
    /// them (`casberi://settings`, ⌘,, the search's hit, `-openSettings`)
    /// open the page scrolled to that card, never at the top of Account.
    func openSettings() {
        // The Mac carries no wallet (prd §1893): Settings are a page.
        guard WalletHere.isOn else { settingsRequest &+= 1; return }
        openYourAccount(at: Self.settingsAnchor)
    }

    /// Settings' own page asked for, where there is no wallet to hold them
    /// (the Mac, prd §1893); `MainSurface` pushes it.
    var settingsRequest = 0

    func openYourAccount(at anchor: String) {
        guard WalletHere.isOn else { return }
        walletScope = nil
        landWallet(on: .yourAccount)
        walletScrollRequest = anchor
        sourceRequest = CategoryFold.walletRoom
    }

    /// Land in a connected app's feed from a sheet that has just closed.
    /// Already standing in that app's sheet, the closed sheet was the way
    /// back to it; another app's sheet steps down first (prd §1372).
    func openApp(_ source: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            sourceRequest = source
        }
    }

    // MARK: - The keyboard walk (Mac, 2026-07-31)

    /// The rows the ACTIVE feed page is showing, as ids only — the list half
    /// of list+detail, walkable from the keyboard (↑/↓ move, Return opens,
    /// Escape closes the pane). A two-pane app you cannot arrow through reads
    /// as a port however good its chrome is; this is the gap the 2026-07-28
    /// Mac pass left.
    ///
    /// **Ids, never models.** A `[Thing]` parked on a long-lived object is the
    /// 2026-07-24 crash class by construction — every bridge heal deletes rows
    /// on the main context while this is held. A `String` can't trap, so the
    /// walk carries row ids and the feed page (which has live models anyway)
    /// resolves one only at the moment it opens it. They are ROW ids, matching
    /// `FeedScreen.FeedRow.id` and every `ForEach` key in the feed, so the
    /// scroll target and the list's identity are one value — see
    /// `FeedScreen.walkRowIDs` for why the order is the rendered rows and not
    /// the corpus.
    ///
    /// Written by the active `FeedScreen`, which only compiles this on Mac.
    var walkOrder: [String] = []

    /// **THE PANE'S VERBS ARE A TOOLBAR ROW (prd §1404).** A thing open in
    /// the pane publishes its acts here — the reading sheet's dial, a note's
    /// Share · Lock · Edit — and the pane draws them as one row of 28pt pills
    /// at its head (`PaneVerbBar`), the menu bar lists them with ⌘⌥1–⌘⌥4.
    /// The phone's 88pt thumb discs never draw inside the pane. `owner` is
    /// the thing's id, so a sheet leaving can only clear its own verbs.
    struct PaneVerb: Identifiable {
        let id: String
        let label: String
        let glyph: String
        /// The thing's own act, drawn in the pick's ink (§1385).
        var primary = false
        let run: () -> Void
    }
    var paneVerbs: [PaneVerb] = []
    /// Exit Demo from the Casberi menu (prd §1405): `RootShell` runs
    /// `DemoLeave` on the bump, as the pill's Exit did.
    var demoExitRequest = 0
    var paneVerbsOwner: String?
    func publishPaneVerbs(_ verbs: [PaneVerb], owner: String) {
        paneVerbsOwner = owner
        paneVerbs = verbs
    }
    func clearPaneVerbs(owner: String) {
        guard paneVerbsOwner == owner else { return }
        paneVerbs = []
        paneVerbsOwner = nil
    }

    /// The row the keyboard has landed on. nil = nothing selected yet, which
    /// is the resting state — the first ↓ selects the first row rather than
    /// the app pre-selecting something the person didn't ask for.
    var walkSelected: String?

    /// Bumped by the Open command; the active feed page opens `walkSelected`
    /// through its own `openThing` (so the pane/sheet split stays in one
    /// place). A counter rather than a flag, for the same reason
    /// `composerRequest` is one: two Returns in a row are two opens.
    var walkOpenPulse = 0

    /// Something is raised over the shell — the risen agent, the sources tray,
    /// a deep-linked thing or person, the onboarding cover. Written by
    /// `RootShell` only, as one expression over every presentation it owns.
    var walkModalOpen = false

    /// A sheet raised by the feed itself (a thing, a token, a market book).
    /// Written by the active `FeedScreen` only. Separate from `walkModalOpen`
    /// because it has a different owner, not because it means anything
    /// different — and it matters most exactly where the pane doesn't exist: a
    /// Mac window under `PadLayout.minWidthForPane` opens every row as a sheet.
    var walkSheetOpen = false

    /// A pushed room stands on top of the feed. Written by `MainSurface` only.
    /// Settings and every bridge setup form are full of text fields, and a menu
    /// item holding a bare Return or ↓ would take those keys away from them — a
    /// disabled menu item's key equivalent falls through to the responder
    /// chain, an enabled one does not. Three flags with one writer each rather
    /// than one Bool three views race to set.
    var walkInPushedRoom = false

    /// Nothing is raised over the shell and nothing is pushed on top of it —
    /// i.e. the shell's own chrome (the strip, the room switcher, the wallet
    /// rail) is what the person is actually looking at.
    ///
    /// Extracted from `canWalk` (2026-08-11) because the room-control shortcuts
    /// need exactly this and nothing else: `walkOrder` is about feed ROWS, which
    /// is a real requirement for ↑/↓ and irrelevant to changing venue. Sharing
    /// the three flags rather than restating them keeps one writer each.
    ///
    /// **A shortcut for a control that isn't on screen is a dead control the
    /// person can't even see to distrust.** `MainSurface.roomControls` mounts
    /// its two controls INSIDE the NavigationStack precisely so a pushed room
    /// covers them (§357 — "a scope control above a screen it does not scope is
    /// a dead control"); a key equivalent that kept working there would reopen
    /// that hole through the menu bar.
    var shellChromeClear: Bool {
        !walkModalOpen && !walkSheetOpen && !walkInPushedRoom
    }

    /// Whether the walk commands are live at all. Mac-only (there is no menu
    /// bar to hold them elsewhere), never over anything raised or pushed, and
    /// never with nothing to walk. This is the single gate — when it is false
    /// the menu items disable, which is what actually hands ↑/↓/Return back to
    /// whatever should have had them.
    var canWalk: Bool {
        DS.isMac && shellChromeClear && !walkOrder.isEmpty
    }

    /// Move the selection by `delta`, clamped at both ends — a walk that
    /// wrapped would silently jump a reader from the newest thing to the
    /// oldest. With nothing selected, the first step lands on the first row
    /// going down and the last going up.
    func walkStep(_ delta: Int) {
        guard canWalk else { return }
        guard let current = walkSelected,
              let index = walkOrder.firstIndex(of: current) else {
            walkSelected = delta > 0 ? walkOrder.first : walkOrder.last
            return
        }
        let next = index + delta
        guard walkOrder.indices.contains(next) else { return }
        walkSelected = walkOrder[next]
    }

    /// Open whatever is selected. The "Open Item" command disables itself when
    /// nothing is (so Return falls through to the responder chain in exactly
    /// that state), which is why this guards rather than selecting a fallback.
    func walkOpen() {
        guard canWalk, walkSelected != nil else { return }
        walkOpenPulse += 1
    }

    /// Bumped by ⌘C; the active feed page copies `walkSelected` (prd §631).
    /// A pulse for `walkOpenPulse`'s reason — copying the same row twice is
    /// two events, and a `String?` written twice with the same value is one.
    var walkCopyPulse = 0

    /// Bumped by Space — Quick Look on the walked row (prd §631).
    var walkPeekPulse = 0

    /// Whether the selected row is the KIND Quick Look previews, published by
    /// the active feed page on every selection change
    /// (`MacRowHandoff.isPeekable`).
    ///
    /// It gates the Space command's enabled state, and that gate is doing real
    /// work rather than tidying: a DISABLED menu item hands its key equivalent
    /// straight back to the responder chain (§256), so on a link row Space
    /// stays the scroll key it is everywhere else on this platform. Enabling
    /// it everywhere would take Space away from the list to open nothing.
    var walkPeekable = false

    /// ⌘C on the walked row. Guards on a selection for `walkOpen`'s reason —
    /// the command disables itself when there is none, which is what returns
    /// ⌘C to the system in exactly that state.
    func walkCopy() {
        guard canWalk, walkSelected != nil else { return }
        walkCopyPulse += 1
    }

    /// Space on the walked row.
    func walkPeek() {
        guard canWalk, walkPeekable, walkSelected != nil else { return }
        walkPeekPulse += 1
    }

    /// A thing ARRIVED while the person watched (a bridge sync, a pull, a
    /// share landing) — the source's chip does one catch bob: the capture
    /// flight's landing beat, generalized to everything that lands (delight
    /// pass 2026-07-13). First-ever thing from a source also blooms its hue
    /// across the header — the moment a new pipe actually flows.
    var arrivedChip: String?
    var arrivedTick = 0
    /// Per-label bloom counters — monotonic per chip, so one source's bloom
    /// never reverts another's coin-flip trigger (review catch 2026-07-13:
    /// a single shared bloomChip made chip X's trigger string change when
    /// chip Y bloomed later).
    var bloomTicks: [String: Int] = [:]
    func chipCaught(_ label: String, firstEver: Bool = false) {
        arrivedChip = label
        arrivedTick += 1
        if firstEver {
            bloomTicks[label, default: 0] += 1
        }
    }

    /// A toast's outcome — `.success`/`.failure` fire the matching haptic
    /// (§ Haptics: the buzz rides WITH the words, never alone) so a call site
    /// can't buzz success and forget to say so, or fail silently. `.neutral`
    /// (the default) is for toasts that aren't reporting a write's outcome
    /// (an informational note, a read, a reversible toggle) — those keep
    /// whatever haptic their own gesture already fired, if any.
    enum Tone { case neutral, success, failure }

    /// The SOURCE whose mark rides the current toast (prd §384) — a moment's
    /// toast wears the brand it's about ("New high" beside the Wallet mark),
    /// so a rare arrival reads as whose it is before a word is read. nil for
    /// ordinary toasts; set and cleared with `toast` so the mark can never
    /// outlive the words it belongs to.
    var toastMark: String?

    /// The current toast's outcome: a failure's words take the attention
    /// ink (2026-12-07; 46 failures were drawn exactly as successes were).
    var toastTone: Tone = .neutral

    /// How long a toast carrying an action stands at least: there is
    /// something to read and then press (2026-12-07; it was 2s).
    static let toastActionSeconds: Double = 5

    func flash(_ text: String, tone: Tone = .neutral, action: ToastAction? = nil,
               mark: String? = nil, seconds: Double = 2) {
        switch tone {
        case .neutral: break
        case .success: DSHaptic.success()
        case .failure: DSHaptic.failure()
        }
        // Replacing an in-flight toast crossfades (id change), never stacks.
        withAnimation(DS.Motion.standard) {
            toast = text
            toastAction = action
            toastMark = mark
            toastTone = tone
        }
        // **VOICEOVER HEARS IT (spec 2026-12-10 item 34):** the toast is
        // never focused, so its words are said as it rises, and one carrying
        // an action stays until it is taken or dismissed (`dismissToast`):
        // five seconds is not long enough to find it by swiping.
        AccessibilityNotification.Announcement(action.map { "\(text), \($0.label)" } ?? text).post()
        if action != nil, UIAccessibility.isVoiceOverRunning { return }
        let seconds = action == nil ? seconds : max(seconds, Self.toastActionSeconds)
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            withAnimation(DS.Motion.standard) {
                if toast == text {
                    toast = nil
                    toastAction = nil
                    toastMark = nil
                    toastTone = .neutral
                }
            }
        }
    }

    /// The toast taken down by hand: VoiceOver's escape, or its action
    /// taken, for a toast kept up while VoiceOver runs.
    func dismissToast() {
        withAnimation(DS.Motion.standard) {
            toast = nil
            toastAction = nil
            toastMark = nil
            toastTone = .neutral
        }
    }
}

/// Mac menu bar commands (2026-07-28) live at the App/Scene level, outside
/// the view hierarchy RootShell's `chrome` (a per-window `@State`, not a
/// `.shared` singleton like `HomeRoute`/`FeedFilter`) is injected into — a
/// `FocusedValue` is the correct bridge back down to it, rather than making
/// transient UI state a global singleton just for this.
private struct ShellChromeFocusedKey: FocusedValueKey {
    typealias Value = ShellChrome
}
extension FocusedValues {
    var shellChrome: ShellChrome? {
        get { self[ShellChromeFocusedKey.self] }
        set { self[ShellChromeFocusedKey.self] = newValue }
    }
}

/// One scroll sample, as `minimizesChrome` reads it.
struct DockScrollSample: Equatable {
    var offset: CGFloat
    /// Content left BELOW the viewport, inset included — zero means the scroll
    /// view is pinned to its maximum offset, which is the one place a fold's
    /// own inset change moves the offset (see `ShellChrome.trackFold`).
    var remaining: CGFloat
}

extension View {
    /// Attach to a screen's ScrollView: feeds the dock's fold from the scroll
    /// (`ShellChrome.fold`), and settles it when the scroll goes idle.
    /// `active: false` mutes the observer without unmounting it — the feed
    /// pager keeps neighbour pages alive (2026-07-16), and three scroll
    /// observers writing one shared fold means an off-screen page settling at
    /// offset 0 can un-fold the chrome while you scroll the visible one.
    func minimizesChrome(_ chrome: ShellChrome, active: Bool = true) -> some View {
        onScrollGeometryChange(for: DockScrollSample.self) { geo in
            DockScrollSample(
                offset: geo.contentOffset.y,
                remaining: geo.contentSize.height + geo.contentInsets.bottom
                    - geo.containerSize.height - geo.contentOffset.y)
        } action: { old, new in
            guard active else { return }
            chrome.trackFold(offset: new.offset, from: old.offset, remaining: new.remaining)
        }
        .onScrollPhaseChange { _, phase in
            guard active else { return }
            let moving = phase != .idle
            if chrome.scrolling != moving { chrome.scrolling = moving; GestureGate.set(scrolling: moving) }
            // The hand, as distinct from the motion (prd §866). `scrolling`
            // above spans the fling too; the feed's day seam is felt only
            // while the finger is actually on the glass, so it needs the
            // narrower fact — and this observer already runs, so taking it
            // here costs nothing.
            FeedSeam.set(dragging: phase == .tracking || phase == .interacting)
            guard phase == .idle else { return }
            chrome.settleFold()
        }
        // A screen that leaves mid-scroll never reports `.idle` — see
        // `ShellChrome.scrolling`. Without this the flag outlives the screen
        // that set it, and every later room waits the whole cap.
        .onDisappear {
            if active, chrome.scrolling { chrome.scrolling = false; GestureGate.set(scrolling: false) }
            // Same reasoning, and the stakes are lower but the shape is the
            // same: a hand flag left true would let the next screen's first
            // seam tick with nothing touching the glass.
            if active { FeedSeam.set(dragging: false) }
        }
    }
}
