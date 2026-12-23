import SwiftUI
import SwiftData
import Observation

/// The iPad layer (2026-07-25). Everything here is gated on the REGULAR
/// horizontal size class and is a no-op on iPhone.
///
/// Why the size class alone is a sound gate: the app ships portrait-only on
/// iPhone (`INFOPLIST_KEY_UISupportedInterfaceOrientations`), so no iPhone
/// this app can run on ever reports regular width — the one case that would
/// otherwise blur the two (a Pro Max in landscape) can't occur. iPad in Slide
/// Over reports COMPACT and therefore correctly gets the phone shell back,
/// which is the right answer for a 320pt column.
///
/// The shape (user rulings, 2026-07-25):
///   • The source chips become a fixed vertical RAIL down the leading edge —
///     same 56pt Stories circles (2026-07-10 ruling), same avatar/catalogue
///     doors at its head, turned 90°. The horizontal strip is untouched on
///     iPhone.
///   • The feed becomes LIST + DETAIL. A row tap fills a trailing pane
///     instead of throwing a sheet over the whole screen.
///
/// Both are width-gated, not idiom-gated: an iPad mini in portrait is a real
/// iPad and still gets the rail, but 744pt cannot hold a list AND a pane, so
/// it keeps the sheet. `minWidthForPane` is where that line sits.
enum PadLayout {

    /// The source rail's width — a 56pt chip plus the air either side of it,
    /// matching the horizontal strip's own `s4` leading inset.
    static let railWidth: CGFloat = 88

    /// **THE iPAD IS THE PHONE, CENTRED (2026-12-05, user).** The iPad draws
    /// the phone's shell (`PhoneHome.isOn`) in one column this wide, centred
    /// on the page's ground, in portrait and landscape: no rail, no pane.
    /// The Mac, which does not ship, keeps the rail and pane below.
    static let phoneColumn: CGFloat = 620
    /// The iPad's scale: the column fills the width less `s5` a side, never
    /// smaller than the phone's own size, never past 1.6.
    static let padScaleMax: CGFloat = 1.6
    static let padMargin: CGFloat = 20
    static func padScale(width: CGFloat) -> CGFloat {
        guard width > 0 else { return 1 }
        return min(padScaleMax, max(1, (width - 2 * padMargin) / phoneColumn))
    }

    /// Below this total width the detail pane is not offered and a row tap
    /// falls back to the sheet. Chosen so the narrowest configuration that
    /// DOES get a pane (iPad Pro 13" portrait, 1032pt) still leaves the list
    /// column ~540pt — wide enough to read as a list, not a sidebar.
    static let minWidthForPane: CGFloat = 980

    /// The Mac window's floor, stated ONCE (2026-08-02).
    ///
    /// It used to be stated twice and the two drifted the day the rail landed.
    /// `CasberiApp`'s `.frame(minWidth:)` gained `+ railWidth` with a comment
    /// explaining that 560 is a statement about the CONTENT column, so leaving
    /// it alone once a fixed 88pt rail moved in "would have quietly redefined
    /// it as 472". `RootShell`'s `UIWindowScene.sizeRestrictions` did not gain
    /// it — and that is the one that BINDS: RootShell's own note records, from
    /// a live measurement, that SwiftUI's `minWidth` does not constrain a
    /// Catalyst NSWindow at all. So the floor really was 560 with a 472pt
    /// column under it, i.e. precisely the outcome the other comment believed
    /// it had prevented. Both sites read this now, so a future rail-width
    /// change moves one number.
    static let macMinContentWidth: CGFloat = 560
    /// **The Mac floor is `minWidthForPane`, not the content column (2026-08-20).**
    ///
    /// The floor was 648 (`macMinContentWidth + railWidth`) against a pane
    /// threshold of 980, so every Mac window from the floor up to 980 rendered
    /// with NO detail pane — and a shell with no pane throws a modal sheet for
    /// every row tap (`PadDetailSelection.present` returns false and the caller
    /// falls back). That is the single largest reason the Mac build read as a
    /// phone app: the app's most common interaction, opening a thing, was a
    /// centred card over the window instead of the list-and-detail shape the
    /// pane was built for, at any window narrower than a 13" iPad in portrait.
    ///
    /// Raising the floor rather than lowering `minWidthForPane` is the honest
    /// direction, and the arithmetic is why: a pane is `paneWidth(for:)`, floored
    /// at 400, and the rail takes a fixed 88 — so a threshold of 900 would leave
    /// the list column 412pt, narrower than the pane beside it, which is a
    /// sidebar wearing a list's name. 980 keeps the list at ~492 and the pane at
    /// its 400 floor, both readable. A Mac can always give 980 points of width;
    /// an iPad mini genuinely cannot, which is why the THRESHOLD stays where it
    /// is and only the Mac's floor moves.
    ///
    /// The DEBUG `-macWindowSize` harness still reaches narrower windows — it
    /// lowers `minimumSize` before asking, deliberately (see
    /// `RootShell.applyMacWindowSizeOverride`), so the narrow-layout branches
    /// stay measurable even though no shipped window can sit in them.
    /// The HEIGHT moved with it, 480 → 640. 480 was chosen when a Mac window
    /// was one scrolling column and "a handful of feed rows above the composer"
    /// was the whole requirement. It is the wrong floor for the shape this app
    /// actually has on a Mac: a detail pane four rows tall is a slot, not a
    /// pane, and a `DSTray` states a height in the 560–660 band that a 480pt
    /// window can only clamp (see `DSSheetSize`). 640 clears the common trays
    /// outright and still asks less of a display than any Mac has offered in a
    /// decade — the smallest current Mac screen is 1280×800.
    static var macMinWindowSize: CGSize {
        CGSize(width: max(macMinContentWidth + railWidth, minWidthForPane), height: 640)
    }

    /// The first-launch window size. Deliberately clear of `minWidthForPane`:
    /// it used to be exactly 980, so a fresh install opened ON the pane
    /// boundary and the first nudge of the resize handle collapsed the pane
    /// and fired the displaced-to-sheet hand-off. A default size should sit in
    /// the middle of a layout, never on its edge.
    static let macIdealWindowSize = CGSize(width: 1120, height: 760)

    /// The list column's cap beside a pane (prd §873). Past this, a wider
    /// window widens the PANE, not the list — Mail's and Notes' shape.
    static let listColumnWidth: CGFloat = 560

    /// The detail pane's width for a given total (the whole surface, rail
    /// included). The pane takes everything the rail and the list column leave
    /// (prd §873, user: "expanding the mac window makes the all feed wider,
    /// but really should expand the side panel"). It was `total * 0.38`
    /// clamped to 400…560, so past ~1,474pt every added point went to the
    /// list, which caps at `readingMaxWidth` and centres — a wide window bought
    /// gutters. Floored at 400 so the narrowest pane shell (980) keeps its
    /// ~492pt list; the pane's own reading rung caps its line length.
    static func paneWidth(for total: CGFloat) -> CGFloat {
        max(total - railWidth - listColumnWidth, 400)
    }

    /// **THE PANE'S MEASURE (prd §1742).** What the pane draws at rest, and a
    /// page it opens, stops at this width and stands at the pane's leading
    /// edge. The pane takes every point past the list (§873), so at a 1440pt
    /// window its rows ran 792pt, a week strip spread across all of it and a
    /// row's trailing fact stood half a screen from its title, wider with
    /// every point the window grew. A thing open in the pane keeps the whole
    /// column: its own reading rung caps the line, and a picture earns the width.
    static let paneMeasure: CGFloat = 620

    /// The reading column — a single file of rows or form fields (Settings,
    /// every bridge setup screen, the feed itself). This is the value
    /// `dsAdaptiveContentWidth()` uses by default. It was 900, which is why
    /// a row's title and its trailing metadata sat ~700pt apart and the app
    /// read as a phone screen stretched to fit.
    static let readingMaxWidth: CGFloat = 700

    /// The wide column — grids and catalogs, which genuinely earn the width
    /// because they answer it with more columns rather than longer rows.
    static let wideMaxWidth: CGFloat = 1040

    /// The floating cluster's cap — today that is the whisper capsule alone.
    ///
    /// It was `agentBarMaxWidth` (680) and it capped the BAR, because the bar
    /// spanned the shell and a capsule holding one placeholder line has no
    /// business being 1376pt wide. Since 2026-08-07 the bar hugs its own two
    /// controls in the bottom-right corner and needs no cap at any width; the
    /// whisper above it still does, and wants a tighter one than the bar ever
    /// did — it is a title over a line of facts, not a row of chrome, so past
    /// a reading column's worth of width the words simply drift apart.
    ///
    /// Deliberately above any iPhone's usable width (the widest is ~430pt, less
    /// two `s4` insets), so this binds on iPad and Mac only and the phone keeps
    /// its whole column.
    static let floatingClusterMaxWidth: CGFloat = 420
}

extension View {
    /// Reserve the source rail's column (user ruling 2026-08-12: "the rail
    /// should be preserved and content not go behind it").
    ///
    /// **Why a padding and not the safe-area inset that is already there.**
    /// The rail rides `.safeAreaInset(edge: .leading)` applied to the
    /// NavigationStack, and that inset NEVER REACHES THE STACK'S CONTENT —
    /// measured on the Mac renderer 2026-08-12, the feed's own
    /// `safeAreaInsets.leading` reads **0** at every window width while the
    /// strip's `.top` inset (applied INSIDE the stack) reads its full 50. This
    /// is the same fact `MainSurface.topInset` already records for the demo
    /// banner — "an inset applied further out reserves space the strip simply
    /// ignores" — met a second time on a second edge, and it is why that band
    /// pads itself by hand rather than trusting the inset.
    ///
    /// So nothing was reserving the rail's 88pt, and what kept it looking
    /// right was arithmetic that only holds on a wide window: the feed is
    /// capped at `readingMaxWidth` and CENTRED, so it clears the rail only
    /// while the space it is centred in exceeds 700 + 2×88 = 876pt. Below
    /// that the column slides under the chips. The detail pane makes that the
    /// NORMAL case rather than an edge one, because its own trailing inset
    /// (applied inside the stack, so it does bind) takes 400–560pt off the
    /// width being centred in: at the shipped default 1120pt window the feed
    /// had 694pt and every row title was drawn beneath the rail, its first
    /// characters cut ("Calendar" → "alendar"). A window had to reach roughly
    /// 1600pt before the collision stopped.
    ///
    /// Applied to the stack's CONTENT — the root pager and each pushed room —
    /// rather than to `dsAdaptiveContentWidth`, which every screen wears: the
    /// same setup screens are also presented as `ConnectFormSheet`, and a
    /// sheet has no rail beside it, so reserving inside that modifier would
    /// shift every connect form 88pt off its own centre.
    ///
    /// What this gives up, stated plainly: rows no longer travel UNDER the
    /// rail, which was the reason the rail became an inset in the first place
    /// (2026-08-10 — "the material finally has something to blur"). That
    /// benefit was never actually being collected, since a capped, centred
    /// column only reaches the chips at the widths where it also reads as
    /// broken. The page photo and the crown pour still run the full width
    /// beneath it — they are painted by a `.background` that ignores the safe
    /// area — so the glass keeps a real backdrop to sample.
    func dsRailColumn(_ reserve: Bool) -> some View {
        padding(.leading, reserve ? PadLayout.railWidth : 0)
    }
}

/// The shell's two iPad columns, restated for a layer that sits OUTSIDE
/// `MainSurface`'s safe-area insets and therefore can't inherit them — today
/// that is `RootShell`'s floating agent cluster (ruling 6: the bar rides every
/// screen the app can push, so it cannot live inside the feed's own insets).
/// One type so the rail/pane arithmetic exists in exactly one place.
struct PadShellInsets {
    let isRegular: Bool
    /// Space the source rail occupies on the leading edge.
    let railInset: CGFloat
    /// Space the detail pane occupies on the trailing edge — zero whenever
    /// the shell is too narrow to render one.
    let paneInset: CGFloat

    /// `paneVisible` is false while a pushed room covers the pane — the rail
    /// lives outside the navigation stack and survives a push, the pane lives
    /// inside it and does not.
    init(regular: Bool, width: CGFloat, paneVisible: Bool = true) {
        isRegular = regular
        railInset = regular ? PadLayout.railWidth : 0
        paneInset = regular && paneVisible && width >= PadLayout.minWidthForPane
            ? PadLayout.paneWidth(for: width) : 0
    }
}

/// The detail pane's selection (2026-07-25) — the iPad half of "a row tap
/// opens a thing".
///
/// A singleton for the same reason `HomeRoute` is one: the row that sets it
/// (`FeedScreen`, deep inside a paged `TabView`) and the view that renders it
/// (`MainSurface`, the pager's own container) are siblings with no binding
/// between them, and threading one through every shape branch would put a
/// binding on rows that don't open things at all.
///
/// `thing` is a HELD `@Model` reference, so it falls squarely under the
/// 2026-07-24 crash class (CLAUDE.md): a foreground bridge heal or a
/// CloudKit-propagated delete can remove it while the pane is open. Every
/// read guards with `isLive`, and `pruneIfDead()` drops it rather than
/// letting the pane trap on a stored property.
@Observable
final class PadDetailSelection {
    // `.shared` DELETED (multi-window, 2026-08-02) — per-window now, held by
    // `SceneState`. A pane selection is the most obviously per-window thing
    // in the app: two windows each open on their own record is the reason to
    // have two.

    /// What the pane is showing. nil = the pane's own resting state.
    var thing: Thing?

    /// Which list that thing was opened from, so the pane's own next/previous
    /// doors walk it (prd §645 pass 3). A VALUE beside the model, never an
    /// array — corollary 4. `.none` for every caller that hands over a row
    /// with no list behind it, which is the default and the safe answer.
    var walk: WalkScope = .none

    /// True only while the shell is ACTUALLY rendering a pane. Written by
    /// `MainSurface` from its measured width; read by every row-tap site, so
    /// no caller has to know the breakpoint or re-derive the size class.
    var paneActive = false

    /// Set the first time the shell measures itself. `paneActive` starts
    /// false and only becomes true after a layout pass, so anything asking
    /// at LAUNCH (a deep link, a Spotlight hand-off, the `-openThing` probe)
    /// would otherwise read a settled-looking `false` that just means "not
    /// measured yet" and take the sheet on a device that has a pane.
    var layoutSettled = false

    /// Handoff when the pane disappears out from under an open thing (Mac
    /// polish, 2026-07-28): on iPad, losing the pane means a ROTATION — a
    /// deliberate act that changes the whole layout at once, so clearing
    /// `thing` outright reads fine. On Mac the same `showsPane` transition
    /// fires on a plain, continuous window drag past `minWidthForPane`, so
    /// silently discarding whatever was open reads as the app randomly
    /// closing what you were reading. `MainSurface` sets this instead of
    /// clearing `thing` directly; `RootShell` observes it and opens the
    /// same thing as a real sheet instead of dropping it.
    var displaced: Thing?

    /// Suspends until the shell has measured itself, so a launch-time route
    /// asks a question that has an answer. Bounded — a shell that never lays
    /// out (nothing on screen to route into) must not hang the caller, it
    /// falls through and the caller takes its normal path.
    func awaitLayout() async {
        for _ in 0..<60 where !layoutSettled {
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    /// Routes a row tap. Returns true when the pane took it — a caller that
    /// gets false must present its own sheet exactly as it always did, which
    /// is what keeps iPhone (and a narrow iPad) on the original path.
    @discardableResult
    func present(_ thing: Thing, walk: WalkScope = .none) -> Bool {
        guard paneActive, thing.isLive else { return false }
        // The open row pressed again gives the box back (prd §1403), as
        // Escape does.
        if let open = self.thing, open.id == thing.id { clear(); return true }
        withAnimation(DS.Motion.standard) { self.thing = thing; self.walk = walk }
        return true
    }

    func clear() {
        withAnimation(DS.Motion.standard) { thing = nil; walk = .none }
    }

    /// Drops a selection whose model died under us (see the class note).
    func pruneIfDead() {
        if let t = thing, !t.isLive { thing = nil }
    }
}

/// **THE iPAD IS THE PHONE, SCALED UP (2026-12-05, user: "it needs to fit
/// the ipad").** The shell lays out at `PadLayout.phoneColumn` wide, reading
/// a COMPACT width as the phone's does, so every phone branch draws; then the
/// whole column (type, marks, spacing) scales to fill the screen less a
/// margin, up to `PadLayout.padScaleMax`. A no-op on the phone and the Mac.
struct PadPhoneColumn: ViewModifier {
    /// The air either side; a sheet's own box is its margin.
    var margin: CGFloat = PadLayout.padMargin
    /// The page's ground behind the column. Off for a cover that stands over
    /// Home and draws its own (`HomeAddCover`).
    var ground = true
    func body(content: Content) -> some View {
        if DS.isPad {
            GeometryReader { g in
                let k = PadLayout.padScale(width: g.size.width + 2 * (PadLayout.padMargin - margin))
                let width = max(1, g.size.width - 2 * margin) / k
                content
                    .environment(\.horizontalSizeClass, .compact)
                    .frame(width: width, height: g.size.height / k)
                    .scaleEffect(k, anchor: .topLeading)
                    .frame(width: width * k, height: g.size.height, alignment: .topLeading)
                    .frame(width: g.size.width, height: g.size.height)
            }
            .background { if ground { DS.page.ignoresSafeArea() } }
        } else {
            content
        }
    }
}

extension View {
    /// A sheet on the iPad: the column's scale inside it (`PadPhoneColumn`)
    /// and the column's width less a sheet's top air, so Move and every
    /// sheet read as the phone's, scaled as Home is. A no-op elsewhere.
    @ViewBuilder
    func padSheet() -> some View {
        if DS.isPad {
            let screen = UIScreen.main.bounds.size
            modifier(PadPhoneColumn(margin: 0))
                .background(PadSheetSize())
                .presentationSizing(DSSheetSize.Sizing(width: screen.width - 2 * PadLayout.padMargin,
                                                       height: screen.height - 6 * PadLayout.padMargin))
        } else {
            self
        }
    }
}

/// **THE SHEET'S SIZE, SAID TO UIKIT (2026-12-23).** `presentationSizing` is
/// ignored for a sheet raised from a pushed page on the iPad: the column calls
/// itself compact (`PadPhoneColumn`), the pushed page's own controller takes
/// that as its trait, and the sheet falls back to the system's small box
/// (seen on How your accounts work and Data; a sheet the shell raises was
/// right). The presented controller's own preferred size is honoured from
/// both. It is read off the window, so a turn or a resized window keeps up.
private struct PadSheetSize: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        return probe
    }

    func updateUIView(_ view: Probe, context: Context) { view.fit() }

    final class Probe: UIView {
        private var turning: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            fit()
            turning = window?.windowScene?.observe(\.effectiveGeometry) { [weak self] _, _ in
                Task { @MainActor in self?.fit() }
            }
        }

        func fit() {
            guard let bounds = window?.bounds, bounds.width > 0 else { return }
            var next = self.next
            while next != nil, !(next is UIViewController) { next = next?.next }
            guard var sheet = next as? UIViewController else { return }
            while let parent = sheet.parent { sheet = parent }
            guard sheet.presentingViewController != nil else { return }
            let size = CGSize(width: bounds.width - 2 * PadLayout.padMargin,
                              height: bounds.height - 6 * PadLayout.padMargin)
            if sheet.preferredContentSize != size { sheet.preferredContentSize = size }
        }
    }
}
