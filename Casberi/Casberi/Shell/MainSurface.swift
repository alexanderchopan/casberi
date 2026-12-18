import SwiftUI
import SwiftData
import UIKit

/// The one surface (2026-07-13, drastic restructure; the Pinned board
/// retired 2026-07-20, docs/archive/agent-brief.md rulings 11-12): the app is a
/// single scrolling destination with a fixed chip header — All leads, then
/// every source. Content-first, always: the per-app glance job the board
/// used to carry moved to the agent's own kept-ask chips; this surface is
/// uniformly the feed now. The agent's bar floats over this from RootShell's
/// own ZStack (not this surface's — it rides every screen this app pushes).
///
/// This container owns the ONE `NavigationStack` and the shared management
/// doors (avatar → Settings, grid → Apps) so they can't drift between screens
/// or reconcile two route singletons the way the old Home/Feed split did. Each
/// body keeps its own inner pushes (a project, a bridge panel) but no longer
/// carries a stack of its own.
// `WalletSection` is Foundation-only so `wallet-section-selftest.sh` can
// compile it WHOLE; the SwiftUI protocol therefore lands here, beside the
// only place that consumes it, rather than on the declaration — one
// control, several vocabularies, no type dragging SwiftUI into a harness.
extension WalletSection: DSSectionScope {}

struct MainSurface: View {
    // Whole corpus, newest first — but hydrating ONLY the columns this surface
    // reads (2026-07-24 perf). This screen never renders a Thing's body
    // (FeedScreen does, with its own query); it only needs source/capturedAt
    // for the chip strip and id/tags/title for the arrival watcher. Without
    // `propertiesToFetch`, every write re-materialized the whole corpus WITH
    // its heavy inline text (content/enrichedText/postText) on the main
    // thread — the dominant steady-state cost as the corpus grows. Every
    // property read off `things`/`feedThings` here is in this set, so nothing
    // faults; the objects never leave this view.
    @Query(MainSurface.chipCorpus) private var things: [Thing]
    @Environment(\.modelContext) private var modelContext
    private static var chipCorpus: FetchDescriptor<Thing> {
        var d = FetchDescriptor<Thing>(sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.propertiesToFetch = [\.id, \.source, \.capturedAt, \.title, \.tags]
        // BOUNDED (2026-08-06). `propertiesToFetch` made each row cheap and
        // never bounded how many, so this materialised the whole corpus every
        // time the body touched it — and `.onChange(of: things.count)` below
        // touches it on EVERY body pass, which is what made it 25.0% of the
        // main thread on a 6,000-row corpus (`main-thread-profile.sh`).
        //
        // What survives the bound is exactly what this query is still for: the
        // newest row for the resting pane (`latestArrival`), and the id set the
        // arrival watcher diffs. Both are inherently about what just landed, so
        // a recent window is the RIGHT input, not a compromised one — an
        // arrival is by construction near the top of a newest-first list.
        //
        // The chip SET no longer comes from here at all (`newestPerSource`),
        // because that question needs an exact answer at any age and a window
        // cannot give one. Two questions, two shapes.
        //
        // Two things the watcher relies on that the bound leaves intact: rows
        // ageing OUT of the window can never fake an arrival, since `fresh` is
        // a set SUBTRACTION and only additions count; and `firstEver` is
        // additionally gated on a persistent `bloom.seen.<source>` flag, so a
        // source whose older rows sit outside the window still cannot replay
        // its connect celebration.
        d.fetchLimit = 400
        return d
    }
    @Environment(ShellChrome.self) private var chrome
    /// Read for the connected-seat chips (prd §234, §1036): a connected seat
    /// earns a chip with nothing landed yet.
    @Environment(BridgeStore.self) private var store
    // Per-WINDOW, not per-process (see `SceneState`): `RootShell` owns one of
    // each and injects them, so a second window routes and filters on its own.
    @Environment(FeedFilter.self) private var filter
    @Environment(HomeRoute.self) private var route
    /// The watch list behind the wallet face rail (prd §357) — this surface now
    /// draws that rail, so it reads the store directly rather than through the
    /// feed. Process-wide by nature: which wallets you watch is not a property
    /// of a window.
    @Bindable private var wallet = WalletStore.shared

    /// iPad (2026-07-25). `regular` alone decides the RAIL; the detail pane
    /// additionally needs real width (see `PadLayout.minWidthForPane`), so
    /// the shell measures itself rather than guessing from the idiom — an
    /// iPad mini in portrait and an iPad in Slide Over are both "iPad" and
    /// neither can hold two columns.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var surfaceWidth: CGFloat = 0
    @Environment(PadDetailSelection.self) private var detail

    private var isRegular: Bool { horizontalSizeClass == .regular }
    private var showsPane: Bool { isRegular && surfaceWidth >= PadLayout.minWidthForPane }
    /// The rail is every regular-width surface now — iPad AND Mac (user
    /// ruling 2026-08-01, reversing 2026-07-28's "Mac keeps the horizontal
    /// strip"). That ruling pre-dates living with the detail pane, and the
    /// pane is what made it wrong:
    ///
    ///   • The strip is a `.safeAreaInset(edge: .top)` applied INSIDE the
    ///     pane's own trailing inset, so it spans the feed column only — and
    ///     the pane takes up to 560pt the moment the window passes
    ///     `minWidthForPane`. The strip's room therefore SHRINKS exactly when
    ///     the window grows enough to earn a pane, which is how it came to be
    ///     cutting chips off (user report).
    ///   • Horizontal scrolling with hidden indicators is a touch idiom.
    ///     Chips past the fold are invisible to a cursor and reachable only by
    ///     shift+scroll; a rail takes a plain wheel and shows more sources at
    ///     once than the pane-narrowed strip ever did.
    ///   • The rail lives OUTSIDE the NavigationStack (see `body`), so it
    ///     survives into Apps, Settings and every bridge form — the strip
    ///     vanishes in all of them. The argument the iPad rail was built on
    ///     ("primary navigation that disappears the moment you use it is the
    ///     phone's compromise, made because a phone has no room to keep it")
    ///     is if anything stronger on a desktop window.
    ///   • Position is half the identity of an icon-only chip. A horizontal
    ///     strip's visible set changes on every window resize; a rail's
    ///     doesn't.
    ///
    /// This also settles a mismatch that shipped with the 2026-07-28 ruling:
    /// `PadShellInsets` insets the floating agent bar by `railWidth` for any
    /// REGULAR shell, and Mac reports regular — so the bar has been floating
    /// 88pt clear of a rail that wasn't rendered. The two agree again now.
    ///
    /// The detail pane (`showsPane`) is untouched — that's a width question,
    /// not an axis one.
    private var showsRail: Bool { isRegular }

    /// The width the ROOM gets out of a shell `width` (prd §805): the shell
    /// minus the rail's column and the detail pane's, both of which are
    /// reserved by modifiers OUTSIDE the frame this feeds. `nil` when there is
    /// no measurement yet, so the pin is never a guess.
    private func pinnedRoomWidth(_ width: CGFloat) -> CGFloat? {
        guard width > 0 else { return nil }
        let rail = showsRail ? PadLayout.railWidth : 0
        let pane = isRegular && width >= PadLayout.minWidthForPane
            ? PadLayout.paneWidth(for: width) : 0
        let room = width - rail - pane
        return room > 0 ? room : nil
    }

    /// What sits BELOW the feed: the demo's marking, the room's own controls,
    /// then the source strip against the bottom edge (prd §591, 2026-09-03,
    /// user: *"what if the rail for source chips was at the bottom of the
    /// screen instead of the top and fab became one of them but was first and
    /// fixed on the left"* — "it would kind of be like a mac dock", "on the
    /// phone").
    ///
    /// **The argument was already written in this codebase, against the
    /// arrangement it shipped with.** `AgentBar`'s own note gives three reasons
    /// the sources tray lives on the bar rather than on the strip's catalogue
    /// door, and the first is *"this bar is in the bottom thumb zone and the
    /// strip is at the top, which is the hardest place to reach on a phone"* —
    /// said of the strip that IS this app's primary navigation. A door was
    /// moved to the bottom because the top could not be reached; the fix is to
    /// move the thing that could not be reached.
    ///
    /// **The stacking order is reading order, and it inverts with the edge.**
    /// At the top the strip led and the room's controls sat under it, nearer
    /// the room. At the bottom the same relationship puts the strip LAST —
    /// against the edge, in the shortest reach, since it is the control used
    /// most and from every room — with the room's own controls above it and
    /// the demo's marking above those. Nothing about what each row IS changed;
    /// only which edge the stack grows from.
    ///
    /// **Why the banner is HERE and not on the shell.** It was tried twice on
    /// `RootShell` — once as a top-aligned child of its ZStack, once as a
    /// `safeAreaInset` on this whole surface — and both drew it straight over
    /// the chips, clipping the avatar and the first two rooms. The cause is
    /// that this strip is itself a `.safeAreaInset` applied INSIDE the
    /// NavigationStack, whose toolbar is hidden so it owns the top of the
    /// screen outright (see `.toolbar(.hidden, for: .navigationBar)` below):
    /// an inset applied further out reserves space the strip simply ignores.
    /// So the marking joins the one inset that already owns this edge.
    ///
    /// **Why it is its own property.** Inlining these two into the modifier
    /// chain blew the type-checker's budget outright ("unable to type-check
    /// this expression in reasonable time") — the same failure `shellPhaseAware`
    /// was split out of in `RootShell`, and it only appears on a cold build,
    /// so an incremental build will happily hide it until a TestFlight archive.
    @ViewBuilder
    private var bandInset: some View {
        // **This band wears the FEED's own geometry — the rail's column reserved,
        // then the same reading cap, centred the same way (prd §361, 2026-08-11,
        // user: "the demo banner is too wide… lets make it thinner").**
        //
        // Both halves are one bug with two faces, and it is worth stating why a
        // hand-rolled inset could not have fixed either. `topInset` is a
        // `.safeAreaInset(edge: .top)` applied INSIDE the NavigationStack while
        // the rail is a `.safeAreaInset(edge: .leading)` applied OUTSIDE it, on
        // the stack — so the rail spans the window's full height from its very
        // top, and this band is laid out across the FULL width beneath it. The
        // stack's CONTENT respects the leading safe area and is then capped by
        // `dsAdaptiveContentWidth()`; a top inset view inherits neither. So the
        // band ran under the rail's doors at one end and past the feed column at
        // the other — the banner's first word sitting behind the avatar, its
        // "Exit" hanging ~100pt beyond the card below it.
        //
        // Reserving the rail with a spacer and applying the FEED'S OWN modifier
        // to what remains makes the two provably agree, rather than approximately
        // agree: same cap, same centring, same region, one modifier. A
        // `.padding(.leading, railWidth)` (the first cut) fixed only the overlap
        // and left the column mismatch, because the cap is not a padding.
        //
        // `dsAdaptiveContentWidth()` is a no-op on compact, and `showsRail` is
        // false there, so the iPhone keeps its full-width band exactly as before.
        //
        // The banner is the visible casualty but not the only one: `roomControls`
        // moved into this inset today (§357), so the venue switcher and the face
        // rail were mis-columned too — harder to notice, since a control is still
        // tappable everywhere it is not covered.
        //
        // **The rail's column is reserved with PADDING, not a spacer view, and
        // that is a measured correction rather than a style preference.** The
        // first cut put `Color.clear.frame(width: railWidth)` in an `HStack`
        // beside the band — and `Color` is a shape that fills whatever it is
        // offered, so constraining only its WIDTH left its height unbounded and
        // it grew to the full window. The top inset then owned the entire
        // surface: the feed rendered nothing at all and the banner floated in the
        // vertical middle of an empty canvas. Caught on the Mac renderer, one
        // snapshot after the change; it builds and it passes every static check.
        //
        // The padding is applied OUTSIDE the cap on purpose. It reduces the width
        // proposed to `dsAdaptiveContentWidth()`, so the 700pt column centres
        // within what remains after the rail — which is precisely the geometry
        // the feed's own content gets from the leading safe area. Inside the cap
        // it would instead eat 88pt OF the column and shift it off-centre.
        // **Capped like the feed but pinned LEADING, and that difference is
        // measured rather than chosen.** `dsAdaptiveContentWidth()` — the
        // modifier the feed itself wears — caps at `readingMaxWidth` and CENTRES;
        // applied here it produced a band of exactly the right width sitting
        // 43pt to the right of the card beneath it, because the feed's column is
        // left-biased in practice rather than centred. Pinning the band to the
        // leading edge instead lands its capsule within ~6pt of the card's edge
        // (measured off the Mac renderer: card at 112pt, banner capsule at 106pt
        // once `DemoBanner`'s own `s4` inset is counted).
        //
        // So this deliberately does NOT reuse the feed's modifier, and says why:
        // sharing a modifier is only worth it when it produces agreement, and
        // here it produced a matching WIDTH with a mismatched EDGE — which reads
        // worse than the overhang it replaced, since the eye tracks the left
        // edge of a stack of cards.
        //
        // **The `.padding(.leading, railWidth)` this used to end with is GONE
        // (2026-08-12).** It was this band paying for the rail on its own,
        // because nothing else did; the pager now reserves that column for
        // everything inside it (`dsRailColumn`), and keeping the padding here
        // as well would inset the band twice and put it 88pt right of the
        // cards it sits above. The cap and the leading pin stay exactly as
        // measured above — the band still wears the feed's own geometry, it
        // just no longer has to reach outside itself to get it.
        bandContent
            // THE SCRIM (2026-08-23, inverted by §591). This band had NO
            // background of its own: each chip carries its own glass, and the
            // gaps BETWEEN the strips were fully transparent — so scrolling
            // content passed through the chrome and collided with it. Reported
            // on the Wallet room, where three strips stack (source chips,
            // venue switcher, face rail) and a card headline was legible in
            // the gaps between all three at once.
            //
            // A GRADIENT, not a plate: this band is up to three rows tall,
            // and a flat opaque block that deep reads as a second header
            // rather than as chrome the page slides under. Solid where the
            // chips sit, clearing at the edge that faces the feed, so the
            // page still visibly continues underneath — the thing that makes
            // this surface feel airy, kept, minus the collision.
            //
            // `DS.page`, never a material: design law puts Liquid Glass on
            // the FLOATING layer alone, and this is chrome that content
            // scrolls beneath, not a floating panel.
            //
            // **THE POUR IS NOT COMPOSITED HERE ANY MORE, and that is the
            // edge change rather than a reversal of the 2026-08-24 fix.** That
            // fix existed because this band sat in `crownPour`'s densest stop:
            // an opaque plate there blanked the one field §159 promises
            // "everywhere, always". At the bottom of the screen the pour has
            // already faded to nothing (150pt from the top, `crownPourRecipe`),
            // so there is nothing under this band to preserve — compositing it
            // would paint a second, upside-down pour against the bottom edge,
            // which is a wash §524 does not describe and no other surface
            // wears. The pour itself is untouched and still drawn by `body`.
            //
            // The mask runs the other way for the same reason the stack does:
            // solid against the bottom edge where the chips sit, clearing
            // upward into the feed.
            //
            // **THE RAMP IS A FIXED LENGTH, NOT A FRACTION OF THE BAND** (prd
            // §649 amendment, 2026-09-08). It was `location: 0.25` — a quarter
            // of the band's OWN HEIGHT — so the softness grew with the number
            // of rows stacked in it, which is exactly backwards: the more this
            // band holds, the more of it went see-through.
            //
            // MEASURED off the report's own screenshot (1320×2868, scale 3.36,
            // a 393pt screen), Social with three rows:
            //
            //   venue capsule   2136–2292px
            //   gap             2292–2352px   ← feed text legible here
            //   face rail       2352–2508px
            //   gap             2508–2544px
            //   dock slab       2544–2736px
            //
            // Band 2136px → screen bottom = 218pt, so the quarter was a **54pt**
            // ramp: it covered the whole first control row and did not reach
            // full opacity until the top of the second. That is the line of feed
            // text sitting between the strips in the report.
            //
            // **s6 (24pt) is not a chosen number — it is what the fraction
            // already yields for a dock-only band**, which measures 96pt on the
            // same screenshot (dock slab 192px + the bottom safe area). So the
            // one-row case, where the old rule was right, is unchanged to the
            // point; only the stacked case moves, and it moves to the same edge
            // the dock alone has always had.
            //
            // **The 2026-08-23 airiness argument survives this and is why the
            // ramp stays at all.** "A flat opaque block that deep reads as a
            // second header" is about the EDGE where the band meets the feed,
            // and a 24pt ramp is that edge. The gaps BETWEEN the strips are
            // interior to one control cluster, and a feed row legible in them is
            // the collision this scrim exists to stop, not airiness. The change
            // in solid area is smaller than that argument suggests: 75% → 89%
            // for a three-row band.
            //
            // A fixed ramp is also steadier. The band's height changes on its
            // own — a row appears, the dock folds under a scroll — and a
            // fractional ramp re-lengthed on every one of those; this one does
            // not move.
            .frame(maxWidth: showsRail ? PadLayout.readingMaxWidth : .infinity,
                   alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the top band actually stacks. Split out of `topInset` only so that
    /// view can reserve the rail's column around it — see there.
    @ViewBuilder
    private var bandContent: some View {
        VStack(spacing: 0) {
            // The demo's marking is NOT in this band any more (§591 amendment,
            // user: "i think for demo purposes the demo banner should be at the
            // top of the screen"). Its 2026-08-07 note said it had to join this
            // inset because two attempts to host it on `RootShell` drew it
            // straight over the chips — and that was a fact about the CHIPS
            // being at the top, not about the banner. With the band at the
            // bottom the top of the screen is empty, so the obstacle is gone
            // and the reason to move is plain: this is a marking about the
            // whole app state, not a control, and at the bottom it was pushing
            // the dock up by its own height while sitting in the thumb zone
            // reserved for things you press. Since prd §919 it is a layer of
            // `RootShell`'s stack, an overlay that moves nothing.
            // The room's own two controls, ABOVE the strip and BELOW the feed
            // (prd §357, moved to this edge by §591). Both were
            // `safeAreaInset`s on `FeedScreen` until §357 — see `roomControls`
            // for why that could not work, an argument the edge does not
            // change.
            // **A RAIL APPEARING MUST NOT BOUNCE THE SCREEN (prd §674, user:
            // "when i enter social the screen bounces b/c we have extra stuff
            // at the bottom, it shouldn't do that").** This band is the feed's
            // bottom `safeAreaInset`, so anything that changes its HEIGHT
            // changes the scroll view's content inset — and the room change
            // that reveals a face rail runs inside `land`'s
            // `DS.Motion.standard`, a spring with **bounce 0.15**. A bouncing
            // spring driving a scroll view's inset is a bouncing screen: the
            // rows settle, overshoot and come back, which is what was reported
            // for Social and is true of any room that carries a rail.
            //
            // The override is `DS.Motion.glide` (bounce 0), not nil: the height
            // still needs to change smoothly, it just must not overshoot —
            // §667's own ruling for anything that names a position, which is
            // what an inset is. Guarded on `t.animation != nil` for §697's
            // reason, so an un-animated write stays un-animated.
            //
            // Scoped to `roomControls`, NOT the whole band: the strip below it
            // owns the folder's spring (`DS.Motion.folder`, bounce 0.32,
            // §663/§668), and flattening that would take the dock's signature
            // with it.
            roomControls
                .transaction { t in
                    if t.animation != nil { t.animation = DS.Motion.glide }
                }
            // THE STRIP IS GONE FROM THE PHONE'S BAND (prd §930, 2026-09-26).
            // The category tiles are rows of the rooms tray now (`RoomsTray`,
            // a layer of `RootShell`'s stack the face opens), so nothing here
            // scrolls and the band is the room's own controls alone. The rail
            // (`sourceStrip(axis: .vertical)`) is untouched: on iPad and Mac
            // the tiles stand at the leading edge and never needed a scroll.
        }
    }

    /// The folded-category switcher and the wallet face rail, mounted at the
    /// SHELL rather than inside the feed (prd §357, 2026-08-11).
    ///
    /// **They were pinned to the one thing that gets destroyed on every move
    /// they make.** Both were `.safeAreaInset(edge: .top)` on `FeedScreen`, and
    /// this surface renders exactly one `FeedScreen` carrying `.id(filter.source)`
    /// under an asymmetric move transition (see `surface`) — so picking a venue
    /// tore down the switcher that was picked, slid it off one edge, and slid an
    /// identically-configured new one in from the other. Three costs, all
    /// invisible as bugs because everything still worked:
    ///
    ///   • `CategoryVenueSwitcher`'s selection fill rides `matchedGeometryEffect`
    ///     and its `@Namespace` died with the screen. A venue pick is the ONLY
    ///     event that changes `active`, so the fill could never once travel —
    ///     the control documented "a selection fill traveling on matched
    ///     geometry" and shipped two states blinking, which is precisely what
    ///     the source chips' own 2026-07-14 ruling forbids. Same for its
    ///     `proxy.scrollTo(active)` re-centre, which was a fresh `onAppear`
    ///     every time rather than the animated move it is written as.
    ///   • The wallet rail replayed five identical faces sliding out and back
    ///     in to say nothing had changed — §356 moved the SCOPE to the shell
    ///     because it spans the category, while the control that sets it stayed
    ///     a property of one room.
    ///   • Chrome that is pinned so content can travel beneath it was itself
    ///     travelling. That is the whole argument the pinning was chosen for.
    ///
    /// Mounted here they stand still and the room moves under them, which also
    /// means the transition animates only what actually changed.
    ///
    /// **They still vanish into a pushed room, and that is not incidental.**
    /// This inset is applied INSIDE the `NavigationStack` (unlike `railInset`),
    /// so wallet history, the wallet manager and every bridge form cover it —
    /// the behaviour they had for free as feed insets, kept deliberately: a
    /// scope control above a screen it does not scope is a dead control.
    ///
    /// Gating lives with each control (`CategoryFold.switcherFloor`,
    /// `WalletScopeRail.shows`) rather than being restated here.
    /// **One rail, two rooms** (prd §362, 2026-08-11). The social faces were a
    /// head CARD inside the feed (`SocialRosterHero`) that scrolled away and
    /// navigated; they are the same pinned filtering rail the wallets wear now.
    /// They can never both draw — a source is in the Wallet category or it is a
    /// social room, never both — so the two `if`s are alternatives, not a stack.
    @ViewBuilder
    private var roomControls: some View {
        // **THE FOLDER TOUCHES THE DOCK; THE FACES SIT ABOVE IT** (user,
        // 2026-09-08: "on socials we can't have the avatars in between rows!
        // the rows of sources need to be by the doc and the faces can be above
        // the row not the other way around" — prd §649).
        //
        // The two are different kinds of control and the order is not a taste
        // question, because ONE OF THEM POINTS. `DockSpringRow` draws a tail —
        // a rounded diamond at its `.bottomLeading`, offset to the tapped
        // chip's x — and springs from `UnitPoint(y: 1.15)`, i.e. out of a point
        // BELOW itself. With the face rail stacked underneath, that diamond
        // aimed at a row of avatars and the folder appeared to spring out of
        // them. The folder is the dock's own chip opened; a filter within the
        // room it lands you in is a separate object and belongs further from
        // the hand.
        //
        // **…AND SINCE §753 THEY ARE ONE ROW** (user: "b seems most like a mac
        // dock", then "lets go with B"). Three glass strips stacked — faces,
        // folder, dock — put two pills of circles over the dock, one pointing
        // and one not, and they read as one object repeated. The faces now
        // ride the folder's own capsule AFTER the venues, so §649's reason
        // survives inside the row: the venues lead, the tail still lands on a
        // venue over its chip, and nothing that points sits above anything it
        // does not point at. With the folder closed the capsule draws no tail.
        //
        // **AND THE VENUES LEAD IT WITH THE FOLDER SHUT TOO (prd §754, user:
        // "this isn't how we designed the dock, how a user know they're on
        // forecastor").** For a day the closed capsule carried the faces
        // ALONE — a pill of avatars over a dock whose lit tile said `Social`.
        // That tile names the CATEGORY, and it may not name the room: a
        // category chip carries no brand mark by the 2026-08-11 ruling
        // ("honestly i think it just looks confusing for those logos to be in
        // the category chips"), so with the venue row gone nothing on the
        // screen said Farcaster rather than Bluesky or Nostr. The capsule now
        // always leads with WHERE YOU ARE: one seat shut, the category's
        // venues open, and `lead` is nil whenever `venues` is not.
        //
        // The MOUNT is untouched, which is the whole of 2026-09-06's objection
        // ("every folded room wear[ing] its venues row permanently … 80-odd
        // rooms each carrying a second row"): this row appears where it already
        // appeared — an open folder, or a room whose faces show — and a room
        // with neither still has no row at all.
        //
        // **A FACE RAIL SHOWS WHENEVER ITS ROOM HAS SOMETHING TO PICK (prd
        // §750, 2026-09-15).** It showed only while the category's folder was
        // up or a scope was already live, so a person who swiped into
        // Farcaster or Wallet with the folder closed never learned the faces
        // existed. Each rail's own `shows` (more than one account) is the
        // whole gate. §674 is untouched: a room change still settles this
        // row's height on `glide`.
        //
        // **THE FOLDERS SPRING UP OUT OF THEIR CHIP (2026-09-05, the Mac-dock
        // folder — see `DockSpringRow`).** The chip itself never moves, so the
        // word that closes the folder is where the finger just was.
        //
        // **A CAPSULE THAT IS ALREADY UP SHOWS ITS ROOMS (prd §823, user: "when
        // you open wallet it shows all and the other wallets you are following
        // but doesn't show the other rooms unless you press wallet again, and
        // someone may not realize that").** Where the faces mount the row
        // anyway, the category's venues ride it at rest too, so the sibling
        // rooms are never behind the lone lead seat's unmarked tap. No row is
        // added — the mount below is unchanged — and a room with no faces
        // keeps §754's one seat and no capsule.
        //
        // **EXCEPT IN A SOCIAL ROOM (prd §956, user: "when a social room is
        // open, like Farcaster here, we can't have the X room showing", then
        // "to reach X, the person should have to swipe or open the tray").**
        // A social room's faces are that network's people, and X lit between
        // Farcaster's seat and Farcaster's faces read as if they were X's.
        // On the phone the capsule draws nothing since §959 moved the faces
        // into the room (§1044): venues are a swipe or the tray. Where the rail stands, a folder the rail's chip springs is the
        // rail's own navigation and keeps its rooms.
        let socialRoom = FeedScreen.isSocialRoom(filter.source)
        let openVenues = socialRoom && !showsRail ? [] : folderVenues
        let facesShow = roomFacesShow
        let venues = openVenues.isEmpty && facesShow && !socialRoom ? restingVenues : openVenues
        if !venues.isEmpty || facesShow {
            // BESIDE THE FACE, never under it (prd §935). The capsule stood
            // above the strip; with the strip in the tray (§930) it fell onto
            // the seat's own line at the leading edge, where the face already
            // stands, and covered it in every room with faces or venues. On
            // the phone it starts where the seat ends and shares its centre
            // line; where the rail stands no seat shares the edge.
            DockSpringRow(anchorX: openVenues.isEmpty ? nil : chrome.folderAnchorX,
                          seatClearance: showsRail ? 0 : DSDock.agentSeat(minimized: false) - DS.Space.s4,
                          bottomInset: showsRail ? DS.Space.s2 : DSDock.agentBottomInset(minimized: false)) { anchorLocalX in
                DockFolderRow(
                    venues: venues,
                    springs: !openVenues.isEmpty,
                    standing: filter.source,
                    lead: venues.isEmpty ? standingVenue : nil,
                    onOpenFolder: openStandingFolder,
                    category: openCategory ?? currentCategory ?? "",
                    compact: chrome.minimized && !showsRail,
                    anchorLocalX: anchorLocalX,
                    onPick: { venue in
                        // A finger on the strip, one row down (prd §674).
                        chrome.lastChipTouch = Date.timeIntervalSinceReferenceDate
                        chrome.sourceRequest = venue
                    },
                    faces: { roomFaces })
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, facesShow && showsRail ? DS.Space.s2 : 0)
        }
        // THE OCTOPUS'S FOLDER IS GONE (prd §697, 2026-09-11) — with the
        // ask deprecated it held two doors, and two doors are cheaper drawn
        // than hidden behind a tap (`DockDoors`, in the seat the bar had).
    }

    // `roomControlsAvailable` was DELETED in the §591 amendment. It existed to
    // decide whether a re-tap on the active chip should toggle the room's row
    // or fall back to popping the stack, back when a chip tap ALSO switched
    // rooms and the two behaviours had to share one gesture. A folder tap no
    // longer switches anything, so `CategoryFold.isCategory` answers the whole
    // question at the call site: a category chip opens, everything else moves.

    /// The category whose folder is open, if one is.
    private var openCategory: String? {
        if case .category(let category) = chrome.openFolder { return category }
        return nil
    }

    /// The open folder's venues, or none. Under `CategoryFold.switcherFloor` a
    /// folder has nothing to switch between, so it draws no seats.
    private var folderVenues: [String] {
        guard let category = openCategory else { return [] }
        let venues = categoryVenues[category] ?? []
        guard venues.count >= CategoryFold.switcherFloor else { return [] }
        return CategoryFold.scopes(category: category, present: Set(venues))
    }

    /// The standing category's venues, for a capsule the faces keep up while
    /// the folder is shut (prd §823). Same floor and order as an open folder.
    private var restingVenues: [String] {
        guard let category = currentCategory else { return [] }
        let venues = categoryVenues[category] ?? []
        guard venues.count >= CategoryFold.switcherFloor else { return [] }
        return CategoryFold.scopes(category: category, present: Set(venues))
    }

    /// The seat drawn alone at the capsule's head while the folder is shut
    /// (prd §754) — the room you are standing in.
    ///
    /// Nil where there is no room to name: the All feed, and any seat the
    /// catalogue files under no category. `filter.source` is a REAL seat at all
    /// times (`CategoryFold`'s central invariant), so this is never a category
    /// word and `BridgeIcon` always has a mark to draw.
    private var standingVenue: String? {
        guard currentCategory != nil, !filter.source.isEmpty else { return nil }
        return filter.source
    }

    /// The lead seat's act: spring the standing room's folder open.
    ///
    /// Routed through `ShellChrome.folderRequest` rather than set here, because
    /// the ANCHOR is the strip's own geometry — the tail must land on the
    /// category's chip, and only `SourceChips` knows where that chip is (see
    /// `anchorX(for:)`). Same hop, same reason, as `sourceRequest`.
    private func openStandingFolder() {
        guard let category = currentCategory else { return }
        // On the phone the strip is the rooms tray (prd §930): the seat's tap
        // raises it, which is the folder one size up — every category and
        // every source, not just this one's.
        if showsRail {
            chrome.folderRequest = category
        } else {
            // The tray is Search since prd §1714: the seat lands in its
            // category's room, as the Feed's section name does.
            chrome.sourceRequest = category
        }
    }

    /// Whether any of the room's face rails has something to pick — the same
    /// test each rail makes, asked once so the folder row can decide to mount
    /// with no venues in it (prd §753).
    private var roomFacesShow: Bool {
        // THE BAND CARRIES NO FACES (prd §1407): the wallet family's accounts
        // (§1405) and a social room's people are menus on the room's title.
        false
    }

    /// The faces the folder row carries after its venues (prd §753). At most
    /// one of the two draws: a source is a social room or in the wallet
    /// family, never both.
    @ViewBuilder
    private var roomFaces: some View {
        EmptyView()
    }

    /// The category the room you are STANDING IN belongs to, if any.
    private var currentCategory: String? {
        BridgeCatalog.category(forSource: filter.source)
    }



    // THE SOCIAL FACES LEFT THE BAND TOO (prd §1407): `FeedScreen.peopleTitleMenu`.

    // THE ACCOUNT RAIL LEFT THE BAND (prd §1405): the wallet family's accounts
    // are a menu on the room's title (`FeedScreen.accountTitleMenu`), read off
    // the rail the chrome still publishes (`ShellChrome.accountRail`).


    /// One pushed room. Split out of the `navigationDestination` closure only
    /// so that closure can reserve the rail's column around it (see there) —
    /// the switch itself is unchanged, case for case.
    @ViewBuilder
    private func pushedRoom(_ node: HomeRoute.Node) -> some View {
        switch node {
        case .apps:
            // A door, never pushed since prd §1129 (`HomeRoute.present`).
            appsPlace
        default:
            leafRoom(node)
        }
    }

    /// **APPS, ADDRESSES AND SETTINGS ARE PLACES IN YOU (prd §1129).** They
    /// stand where a room stands, under the You title row each draws
    /// (`YouHead`), so a pick from the pill or the tray cuts to them like
    /// Notes: no push, no back door. The demo's pill reserves its band, as a
    /// pushed screen's did, because these have no lead well to absorb it.
    @ViewBuilder
    private func youPlace(_ place: HomeScope.Place) -> some View {
        switch place {
        case .apps: appsPlace.dsDemoMarkClearance()
        // The master list of everything connected (prd §1136 item 3). It
        // draws through the room's frame (prd §1136f), whose title row
        // already reserves the demo's band, as every room's does.
        case .settings: SettingsHome()
        // Your account (prd §1422): a page of its own, never a room.
        case .move: MoveScreen()
        }
    }

    /// Apps, and its pane wherever the shell has one. **Two columns (prd
    /// §876):** the list keeps the feed's column and what a row opens is
    /// drawn beside it (`HomeRoute.accountsPane`) — the same split the feed
    /// makes for a thing, at the same widths.
    @ViewBuilder
    private var appsPlace: some View {
        if showsPane {
            HStack(spacing: 0) {
                SettingsHome()
                    .frame(maxWidth: .infinity)
                accountsPane
                    .frame(width: PadLayout.paneWidth(for: surfaceWidth))
            }
        } else {
            SettingsHome()
        }
    }

    /// Every pushed screen but Accounts itself — split out so the Accounts
    /// pane can draw them without `pushedRoom` calling itself.
    @ViewBuilder
    private func leafRoom(_ node: HomeRoute.Node) -> some View {
        switch node {
        case .apps:
            // The catalogue rises as a sheet on the phone since prd §1142:
            // `HomeRoute.place` no longer cuts to it.
            SettingsHome()
        case .casberi:
            SettingsHome()
        case .settings:
            SettingsScreen()
        case .move:
            MoveScreen()
        case .reach:
            NetworkReachScreen()
        case .settingsPage(let page):
            SettingsPageView(page: page)
        case .bridge(let dest):
            // Mac's connect form is PUSHED, not raised (see
            // `Destination.raisedByConnect`), and the phone's can stack inside
            // the one sheet (prd §1132), so the one behaviour the sheet's root
            // owns — a one-shot form leaving once its key lands — rides here.
            BridgeDestinationView(destination: dest)
                .connectPushWatcher(dest)
        case .project(let name):
            ProjectDetailScreen(projectName: name)
        case .notes:
            // The Notes room itself (prd §1347): pushed on the phone and the
            // Mac, risen in the sheet on the iPad, so it draws as a sheet's
            // page there.
            FeedScreen(source: Pinboard.room, isActive: true, inSheet: !HomeRoute.pushes)
        case .contacts(let query):
            ContactsPage(query: query)
        case .calendars:
            CalendarsPage()
        case .license(let name):
            LicensePage(name: name)
        case .walletbeatDirectory:
            WalletbeatDirectoryScreen()
        case .l2beatDirectory:
            L2beatDirectoryScreen()
        }
    }

    /// **THE ONE SHEET (prd §1132).** A connect form keeps its own rule
    /// (`ConnectFormSheet` leaves once a one-shot key lands); any other root
    /// is the screen that used to push, with Done and the sheet's own stack
    /// for a step deeper.
    @ViewBuilder
    private func raisedSheet(_ root: HomeRoute.SheetRoot) -> some View {
        @Bindable var route = route
        switch root {
        case .connect(let destination):
            ConnectFormSheet(destination: destination, path: $route.sheetPath) { node in
                leafRoom(node)
            }
        case .node(let node):
            NavigationStack(path: $route.sheetPath) {
                leafRoom(node)
                    .dsSheetDismiss { route.closeSheet() }
                    .navigationDestination(for: HomeRoute.Node.self) { leafRoom($0).dsSheetStep() }
            }
            // A note opened in here (a thing's Edit) rises over the sheet.
            .noteCover(chrome, when: true) { page in
                page.environment(\.modelContext, modelContext)
                    .environment(store)
                    .environment(\.locale, LanguageStore.shared.locale)
            }
            .environment(\.dsInSheetStack, true)
            .dsNavSheet()
        }
    }

    /// The Accounts pane (prd §876): the page a row opened, or nothing at
    /// rest. It says nothing at rest on purpose — the list beside it is the
    /// whole invitation, and a sentence telling you to pick a row is the
    /// explanation §748 asks a screen to earn.
    @ViewBuilder
    private var accountsPane: some View {
        Group {
            if let node = route.accountsPane.last {
                leafRoom(node)
                    .id(node)
                    .transition(.opacity)
                    // The pane's measure (prd §1742).
                    .frame(maxWidth: PadLayout.paneMeasure)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DS.inkGround.ignoresSafeArea())
    }

    /// The rail: the same source strip turned 90° down the leading edge of
    /// every regular-width surface (see `showsRail`), ridden as the stack's
    /// own `.safeAreaInset(edge: .leading)` — see `body` for why.
    ///
    /// It adds NO container material of its own. The doors and the "All" chip
    /// already wear glass inside `SourceChips`, and a slab behind them would
    /// be glass on glass; a source chip is an app icon and stays unfrosted by
    /// the same 2026-07-20 ruling the horizontal strip follows. What the move
    /// changes is not how much glass the rail wears but what is behind it.
    ///
    /// `SourceChips` pins `PadLayout.railWidth` on its vertical branch, so
    /// the width this inset reserves is the same number `PadShellInsets`
    /// holds the agent bar clear by — one constant, not two that can drift.
    @ViewBuilder
    private var railInset: some View {
        if showsRail {
            // THE RAIL IS THE TAB BAR (prd §1402): the three places and
            // Move, your face at its head as Library's tile; the category
            // strip turned 90° (§273) went with the phone's dock. Search is
            // Library's field (prd §1715), which ⌘F focuses.
            PlaceRail(current: PlaceTab.current(filter.source),
                      open: { PlaceTab.open($0, chrome: chrome, route: route) })
                // Clearance for the traffic lights (2026-08-17). With the
                // title bar collapsed (`RootShell.applyMacWindowChrome`) the
                // content runs to the top edge, and the window buttons float
                // over the top-LEFT — which on this layout is exactly where
                // the rail's first source chip sits. Without this the close
                // button lands on a chip: the chip is unclickable and the
                // button looks like part of the app.
                //
                // A fixed inset rather than a safe-area read, because Catalyst
                // reports no safe area for the window buttons — they are drawn
                // by the window, not the scene, so nothing publishes their
                // frame. 32pt is measured against the standard macOS button
                // row (~28pt tall from the top edge) plus a hair, and it is
                // spent only on the Mac.
                .padding(.top, ProcessInfo.processInfo.isMacCatalystApp
                         ? DS.Space.s8 : 0)
        }
    }

    /// The corpus MINUS search-only sources (Contacts) — the same rule Home and
    /// Feed already share (`Corpus.surfaced`), so the chip row lists exactly the
    /// sources the feed shows.
    /// The whole corpus, minus search-only sources — a full walk and a fresh
    /// array every call, so it is read from EVENTS (mount, foreground, an
    /// arrival) and never from a body pass. Measured 2026-07-31: it ran 74
    /// times in one cold launch, because both `chipLabels` and the arrival
    /// watcher's `onChange(of:)` value asked for it on every body evaluation.
    /// See `liveChips` and the watcher below for the two fixes.
    private var feedThings: [Thing] { perfAccum("MainSurface.feedThings") { Corpus.surfaced(things) } }

    /// What the two `onChange(of:)` watchers below key on (2026-08-11) — see
    /// `FeedScreen.corpusRevision` for the full argument; both halves of it
    /// apply here unchanged.
    ///
    /// The part that is specific to this surface: `chipCorpus` is bounded at
    /// 400, so past that `things.count` was pinned and NEITHER watcher ever
    /// fired — no arrival bob, no berry rain, no `refreshLiveChips()` on a
    /// source appearing, no `detail.pruneIfDead()`. Silent, and it reads as
    /// "delight is a bit random" rather than as a broken trigger.
    ///
    /// The watcher still reads `feedThings` INSIDE its closure, where it is
    /// paid once per arrival rather than once per body pass — the point of
    /// the split.
    private var corpusRevision: Corpus.Revision { Corpus.revision(in: modelContext) }

    /// The pane's resting companion to the day (2026-08-02): the newest thing
    /// the All feed would show, rendered as the record it IS rather than named
    /// in a row. See `paneRest`.
    ///
    /// A deliberate exception to the chip corpus's "nothing faults" invariant
    /// above — the card renders a real body, so SwiftData faults the heavy
    /// inline columns back in for exactly ONE object, once. That is precisely
    /// why this isn't a second `@Query`: a fully-hydrated fetch would
    /// materialize a window of records on every write, on every device,
    /// including the phone, where this pane is never rendered and nobody reads
    /// the result. One fault on the surface that shows it beats a standing
    /// cost on the surface that doesn't.
    ///
    /// The eligibility rule is All's own (`Corpus.showsInAll`), so the pane and
    /// the column beside it can never disagree about what just landed — plus
    /// the import receipt, which All keeps and this drops: a receipt is a fact
    /// about the pile, and §249 keeps those off the app's resting surfaces.
    ///
    /// A FUTURE `capturedAt` is skipped, which is the one place this parts from
    /// All's order on purpose. A calendar event carries the event's own time as
    /// its `capturedAt` (that is what lets the agenda lead with what's next), so
    /// the top of All is routinely something that hasn't happened — and a card
    /// captioned "Latest" over "Evening run · in 45 minutes" is a wrong word,
    /// not a debatable one. What's ahead is the DAY's job, one card up.
    ///
    /// `first` on a newest-first array short-circuits, so this walks a handful
    /// of elements, and only `source` is read for a non-bulk thing (both
    /// `Corpus` checks guard on it before reaching `sourceRef`, which is NOT in
    /// the fetch set above).
    private var latestArrival: Thing? {
        let now = Date.now
        return things.first {
            $0.isLive
                && $0.capturedAt <= now
                && !Corpus.roomOnlySources.contains($0.source)
                && Corpus.showsInAll($0)
                && !Corpus.isImportReceipt($0)
        }
    }

    /// First-ever thing from a source blooms its hue across the header once.
    @State private var bloomHue: Color?
    /// Generation token — a second bloom inside the first's 1.4s window must
    /// not be cut short by the first's clear timer (review catch 2026-07-13).
    @State private var bloomGen = 0
    /// The ids seen at the last watcher pass — the arrival watcher diffs
    /// against them, because "newest thing changed + captured recently" was
    /// wrong twice over (review catches 2026-07-13): a DELETION resurfaces
    /// the runner-up, and a bridge item lands with its PUBLISH date as
    /// capturedAt, so an article published an hour ago never read as fresh
    /// even though it just arrived. Set-diff on the real records instead.
    @State private var seenIDs: Set<UUID>?

    /// The order the strip is actually WEARING — frozen at launch and at each
    /// foreground (2026-07-30). See `chipLabels`.
    @State private var frozenChips: [String] = []
    @Environment(\.scenePhase) private var scenePhase

    /// The strip's order, held still while you use it (2026-07-30).
    ///
    /// `computedChipLabels` below is derived, so it recomputed on EVERY body
    /// evaluation of this surface — and both of its inputs move on their own:
    /// recency changes whenever anything lands anywhere in the corpus, and the
    /// learned weight changes on every chip tap. A Bluesky post arriving while
    /// you were reaching for Photos could slide the chips sideways under your
    /// thumb, and the order differed between one launch and the next.
    ///
    /// That is fatal for THIS strip specifically. These are 56pt icon-only
    /// circles with no labels (ruling 2026-07-09) — an icon-only control is
    /// legible at a glance only because you know where it lives. Position is
    /// half the identity, and it was the half that wouldn't hold still.
    ///
    /// So the learning is unchanged and the freeze is on the DISPLAY: the order
    /// is computed at launch and at each foreground — moments when nobody is
    /// mid-reach — and held for the whole session in between. A tap still
    /// counts (`ChipMemory.visited`); it simply lands next time you come back.
    /// The live label set, cached (2026-07-31 perf).
    ///
    /// `computedChipLabels` walks the WHOLE corpus and sorts it, and `chipLabels`
    /// reads it to decide which frozen slots still have a source behind them —
    /// so before this cache, every body evaluation of the shell paid for a full
    /// corpus walk. Measured: 74 walks in one cold launch, which is the shell's
    /// single largest launch-window cost and one that grows with the corpus
    /// forever.
    ///
    /// `nil` means "never computed", which only happens on the very first body
    /// pass — it computes inline there rather than rendering an empty strip for
    /// a frame and writing state to fix it. After that it is refreshed from the
    /// three events that can genuinely change the SET of sources: mount,
    /// foreground, and a corpus count change (an arrival or a deletion). A chip
    /// tap changes only the ORDER, which is frozen until foreground anyway.
    @State private var liveChips: [String]?
    /// A routed door moved the filter (prd §1208): the next source change is
    /// that move, and the scopes it picked stand.
    @State private var keepScopes = false

    /// Connected seats earn a chip with nothing
    /// landed, so connecting one changes the label set without changing the
    /// corpus count. Cheap enough to read per body pass — it walks the ~25
    /// bridges, not the corpus — and it's what lets a chip appear the moment you
    /// come back from connecting rather than waiting for the next foreground.
    private var liveRoomChipCount: Int {
        // Every connected seat earns a room since §1036, so a connect is a
        // label-set change whatever the seat.
        store.bridges.filter {
            $0.status == .connected
                && LiveRoomSources.earnsEmptyRoom($0.name)
        }.count
    }

    private var chipLabels: [String] {
        foldedLabels(live: liveChips ?? computedChipLabels)
    }

    /// `chipLabels` over an ALREADY-RESOLVED live list.
    ///
    /// Split out (2026-08-11) so `chipSnapshot` can fold the strip's three
    /// answers out of ONE walk. Pure set arithmetic over two arrays — the
    /// expensive half is entirely in resolving `live`.
    private func foldedLabels(live: [String]) -> [String] {
        guard !frozenChips.isEmpty else { return live }
        // Anything the freeze knows about keeps its frozen slot; a source whose
        // last thing was deleted meanwhile drops out.
        let liveSet = Set(live)
        let held = frozenChips.filter { liveSet.contains($0) }
        let heldSet = Set(held)
        let fresh = live.filter { !heldSet.contains($0) }
        guard !fresh.isEmpty else { return held }
        // A source with no chip until now is a NEW ROOM — it goes to the head,
        // not the tail, because it arrives wearing the bloom and the catch bob
        // (see the arrival watcher below) and a celebration that happens off
        // the right edge of the strip is a celebration nobody sees. This is the
        // one thing allowed to move the strip mid-session, and it moves it for
        // an event the person can watch happen.
        return [held.first ?? "All"] + fresh + held.dropFirst()
    }

    /// Freeze the order as it stands. Called at mount and on every foreground —
    /// never mid-session, which is the whole point. One walk serves both the
    /// freeze and the live cache, since at this instant they are the same list.
    /// When the strip last froze. See `freezeChips(force:)`.
    @State private var lastFreeze: Date?
    /// Two freezes closer together than this cannot mean two different orders.
    private static let freezeCoalesce: TimeInterval = 1.0

    private func freezeChips(force: Bool = false) {
        // Coalesced (2026-08-11). A cold launch fires this TWICE within
        // milliseconds — `onAppear` and the first `.active` scenePhase — and on
        // the Mac every focus flip fires it again. That was genuinely free
        // while this was a pure local sort over an already-materialised array,
        // which is what the call site below still says; since 2026-08-06 it is
        // `newestPerSource()`, one indexed store read per candidate seat, and a
        // cold-launch profile put the pair at ~640 of 4,300 main-thread samples.
        //
        // `force` belongs to the `onAppear` call and only it: that one runs
        // AFTER `-chipStats` seeds `ChipMemory`, so letting it be the freeze
        // that gets skipped would quietly stop the probe deciding the order it
        // exists to decide.
        if !force, let lastFreeze,
           Date().timeIntervalSince(lastFreeze) < Self.freezeCoalesce { return }
        lastFreeze = Date()
        walkChips(freeze: true, debounced: false)
    }

    /// Which walk is the latest — a slower, older walk landing after a newer
    /// one must not overwrite it (the guarded-timer shape this app uses
    /// wherever a later task must not clear a newer value).
    @State private var chipWalkGeneration = 0
    /// The newest generation whose result has been applied — see `walkChips`.
    @State private var chipWalkApplied = 0

    /// One walk of the store for the strip, OFF the main thread, applied on
    /// it (PERF 2026-09-08, `ChipWalker`).
    ///
    /// **What moved.** `computedChips()` walked the store synchronously — one
    /// indexed fetch per candidate seat plus a 400-row read of this surface's
    /// own query — and on a cold launch it ran twice before the first frame
    /// (the first body pass inline, then `onAppear`'s freeze). Both are gone
    /// from the paint's path: the first frame reads `ChipOrderCache`, this
    /// walk runs on a `ModelActor`, and its answer waits for `FirstPaint`
    /// before it is applied, so the state write that re-renders the strip
    /// can never land in front of the first pixel.
    ///
    /// **Debounced for the arrival watcher.** `refreshLiveChips` fires on
    /// every corpus revision — ~30 times in a cold-launch bridge burst — and
    /// each used to be a full walk on main. A refresh now waits 300ms for the
    /// burst to quiet; the generation check drops every superseded walk.
    /// A freeze (launch, foreground) walks at once.
    private func walkChips(freeze: Bool, debounced: Bool) {
        chipWalkGeneration &+= 1
        let generation = chipWalkGeneration
        // Read on main, handed over as plain names.
        let seeds = Set(store.bridges.map(\.name))
        Task { @MainActor in
            if debounced {
                try? await Task.sleep(for: .milliseconds(300))
                guard generation == chipWalkGeneration else { return }
            }
            let walkT0 = Date()
            guard let walk = await ChipWalker.walk(seeds: seeds) else { return }
            // Recorded for a FREEZE only — launch and foreground, one per
            // event, the reading's contract. The debounced refreshes ride a
            // bridge burst's saves and are not the same measurement.
            if freeze { PerfReadings.record("ChipsWalk", ms: Date().timeIntervalSince(walkT0) * 1000) }
            await FirstPaint.painted()
            // Drop a result OLDER than the last one applied — never one merely
            // older than the last one REQUESTED. The first cut did the latter,
            // and a cold launch's walk was thrown away every time: the bridge
            // burst bumps the generation with every save, so the launch walk
            // always found a newer request waiting and the strip sat on its
            // cache (or, with no cache, on the synchronous fallback) for the
            // whole burst. Measured on the 6k fixture: no `chipLabels:` line in
            // nine seconds, and the fallback's 54–119ms walk on every launch.
            guard generation > chipWalkApplied else { return }
            chipWalkApplied = generation
            let computed = assembleChips(ordered: walk.newest)
            liveChips = computed.labels
            if freeze { frozenChips = computed.labels }
            categoryVenues = computed.venues
            let landed = Set(computed.sources + walk.folded)
            if chrome.landedSources != landed { chrome.landedSources = landed }
            ChipOrderCache.save(.init(labels: computed.labels, venues: computed.venues,
                                      sources: computed.sources))
            #if DEBUG
            NSLog("[Casberi] chipLabels: %@", chipLabels.joined(separator: ", "))
            #endif
        }
    }

    /// Refresh the live set WITHOUT re-freezing — a source arriving or leaving
    /// mid-session must be reflected (that's what earns a new room its head
    /// slot in `chipLabels`), but re-freezing here would slide the strip under
    /// a thumb, which is the one thing the freeze exists to prevent.
    private func refreshLiveChips() {
        // The venue list is NOT frozen with the order (unlike `frozenChips`):
        // it decides which scopes the switcher offers, and a seat that just
        // landed its first row must be reachable from inside the room the same
        // foreground — the fold is what took away its own chip, so if this
        // waited it would be a source with no door at all. `walkChips` applies
        // `categoryVenues` on every walk, frozen or not.
        walkChips(freeze: false, debounced: true)
    }

    /// The seats behind every folded category chip, in LEARNED order, keyed by
    /// category, published to `ShellChrome.categoryVenues` (prd §351,
    /// 2026-08-11 — generalizes what was a single-array `marketVenues`).
    @State private var categoryVenues: [String: [String]] = [:]

    // The unfolded `sourceOrder` mirror was DELETED in §591 with the tray that
    // was its only reader — see `ShellChrome` for the whole reasoning.
    // `computedChips().sources` still exists and is still computed, because
    // `chipLabels` is derived FROM it; nothing publishes it any more.

    /// Everything the strip needs, from AT MOST ONE walk (2026-08-11).
    ///
    /// The strip's three arguments — labels, the active chip, and the folded
    /// room's venues — are all derived from the same list, and each used to
    /// resolve it independently: `chipLabels` walked, `activeChip` walked
    /// again through `chipLabels`, and `displayedMarketVenues` walked a third
    /// time (and a fourth, since its own guard read `chipLabels`). A cold
    /// launch profile on a 6,000-row corpus put that at **34% of the main
    /// thread** — `MainSurface.topInset` 1603 of 4722 samples, nearly all of it
    /// inside `newestPerSource`'s per-seat SQLite reads, and launch at 3.5–4.4s
    /// against 2.8–2.9s before the markets fold added the last two call sites.
    ///
    /// Each answer is still exactly what it was; they are simply asked once.
    /// `walk()` is lazy AND memoised, so the steady state — `liveChips` warm,
    /// `categoryVenues` mirrored — costs zero walks rather than one per reader.
    ///
    /// The venue fallback keeps its reason for existing (see below) but no
    /// longer pays for it up front: it used to test `marketVenues.isEmpty`
    /// FIRST, which is true for everyone who has not folded a Markets chip —
    /// i.e. almost everyone — and then evaluate the expensive half of the `&&`
    /// on every single body pass to prove a fold it was never going to find.
    /// (Now checked per-category, and per-category the same shortcut still
    /// applies — see the loop below.)
    private func chipSnapshot()
        -> (labels: [String], active: String, venues: [String: [String]], standing: String) {
        var walked: (labels: [String], venues: [String: [String]], sources: [String])?
        func walk() -> (labels: [String], venues: [String: [String]], sources: [String]) {
            if let walked { return walked }
            // The first body pass of a launch paints the order the strip wore
            // LAST time (PERF 2026-09-08, `ChipOrderCache`) — the store walk
            // this used to run inline here sat between `init` and the first
            // pixel, and `onAppear` ran it a second time. The background walk
            // (`walkChips`) corrects the cache once the frame is on screen.
            let fresh = fallbackChips()
            walked = fresh
            return fresh
        }
        let labels = foldedLabels(live: liveChips ?? walk().labels)
        // The mirror, but falling back to a fresh computation when it is empty
        // while the labels already carry a folded chip — which is exactly the
        // first body pass, before `onAppear` runs `freezeChips()`. Without this
        // a freshly-folded chip renders as a bare grey circle with no marks on
        // every cold launch (and, briefly, with no attention ring and no venue
        // names in its accessibility label). Checked per-category (2026-08-11,
        // generalizing what was a single `marketVenues.isEmpty` test): the
        // mirror can be warm for some categories and cold for a brand-new one
        // in the same pass.
        var venues = categoryVenues
        for label in labels where CategoryFold.isCategory(label) && venues[label] == nil {
            venues[label] = walk().venues[label] ?? []
        }
        // **THE LIT CHIP IS THE OPEN FOLDER (§591c, user: "when a user selects a
        // category chip, it should turn blue" — "right now when i click wallet
        // it stays white").**
        //
        // It was `chipLabel(for: filter.source)`, which was the whole answer
        // while a chip tap switched rooms: what you tapped and where you stood
        // were one thing. §591a made a folder tap open without moving the feed,
        // so tapping Wallet left `filter.source` alone and the chip you had
        // just pressed stayed unlit — a control that gives no sign it received
        // your tap, which is the worst thing a control can do.
        //
        // The strip's selection is what you last SELECTED, so the open folder
        // takes it. The two coincide almost always, because arriving in a room
        // opens that room's folder; they diverge only when you deliberately
        // open one folder while standing in another, and then the blue follows
        // your finger, which is what was asked for.
        //
        // Where you are standing is not lost in that case — see `standingChip`,
        // which the strip rings.
        //
        // `filter.source` is always a REAL seat, so inside a folded category
        // room it names a source with no circle of its own — and an active
        // room with no lit chip reads as no filter at all.
        let standing = CategoryFold.chipLabel(for: filter.source, folded: labels)
        let lit: String = {
            if case .category(let open) = chrome.openFolder, labels.contains(open) {
                return open
            }
            return standing
        }()
        return (labels, lit, venues, standing)
    }

    /// The chip that should read as active. See `chipSnapshot`, which is what
    /// the strip itself uses; this serves the readers that need it alone.
    private var activeChip: String {
        CategoryFold.chipLabel(for: filter.source, folded: chipLabels)
    }

    /// A cheap stand-in for `chipLabels` as an `.onChange` key.
    ///
    /// `.onChange(of:)` evaluates its key on EVERY body pass, so keying the
    /// `chrome.chipOrder` mirror off `chipLabels` put a fifth full walk on the
    /// body path. These two `@State` arrays are the only inputs `foldedLabels`
    /// has, so they change exactly when the folded order does — and the walk
    /// then happens once, inside the handler, where it is rare.
    private var chipOrderKey: [String] { (liveChips ?? []) + ["\u{0}"] + frozenChips }

    /// Every source that owns at least one row, newest first — one indexed
    /// `fetchLimit: 1` read per candidate name.
    ///
    /// CANDIDATES are the catalog's own seats plus whatever the recent window
    /// happens to name. The catalog half is what makes this exact where a
    /// bounded corpus walk was not: a seat is asked directly, so a source whose
    /// newest row is years old still answers and still earns its chip. The
    /// window half catches a source the catalog does NOT name — a retired seat,
    /// a demo seed — which can only be found by having a row, and is therefore
    /// subject to the same recency limit the old code had for everything. That
    /// is a strictly smaller blind spot than before, not a new one.
    ///
    /// `capturedAt` can sit in the FUTURE (a calendar event carries the event's
    /// own time), so ordering on it puts a source with something scheduled
    /// ahead of one that just landed. That is the order the strip has always
    /// had — `things` is sorted the same way and first-appearance drove the old
    /// list — so it is preserved deliberately rather than quietly corrected.
    private func newestPerSource() -> [(String, Date)] {
        var candidates = Set(store.bridges.map(\.name))
        for thing in things where thing.isLive { candidates.insert(thing.source) }
        var out: [(String, Date)] = []
        for name in candidates where Corpus.earnsRoom(name) {
            var d = FetchDescriptor<Thing>(
                predicate: #Predicate { $0.source == name },
                sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            d.fetchLimit = 1
            // Only the column the sort and the order need. Without this the one
            // row faults its heavy inline text in — per source, per refresh.
            d.propertiesToFetch = [\.source, \.capturedAt]
            guard let newest = (try? modelContext.fetch(d))?.first, newest.isLive
            else { continue }
            out.append((name, newest.capturedAt))
        }
        return out.sorted { $0.1 > $1.1 }
    }

    /// Chip order: All, then every source, MOST RECENT FIRST (`things` is
    /// newest-first, so a source's first appearance IS its newest thing).
    ///
    /// The tap-learned promotion that sat on top of this from 2026-07-21 is
    /// gone (user, 2026-09-06, prd §634) — see `computedChips`. One order, and
    /// it is one a person can state after a single look at the strip.
    private var computedChipLabels: [String] { fallbackChips().labels }

    /// What the strip reads before the first background walk lands — the
    /// cached order, or on a launch with no cache the one synchronous walk —
    /// resolved AT MOST ONCE per mount (PERF 2026-09-08).
    ///
    /// **A plain box, written during body evaluation, and that is the fix for
    /// a launch that never painted.** The first cut resolved this per body
    /// pass, and on a cache-less launch each pass walked the store AND
    /// recorded a `PerfReadings` line — a `UserDefaults` write that this
    /// surface's own `@AppStorage` observes. A body that writes what it
    /// observes re-runs forever: the first commit never finished, the window
    /// stayed white, the main thread sat at 105% (sampled: every frame inside
    /// `_firstCommitBlock` → `MainSurface.body`). Memoisation, not state —
    /// `FeedScreen.memo`'s rule — so nothing here can schedule a render.
    private func fallbackChips()
        -> (labels: [String], venues: [String: [String]], sources: [String]) {
        if let held = chipFallback.value { return held }
        let fresh: (labels: [String], venues: [String: [String]], sources: [String])
        if let cached = ChipOrderCache.load(), !cached.labels.isEmpty {
            // A cache written before prd §1127 still holds Notes and Markets.
            // One written before the six categories holds Day (2026-12-05).
            fresh = (cached.labels.filter { !HomeScope.leavesWalk($0) && $0 != RoomAccounts.dayRoom },
                     cached.venues, cached.sources)
        } else {
            fresh = computedChips()
        }
        chipFallback.value = fresh
        return fresh
    }

    @State private var chipFallback = ChipFallbackBox()

    /// The strip's labels AND the market seats behind its folded chip, from ONE
    /// walk (2026-08-10).
    ///
    /// All three answers come out of the same pass because the expensive half
    /// is `newestPerSource()` — one indexed fetch per candidate seat — and
    /// asking it three times to learn three things about the same list would
    /// triple the strip's whole cost.
    ///
    /// They are derived from the same instant, so the tuple is internally
    /// consistent. That is NOT the same as the VIEW seeing them consistently:
    /// `chipLabels` can compute inline on the first body pass while the `@State`
    /// mirrors are still empty, which is why `sourceStrip` hands the strip a
    /// venue list with its own fallback rather than reading the mirror (see
    /// `chipSnapshot`).
    private func computedChips() -> (labels: [String], venues: [String: [String]], sources: [String]) {
        // Asked SOURCE BY SOURCE since 2026-08-06, not by walking the corpus.
        //
        // This used to read `feedThings`, i.e. the whole corpus materialised as
        // model objects, to learn two things: which sources exist, and how
        // recent each one's newest row is. `scripts/main-thread-profile.sh` put
        // `MainSurface.things.getter` at 25.0% of the main thread on a
        // 6,000-row corpus — a quarter of the thread spent instantiating every
        // row the person owns to answer a question about a few dozen names.
        //
        // The feed's bound (`FeedScreen.allRoomFetchLimit`) cannot be copied
        // here, and that is the whole reason this is shaped differently: a
        // newest-N limit answers "which sources exist" WRONGLY, by dropping any
        // source whose newest row is older than the Nth newest row overall.
        // That is a room vanishing from the strip — a correctness bug, not the
        // recency trade the feed accepted.
        //
        // So each candidate is asked for its newest row alone: one indexed
        // fetch, one object, per name. Dozens of tiny reads instead of
        // thousands of materialisations, and the answer is exact at any corpus
        // size. It stays off the body path for the reason it always did — the
        // callers are `freezeChips`/`refreshLiveChips`, driven by mount,
        // foreground and arrival.
        // TIMED, AND IN RELEASE (prd §600, 2026-09-04). The 2026-08-11 pass
        // measured this walk at ~640 of 4,300 main-thread samples on a cold
        // launch and `#Index` landed on 2026-09-01 to make it cheaper — and
        // nothing has ever re-read the number, on either build configuration.
        // `LaunchPerf.time` cannot answer it (that whole file is `#if DEBUG`),
        // so this uses the clock that reports on a phone under `-swipeTimer`.
        // It is the measurement that decides whether the strip needs to paint
        // from a persisted order at all; do not add that persistence before
        // reading this line.
        //
        // **THE FALLBACK ONLY, since 2026-09-08.** This synchronous walk is
        // reached on the first body pass of a launch that has no
        // `ChipOrderCache` yet — the first launch ever — and nowhere else.
        // Every other walk runs on `ChipWalker`, off the main thread, and
        // lands through `walkChips`; the assembly below is shared with it
        // (`assembleChips`) so the two cannot drift.
        var ordered: [String] = []
        // No `PerfReadings.record` here (it is a defaults write, and this
        // can run inside a body pass — see `fallbackChips`); the background
        // walk records the reading.
        for (name, _) in SwipeClock.span("newestPerSource", { newestPerSource() }) {
            ordered.append(name)
        }
        return assembleChips(ordered: ordered)
    }

    /// The pure half of `computedChips`: the walked order plus everything the
    /// strip decides on main — the connected live-room seats, the Notes
    /// room, the catalog fold and the stored category order. Shared by the
    /// synchronous fallback and the background walk (PERF 2026-09-08).
    /// The place beside you on the phone's two-place walk, once it has been
    /// mounted after a settled moment (prd §1208l); nil keeps the cover.
    @State private var warmNeighbour: String?

    /// The Wallet's Home standing where the phone's Home is the feed's page
    /// (prd §1843): Yours, Following and All are Home's own choices; an app
    /// picked is a page of its own and stays, and one account's is
    /// `followedPickOnHome`.
    private var walletHomeIsFeed: Bool {
        guard !isRegular, PhoneHome.isOn, filter.source == CategoryFold.walletRoom,
              (chrome.walletSection ?? .home) == .home else { return false }
        guard let scope = chrome.walletScope else { return true }
        if RoomAccounts.isSeat(scope) { return false }
        if WalletWhose.isFollowing(scope) { return true }
        return WalletWhoseSwitch.yours.map { WalletWatch.sameAddress(scope, $0) } ?? false
    }

    /// One account picked on the Wallet's Home, which the phone does not
    /// have: its own page stands instead, whatever door picked it
    /// (2026-12-16: the rail's six cards drew on a phone after a follow).
    private var followedPickOnHome: Bool {
        guard !walletHomeIsFeed, !isRegular, PhoneHome.isOn, filter.source == CategoryFold.walletRoom,
              (chrome.walletSection ?? .home) == .home,
              let scope = chrome.walletScope else { return false }
        return !RoomAccounts.isSeat(scope)
    }

    private func homeIsFeedRedirect() {
        if followedPickOnHome { chrome.landWallet(on: .followedWallet); return }
        guard walletHomeIsFeed else { return }
        withAnimation(DS.Motion.standard) { filter.source = "All" }
    }

    private var walkNeighbour: String? {
        guard !isRegular else { return nil }
        let walk = HomeScope.phoneWalk(chips: chrome.chipOrder)
        guard walk.count == 2, let i = walk.firstIndex(of: shownRoom) else { return nil }
        return walk[1 - i]
    }

    private var readyNeighbour: String? {
        guard let n = walkNeighbour, n == warmNeighbour else { return nil }
        return n
    }

    /// Whether the neighbour stands to the right of the page you are on.
    private func neighbourFromRight(_ neighbour: String) -> Bool {
        let walk = HomeScope.phoneWalk(chips: chrome.chipOrder)
        return (walk.firstIndex(of: neighbour) ?? 0) > (walk.firstIndex(of: shownRoom) ?? 0)
    }

    /// The room on stage.
    private var shownRoom: String { filter.source }

    private func assembleChips(ordered walked: [String])
        -> (labels: [String], venues: [String: [String]], sources: [String]) {
        var ordered = walked
        var seen = Set(ordered)
        // A KEYED AGENT earns its chip by being CONNECTED, not by having
        // landed anything (prd §842, `LiveRoomSources`), appended after the
        // corpus sources so the learned sort below still decides real order,
        // and through the SAME `earnsRoom` gate the corpus walk uses: a
        // retired seat (`Corpus.retiredSources`, prd §638) that is still
        // connected on an older install must not earn a chip by this door
        // after losing it by the other. Its room is real
        // the moment the key is, because the Chat tile is what fills it — and
        // waiting for the first conversation meant waiting for a door that
        // only exists inside the room you could not reach.
        for bridge in store.bridges where bridge.status == .connected
            && LiveRoomSources.keyedAgent(bridge.name)
            && Corpus.earnsRoom(bridge.name)
            && seen.insert(bridge.name).inserted {
            ordered.append(bridge.name)
        }
        // EVERY OTHER CONNECTED SEAT KEEPS A ROOM, EMPTY (prd §1036): the
        // room holds its settings door (§1033) and Apps gives a connected row
        // no other way in. Skipped when a landed source already resolves to
        // the seat (an aliased one — "Privacy Pools" for "0xBow Privacy
        // Pools" — must not gain a second room), and a seat whose rows land
        // in another seat's room (`roomSource(forID:)`) is placed there.
        let seatsSeen = Set(ordered.map { BridgeCatalog.seatName(forSource: $0) })
        for bridge in store.bridges where bridge.status == .connected
            && LiveRoomSources.earnsEmptyRoom(bridge.name)
            && !seatsSeen.contains(bridge.name) {
            let room = BridgeRouter.roomSource(forID: bridge.id) ?? bridge.name
            guard Corpus.earnsRoom(room), BridgeCatalog.offer(forSource: room) != nil,
                  seen.insert(room).inserted else { continue }
            ordered.append(room)
        }
        // **THE STRIP DOES NOT LEARN ANY MORE (user, 2026-09-06: "get rid of
        // chip memory ... b/c user wanting to reorder is more important").**
        // `ChipMemory`'s decaying visit weight used to re-sort the seats, so
        // the dock quietly rearranged itself between opens — against a person
        // who had just been given a screen for saying what order they want
        // (§533). Two orders competing for one strip is one too many, and the
        // one a person typed beats the one we inferred.
        //
        // What decides a seat's place now is `ordered` above: the corpus, most
        // recently landed first. That is a rule a person can state after one
        // look at the strip, which the weight never was.
        //
        // `ChipMemory` still RECORDS visits — the daily brief and the agent
        // panel rank by them — but nothing about the dock reads it.
        //
        // **THE APPS A MERGED ROOM FOLDED IN ARE NOT ROOMS (prd §1048, step
        // 4).** Their rows ride the merged room, so they leave the list here —
        // and with it the tray, Recent, search and the swipe, which all read
        // these venues — and the merged room stands in for them even when
        // nothing has landed under its own name (a card alone still opens a
        // Wallet).
        // **DAY IS NO CHIP (the six categories, 2026-12-05; user: "i also
        // still see 'Day' but we got rid of that as a section name").** Its
        // calendars and to-dos are Life's apps, so they stand under Life's.
        let hosts = Set(ordered.compactMap { RoomAccounts.host(ofSource: $0)?.room }
            .map { $0 == RoomAccounts.dayRoom ? RoomAccounts.lifeRoom : $0 })
        ordered.removeAll { RoomAccounts.host(ofSource: $0) != nil }
        for room in RoomAccounts.mergedRooms where hosts.contains(room) && !ordered.contains(room) {
            ordered.append(room)
        }
        let learned = ordered
        // Notes is not in the walk (prd §1127, reversing §969's "Notes sits
        // second"): it is a place in Home, picked from Home's You pill, and
        // so is Markets. Its door is still always drawn — the pill and the
        // tray's You row — so an empty Notes is still where a first note
        // starts.
        let pinned: [String] = []
        // EVERY catalog category folds into its own chip, ALWAYS (prd §351,
        // 2026-08-11 — generalizes what was one Markets-specific fold applied
        // above a floor of 2). Applied LAST, over the finished list, so the
        // fold is a presentation of the learned order rather than a competitor
        // to it: each folded chip inherits the position of the best-ranked
        // seat it replaces, and every member's weight is still recorded.
        // Composable across categories because membership is disjoint — see
        // `CategoryFold.foldAll`. Nothing above this line knows any fold
        // exists.
        let unfolded = ["All"] + pinned + learned
        let folded = CategoryFold.foldAll(unfolded)
        // The category chips sit in a FIXED order (user ruling 2026-08-11:
        // "wallet, markets, work, agents, life, social, media, reading, notes,
        // voice, shopping" — Wallet first because it's "more important to
        // users", Social placed "after life and before media" on request) —
        // not the learned order every other kind of chip still earns. That
        // ruling is now the DEFAULT rather than the only answer: it is
        // `CategoryOrder.defaultOrder`, and Settings lets the person rearrange
        // it (prd §533). Everything else about this line is unchanged — "All"
        // and Pinned are untouched (never part of this ordering) and split off
        // first so the sort below only ever touches what comes after them; a
        // stable sort keeps their relative position exact, and a label the
        // order has never heard of still keeps its learned-order slot at the
        // tail (`rank`'s `Int.max`).
        //
        // Read ONCE per walk, not once per comparison: `current` deserializes
        // a UserDefaults array, and an O(n log n) comparator asking for it per
        // compare is exactly the mistake `ChipMemory.snapshot()` exists to
        // stop (2026-07-21 audit).
        let order = CategoryOrder.current
        let head = Array(folded.prefix(1 + pinned.count))
        let rest = Array(folded.dropFirst(1 + pinned.count))
            .sorted { CategoryOrder.rank(of: $0, in: order)
                    < CategoryOrder.rank(of: $1, in: order) }
        // Markets keeps its venues below (the tray's door and Home's pill
        // read them to know whether it has a room) and leaves the walk
        // (prd §1127).
        let walk = head + rest
        let labels = walk.filter { !HomeScope.leavesWalk($0) }
        // The tray gets the SOURCES, so Pinned is dropped from its list for the
        // same reason a folded category label is: it is a room, not a source.
        // The tray groups by catalog category itself and the catalog has never
        // heard of Pinned, so it landed in the trailing "Other" block wearing
        // the generic placeholder mark — a cell that looks like a connection
        // nobody can name, on the one screen whose job is to name every source.
        let sources = ["All"] + learned
        // Venues for every category that actually folded, keyed by category
        // name. Unconditional now — there is no floor below which a category
        // keeps its members' own chips (that floor lived on the OLD Markets-
        // only fold, deleted with the category on 2026-09-06, prd §638; see
        // `CategoryFold.switcherFloor` for the different question of when a
        // SWITCHER control is worth drawing).
        //
        // LEARNED order, not catalog order, and the distinction is
        // load-bearing in one place: `CategoryFold.landing` takes the first
        // entry as its fallback, so catalog order would open a folded chip on
        // the catalog's first member for somebody who lives in a different
        // one — "the fold does not cost a tap" failing on the very first tap.
        // A folder's venue row re-sorts its scope into catalog order for
        // DISPLAY (`CategoryFold.scopes`), because a row this short has not
        // earned learned order and one that reshuffles between opens reads
        // as broken. Two orders, each where it belongs.
        var venues: [String: [String]] = [:]
        for category in BridgeCatalog.categories where walk.contains(category.name) {
            venues[category.name] = learned.filter { CategoryFold.isMember($0, of: category.name) }
        }
        return (labels, venues, sources)
    }

    // `feedLabels` retired here (2026-08-10). It existed to guarantee the
    // selected source always had a PAGE — `filter.source` is written
    // unvalidated (a deep link, a bridge connected but not yet synced, the last
    // thing in the room you're standing in being deleted), and a
    // `TabView(.page)` with an unmatched selection quietly renders a DIFFERENT
    // page: the Gmail wash over the All feed, no chip lit, and the honest
    // "Nothing from Gmail yet" empty state unreachable (measured 2026-07-16).
    //
    // §265 replaced the pager with ONE `FeedScreen(source: filter.source)`
    // carrying `.id(filter.source)`, which renders whatever the filter names
    // whether or not a chip exists for it — so the guarantee became structural
    // and this became a list nothing read. Its last two callers (`go(to:)` and
    // `step(_:)`) moved to `chipLabels`, which is the right domain for both:
    // one asks where a chip sits, the other walks chips.

    // The per-source brand-hue wash that once flooded this surface is gone
    // (user ruling 2026-07-18: full ink). A feed's identity lives in its chip
    // and icon, not a borrowed brand-color field — the wash read as decoration
    // over the content, and hues like Calendar's red collided with the
    // alert/loss meaning red carries elsewhere. (`DS.washHue` stays for the
    // sheet/detail/setup surfaces, which still wear a source's identity.)
    //
    // What replaced it (prd §159, 2026-07-21, user: "the app could permanently
    // have that blue pour up there instead of black"): a PERMANENT crown pour
    // — one owned field, everywhere, always, which is the boldness §129
    // itself endorsed ("Cash App is bold in ONE color that's *theirs*") and
    // none of what it retired (nothing borrowed, nothing per-source, nothing
    // deciding per screen). Scoped to a wallet, the Wallet feed re-tints it to
    // that wallet's face color through `chrome.pourHue` — identity as
    // information, the switcher capsule's own grammar at room scale.
    //
    // AMENDED prd §204 (2026-07-24), then RETIRED (prd §635, 2026-09-06): the
    // pour became the person's colour, one of six curated options — and by
    // default that option was Ink, which pours nothing. So the shipped state
    // of this whole idea was a settings screen whose only job was to switch on
    // a wash §524 later ruled against outright ("EVERY POUR IS INK"). The
    // gradient, the six swatches and the Color tray all went together.
    //
    // It lives HERE, not on the feed pages, because the first cut lived on the
    // page and taught why that can't work (user screenshot, 2026-07-21): the
    // chip strip floats over the pager on a `safeAreaInset`, so a page-level
    // field stops at the page's edge and the strip zone stays flat black — a
    // hard seam exactly on the no-hairlines law. The shell owns the crown; the
    // field must too.
    //
    // AMENDED AGAIN (2026-08-04, user: "one as black / ink, so in case a user
    // doesn't want to see crown pours they don't have to", then "lets make the
    // default dark mode be black / ink theme not blue"): Ink is a sixth option
    // that does not pour, and it is now the DEFAULT — so out of the box this
    // field is off and the crown is the page. It takes the dose to zero rather
    // than painting black, because black at the light theme's own 0.16 is a
    // grey stain across the top of every screen; an absence has to be absent,
    // not dark. A SCOPED wallet still tints: that pour says which room you're
    // standing in, which is the same reason §297 drains the dose on a source
    // room without dropping the hue. So the pour survives exactly where it
    // carries information and is silent everywhere it was decoration —
    // which is §159's own argument, arriving at the opposite default.
    // AMENDED A THIRD TIME (2026-08-15, user: "on the wallet screen, i don't
    // want a crown pour to change color when you select different wallets b/c
    // it doesn't match the blue card"). THIS REVERSES the wallet-face
    // carve-out described at length above, and the reversal is recorded rather
    // than quietly deleted because that carve-out was a real ruling twice
    // over: §159 introduced it and the §204 amendment deliberately preserved
    // it as "identity as information".
    //
    // What changed underneath it is that the information MOVED. The wallet
    // room's balance card became a bright `DS.tint` hero the same day, so the
    // room now states its own identity in the loudest element on the screen —
    // and a per-wallet hue pouring down the crown above a fixed blue card is
    // two identity colours on one screen disagreeing, which is worse than
    // either alone. §297's test still decides it: a pour survives where it
    // carries information and is silent where it is decoration. It is
    // decoration now, because the card got there first.
    //
    // Scoped to the CROWN on purpose. `chrome.pourHue` still publishes the
    // scoped wallet's hue, so `AgentBar.roomTint` — which reads the same field
    // — is untouched: the bottom chrome keeps saying which wallet you are in,
    // where there is no card beside it to argue with. Killing the field at its
    // source would have silently un-tinted that bar too.
    /// The pour's stops and dose, shared by the full-page field below and the
    /// chip band's own scrim (`topInset`) — so the two can never paint two
    /// different answers for the same room. Split out 2026-08-24 auditing the
    /// pour rules: the band's scrim used to reset to a flat `DS.page` for its
    /// own height, which quietly painted over this field's densest stop for
    /// the whole time the chips are on screen — the crown was only ever
    /// visible in the gaps BETWEEN rows, never behind the chrome itself.
    // THE CROWN POUR IS GONE (2026-09-06, prd §635), with the picker that
    // was the only thing that could turn it on. It was a coloured wash down
    // the top of the feed, defaulting to Ink — i.e. OFF — so the feature was
    // six swatches in Settings whose whole job was to switch on a decoration
    // §524 had already ruled against ("EVERY POUR IS INK — one token, no
    // exceptions"). `chrome.pourHue`, the per-wallet re-tint this recipe used
    // to honour, was itself killed on 2026-08-15 for arguing with the wallet
    // hero's fixed blue, so nothing was left feeding it but a preference.

    /// The chip strip in whichever orientation this device wears it. One
    /// call site for the taps so the strip and the rail can never drift on
    /// what a chip actually DOES.
    private func sourceStrip(axis: Axis) -> some View {
        // One walk for all three, not three (2026-08-11) — see `chipSnapshot`.
        let chips = chipSnapshot()
        // Outside `#if DEBUG` since prd §600 — `SwipeClock` gates itself at
        // runtime so a phone in Release can print this trace.
        SwipeClock.mark("chips")
        return SourceChips(labels: chips.labels, active: chips.active,
                    standing: chips.standing,
                    axis: axis,
                    categoryVenues: chips.venues,
                    minimized: chrome.minimized,
                    // The rail's face opens the rooms tray, as the phone's
                    // does (prd §1133f): since §1133 deleted the title pill,
                    // the tray is the only place a room's apps, You's places
                    // and search live, and a rail whose face opened Apps left
                    // the iPad and the Mac no way to them.
                    // The rail's face goes to the Feed (prd §1714), as the
                    // phone's has since §1280: the tray it opened is Search,
                    // the rail's own Search tile and ⌘F.
                    onAccounts: {
                        withAnimation(DS.Motion.standard) {
                            chrome.goToFeed()
                        }
                    },
                    refreshSpin: chrome.refreshPulse) { label in
            // Compared against the CHIP, not the source: re-tapping the folded
            // Social chip while standing in Bluesky is a re-tap of the chip
            // you're on, and comparing raw sources would read it as a switch
            // and silently do nothing (the guard in `go(to:)` catches it).
            // **A FOLDER OPENS; IT DOES NOT MOVE THE FEED (§591 amendment,
            // user: "if you tap a folder on mac dock for example it doesn't
            // switch what is on your screen").** Every source-bearing chip is a
            // category chip with no floor (§351), so this is nearly every tap:
            // it toggles that category's sources above the strip and leaves the
            // room alone. Picking one of those sources is what moves you, via
            // `chrome.sourceRequest`.
            //
            // Compared against the LABEL, so re-tapping an open folder shuts
            // it — including the folder of the room you are standing in, which
            // is the "make the second row go away" the amendment started from.
            // **A TAP LANDS, AND THE FOLDER SPRINGS UP OVER THE ROOM IT
            // LANDED IN (prd §663, 2026-09-09, user: "should we make it so if
            // you click another chip it goes to the first thing in that room
            // … or keep it the way it is now, where it only pulls up the
            // icons" → "do it").** This overturns the paragraph above, and
            // the reason is the honesty rule: a tap that changes nothing on
            // screen is a two-tap navigation dressed as one, and the strip is
            // also the app's tab bar, where a tap switches. The Mac-dock
            // reading ("a folder tap doesn't switch what is on your screen")
            // was right about the FOLDER and wrong about the row: this is a
            // navigation strip that happens to have folders, not a dock of
            // folders. So: ANOTHER category's chip lands in that category's
            // room — `go(to:)` resolves the landing (anchor, else where you
            // left off, else the best-ranked member; §354, which VoiceOver
            // already speaks as "opens on X") — and opens its folder so the
            // venues are there to refine with. The chip of the category you
            // are STANDING IN keeps the toggle: its tap opens or shuts the
            // folder and moves nothing, since there is nowhere new to go.
            if CategoryFold.isCategory(label) {
                let standingHere = BridgeCatalog.category(forSource: filter.source) == label
                if standingHere {
                    // Nowhere to go: the tap is the folder's own toggle, and it
                    // is the only thing happening, so it happens now.
                    let opening = chrome.openFolder != .category(label)
                    // The spring is felt when it opens, not when it shuts
                    // (2026-09-06, the haptic grammar) — the chip's own tick
                    // already marked the tap; this is the folder landing.
                    if opening { DSHaptic.spring() }
                    withAnimation(DS.Motion.folder) {
                        chrome.openFolder = opening ? .category(label) : nil
                    }
                    return
                }
                // **ONE ANIMATION AT A TIME (prd §668, 2026-09-10, user: "when
                // switching tabs on the [dock] bar it lags. if i switch to All
                // it goes fast, but between any others there is a stutter").**
                // §663 sprang the folder and dealt the room in the SAME frame,
                // so a category tap overlapped three things a tap on All does
                // not: the folder's spring, the room card's flight, and — 280ms
                // in, mid-stagger — the new room's mount together with a full
                // folder-row rebuild (the row is handed `standing`, which the
                // landing changes). All was fast because it does none of it.
                // Now the room lands first and the folder springs onto the room
                // it belongs to: nothing overlaps, and the row mounts already
                // knowing which venue is lit, so its lens never morphs either.
                let anchor = chrome.folderAnchorX
                HitchMeter.shared.span(.tap, for: Self.flightMs + 450)
                if chrome.openFolder != nil {
                    // The folder that was up is about a room being left.
                    withAnimation(DS.Motion.standard) { chrome.openFolder = nil }
                }
                let before = filter.source
                let mountsBefore = chrome.roomMounts
                go(to: label, landNow: true)
                if filter.source != before { ChipMemory.visited(filter.source) }
                let generation = flightGeneration
                Task { @MainActor in
                    // **PAST the landing, not level with it** (§668, measured on
                    // the simulator: level with it, this task and the landing
                    // were both due, this one ran first, `filter.source` was
                    // still the room being left, and the guard below threw the
                    // folder away). Since §671 the landing is the tap's own
                    // frame, so "past it" means past the ROOM'S MOUNT — the
                    // new room's first body has run and painted — read off
                    // `chrome.roomMounts`, capped at the flight's length plus
                    // the old margin for a room whose mount never reports
                    // (the fallback flight lands at `flightMs`, its mount
                    // follows).
                    try? await Self.roomMounted(after: mountsBefore, chrome: chrome)
                    // A second tap, a swipe or a deep link in the meantime owns
                    // the strip now — `deal` bumps the generation, and the
                    // category check covers every route that does not.
                    guard flightGeneration == generation,
                          BridgeCatalog.category(forSource: filter.source) == label
                    else { return }
                    DSHaptic.spring()
                    chrome.folderAnchorX = anchor
                    withAnimation(DS.Motion.folder) {
                        chrome.openFolder = .category(label)
                    }
                }
                return
            }
            // "All" and any bare source are not folders — there is nothing
            // inside them to open, so their tap is the switch it always was,
            // and it shuts whatever folder was showing.
            if label == chips.active {
                // Re-tapping the room you are already in pops back to root, the
                // old per-tab habit, as it did before folders existed.
                chrome.popHome += 1
                return
            }
            let before = filter.source
            withAnimation(DS.Motion.standard) { chrome.openFolder = nil }
            go(to: label, landNow: true)
            if filter.source != before { ChipMemory.visited(filter.source) }
        }
    }

    /// The detail pane. Always present once the shell is wide enough — the
    /// two-pane shape is the layout, not a state the layout enters, so the
    /// canvas never collapses back to one column and half a screen of black
    /// under a tap.
    ///
    /// `isLive` guards the held model (the 2026-07-24 crash class): a
    /// foreground bridge heal can delete the open thing under the pane, and
    /// reading any stored property on it then traps inside SwiftData. Unlike
    /// a sheet there is nothing to dismiss here — it simply falls back to the
    /// resting state, which sidesteps the presentation-transition corollary
    /// (build 142) entirely.
    @ViewBuilder private var detailPane: some View {
        Group {
            if let thing = detail.thing, thing.isLive {
                // Ink, exactly as this view is everywhere else it appears
                // (`dsInk` — a detail surface is black in both themes). The
                // ink starts only when there IS a detail: painting it at rest
                // put a hard black column beside the poured feed, which is
                // the no-hairlines law broken with a background instead of a
                // stroke.
                ThingSheetView(thing: thing, walk: detail.walk, onBack: { detail.clear() })
                    .id(thing.id)
                    // The pane's verbs are its header row (prd §1404).
                    .environment(\.dsInPane, true)
                    .safeAreaInset(edge: .top, spacing: 0) { PaneVerbBar() }
                    // Fill the column BEFORE the ink goes on: `dsInk`'s black
                    // is a `.background`, which sizes to its content — without
                    // this the ink stopped at the bottom of a short record and
                    // left the rest of the pane showing the feed's own field
                    // through a hard horizontal edge.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .dsInk()
                    .transition(.opacity)
            } else {
                // At rest the pane is a WINDOW, not a surface: the shell's own
                // themed page and crown pour run straight through it, so the
                // two columns read as one canvas until something is opened in
                // this one.
                paneRest
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: corpusRevision) { _, _ in detail.pruneIfDead() }
    }

    /// The pane at rest — the largest single area the app shows when nothing is
    /// selected: up to 560pt of the widest column, for the whole session.
    ///
    /// It held a mark and "Pick something to open it here" until §248 (a
    /// sentence describing the layout is not content), then the DAY as a card
    /// (2026-07-31), and now the newest record itself.
    ///
    /// The day line above the record opened the brief, and went with the ask
    /// (dark since prd §697b, deleted 2026-10-01).
    ///
    /// No berry anywhere in here — §249's ruling ("i like our logo in the
    /// search / whisper bar, but not inside the daily brief itself"). The mark
    /// survives only in the nothing-landed branch, which has no brief and no
    /// record for it to be inside of.
    ///
    /// **The pane at rest holds the newest RECORD, open (2026-08-02).** A brief
    /// is three or four lines and the pane is a full-height column, so leading
    /// with the day still left most of it empty — the same complaint §248 was
    /// answering, one size down. What fills a reading column is something to
    /// read, so the pane opens the newest thing exactly as a selection would:
    /// the real `ThingSheetView`, real body, real verbs. This is the shape Mail
    /// and Notes keep, and the reason it isn't duplication of the column beside
    /// it is that the column lists ENTRIES and this shows a BODY.
    ///
    /// The day keeps its lead (§248) as one line above it — the capsule's own
    /// sentence (§165) rather than a card, opening the same Today brief through
    /// the same door (§132). Nothing about what the day says changes; only how
    /// much of the column it occupies.
    ///
    /// **`detail.thing` stays nil.** This is deliberately NOT a selection made
    /// on your behalf: `pruneIfDead`, `clear()` and above all the Mac's
    /// `displaced` hand-off (narrowing the window re-opens the pane's thing as
    /// a sheet) all describe something the person chose, and firing them for a
    /// record nobody picked would open sheets out of nowhere. So the rest
    /// branch RENDERS the record without selecting it, and the "Latest" marker
    /// says which of the two states you're looking at — the honesty law applied
    /// to a state rather than to a control.
    ///
    /// The ink comes with the record, and the §248 objection it was avoiding
    /// ("painting it at rest put a hard black column beside the poured feed")
    /// no longer applies: that was ink under a PLACEHOLDER. With a record here
    /// the pane wears exactly the background it wears the moment you click
    /// anything, so there is no state where the seam is new information.
    ///
    /// The nothing-landed branch (a fresh install) is UNCHANGED — no ink, no
    /// strip, the centered mark on the shell's own poured page.
    @ViewBuilder private var paneRest: some View {
        // **THE PANE AT REST IS THE ROOM'S BOX (prd §1403, user: "we don't
        // use the side panel on the right well, it always looks kind of
        // empty").** "Latest" — the newest thing in the whole corpus, a note
        // beside the Wallet and the same note the Feed already led with — is
        // deleted. The phone draws every room as a box over a list; the Mac
        // has two columns, so the box takes this one: the same `FeedScreen`,
        // told it IS the box (`.paneBox`), draws its lead at the box's one
        // size and, for the Feed, the Day section under it (the week, the
        // next thing, Needs you, the days). Notes' box is the newest note,
        // open. Nothing landed keeps the mark below.
        if HomeScope.Place(source: filter.source) == .settings {
            // LIBRARY'S PANE (prd §876, §1405, §1407): Casberi's folder, the
            // setting it opened, or an app's page (Contacts, Calendars). At
            // rest it is empty ink: Library's counts box, which stood here,
            // is deleted (2026-10-30), and the folders beside it are the page.
            if let node = route.accountsPane.last {
                leafRoom(node)
                    .id(node)
                    .transition(.opacity)
                    // The pane's measure (prd §1742).
                    .frame(maxWidth: PadLayout.paneMeasure)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(DS.inkGround.ignoresSafeArea())
            } else {
                // The pane is ink at rest as it is with a thing open (prd
                // §1407): no seam at its top, no change when a row opens.
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .dsInk()
            }
        } else if latestArrival != nil, HomeScope.Place(source: filter.source) == nil, !feedFirstRun {
            if Pinboard.isPinnedRoom(filter.source) {
                if let note = things.first(where: { $0.isLive && Pinboard.inRoom($0) }) {
                    ThingSheetView(thing: note, inlineRest: true)
                        .id(note.id)
                        .environment(\.dsInPane, true)
                        .safeAreaInset(edge: .top, spacing: 0) { PaneVerbBar() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .dsInk()
                }
            } else {
                FeedScreen(source: filter.source, isActive: false, nearActive: true)
                    .equatable()
                    .environment(\.dsRoomBoxPlace, .paneBox)
                    .id("paneBox:" + filter.source)
                    // The pane's measure (prd §1742): the box and its lists
                    // stop at a reading width, at the pane's leading edge.
                    .frame(maxWidth: PadLayout.paneMeasure)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    // Ink at rest as with a thing open (prd §1407): the box
                    // column paints from its top edge, no seam.
                    .dsInk()
            }
        } else {
            // Nothing landed, or nothing added yet (prd §1742): the mark
            // alone. The sentence that stood under it described the layout
            // (§248), and on a first run the start box in the list column
            // is the invitation.
            CasberiMark(size: 44)
                .opacity(0.32)
                .accessibilityHidden(true)
                .padding(DS.Space.s6)
        }
    }

    /// **THE FIRST RUN DRAWS ITS START BOX ON THE MAC (prd §1742).** The
    /// Feed's box is the pane's beside a pane (§1403), and the pane hosts it
    /// only once something has landed, so a new Mac saw the word "Feed", a
    /// faint mark and nothing to press: the start box (§1741), the whole
    /// first run on the phone, drew nowhere. With nothing added the Feed's
    /// list column keeps its box and the pane rests on the mark.
    private var feedFirstRun: Bool {
        filter.source == "All" && FirstRun.shared.isEmpty(bridges: store)
    }

    var body: some View {
        // The rail rides the NavigationStack's own LEADING safe-area inset
        // (2026-08-10) rather than sitting beside it in an HStack — the same
        // mechanism the phone's strip has used on `.top` since 2026-07-20,
        // one axis apart. It is still applied to the STACK and not inside its
        // content closure, so it survives into every pushed room, which is
        // the property the whole rail was built on (see `showsRail`).
        //
        // Why it moved. As an HStack sibling the rail was a column the feed
        // started BESIDE, so nothing ever passed behind it — and the glass
        // its doors and "All" chip wear was blurring a flat themed fill,
        // paying a backdrop blur for nothing. That is the 2026-07-20 lesson
        // verbatim ("it was a VStack sibling, which meant nothing ever passed
        // behind the chips, so the glass they wear blurred a flat color and
        // rendered indistinguishable from a solid fill"), which the rail was
        // built without a year later. As an inset the stack spans the full
        // width, rows travel UNDER the rail, and the material finally has
        // something to blur — paired with `dsSoftScrollEdges()`, which gained
        // a `.leading` edge on regular width in the same change so rows melt
        // under the rail instead of meeting it with a hard edge.
        //
        // Two things this DELETES rather than fixes. The rail no longer
        // carries the shell's field itself: outside the stack's opaque UIKit
        // backing (the standing gotcha) it had to paint its own copy of
        // `DS.themedPage` plus the pour, and that copy then had to be gated
        // on `route.path.isEmpty` — because a pushed room paints an opaque
        // page with no pour, so a rail that kept pouring met it as a hard
        // vertical edge, the no-hairlines law broken with a background. Glass
        // over the stack has no seam to manage and nothing to gate: it
        // samples whatever the room behind it painted, feed or Apps or a
        // bridge form, and the pour reaches under it because the stack is now
        // full-width.
        // **THE SHELL MEASURES ITSELF IN THE PASS THAT BUILDS THE ROOM, NOT
        // THE ONE AFTER (prd §805, user: "app still loads like this for a
        // second or two", with a screenshot of the feed drawn in a column
        // about a third of the screen wide).**
        //
        // Measured, not reasoned (the 2026-09-12 lesson: a complaint about
        // how something LOOKS gets recorded and counted). A launch recorded
        // at 30fps holds ten frames — ~0.3s — with every row laid out at
        // 149pt of a 402pt screen, and a width probe at four depths says why:
        // `RootShell` and this surface are 402 on their first layout pass,
        // and the NavigationStack hands its root content **36**. The `List`
        // is BORN in that pass, its first cell self-sizes to 36 minus its
        // insets, and the stale size then survives the container's correction
        // (402, 37ms later) by another ~250ms — the cell is only re-measured
        // when the next content update forces it, and at launch that is
        // whenever the first sweep lands.
        //
        // So the fix is upstream of the List: hand the room a width that is
        // right in the FIRST pass. A `GeometryReader` is the only thing that
        // reads a real width in the same pass it proposes one —
        // `.onGeometryChange` writes `@State`, which by definition lands a
        // pass late, and that pass is exactly the one that already corrects
        // itself. One container on the launch path's deepest tree, accepted
        // for the same reason `feedList`'s `ScrollViewReader` is.
        GeometryReader { g in
            surface(pinned: g.size.width)
        }
        // Measured on the WHOLE surface — the stack now spans it, but this
        // stays true of the pane too:
        // `minWidthForPane` and `paneWidth(for:)` are both stated against the
        // device's total width (and `RootShell` reads the same number for the
        // agent bar), so measuring the post-rail remainder here would put the
        // two out of step by exactly `railWidth` — enough to drop the pane in
        // portrait on the one iPad that most wants it.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            surfaceWidth = width
            detail.layoutSettled = true
            #if DEBUG
            // The iPad shape, stated. Every branch here is invisible on the
            // device that DOESN'T take it — a mini falling back to the sheet
            // and a 13" opening the pane look identical in a screenshot of
            // the feed alone — so the shell says which one it computed. Logs
            // on every rotation, which is exactly when it changes.
            NSLog("[Casberi] padLayout: width=%.0f regular=%@ rail=%.0f pane=%@",
                  width, showsRail ? "YES" : "NO",
                  showsRail ? PadLayout.railWidth : 0,
                  showsPane ? String(format: "%.0f", PadLayout.paneWidth(for: width))
                            : "none (sheet)")
            #endif
        }
        // Told once, read everywhere: a row-tap site asks the selection
        // whether a pane exists rather than re-deriving the breakpoint.
        .onChange(of: showsPane, initial: true) { _, now in
            detail.paneActive = now
            // …and Accounts reads the same fact (prd §876). A window dragged
            // narrow past the pane's floor pushes whatever the pane held.
            route.accountsSplit = now
            if !now, !route.accountsPane.isEmpty {
                // A step, so the phone's sheet takes it as it takes any (§1132).
                let held = route.accountsPane
                route.accountsPane = []
                held.forEach { route.push($0) }
            }
            // Rotating a mini into a shape that can't hold a pane must
            // not strand a selection nothing renders. On Mac this same
            // transition fires on an ordinary window drag rather than a
            // deliberate rotation, so hand the open thing to RootShell's
            // sheet fallback instead of silently discarding it (see
            // `PadDetailSelection.displaced`).
            if !now {
                if ProcessInfo.processInfo.isMacCatalystApp,
                   let thing = detail.thing, thing.isLive {
                    detail.displaced = thing
                }
                detail.thing = nil
            }
        }
        // Mac's ⌘1–⌘9 (2026-07-28) reads this mirror — see `ShellChrome.chipOrder`.
        .onChange(of: chipOrderKey, initial: true) { _, _ in
            // Nothing to publish until the strip has resolved its own order.
            // The initial fire lands BEFORE `onAppear`, so without this guard
            // `chipLabels` walks the store here for an answer `freezeChips` is
            // about to compute a few milliseconds later — measured at 634 of
            // 4376 main-thread samples on a cold launch, a second full walk for
            // nothing. Setting `liveChips` moves this key, so the handler runs
            // again the moment there is something true to publish.
            guard liveChips != nil else { return }
            chrome.chipOrder = chipLabels
        }
        // A rearrangement in Settings (prd §533) — see
        // `ShellChrome.chipOrderPulse` for why the strip is re-frozen rather
        // than reading the order live. `force`d past the coalescing window:
        // this is a deliberate act, not a lifecycle event, and coalescing it
        // against a foreground that happened a moment earlier would drop the
        // one refresh somebody is waiting for.
        .onChange(of: chrome.chipOrderPulse) { _, _ in
            withAnimation(DS.Motion.standard) { freezeChips(force: true) }
        }
        // Every folded room's scopes — see `ShellChrome.categoryVenues`.
        .onChange(of: categoryVenues, initial: true) { _, venues in
            chrome.categoryVenues = venues
        }
        // The folder opens on arrival (§591 amendment) — see
        // `ShellChrome.openFolder`. Keyed off `filter.source` itself so
        // EVERY way into a room opens its row: a chip tap, a swipe, a deep
        // link, the panel's All capsule. Only a re-tap of the chip you are
        // standing on closes it, and only until you leave.
        // Arriving in a room opens ITS folder (§591 amendment) — every route
        // counts: a venue pick, a swipe, a deep link, the composer. Only a
        // re-tap on an open folder closes it, and only until you leave.
        // **ARRIVING IN A ROOM NO LONGER OPENS ITS FOLDER (2026-09-06).** This
        // set `openFolder` to the room's category on every source change, so
        // that the old always-visible venue switcher had a row to draw in a
        // folded seat (§357). With the folder a Mac-dock stack that springs
        // up on a tap and closes on a pick, auto-opening it on arrival made
        // every folded room wear its venues row permanently — measured on the
        // demo census's shots: 80-odd rooms each carrying a second row, and
        // the social rooms a THIRD (the faces rail), stacked over the feed.
        // The lit category chip says where you are; a tap on it shows the
        // venues. A person scope still forces its rail open (below), since a
        // filter you are standing in must show its own exit.
        .onChange(of: filter.source, initial: true) { _, _ in
            _ = BridgeCatalog.category(forSource: filter.source)
        }
        // A scope taken while its own folder is shut re-opens it, or §357's
        // exit is behind a tap nobody knows to make.
        .onChange(of: chrome.personScope) { _, scope in
            // Not in a social room (prd §956): its capsule is up with the faces
            // and their All, which is the scope's exit, and the folder would
            // lay the sibling networks beside that network's people.
            guard scope != nil, !FeedScreen.isSocialRoom(filter.source),
                  let category = currentCategory else { return }
            chrome.openFolder = .category(category)
        }
        // Where each folded chip reopens (prd §351, generalizing 2026-08-10).
        // Keyed off `filter.source` itself rather than written inside
        // `go(to:)`, so EVERY route into a category room counts: a chip tap, a
        // swipe, a room's own switcher, and a deep link
        // (casberi://feed/source/Bluesky), which writes the filter directly and
        // never passes through `go`. `CategoryFold.remember` is a no-op for a
        // source that belongs to no catalog category, so this costs a
        // dictionary lookup on every source switch and nothing else.
        // **THE PHONE'S HOME IS THE FEED'S PAGE (prd §1843).** The Wallet's
        // own Home is never the page on the phone: a door, a way back or a
        // launch that lands there lands on Home.
        .onChange(of: chrome.walletSection) { _, _ in homeIsFeedRedirect() }
        .onChange(of: chrome.walletScope) { _, _ in homeIsFeedRedirect() }
        .onChange(of: filter.source, initial: true) { old, source in
            if walletHomeIsFeed {
                filter.source = "All"
                return
            }
            if followedPickOnHome { chrome.landWallet(on: .followedWallet) }
            // The Mac carries no wallet (prd §1893): every door, link, key
            // or launch that names a wallet place lands on Activity.
            if !WalletHere.isOn, WalletHere.isWalletSource(source) {
                filter.source = "All"
                return
            }
            // A section change is a step inside the Wallet only while it is
            // the room on screen (prd §1827, `ShellChrome.walletTrail`).
            chrome.walletStanding = source == CategoryFold.walletRoom
            // Back on Activity from the Wallet (prd §1827).
            if source == "All", old == CategoryFold.walletRoom {
                chrome.walletReturned(phone: !isRegular)
                // Home's card reads the choice Holdings holds (prd §1843).
                if PhoneHome.isOn { WalletWhoseSwitch.settleHome(chrome) }
            }
            // A door that wrote Markets straight into the filter (a deep
            // link, a stored order) lands on the Wallet's Markets tile, in
            // place (prd §1337): Markets is no page of its own.
            if HomeScope.isMarkets(source) {
                filter.source = walletLanding(source)
                return
            }
            // Home and Activity are the places; a page stood only while its
            // room did (prd §1809).
            if source == "All" || source == CategoryFold.walletRoom { chrome.pageRoom = nil }
            // **BACK ON HOME FROM A PAGE LANDS AT ITS TOP (user: "if user
            // swipes right it should go to top of home page"),** retiring
            // §1827's landing on the section you left from. The swipe and
            // the title's grey word both come through here.
            if source == "All", chrome.activityReturn != nil {
                chrome.activityReturn = nil
                chrome.feedJump = FeedScreen.topJump
            }
            // On the phone a category is a section of the Feed (prd §1208),
            // whichever door wrote the filter, unless it was asked for as a
            // page (§1809): the page underneath stays where it was.
            if source != "All", let routed = routeIntoFeed(source) {
                // A category left the filter on the Feed; an app rose as a
                // sheet over the page you were on, so that page comes back.
                if routed == .app {
                    let back = old == source || HomeScope.isFeedSection(old)
                        || RoomAccounts.host(ofSource: old) != nil ? "All" : old
                    if filter.source != back {
                        keepScopes = true
                        filter.source = back
                    }
                }
                return
            }
            // Back on a page a routed door put you on: the scopes that door
            // picked (Media's Read, a follow list) stand, and nothing resets.
            if keepScopes {
                keepScopes = false
                return
            }
            // The doors that write `filter.source` directly (a deep link, a
            // bundle row in All, ⌘1–9, the composer) never pass through
            // `go(to:)`, so a folded app's name is caught here too and sent on
            // to its merged room, scoped (prd §1048, step 4).
            if let fold = RoomAccounts.host(ofSource: source) {
                chrome.pickSeat(fold.seat, in: fold.room)
                filter.source = fold.room
                return
            }
            // A door that still names Reading — a widget set up before
            // §1204, `casberi://room/Reading`, a stored order — lands on
            // Media's Read, which is what the Reading room became.
            if source == RoomAccounts.readingRoom {
                chrome.landingMediaScope = .read
                filter.source = RoomAccounts.mediaRoom
                return
            }
            // A door that still names Work (a widget, `casberi://room/Work`,
            // a remembered landing) lands in Build, which is what Work became
            // (the six categories, 2026-12-05). Day and Notes are still the
            // Feed's sections, so a door naming either still lands there.
            if source == RoomAccounts.legacyWorkRoom {
                filter.source = RoomAccounts.workRoom
                return
            }
            CategoryFold.remember(source)
            // A person scope belongs to ONE network, so it dies with the room
            // (prd §362) — unlike the wallet scope, which spans its category on
            // purpose. Carried into the next room it would match no row there and
            // paint an empty feed with nothing able to explain why. Here rather
            // than in `go(to:)` because a swipe and a deep link move the source
            // too, and a scope that survives one of the three doors is worse than
            // one that survives none.
            chrome.personScope = nil
            // An agent's Chat tile belongs to that agent, and every room opens
            // on All (prd §815, §841): carried across, swiping
            // from Bankr into Claude's room lands you in a keyboard, which is
            // not a room you opened to look something up in. §840 documented
            // this reset and never wrote it — the comment was here, the line
            // was not.
            chrome.agentScope = .all
            // The Notes room opens on All too (prd §969).
            chrome.notesScope = .all
            chrome.notesFolder = nil
            chrome.workScope = .all
            chrome.mediaScope = .all
            if source == RoomAccounts.mediaRoom, let scope = chrome.landingMediaScope {
                chrome.mediaScope = scope
            }
            chrome.landingMediaScope = nil
            chrome.socialScope = .all
            // Unless a door asked for the room's follow list (prd §1118).
            if let room = chrome.landingFollowing, ShellChrome.roomName(room) == source {
                chrome.pickFollowing(room)
            }
            chrome.landingFollowing = nil
            // And the Tokens room's packs.
            chrome.tokensScope = .watchlist
            chrome.freshHandles = []
        }
        // A room asking to move to another room — the Markets switcher. See
        // `ShellChrome.sourceRequest` for why it takes this hop instead of
        // writing the filter itself.
        // A You place asked for through the route (prd §1129): Apps,
        // Addresses or Settings land as a room does, cut, never pushed — and
        // "All" leaves one, for the face's second press.
        .onChange(of: route.placeRequest, initial: true) { _, request in
            guard let request else { return }
            route.placeRequest = nil
            go(to: request, landNow: true)
            // Counted like any landing, so the tray's You row leads with the
            // places you open most (prd §1133).
            ChipMemory.visited(request)
        }
        // The route keeps the place on screen, for the face's toggle and the
        // Apps pane, which only this surface can tell it.
        .onChange(of: filter.source, initial: true) { _, source in
            route.shownPlace = HomeScope.Place(source: source)
        }
        // Settings' own page, where there is no wallet to hold them.
        .onChange(of: chrome.settingsRequest) { _, _ in route.present(.settings) }
        .onChange(of: chrome.sourceRequest) { _, named in
            guard let named else { return }
            chrome.sourceRequest = nil
            // Work is Build since the six categories (2026-12-05).
            let asked = named == RoomAccounts.legacyWorkRoom ? RoomAccounts.workRoom : named
            if !WalletHere.isOn, WalletHere.isWalletSource(asked) { return }
            // Beside the rail there is no Feed section to scroll to: the
            // Notes category opens your notes (prd §1347).
            let request = isRegular && asked == HomeScope.notesSection ? Pinboard.room : walletLanding(asked)
            if routeIntoFeed(request) != nil {
                ChipMemory.visited(request)
                return
            }
            go(to: request, landNow: true)
            ChipMemory.visited(request)
            // A pick closes the folder, like a stack — a beat later, once the
            // ring has been seen arriving on the venue just chosen.
            if chrome.openFolder != nil {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(380))
                    withAnimation(DS.Motion.folder) { chrome.openFolder = nil }
                }
            }
        }
        // The keyboard walk stands down inside a pushed room (2026-07-31):
        // Settings and every bridge setup form are full of text fields, and a
        // menu item holding a bare Return or ↓ would take those keys from
        // them. This surface owns the stack, so it is the one honest reporter
        // of how deep it is. See `ShellChrome.canWalk`.
        .onChange(of: route.path.isEmpty && route.sheet == nil, initial: true) { _, atRoot in
            // The one sheet covers the pager as a push did (prd §1132).
            chrome.walkInPushedRoom = !atRoot
        }
        // Re-sort the strip on the way back IN, never while you're in it
        // (2026-07-30, see `chipLabels`). A foreground is the one moment the
        // order can change without moving under a finger — and it's also when
        // a batch that landed while backgrounded should be reflected.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { freezeChips() }
        }
        // The Mac's foreground (2026-08-01): Catalyst never delivers the
        // scenePhase transition above (the scene is .active before the
        // observer attaches — see RootShell.handleActivation), so the strip
        // re-sorts on the AppKit focus-in instead. The extra fires a Mac's
        // focus flips produce are absorbed by `freezeChips(force:)`'s
        // coalescing window — they were free when this was a local sort, and
        // stopped being free when it became one store read per seat.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in
            if ProcessInfo.processInfo.isMacCatalystApp { freezeChips() }
        }
        // Connecting a seat earns a chip with
        // nothing landed, so it changes the label set without changing the
        // corpus count the watcher above keys on. Without this the new chip
        // would wait for the next arrival or foreground — i.e. you'd come back
        // from connecting one and find no room to open, which is the whole
        // point of connecting it (prd §234).
        .onChange(of: liveRoomChipCount) { _, _ in refreshLiveChips() }
    }

    /// Which edge the incoming room slides from — set by `go(to:)` BEFORE the
    /// source changes, so both halves of the transition read the same answer.
    @State private var slideEdge: Edge = .trailing
    /// The one door every source switch walks through (prd §265): chip taps and
    /// swipes both come here, so direction, the tag reset, and tap-learning
    /// cannot drift between them.
    private func go(to asked: String, landNow: Bool = false) {
        let label = walletLanding(asked)
        // Picking a source means the WHOLE of that source — a kind filter never
        // survives the tap. Two changes from the old rule (2026-08-01), both
        // forced by the "× Links" chip's removal, which was the only way out:
        // it clears for EVERY label (a specific source used to "keep its own
        // tag", which silently emptied the room you swiped into), and it clears
        // BEFORE the same-source guard, so re-tapping the source already showing
        // is the one gesture that drops the filter — the chip's job, minus the
        // chip. The old rule pre-dates the tag being agent-set only.
        if filter.tag != "All" {
            withAnimation(DS.Motion.standard) { filter.tag = "All" }
        }
        // Resolve a folded chip label to the seat it opens (prd §351,
        // generalizing 2026-08-10). This is the ONE place a fold becomes a
        // real source, which is what keeps a category name out of
        // `filter.source` and therefore out of every query, shape, empty
        // state and deep link downstream. A chip that resolves to nothing
        // does nothing, rather than routing to a room that isn't there.
        // The Notes door opens every note; an app's icon narrows it (§1235).
        if label == Pinboard.room { chrome.mergedScope[Pinboard.room] = nil }
        let target: String
        if !isRegular, let page = chrome.pageRoom, label == page {
            // A PAGE ASKED FOR BY ITS ROOM (prd §1809) lands as that room:
            // never resolved to the venue you last opened in it, which put
            // Telegram where all of Social was asked for. The pick the door
            // made, or cleared, stands.
            target = page
        } else if CategoryFold.isCategory(label) {
            // THE WALLET IS A TAB (prd §1327): it lands with nothing in it,
            // and before the launch walk has listed its venues. Waiting on
            // the venues left the tab, its swipe and every Markets door dead
            // for a person whose wallets had landed nothing.
            guard let landing = CategoryFold.landing(category: label, present: categoryVenues[label] ?? [])
                    ?? (label == CategoryFold.walletCategory ? CategoryFold.walletRoom : nil)
            else { return }
            target = landing
        } else if Pinboard.isWritten(label),
                  let seat = RoomAccounts.seat(RoomAccounts.seatPrefix + label, in: Pinboard.room) {
            // What you write lives in Notes (prd §1235).
            chrome.pickSeat(seat, in: Pinboard.room)
            target = Pinboard.room
        } else if let fold = RoomAccounts.host(ofSource: label) {
            // **AN APP FOLDED INTO A MERGED ROOM HAS NO ROOM (prd §1048, step
            // 4).** Every door that named it lands in the merged room, scoped
            // to it — set BEFORE the same-room guard, so a door taken while
            // already standing in the Wallet still narrows it.
            chrome.pickSeat(fold.seat, in: fold.room)
            target = fold.room
        } else {
            target = label
        }
        guard target != filter.source else { return }
        deal(to: target, landNow: landNow)
    }

    /// The room the flight will land on, once the card is off the edge —
    /// nil when nothing is in flight. See `deal(to:)`.
    @State private var pendingLanding: String?
    /// Which deal the pending landing belongs to, so a superseded flight's
    /// timer cannot land or clear a newer one (the guarded-timer shape).
    @State private var flightGeneration = 0

    /// EVERY ROUTE INTO A ROOM DEALS A CARD (2026-09-08, prd §651 pass 2 —
    /// the chip tap was the one route still building the room inside its own
    /// slide). A swipe, a tap on All or Pinned, a venue picked in a folder,
    /// and a room's own switcher all come here after `go(to:)` has resolved
    /// the label: the card on screen flies off the edge the room lies beyond
    /// while the next room's cover comes to rest beneath it, and the real room
    /// swaps in `flightMs` later, over an idle main thread, under a cover that
    /// is a picture of the very room arriving (or its mark on the page). One
    /// motion for the carousel, and the build never runs while it is moving.
    ///
    /// A deal begun mid-flight LANDS the pending room first (`settleFlight`),
    /// so a person flicking through three rooms is never ignored — the second
    /// flick pays the first room's build as a cut and starts from the room
    /// it was heading for, which is what a stack of cards does.
    private func deal(to target: String, landNow: Bool = false) {
        settleFlight()
        // **A TAP CUTS. NOTHING TRAVELS (prd §676, user, four builds running:
        // "there wasn't a sort of scroll when you click the icons in the tab
        // bar" → "it is still the same in 557").** §651 sent every route
        // through the flight below, §671 moved the tap's LANDING to its own
        // frame but still flew a picture of the room being left across the
        // screen, and that picture is the scroll being reported: the whole
        // surface slides sideways when a finger touches a tab. Measured on
        // the simulator with a WARM snapshot cache — 8 frames of travel — and
        // the reason §671 read as verified is that its check ran on a COLD
        // cache, where no picture existed, so the card never flew and the
        // room cut in one frame. A tab bar cuts. Only a SWIPE flies, because
        // there a finger is already carrying the page.
        if landNow {
            // The tap's whole cost is the room's build in this one frame, so
            // that is the span worth reading off a phone.
            HitchMeter.shared.span(.tap, for: 400)
            cutNow(to: target)
            return
        }
        let toward = direction(from: filter.source, to: target)
        let side: CGFloat = toward == .trailing ? -1 : 1
        let width = max(chrome.pagerFrame.width, 1)
        swipeCommit = true
        pendingLanding = target
        flightGeneration &+= 1
        let generation = flightGeneration
        // A tap has no drag behind it, so the cover is named here; a swipe's
        // `dragMove` named it on the first move and it stays as it is.
        if chrome.pageDragTarget == nil { chrome.pageDragTarget = target }
        withAnimation(DS.Motion.standard) {
            chrome.pageDragCommitted = true
            chrome.pageDragX = side * width
            chrome.pageDragProgress = toward == .trailing ? 1 : -1
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Self.flightMs))
            guard generation == flightGeneration else { return }
            settleFlight()
            // The cover leaves once the room has had its first frame over it.
            try? await Task.sleep(for: .milliseconds(250))
            guard generation == flightGeneration else { return }
            swipeCommit = false
            chrome.pageDragTarget = nil
            chrome.pageDragCommitted = false
        }
    }

    /// Land the pending room now, if one is in flight. Idempotent.
    /// The picture of the room being left, flying off above the room that
    /// **A TAP'S LANDING: a CUT (prd §676).** No card, no cover, no slide —
    /// the room on screen is replaced by the room you asked for, on the frame
    /// you asked for it, which is what every tab bar on this platform does.
    ///
    /// `swipeCommit` is what makes the transition `.identity` at both edges,
    /// so neither room moves; it is cleared a beat later so the next SWIPE
    /// still gets its `.move`. Any flight already in the air is landed and its
    /// drag state cleared first, so a tap during a swipe's travel is honoured
    /// immediately rather than fighting a cover that is still on screen.
    private func cutNow(to target: String) {
        flightGeneration &+= 1
        let generation = flightGeneration
        settleFlight()
        chrome.pageDragCommitted = false
        chrome.pageDragTarget = nil
        swipeCommit = true
        land(target, animated: false)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard generation == flightGeneration else { return }
            swipeCommit = false
        }
    }

    private func settleFlight() {
        guard let target = pendingLanding else { return }
        pendingLanding = nil
        land(target)
        ChipMemory.visited(target)
    }

    /// The switch itself — the one transaction every room change has always
    /// walked through: the budget, the source, the drag reset.
    /// **A TAP LANDS WITHOUT AN ANIMATION, and that is §671's second half.**
    /// `filter.source = target` swaps a whole `FeedScreen` behind an `.id()`,
    /// and doing that inside `withAnimation` builds the entire fresh tree
    /// inside an animated transaction — every animatable modifier in the new
    /// room gets an implicit animation attached and interpolation set up for
    /// it, in the one frame already paying for the room's fetch and its head.
    /// **Nothing is animating**: with `swipeCommit` true both edges of the
    /// transition are `.identity`, and on a tap the only motion is the
    /// departing card's own spring, a separate transaction on `departing.x`.
    /// The SWIPE keeps the animation, because there `chrome.pageDragX` is
    /// mid-travel and has to be brought home.
    private func land(_ target: String, animated: Bool = true) {
        slideEdge = direction(from: filter.source, to: target)
        SwipeClock.step(to: target)
        // THE SLIDE GETS ITS FRAMES (PERF 2026-08-21, corrected 2026-09-01) —
        // see `swipeRowBudget` and `swipeBudgetSource`. ALL THREE WRITES IN
        // ONE TRANSACTION with the source, so the incoming room's very first
        // `init` carries the bound and the outgoing room is never rebuilt.
        let swap = {
            swipeRowBudget = Self.swipeRowBudgetRows
            swipeBudgetSource = target
            swipeBudgetGeneration &+= 1
            filter.source = target
            chrome.pageDragX = 0
            chrome.pageDragProgress = 0
        }
        if animated {
            withAnimation(DS.Motion.standard) { swap() }
        } else {
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain) { swap() }
        }
        // The arriving room has not scrolled (2026-09-09): the room being
        // left may have been mid-deceleration, and its observer will never
        // say `.idle` now — see `ShellChrome.scrolling`. Left set, the flag
        // held this room's lift for the whole cap and every room after it.
        chrome.scrolling = false
        GestureGate.set(scrolling: false)
        GestureGate.set(swipe: false)
    }

    /// A transient bound on the incoming room's query, for the length of the
    /// slide (PERF 2026-08-21, prd §434 ruling 2). See `FeedScreen.rowBudget`,
    /// which carries the full reasoning and the honesty argument.
    ///
    /// It lives HERE rather than inside `FeedScreen` because §265's transition
    /// is a REMOUNT and `@Query`'s descriptor is fixed at `init` — so the only
    /// place that can bound the incoming room's first fetch is the parent that
    /// builds it. That is also why it must be part of `FeedScreen`'s
    /// `Equatable`: clearing it is a parameter change, and a parameter change
    /// is the only thing that re-runs `init` and re-arms the query.
    // Set from the first frame (PERF 2026-09-08) — see `releaseSwipeBudget`.
    @State private var swipeRowBudget: Int? = MainSurface.swipeRowBudgetRows

    /// WHICH room that bound belongs to (PERF 2026-09-01).
    ///
    /// The bound used to be a bare number applied to whatever room the surface
    /// was rendering, and a swipe still produces one body pass in which
    /// `filter.source` names the room being LEFT. So the outgoing room was
    /// re-initialised with a bounded descriptor and re-fetched — a predicated
    /// SwiftData fetch, on the main actor, mid-slide, for rows nobody will
    /// see. Since 2026-08-31 that fetch also materialises the heavy inline
    /// text, so it got more expensive rather than less.
    ///
    /// Named, it is inert in that pass: the outgoing screen is handed exactly
    /// the parameters it already had, `FeedScreen: Equatable` compares equal,
    /// and SwiftUI does not rebuild it. Measured on the same two swipes as the
    /// coalescing above: 425ms → 235ms and 246ms → 131ms, gesture to rows.
    ///
    /// Cleared with the bound, so the two can never disagree about which room
    /// is being entered.
    // The landing room (`FeedFilter.source`'s default). A launch that lands
    // elsewhere — a deep link, `-feedSource` — simply mounts unbounded, as
    // every room did before.
    @State private var swipeBudgetSource: String? = "All"

    /// Which swipe the current budget belongs to, so a fast second swipe can
    /// never have the FIRST one's timer clear its bound out from under it.
    /// Bumped per step and captured by the release task — the guarded-timer
    /// shape this app uses wherever a later timer must not clear a newer
    /// value out from under itself.
    @State private var swipeBudgetGeneration = 0

    /// 150 rows — five of the feed's own 30-row windows.
    ///
    /// Not a tuning knob but an arithmetic one: the room windows at
    /// `windowRowTarget` and grows by that much per "Show older" tap, so this
    /// is the smallest bound that cannot change a single pixel of the first
    /// paint, with four spare windows nobody can open inside a slide.
    private static let swipeRowBudgetRows = 150

    /// Release the bound once the slide has had the main actor to itself.
    ///
    /// Keyed on the SOURCE, so it re-arms per room change and a superseded
    /// swipe's task is cancelled by SwiftUI rather than racing this one. The
    /// generation check is the second guard, for the case the cancellation
    /// lands after the sleep has already returned.
    private func releaseSwipeBudget() async {
        guard swipeRowBudget != nil else { return }
        let generation = swipeBudgetGeneration
        // A LAUNCH is bounded too (PERF 2026-09-08): the All room's first
        // mount used to materialise its whole 1,200-row window and shape it
        // before the first pixel, for a first paint that shows thirty rows.
        // `swipeRowBudget` starts set for the landing room, so the first
        // build is the same 150-row build a swipe pays; the full window
        // follows once the frame is on screen. On a swipe this returns at
        // once.
        await FirstPaint.painted()
        // Just past `DS.Motion.standard`'s own settle — long enough that the
        // full fetch lands after the last animated frame, short enough that the
        // head follows the room rather than trailing it.
        try? await Task.sleep(for: .milliseconds(360))
        // …and not while the finger is on the room (PERF 2026-09-08). The
        // lift re-runs `FeedScreen.init` unbounded — a 600/1,200-row fetch
        // plus its per-model snapshot (§646) — and 360ms after a landing is
        // exactly when a person has started to scroll the room they just
        // reached, so the biggest build of the whole room change used to
        // land inside their scroll. Wait for stillness, bounded: past
        // `Self.stillnessCapMs` the head is owed regardless (§83 — a room
        // that describes 150 rows as its whole is the fake status the bound
        // was ruled never to become).
        //
        // …and not while the DOCK is in hand either (2026-09-09, user: "the
        // nav bar is now very laggy"): a person who has just landed is very
        // often already sliding the strip toward the next room, and this
        // build landing under that motion is the hitch the report names.
        // `ShellChrome.dockBusy` is the strip's finger and its flick.
        //
        // **THE FEED'S CAP DOES NOT APPLY TO THE DOCK (prd §725, 2026-09-13,
        // user: "the dock sometimes freezes when scrolling back and forth").**
        // `stillnessCapMs` is §83's trade: a person scrolling the ROOM can
        // see its head describe 150 rows as the whole, so the build is owed
        // to them at three seconds even under their finger. A person
        // flicking the DOCK is not reading the room and can see no such
        // thing — so the dock holds the lift until the flick is over, and
        // three seconds of back-and-forth no longer lands the 1,200-row
        // build under the strip. `GestureGate.stuckFlagCapMs` still bounds
        // it, for a flag nobody clears, never for a hand.
        var waited = 0
        while chrome.dockBusy || (chrome.scrolling && waited < Self.stillnessCapMs),
              waited < GestureGate.stuckFlagCapMs, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 100
        }
        guard !Task.isCancelled, swipeBudgetGeneration == generation else { return }
        swipeRowBudget = nil
        swipeBudgetSource = nil
    }

    /// How long a scroll may hold the budget's release. Three seconds is
    /// longer than any flick's deceleration and shorter than a read.
    private static let stillnessCapMs = 3000

    /// Which edge the incoming room slides from.
    ///
    /// Two orders, because a fold gives a member source two different notions
    /// of "where it sits": inside the folded room the venues have no chip
    /// positions at all, so a switcher move reads its direction from the
    /// switcher's own order — otherwise every venue tap would slide the same
    /// way and the capsule's travel would contradict the room's.
    private func direction(from: String, to: String) -> Edge {
        // Against a switcher's DISPLAYED order (catalog), not the learned
        // order `categoryVenues` carries — the slide has to agree with the
        // capsule the finger just touched, or the room travels one way while
        // the selection fill travels the other. That agreement became visible
        // rather than theoretical with §357: the fill now really does travel
        // (its namespace survives the room change), so a disagreement here
        // would be two objects crossing in opposite directions on one screen.
        // Reachable for every folded category, not just Markets (prd §351
        // generalized what had been Markets-only here on 2026-08-10).
        if let category = BridgeCatalog.category(forSource: from),
           category == BridgeCatalog.category(forSource: to) {
            let present = Set(categoryVenues[category] ?? [])
            let shown = CategoryFold.scopes(category: category, present: present)
            if let a = shown.firstIndex(of: from), let b = shown.firstIndex(of: to) {
                return b >= a ? .trailing : .leading
            }
        }
        // The phone reads its own walk (prd §1207), the Feed first (§1208g).
        if !isRegular {
            // The Feed's own places stand after it (prd §1208c).
            if HomeScope.contains(from), HomeScope.contains(to), from != to {
                return to == "All" ? .leading : .trailing
            }
            let walk = phoneWalk
            let place: (String) -> Int? = { walk.firstIndex(of: HomeScope.walkStop($0)) }
            if let a = place(from), let b = place(to) { return b >= a ? .trailing : .leading }
        }
        let labels = chipLabels
        // Notes and Markets sit at Home's place in the walk (prd §1127).
        let start = HomeScope.contains(from) ? "All" : from
        let end = HomeScope.contains(to) ? "All" : to
        let a = labels.firstIndex(of: CategoryFold.chipLabel(for: start, folded: labels)) ?? 0
        let b = labels.firstIndex(of: CategoryFold.chipLabel(for: end, folded: labels)) ?? a
        return b >= a ? .trailing : .leading
    }

    /// **A DOOR THAT STILL NAMES MARKETS LANDS ON THE WALLET (prd §1529).**
    /// Markets is gone; an old link (`casberi://room/Markets`, a Shortcut, a
    /// remembered landing) opens the Wallet's Home rather than nothing.
    private func walletLanding(_ label: String) -> String {
        guard HomeScope.isMarkets(label) else { return label }
        chrome.walletSection = .home
        return CategoryFold.walletRoom
    }

    /// **ON THE PHONE THE FEED HOLDS THE CATEGORIES (prd §1208).** A door
    /// that names a category scrolls the Feed to its section; a door that
    /// names an app of one raises that app as a sheet over the page you are
    /// on (§1208a). The Wallet stays a place, and the rail's
    /// layouts keep their rooms. True when the request was handled here.
    private func routeIntoFeed(_ label: String) -> Routed? {
        guard !isRegular else { return nil }
        // AN APP YOU WRITE IN OPENS NOTES, NARROWED TO IT (prd §1235); the
        // Notes door itself opens every note.
        if Pinboard.isWritten(label), let seat = RoomAccounts.seat(RoomAccounts.seatPrefix + label, in: Pinboard.room) {
            chrome.pickSeat(seat, in: Pinboard.room)
            return routeIntoFeed(Pinboard.room, keepingPick: true)
        }
        return routeIntoFeed(label, keepingPick: false)
    }

    private func routeIntoFeed(_ label: String, keepingPick: Bool) -> Routed? {
        // A PAGE AT ACTIVITY'S PLACE (prd §1809): the category asked for as a
        // page lands as its room, and an app as its category's, narrowed.
        if let page = chrome.pageRoom, (RoomAccounts.host(ofSource: label)?.room ?? label) == page {
            return nil
        }
        if label == Pinboard.room, !keepingPick { chrome.mergedScope[Pinboard.room] = nil }
        // The Notes CATEGORY is the Feed's Notes section (prd §1347), as Day's
        // is; `Pinboard.room` stays the page Library's folder pushes.
        let section: String? = label == RoomAccounts.readingRoom ? RoomAccounts.mediaRoom
            : HomeScope.isFeedSection(label) || label == HomeScope.notesSection ? label : nil
        if let section {
            if label == RoomAccounts.readingRoom { chrome.mediaScope = .read }
            // A door that asked for the section's follow list (prd §1118).
            if let room = chrome.landingFollowing, ShellChrome.roomName(room) == section {
                chrome.pickFollowing(room)
            }
            chrome.landingFollowing = nil
            chrome.feedJump = section
            chrome.routedRequest = label
            if filter.source != "All" {
                keepScopes = true
                filter.source = "All"
            }
            return .section
        }
        // WHAT OPENS ON TOP IS AN APP (prd §1321, retiring §1208l's rule for
        // places, user: "if it is a page then we can do the nav better"):
        // your notes are a page beside the Feed, under the band, as Sources
        // and Settings are (Markets is the Wallet's tile, §1337, redirected
        // before this; Day is the Feed's section, §1343, and has no page,
        // §1344); an app picked from the tray, or one that lives in Day
        // (Calendar, Reminders…), still rises over the page you are on.
        if label != Pinboard.room,
           let host = RoomAccounts.host(ofSource: label), HomeScope.isFeedSection(host.room) {
            // **AN APP IS A PAGE, NEVER A SHEET (prd §1809, retiring §1208a's
            // risen app).** A sheet that holds things pushed them inside
            // itself, a second way to open a thing. The app lands as its
            // category's page narrowed to it ("Activity · X"), and whatever
            // was up (Apps, a sheet) steps aside for it.
            chrome.routedRequest = label
            chrome.pageRoom = host.room
            if route.sheet != nil || !route.path.isEmpty { route.path = [] }
            return nil
        }
        return nil
    }

    /// What `routeIntoFeed` did with a request.
    enum Routed { case section, app }

    /// One step left or right in the strip's order. The swipe's whole job.
    private func step(_ delta: Int) {
        guard let target = neighbour(delta) else {
            // Nothing that way: the rubber-banded room springs home.
            dragCancel()
            // **A SWIPE PAST EITHER END STOPS (prd §1714, retiring §1062's
            // and §1125's tray).** The ends raised the tray; the tray is
            // Search now, a mode with the keyboard up and its own button, so
            // the walk's ends spring back, as they did beside the rail (§1402).
            return
        }
        // Back inside the room (prd §1814): the page comes to rest as a room
        // swipe's does, a cut, and the screen takes its title's way back.
        if target == ShellChrome.backTarget {
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain) {
                chrome.pageDragX = 0
                chrome.pageDragProgress = 0
                chrome.pageDragTarget = nil
            }
            GestureGate.set(swipe: false)
            chrome.swipeBack &+= 1
            return
        }
        // Apps goes to Home itself, not the page of it you last opened.
        if target == CategoryFold.walletRoom, HomeScope.Place(source: filter.source) != nil {
            chrome.walletSection = .home
        }
        // A Wallet page goes back to the section of Activity it came from.
        if target == "All", filter.source == CategoryFold.walletRoom { chrome.walletNamesActivityReturn() }
        // The card leaving is the heaviest thing the dock does, and it felt
        // like a chip tick (2026-09-06, the haptic grammar).
        DSHaptic.fly()
        // A swipe closes an open folder (spec 2026-09-05): you have left the
        // room it was about — **unless the step stays INSIDE that folder's
        // category (prd §663)**, in which case it is the venue pick the
        // folder exists for, made with a swipe, and the ring is seen arriving
        // on the next venue exactly as a tap's would be.
        if case .category(let open) = chrome.openFolder,
           BridgeCatalog.category(forSource: target) != open {
            withAnimation(DS.Motion.standard) { chrome.openFolder = nil }
        }
        // A merged room's combined page is the room with NO pick (prd §1136
        // item 9): a pick an app step made, or an earlier visit left, goes.
        if RoomAccounts.mergedRooms.contains(target) {
            if target == CategoryFold.walletRoom { chrome.walletScope = nil } else { chrome.mergedScope[target] = nil }
        }
        // A step that stays in the room (combined page ↔ an app, app ↔ app)
        // changes the pick and lands nothing, so the card settles back here.
        let staysInRoom = (RoomAccounts.host(ofSource: target)?.room ?? target) == filter.source
        // A room's own switcher is a tap: it lands now (prd §671), through
        // `go(to:)` so a folded chip label resolves the same way a chip's does.
        go(to: target, landNow: true)
        if staysInRoom { dragCancel() }
    }

    /// How long the released card flies before the room underneath swaps —
    /// `DS.Motion.standard`'s own settle, so the swap lands on the first
    /// still frame after it.
    private static let flightMs = 280

    /// The chip one step along from the room you are in, or nil at either end.
    ///
    /// **Walks ROOMS, in the dock's order (prd §663, 2026-09-09, user:
    /// "should swipe swipe between categories as it does now or individual
    /// rooms" → "individual rooms").** From 2026-08-10 until today this
    /// walked CHIPS — a folded category was one stop, on the reasoning that
    /// stepping through members would make a five-venue fold five swipes
    /// wide while showing one chip. That reasoning assumed the fold's
    /// members were interchangeable, and they are the opposite: the feed
    /// always shows ONE room, and a swipe from GitHub that landed on Photos
    /// skipped Linear, Jira and Slack — the rooms a person in GitHub most
    /// wants next. Neighbours inside a category are related; neighbours
    /// across categories are not. So the walk is every chip in strip order,
    /// each category expanded to its present venues in the folder's own
    /// displayed order (`CategoryFold.scopes`, the order the venues spring
    /// up in, so the card's travel and the folder's ring agree), and a swipe
    /// past a category's last venue crosses into the next category's first.
    /// The lit chip follows by construction (`activeChip` is derived from
    /// `filter.source`), so the dock is the map of the walk. Crossing the
    /// whole corpus takes more swipes than nine; nobody crosses the corpus
    /// by swiping — a flick on the dock and a tap is how you jump far.
    private func neighbour(_ delta: Int) -> String? {
        // **TWO POLES ON THE PHONE (prd §1203, user: "i think it is something
        // about all the swiping in the app … you swipe between wallet, today,
        // and maybe thats it").** The Feed and the Wallet stand side by side;
        // every other room opens on top of the pole you came from, so its
        // swipe right goes back there and its swipe left goes nowhere. You's
        // places (Notes, Markets) stand at the Feed's place. The rail's walk
        // below is untouched: the iPad and the Mac keep every room in a row.
        //
        // **TWO PLACES AGAIN (prd §1208, retiring §1207's walk).** The
        // Wallet and the Feed; the categories are sections of the Feed's
        // scroll and an app rises as a sheet (`routeIntoFeed`), so a room
        // off the walk goes back to the Feed.
        if !isRegular {
            // The tabs, in the bar's order (prd §1327 item 6); Markets walks
            // from the Wallet, whose tile it is.
            let walk = phoneWalk
            // **EVERY PAGE SWIPES RIGHT TO ITS PARENT, AND NOWHERE ON THE LEFT
            // (prd §1814, user: "when i am on Apps page it swiped back to
            // wallet but most other pages don't swipe").** Apps opens from
            // Home and swiped to Activity; Home's pages sprang back on the
            // right and walked to Activity on the left. Apps goes Home, and
            // a page with a parent in its own room (Positions, an app's
            // list, a Notes folder) goes to it, the way its title's grey
            // word does. Home and Activity alone stand side by side.
            if HomeScope.Place(source: filter.source) != nil {
                return delta < 0 ? (PhoneHome.isOn ? "All" : CategoryFold.walletRoom) : nil
            }
            // A Wallet page opened from Activity goes back there (prd §1827):
            // Needs you, Money, Account from Needs you's row.
            if filter.source == CategoryFold.walletRoom, chrome.pageBackWord == nil,
               chrome.walletBacksToActivity {
                return delta < 0 ? "All" : nil
            }
            if filter.source != "All", chrome.pageBackWord != nil {
                return delta < 0 ? ShellChrome.backTarget : nil
            }
            // A page at Activity's place goes back to Activity on the swipe
            // right, and nowhere on the left (prd §1809).
            if filter.source != "All", filter.source != CategoryFold.walletRoom,
               !HomeScope.isMarkets(filter.source) {
                return delta < 0 ? "All" : nil
            }
            let here = PlaceTab.current(filter.source)?.source ?? HomeScope.walkStop(filter.source)
            // **NO SWIPE FORWARD (prd §1836, user: "make the activity change
            // re swipe").** Home is the root: its Activity card is the one
            // way in, as every card's page is, and a pull left on Home moves
            // nothing (§1834). Activity still swipes right to Home, its
            // parent, so the whole app is one rule: a tap goes in, a swipe
            // right goes back.
            if here == CategoryFold.walletRoom, delta > 0 { return nil }
            guard let i = walk.firstIndex(of: here) else { return delta < 0 ? "All" : nil }
            return walk.indices.contains(i + delta) ? walk[i + delta] : nil
        }
        // **…AND EACH OF ITS APPS (prd §1136 item 9, user: "i swipe and swipe
        // between the apps and when i hit the last one i swipe into the next
        // room").** A merged room is its combined page, then each connected
        // app A–Z as that room picked to it, then the next category. The
        // length is accepted: the tray is the jump.
        let names = Set(store.bridges.lazy.filter { $0.status != .paused }.map(\.name))
        var rooms: [String] = []
        for label in chipLabels {
            if CategoryFold.isCategory(label) {
                let present = Set(categoryVenues[label] ?? [])
                for room in CategoryFold.scopes(category: label, present: present) {
                    rooms.append(room)
                    rooms.append(contentsOf: walkApps(in: room, names: names))
                }
            } else {
                rooms.append(label)
                rooms.append(contentsOf: walkApps(in: label, names: names))
            }
        }
        // The room you are standing in may be in no walk at all — a deep
        // link (casberi://feed/source/Gmail), a bridge connected but not yet
        // synced, or deleting the last row in the room you're in. It still
        // has to be somewhere, or the swipe silently dies exactly there and
        // the only way out is the strip. This is the guarantee the retired
        // `feedLabels` used to make for the pager's pages, kept.
        //
        // Notes and Markets stand in Home (prd §1127), so a swipe from either
        // walks from Home's place: left to the first room, right to the tray.
        var here = HomeScope.contains(filter.source) ? "All" : filter.source
        // Standing on an app's page: the walk is at that app, not the room.
        if let seat = RoomAccounts.seat(chrome.roomScope(filter.source), in: filter.source),
           rooms.contains(seat.source ?? seat.name) {
            here = seat.source ?? seat.name
        }
        if !rooms.contains(here) { rooms.append(here) }
        guard let idx = rooms.firstIndex(of: here),
              rooms.indices.contains(idx + delta) else { return nil }
        return rooms[idx + delta]
    }

    /// The phone's walk (prd §1208 item 1, §1208g): the Feed, then the
    /// Wallet. Read left to right, so a swipe left (delta +1) walks toward
    /// the Wallet.
    var phoneWalk: [String] { HomeScope.phoneWalk(chips: chipLabels) }

    /// A merged room's apps as stops in the walk (prd §1136 item 9): the
    /// connected ones its menu shows, A–Z, each by the source `go(to:)`
    /// resolves into "this room, picked to this app". None where the room
    /// draws no pick (one app).
    private func walkApps(in room: String, names: Set<String>) -> [String] {
        guard RoomAccounts.mergedRooms.contains(room) else { return [] }
        let seats = RoomAccounts.connected(in: room, names: names)
            .filter(chrome.seatShows)
            .filter(\.picks)
        guard seats.count > 1 else { return [] }
        return seats
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { $0.source ?? $0.name }
    }

    /// One chip's pitch in the strip — how far the ring travels for one whole
    /// page: a chip's frame plus the gap after it.
    private static let dragPitch: CGFloat = 56 + DS.Space.s2

    /// The finger moved: the room follows, the ring leans (2026-09-05).
    ///
    /// Against the END of the walk the room stays put (prd §1834): a page
    /// with nowhere to go on that side does not move under the finger.
    private func dragMove(_ t: CGFloat) {
        // A finger arriving mid-flight lands the pending room as a cut and
        // starts this drag from it (2026-09-08) — see `deal(to:)`.
        if chrome.pageDragCommitted {
            flightGeneration &+= 1
            settleFlight()
            swipeCommit = false
            chrome.pageDragCommitted = false
            chrome.pageDragTarget = nil
        }
        let target = neighbour(t < 0 ? 1 : -1)
        let free = target != nil
        GestureGate.set(swipe: true)
        // **NOWHERE TO GO, NOTHING MOVES (prd §1834, user: "on other screens
        // where there should be no swipe I can still partially left swipe the
        // screen and move the content").** A pull that met nothing dragged
        // the page at a third of the finger (2026-09-05) and read as a swipe
        // about to happen; the page stays put.
        chrome.pageDragX = free ? t : 0
        chrome.pageDragProgress = free ? min(1, max(-1, -t / Self.dragPitch)) : 0
        if chrome.pageDragTarget != target { chrome.pageDragTarget = target }
    }

    private func dragCancel() {
        GestureGate.set(swipe: false)
        withAnimation(DS.Motion.standard) {
            chrome.pageDragX = 0
            chrome.pageDragProgress = 0
        }
        // The card underneath leaves once the room has settled back over it.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            if chrome.pageDragX == 0 { chrome.pageDragTarget = nil }
        }
    }

    /// True from a swipe's release until its cover leaves (2026-09-06; the
    /// swap deferred 2026-09-08): the card underneath is already showing the
    /// next room's cover and the outgoing card has already flown, so the
    /// swap is a cut both ways — the incoming room appears whole over its
    /// cover, and nothing slides in from an edge.
    @State private var swipeCommit = false


    private func surface(pinned pinnedWidth: CGFloat) -> some View {
        // `@Environment` hands back the object, not a projection, so the two
        // places this body needs a real `Binding` — the stack's path and the
        // connect form — take one through a local `@Bindable` re-declaration
        // (the documented Observation pattern).
        @Bindable var route = route
        return NavigationStack(path: $route.path) {
            // The feeds are one surface and a swipe is a STEP, not a drag
            // (prd §265, 2026-08-01 — this replaced `TabView(.page)`).
            //
            // The pager carried a continuous scroll position, and for two weeks
            // of builds that position could rest BETWEEN two pages: the user's
            // recording showed a half-and-half frame held for ~0.8s, reported
            // as "swipes only go half way" across 220–225. Four measured cost
            // removals (§257–§264) each shaved the app's main-thread work and
            // none fixed it — the last, windowed rows, removed the single
            // largest cost in the app and the symptom survived it. Whatever
            // corrupts a `UICollectionView`'s mid-gesture offset under this
            // shell was never isolated; this removes the CLASS instead of the
            // instance. A discrete transition has no intermediate position to
            // strand at — the gesture ends, one full page slides in, done.
            //
            // What this trades away, stated: the page no longer tracks the
            // finger mid-drag, and only the ACTIVE room is mounted, so
            // switching away and back re-enters the room at its top (the
            // re-tap-a-chip pop already made that the going rate). What it
            // buys beyond the fix: the `nearActive`/`neighborsReady` machinery
            // is gone because there are no neighbour pages to pre-build, and a
            // re-render wave now touches ONE mounted FeedScreen, not every
            // room in the strip — the §258-era "23 page rebuilds per swipe"
            // measurement becomes structurally impossible.
            //
            // A chip tap and a swipe are still the same move: both walk
            // through `go(to:)`, which writes the SAME `filter.source` every
            // deep link (casberi://feed/source/X) already writes, so there is
            // still no second source of truth. `.id(filter.source)` is what
            // makes the switch a remove+insert pair the transition can
            // animate; the windowed rows (§264) are what make a fresh mount
            // cheap enough to pay at every switch.
            // No SwiftUI gesture here, and that is measured, not stylistic:
            // the first cut used `.simultaneousGesture(DragGesture)` and froze
            // vertical scrolling dead — the standing CLAUDE.md gotcha, which
            // the deck had already measured applies to simultaneous gestures
            // too. The swipe rides `PageSwipeCatcher` (a UIKit pan on the
            // List's own scroll view, mounted by FeedScreen), which hands its
            // one-step decision up through `chrome.pageStep` below.
            ZStack {
                // THE CARD UNDERNEATH (2026-09-06, the carousel): while a swipe
                // is in progress the next room's cover — its mark and word on
                // the page, scaled up as the finger commits — sits beneath the
                // room being dragged, so the turn reads as a card lifted off a
                // stack rather than a page pushed aside. A COVER, not the room:
                // §258 measured that pre-building the neighbour is what made
                // swipes stall, so the full room mounts on commit and fades in
                // over its own cover.
                // THE REAL PAGE FOLLOWS THE FINGER (prd §1208l): with two
                // places on the phone, the one beside you is mounted (once the
                // screen has settled, never inside a swipe) and slides in with
                // the page you drag; the cover stands in only until then.
                if let neighbour = readyNeighbour {
                    PagerNeighbour(label: neighbour, fromRight: neighbourFromRight(neighbour)) {
                        FeedScreen(source: neighbour, isActive: false, nearActive: true)
                            .equatable()
                    }
                }
                // **EVERY SWIPE NAMES WHERE IT GOES (prd §1834, user: "on some
                // screens when I right swipe I see the name of the page I am
                // about to go to … not if I am on Risks").** On Home's pages
                // Activity stands mounted beside you, and the cover was drawn
                // only when nothing was, so a swipe back to Home drew an
                // empty page. The cover stands under every swipe whose
                // target is not the page already mounted.
                PagerCover(except: readyNeighbour)
                // THE ROOM FOLLOWS THE FINGER (2026-09-05). `PagerDrag` offsets
                // the room by `chrome.pageDragX` while a swipe is in progress,
                // in a body of its own so this surface is not re-evaluated on
                // every touch move. On release past the threshold the turn
                // commits through `go(to:)` as it always did: the outgoing
                // room continues off the edge it was already heading for (its
                // held offset plus the move transition), and the incoming one
                // slides in from the other. Short of the threshold the room
                // springs home. Only the room being LEFT is on screen during
                // the drag — the neighbour is not pre-built, for the §258
                // reason recorded below.
                PagerDrag {
                    if let place = HomeScope.Place(source: shownRoom) {
                        youPlace(place)
                    } else {
                        FeedScreen(source: shownRoom,
                                   isActive: true, nearActive: true,
                                   // Only the room the swipe is going TO — see
                                   // `swipeBudgetSource`.
                                   rowBudget: swipeBudgetSource == filter.source ? swipeRowBudget : nil)
                            // See `FeedScreen: Equatable` — this is what stops a
                            // MainSurface render from rebuilding the whole feed
                            // (measured 15 body builds → 2).
                            .equatable()
                            // WHERE THE BOX DRAWS (prd §1403): beside a pane
                            // this column is title, tiles, sections, rows; the
                            // box is the pane's at rest (`paneRest`).
                            // A first run keeps its start box here (prd §1742).
                            .environment(\.dsRoomBoxPlace,
                                         showsPane && !(shownRoom == "All" && feedFirstRun) ? .listWithoutBox : .list)
                    }
                }
                    .id(shownRoom)
                    .transition(.asymmetric(
                        // ARRIVES, never materializes (user, 2026-09-06: "when
                        // content from the new screen materializes it looks
                        // like an error"). On commit the room used to fade in
                        // ON TOP of the cover, so for the length of that fade
                        // the new room's rows were drawn over the cover's mark
                        // — a double exposure that reads as a rendering fault
                        // rather than as a page turn. `.identity` puts the
                        // room there whole, at rest, over a cover that has
                        // finished its own trip to the same place: for a
                        // snapshot cover the swap is invisible (it is a
                        // picture of this very room), and for a mark cover it
                        // is a clean cut. The cover is what covers a room that
                        // needs a frame to draw — that is its whole job, and
                        // fading it was asking it to do the opposite.
                        insertion: swipeCommit ? .identity : .move(edge: slideEdge),
                        // The outgoing card has already FLOWN by the time a
                        // swipe's swap lands (PERF 2026-09-08, `step`): the
                        // drag state carried it off the edge over an idle main
                        // thread, so its removal is a cut off screen, never a
                        // transition running beside the build.
                        removal: swipeCommit
                            ? .identity
                            : .move(edge: slideEdge == .trailing ? .leading : .trailing)))
            }
            // The swipe input, mounted ONCE at the shell — never inside the
            // transitioning subtree (see PageSwipeCatcher for the two designs
            // that died first). The gates are the walk's own modal flags: a
            // window-level recognizer must stand down when anything covers
            // the pager.
            // Mount the neighbour once you have settled on a page: after a
            // landing, never during one (§258's stall was a neighbour built
            // inside the swipe).
            .task(id: walkNeighbour) {
                guard let next = walkNeighbour, next != warmNeighbour else { return }
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled, chrome.pageDragTarget == nil else { return }
                warmNeighbour = next
            }
            .background {
                PageSwipeCatcher(
                    enabled: { !chrome.walkModalOpen && !chrome.walkSheetOpen
                               && !chrome.walkInPushedRoom },
                    move: { t in dragMove(t) },
                    step: { delta in step(delta) },
                    cancel: { dragCancel() })
            }
            // A tap on the feed closes an open folder (spec 2026-09-05) —
            // the Mac dock's own rule. SIMULTANEOUS, so a row's own tap still
            // lands; reading `openFolder` inside the closure rather than the
            // body keeps this surface off its dependency list.
            .simultaneousGesture(TapGesture().onEnded {
                guard chrome.openFolder != nil else { return }
                withAnimation(DS.Motion.standard) { chrome.openFolder = nil }
            })
            // Where the pager is, in window space — the cover's travel and a
            // deal's flight are measured against its width.
            .background {
                GeometryReader { g in
                    Color.clear
                        .onAppear { chrome.pagerFrame = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { _, f in chrome.pagerFrame = f }
                }
            }
            // Hands the room back its whole query once the slide is over.
            // The rail's first read: `onChange` is edge-triggered, so without
            // this the strip is empty until something else lands (2026-09-11).
            .task(id: filter.source) {
                guard filter.source == "GitHub" else { return }
                GitHubWatchStore.shared.refresh(context: modelContext)
            }
            .task(id: filter.source) { await releaseSwipeBudget() }
            // The room's own width, stated (prd §805 — see `body`). This is
            // the shell's width MINUS the two columns that are reserved
            // outside this frame: the rail's leading padding
            // (`dsRailColumn`) and the detail pane's trailing inset. Both are
            // derived from `pinnedWidth` rather than from `surfaceWidth`,
            // because `surfaceWidth` is the `@State` that lands a pass late —
            // using it here would move the one-pass-wrong layout from iPhone
            // to iPad instead of removing it. Zero only before the
            // `GeometryReader` has a size at all, and then nothing is pinned.
            .frame(width: pinnedRoomWidth(pinnedWidth))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The strip FLOATS over the feed rather than sitting above it
            // (2026-07-20). It was a VStack sibling, which meant nothing ever
            // passed behind the chips — so the glass they wear blurred a flat
            // color and rendered indistinguishable from a solid fill, paying a
            // backdrop blur for nothing. `safeAreaInset` reserves the strip's
            // height at rest (rows still start below it, untouched) while letting
            // scrolled content travel UNDER it, which is the only thing that makes
            // the material read as glass. Pairs with each feed's `dsSoftScrollEdges()`:
            // the scroll edge dissolves content as it goes under, so rows melt into
            // the strip instead of colliding with it.
            // The fixed navigation strip — always in reach, never scrolls
            // away with content (the whole point of dropping the tab bar).
            // The avatar leads it now too (2026-07-20) — the system nav
            // bar it used to sit in alone is hidden below, so this strip
            // owns the top of the screen outright; the extra top padding
            // (was s2) is that vacated space becoming air, not bigger
            // chips (the 56pt Stories size is a 2026-07-10 ruling, not
            // being revisited here).
            //
            // On a regular-width surface the strip folds away here (see
            // `topInset`'s `showsRail` gate) and returns as the rail — same
            // view, same inset mechanism, one axis apart. The rail's own
            // inset is applied to the STACK rather than in here, because the
            // two differ on exactly one thing: this strip is allowed to
            // vanish into a pushed room and the rail is not.
            // **A KEYBOARD COVERS THE DOCK, SO THE BAND RESERVES NOTHING WHILE
            // ONE IS UP** (prd §865 amendment, 2026-09-21 — measured).
            //
            // The band's half of §865 is a HEIGHT, not the opt-out that half
            // shipped with, and the conditional belongs HERE rather than
            // inside `bandInset` because this line is what reserves the space.
            // `.safeAreaInset(edge: .bottom)` both reserves its content's
            // height on the content above and positions it, so
            // `ignoresSafeArea` in the content could never move it — the mount
            // is already compressed — and on the mount it strips the scroll
            // view's keyboard inset too, dropping the focused field's baseline
            // under the keyboard. Both measured on the simulator; see
            // `ShellChrome.keyboardUp`, which also carries the height floor
            // that keeps an iPad shortcut bar from counting as a keyboard.
            //
            // Nothing drawn and nothing reserved reads exactly as "the
            // keyboard covers it", and leaves the field sitting directly on
            // the keyboard rather than a dock's height above it. The SEAT's
            // half needs none of this and stays structural
            // (`dsStaysUnderKeyboard`).
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !chrome.keyboardUp { bandInset }
            }
            // THE ONE WRITER OF `keyboardUp` (prd §865 amendment). Here rather
            // than in a leaf because the band mounted on this line is its only
            // reader, and on the notices rather than a `@FocusState` because no
            // screen has to remember a rule for it to reach every field. The
            // height floor is in `ShellChrome.keyboardFloor`; Mac posts neither
            // notice, so the rail is untouched.
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillShowNotification)) { note in
                let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
                             as? NSValue)?.cgRectValue ?? .zero
                let up = frame.height >= ShellChrome.keyboardFloor
                if chrome.keyboardUp != up { chrome.keyboardUp = up }
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillHideNotification)) { _ in
                if chrome.keyboardUp { chrome.keyboardUp = false }
            }
            // The detail pane (2026-07-25) — the iPad half of "a row tap
            // opens a thing". A trailing inset rather than an HStack sibling
            // so every modifier already hanging off the pager (the crown
            // background, the bloom overlay, the arrival watcher, the
            // navigation destinations) keeps applying to exactly what it
            // always did; the pane is simply reserved space beside it.
            .safeAreaInset(edge: .trailing, spacing: 0) {
                if showsPane {
                    detailPane
                        .frame(width: PadLayout.paneWidth(for: surfaceWidth))
                }
            }
            // The rail's column, reserved (user ruling 2026-08-12) — see
            // `dsRailColumn` for why the `.safeAreaInset` that draws the rail
            // cannot do this itself. Applied AFTER both insets so the band and
            // the pane sit inside the reserved region too: the pane keeps its
            // own width against the window's trailing edge, and `topInset`
            // stops paying for the rail by hand (see there).
            .dsRailColumn(showsRail)
            // The themed page behind the chip header too — the header sits
            // OUTSIDE the screens' own dsPageBackground, so in light mode the
            // stack's white UIKit backing showed through here and drew a hard
            // seam against the gray page below (the no-hairlines law, made of
            // background). Just the color coat, not DSPageBackground: the
            // screens already render the theme photo themselves, and a second
            // full render here would be pure waste under an opaque layer.
            .background {
                ZStack(alignment: .top) {
                    DS.themedPage
                    // THE PANE'S COLUMN IS INK TO THE WINDOW'S EDGE (prd
                    // §1407): the pane rides a trailing safe-area inset, which
                    // cannot reach above the top safe area (the title bar's
                    // band in the demo), so the lighter page showed through
                    // there as a seam across the pane. The shell's own coat
                    // paints the column, which does reach the edge.
                    if showsPane {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            DS.inkGround.frame(width: PadLayout.paneWidth(for: surfaceWidth))
                        }
                    }
                    // The table a swipe is dealt on (prd §898) — here, on
                    // the shell's own coat, so it reaches the status bar
                    // and the band, not just the pager's frame: the whole
                    // ground goes to the brand hue while a card is in the
                    // air (user: "it would need to make the entire
                    // background pink").
                    SwipeGround()
                }
                .ignoresSafeArea()
            }
            // The first-thing bloom — a new app's first landing washes its
            // hue across the header for a beat, then fades. The one moment
            // the connect promise visibly comes true (delight 2026-07-13).
            .overlay(alignment: .top) {
                if let bloomHue {
                    LinearGradient(colors: [bloomHue.opacity(0.8), .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 300)
                        .ignoresSafeArea(edges: .top)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .onAppear {
                seenIDs = Set(feedThings.map(\.id))
                #if DEBUG
                // `-chipStats "Wallet:9,Photos:2"` seeds tap-learning counts
                // headlessly, then this logs the computed order so a chip
                // promotion verifies in one launch (seed Wallet high, watch
                // it lead the sources behind All).
                ChipMemory.seedFromLaunchArgs()
                // `-categoryOrder "Life,Wallet"` seeds a rearranged strip
                // headlessly (prd §533). Same position and same reason as the
                // seed above: it must land before the freeze it is meant to
                // decide.
                CategoryOrder.seedFromLaunchArgs()
                #endif
                // The session's order, taken once (see `chipLabels`). AFTER the
                // seed above, so `-chipStats` still decides what freezes —
                // which is also why this one is `force`ed past the coalescing
                // window in `freezeChips(force:)`.
                freezeChips(force: true)
                #if DEBUG
                NSLog("[Casberi] chipLabels: %@", chipLabels.joined(separator: ", "))
                // The category fold, reported from where it is actually
                // decided (prd §351, 2026-08-11, superseding the Markets-only
                // `marketsFold|` line this replaces) rather than re-derived in
                // `ProbeHooks` — which cannot reach `BridgeStore` anyway, and a
                // probe that recomputes an answer can only ever prove its own
                // copy of the rule. One line PER CATEGORY (the `-todayProbe`
                // truncation lesson) — an unfolded category has TWO causes
                // that look identical from outside (no member present, or the
                // catalog category renamed out from under `CategoryFold.members`),
                // so both are printed rather than just the verdict.
                for category in BridgeCatalog.categories {
                    let venues = categoryVenues[category.name] ?? []
                    NSLog("categoryFold| category=%@ folded=%@ venues=%d [%@] landing=%@ members=%d",
                          category.name,
                          chipLabels.contains(category.name) ? "YES" : "NO",
                          venues.count,
                          venues.joined(separator: ", "),
                          CategoryFold.landing(category: category.name, present: venues) ?? "none",
                          CategoryFold.members(of: category.name).count)
                }
                #endif
                // A door push that raced launch — casberi://settings arriving
                // before the first frame — used to get silently dropped by
                // the old item-based `navigationDestination(item:)` (audit
                // 2026-07-13: it only fires on a nil→value EDGE, and an early
                // set could land before the modifier was registered to see
                // it). `route.path` is read directly on every body
                // evaluation instead, so a push already sitting in it at
                // mount is rendered on the first frame with no re-landing
                // dance needed.
            }
            // Watches a COUNT, not `feedThings.count` (2026-07-31 perf): an
            // `onChange(of:)` value expression is evaluated on every body
            // pass, so asking it for the filtered count meant a full corpus
            // walk per pass — half of the 74 measured at launch. A
            // search-only source (Contacts) landing moves this count without
            // moving the filtered one; the diff below simply finds nothing
            // fresh and returns, which is the same outcome as never firing.
            //
            // `corpusRevision`, not `things.count`, since 2026-08-11 — the
            // raw count was neither free nor able to change past the query's
            // own 400-row bound. See `corpusRevision`.
            .onChange(of: corpusRevision) { _, _ in
                // The GitHub rail's membership, re-read on a corpus change
                // and only while that room is the one showing (2026-09-11). A
                // watch IS a `Thing` here, unlike every other rail's in-memory
                // roster, so reading it from the rail's own body would put a
                // `FetchDescriptor` on the body path — §628's ruling, and
                // §646's crash one room over. The room gate is what keeps this
                // off the other fifty rooms' corpus changes.
                if filter.source == "GitHub" {
                    GitHubWatchStore.shared.refresh(context: modelContext)
                }
                // One walk for the whole watcher — every derivation below
                // reads this binding rather than asking `feedThings` again.
                let surfaced = feedThings
                // A source may have arrived or emptied out; the strip's live
                // set is derived from the corpus, so it moves with it.
                refreshLiveChips()
                let ids = Set(surfaced.map(\.id))
                defer { seenIDs = ids }
                // nil = the query hasn't been baselined yet (cold mount).
                guard let seen = seenIDs else { return }
                let fresh = ids.subtracting(seen)
                // 1–12 fresh records is an arrival (one capture, one bridge
                // sync burst); more is a backfill (an import, the initial
                // populate) — a bob for a bulk import would be noise.
                guard !fresh.isEmpty, fresh.count <= 12 else { return }
                // The loudest voice of the batch: its newest member.
                guard let lead = surfaced.first(where: { fresh.contains($0.id) })
                else { return }
                // First-ever = nothing OLDER from this source survives AND
                // the source has never bloomed before (persistent — pruning
                // old things must not replay the connect celebration).
                let bloomedKey = "bloom.seen.\(lead.source)"
                let hasOlder = surfaced.contains {
                    $0.source == lead.source && !fresh.contains($0.id)
                }
                let firstEver = !hasOlder
                    && !UserDefaults.standard.bool(forKey: bloomedKey)
                // Bobbed and flipped on the CHIP that's actually showing (prd
                // §351, generalizing 2026-08-10): a folded seat has no circle
                // of its own, so keying the catch on the raw source would
                // silently drop every arrival celebration for the whole
                // cluster — the bloom fires against a chip that isn't in the
                // strip and nothing moves. The hue below still reads the real
                // source.
                chrome.chipCaught(CategoryFold.chipLabel(for: lead.source, folded: chipLabels),
                                  firstEver: firstEver)
                if firstEver {
                    UserDefaults.standard.set(true, forKey: bloomedKey)
                    // A source with no honest brand color to show blooms
                    // neutral, not blue (2026-08-10) — the same "unknown
                    // gets no invented hue" ruling `TokenHue` followed.
                    let hue = DS.washHue(for: lead.source) ?? DS.neutralBadge
                    bloomGen += 1
                    let gen = bloomGen
                    withAnimation(DS.Motion.fade) { bloomHue = hue }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1400))
                        // Only the LATEST bloom clears itself — an older
                        // timer must not cut a newer bloom short.
                        guard gen == bloomGen else { return }
                        withAnimation(DS.Motion.fade) { bloomHue = nil }
                    }
                }
            }
            // The agent bar moved OFF MainSurface entirely (docs/archive/agent-brief.md
            // ruling 6): it now rides RootShell's own ZStack, above EVERY
            // screen this app can push (Apps, Settings, a bridge setup form),
            // not just this one's root — the FAB used to stop at MainSurface's
            // edge on purpose; the bar deliberately doesn't.
            // Refresh delight (2026-07-14): every pull on this one surface
            // bumps chrome.refreshPulse — the berry rain falls over the
            // content and the avatar door spins (below). Decorative only;
            // hit-testing is off inside TileRain.
            // The figure you tapped, on its way to the page it opened.
            .overlay { FigureFlightLayer() }
            .overlay { TileRain(trigger: chrome.refreshPulse,
                                 roster: chrome.refreshRoster) }
            // Library's tab is a pull (`ShellChrome.libraryPull`): the
            // foreground sweep, not a deliberate pull's cache-clearing one,
            // and the shower names what it asked.
            .onChange(of: chrome.libraryPull) { _, _ in
                BridgeRefresh.refreshAllConnected(context: modelContext, store: store)
                chrome.rain(sources: BridgeRefresh.roster(store: store))
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            // The nav bar itself is hidden now (2026-07-20) — nothing lives
            // in it anymore. The avatar (was the sole trailing toolbar item,
            // `TopDoors`) joined the catalogue door as a fixed leading chip
            // in `SourceChips` above; that strip owns the top of the screen
            // outright. First `.toolbar(.hidden, for:)` in this codebase —
            // there was nothing to hide FROM before this move.
            .toolbar(.hidden, for: .navigationBar)
            // One ordered path (see `HomeRoute.Node`) — Apps/Settings and
            // every bridge screen (Feed's Manage, an Apps tile's capsule, a
            // product page's Connect/Open) all push through this single
            // registration, so a bridge screen pushed from on top of Apps
            // genuinely nests under it and the native back chevron always
            // pops exactly one real frame.
            .navigationDestination(for: HomeRoute.Node.self) { node in
                // Every pushed room reserves the rail too, and it is the same
                // one line rather than a rule each screen has to remember: the
                // rail lives OUTSIDE this stack precisely so it survives a
                // push (see `showsRail`), which means Apps, Settings and every
                // bridge form are drawn under it exactly as the feed was.
                // They read as fine on a wide window for the same accidental
                // reason the feed did — `dsAdaptiveContentWidth` centres them
                // — and collide at the same widths.
                pushedRoom(node).dsRailColumn(showsRail)
                    // NO BACK CHEVRON AT THE TOP (prd §767, §752's rule). The
                    // dock's leading seat is the back door on every pushed
                    // screen; hiding the system button also switches off
                    // UIKit's edge swipe, which `DSSwipeBack` turns back on.
                    .navigationBarBackButtonHidden(true)
                    .background(DSSwipeBack())
                    // …AND THE SEAT IT PUTS THERE IS PAID FOR HERE. The band
                    // above reserves the dock for the ROOT only — it is a
                    // `.safeAreaInset` inside this stack, so a push covers it
                    // — and the seat is hosted outside the stack entirely, so
                    // a pushed screen used to end its last row under the
                    // seat's glass. See `DSDock.seatClearance`: reported on an
                    // account page, where the row under the back door is
                    // `Disconnect`. One line here rather than a rule every
                    // pushed screen has to remember, for the same reason
                    // `dsRailColumn` is on this line and not in sixty files.
                    .dsSeatClearance()
                    // …and its top edge for the demo's pill (prd §919): the
                    // mark floats on the shell, and a pushed screen has no
                    // lead well to absorb it, so it reserves the band.
                    .dsDemoMarkClearance()
            }
        }
        // The connect form, raised over wherever the person is (prd §218) —
        // mounted ONCE, on the stack itself, so it covers a pushed catalog or
        // product page too. Every Connect in the app routes through
        // `HomeRoute.openSetup`, so a tile, a peek preview and a product page
        // can't drift into three different presentations of one act.
        .sheet(item: $route.sheet) { root in
            // RE-INJECTED, and this is `rootPresented`'s rule reaching the one
            // presentation that never went through it (App Store review
            // 2.1(a) on the Mac build, crash reproduced 2026-08-18).
            //
            // A sheet is built in its OWN hosting controller, and the shell's
            // `.environment(...)` injections do not reach it here — so
            // `ConnectFormSheet`'s required `@Environment(BridgeStore.self)`
            // read a value that was not there and trapped at mount:
            // "No Observable object of type BridgeStore found", every time,
            // before a single frame of the form was drawn.
            //
            // It is NOT an Apple-bridge bug, which is what the report looked
            // like: `raisedByConnect` is true for every destination but the
            // wallet, so this fired for the FIRST Connect anyone tapped on any
            // setup bridge. The reviewer's happened to be the Apple Notes
            // story card.
            //
            // `RootShell.rootPresented` is the same three lines and cannot be
            // called from here (it is private to that view), so this mirrors
            // it deliberately — see its doc: "any new shell-wide environment
            // object gets added HERE, not to individual sheets", which now
            // means both places.
            //
            // Since prd §1132 this is the ONE sheet: everything that used to
            // push on the phone rises here, and the route is re-injected too,
            // because every page in it moves the route.
            raisedSheet(root)
                .environment(store)
                .environment(chrome)
                .environment(route)
                .environment(filter)
                .environment(detail)
                .environment(\.locale, LanguageStore.shared.locale)
                .padSheet()
        }
        // The rail (2026-08-10) — see `body` and `railInset`. On the STACK,
        // deliberately, not inside its content closure like the `.top` strip
        // above: the strip is allowed to vanish into a pushed room and the
        // rail is not, and that one line of placement is the whole difference
        // between them.
        .safeAreaInset(edge: .leading, spacing: 0) { railInset }
        .tint(DS.pickInk)
    }
}

/// The room following the finger (2026-09-05) — see `MainSurface.surface`.
/// A view of its own so the ONLY body that re-evaluates on a touch move is
/// this one; `MainSurface`'s body is the most expensive in the app and must
/// not depend on a value written sixty times a second.
/// The pager's clip (prd §677): the page's own rounded card while a drag lifts
/// it, and at rest a rectangle that reaches well below the page's bounds, so
/// the rows a List draws beneath the bottom band are not sliced off at the
/// band's top edge. 600pt covers the tallest band (rail + folder + dock) with
/// room to spare; the window's edge clips whatever is left.
private struct PageClip: Shape {
    var lift: CGFloat
    func path(in rect: CGRect) -> Path {
        if lift <= 0 {
            return Path(CGRect(x: rect.minX, y: rect.minY,
                               width: rect.width, height: rect.height + 600))
        }
        return Path(roundedRect: rect, cornerRadius: DS.Radius.glass * lift, style: .continuous)
    }
}

private struct PagerDrag<Content: View>: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let content: Content

    var body: some View {
        let x = chrome.pageDragX
        // **TRAVEL FOLLOWS THE FINGER; CARDNESS FOLLOWS THE TURN** (user,
        // 2026-09-08: "the rooms don't seem to be moving like a card when you
        // swipe" — prd §648).
        //
        // Every one of the five card signals below used to be scaled by
        // `abs(x) / pagerFrame.width` — the fraction of the SCREEN the finger
        // had crossed. **The gesture never crosses much of it.** A turn
        // commits at 60pt of travel (`PageSwipeCatcher.Marker`'s own
        // threshold, or a flick at 140 predicted), which on a 393pt screen is
        // a share of 0.153 — so at the moment the page turned, the corner
        // radius was 4.3pt, the lit edge was white at 0.034, the scale was
        // 0.992, the tilt was 0.61° and the shadow was black at 0.076 on a
        // black page. Four of those five are below anything an eye resolves.
        // The card vocabulary was all there and keyed to a distance nobody
        // ever drags to, because the page turns first.
        //
        // `pageDragProgress` is the value that already means "how far toward
        // turning": `-t / dragPitch`, reaching 1 at 66pt, i.e. within a few
        // points of the commit threshold. **`PagerCover` has been reading it
        // all along** — its own scale and corner run on `p`, so the two halves
        // of one carousel were on two different ramps, one completing in 66pt
        // and the other in 393. They share one now, which is the actual
        // finding: not that the card was too subtle, but that it and the card
        // behind it disagreed about when a turn is a turn.
        //
        // **At the END of the strip there is no card, and now it does not
        // pretend there is one.** `pageDragProgress` is 0 when no neighbour
        // exists (see `dragMove`), so the rubber-band pull — which already
        // moves at a third of the finger, and under which `PagerCover` draws
        // nothing — stays flat. Lifting a card off a stack that is not there
        // was the honest-motion version of a dead control.
        //
        // Reduce Motion still slides flat, as before.
        // ONE STRIP (prd §1207 item 3, retires §648's card): the page slides
        // flat with the finger — no lift, no tilt, no shadow — and the next
        // one comes in from the edge. The card said "a separate thing",
        // right when the app was its feeds.
        let lift: CGFloat = 0
        // The direction of travel, for the tilt. Taken from the offset rather
        // than from the progress so a rubber-band pull and a real turn agree
        // about which way the card is leaning.
        let heading: Double = x < 0 ? -1 : 1
        content
            // **THE CARD IS OPAQUE, AND THAT IS THE FIX FOR THE DOUBLE TEXT**
            // (user, 2026-09-06: "still getting the double text… on swipe left
            // mostly", with a screenshot of one room's rows drawn twice a few
            // points apart).
            //
            // A room paints NO ground of its own — §159 moved the page coat up
            // to the shell, so a `FeedScreen` is transparent rows and nothing
            // else. `PagerCover` sat between that shell ground and this card
            // holding a PICTURE of the room being turned to, so its rows were
            // showing straight through the live room's own: the same list
            // twice, offset by whatever the two scroll positions differed by.
            // The picture is gone (prd §898) and the ground beneath is the
            // brand hue while this card is in the air, which is the same
            // reason twice over: an opaque card is the only kind that does
            // not tint.
            // The 2026-09-06 capture guard (`captureCurrentLook`) fixed a
            // different cause of the same symptom — pictures filed under the
            // wrong room — and could not touch this one, which is why it was
            // still reported after that fix.
            //
            // The ground goes HERE rather than on the screen (which the design
            // law forbids re-coating, and which would also coat the chip band
            // it sits under) and rather than blanking the cover on commit: a
            // card in a carousel is an opaque thing at every moment of its
            // trip, so nothing behind it can ever read through it — during the
            // drag, during the fly-out, and in the frames the arriving room is
            // still filling in. Flat `themedPage`, not `DSPageBackground`: a
            // chosen background photo is rendered by the screen itself, one
            // layer up, and a second full render under an opaque layer is the
            // waste the shell's own coat comment calls out.
            .background { DS.themedPage.ignoresSafeArea() }
            // THE CARD (2026-09-06): the dragged room becomes a card as it
            // lifts — corners round, a lit edge appears (a shadow alone is
            // invisible on a black page), it tilts about its bottom edge in
            // the direction of travel, shrinks a hair and casts a shadow.
            // Under Reduce Motion it slides flat, as before.
            // **THE PAGE IS NOT CLIPPED AT REST (prd §677, user: "why is there a
            // black bar. the shapes and glass bar doesn't go over the screen?").**
            // A `clipShape` with a radius of 0 still clips to the view's BOUNDS,
            // and this page's bounds stop at the bottom band's inset — so every
            // row the List drew beneath the dock, the folder and the rails was
            // sliced off at the band's top edge, and the glass floated over
            // the page colour with nothing to refract. That was the black bar,
            // and it was there in every room, one clip for the whole app.
            // `PageClip` covers the safe area below the page at rest and is the
            // rounded card only while a drag lifts it (`lift > 0`), so §648's
            // cardness is untouched. A Shape rather than an `if`, so the page's
            // identity never changes when a drag begins.
            .clipShape(PageClip(lift: lift))
            // The edge is LIT FROM ABOVE (prd §898e): bright at the top,
            // fading down the sides. On the crown's charcoal a black shadow
            // can only darken the ground a few levels, and darkest right
            // against the black card, so the outline is the edge's job, not
            // the shadow's. Still one stroke — the same cost as the even rim.
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.glass * lift, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [.init(color: .white.opacity(0.40 * lift), location: 0),
                                    .init(color: .white.opacity(0.15 * lift), location: 0.3),
                                    .init(color: .white.opacity(0.06 * lift), location: 1)],
                            startPoint: .top, endPoint: .bottom),
                        lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .scaleEffect(1 - 0.05 * lift)
            // THE TILT IS BACK, SMALLER (user, 2026-09-06: "it no longer
            // feels like you are swiping a card in a carousel ... not like a
            // Tinder card"). It was removed the same day on "the pin in the
            // carousel doesn't need to flip", which I read as the rotation —
            // and the rotation turns out to be the whole of what made this
            // read as a card being dealt rather than a page sliding. 4°, not
            // the original 7: enough to say "card", short of the flourish
            // that was called a flip.
            // The DEGREES are unchanged — 4°, the number ruled in §632's
            // amendment ("enough to say card, short of the flourish that was
            // called a flip"). What changes is that a swipe now reaches it:
            // it was chosen against a full-width drag and delivered 0.61° at
            // the distance a turn actually takes. **UNSEEN on a device** — 4°
            // at commit is the amount that ruling asked for, but nobody has
            // watched it arrive there.
            .rotationEffect(.degrees(heading * 4 * lift), anchor: .bottom)
            // The shadow is WIDER since §898b and stays at 40/24: on the
            // charcoal and black tables (§898e) the lit edge carries the
            // cardness and the shadow the depth; a deeper one was boarded
            // and read as black on black at the edge. One shadow, not two —
            // a second full-screen shadow re-rasterised on every touch move
            // is §651's cost.
            .shadow(color: .black.opacity(0.5 * lift), radius: 40, y: 24)
            .offset(x: x)
    }
}

// `CardFly` — the removal transition that flew the outgoing card — is GONE
// (PERF 2026-09-08). The flight is the drag state animating to its end
// (`step`), which `PagerDrag` already draws: the same tilt, the same shrink,
// no fade (a card being dealt off a stack does not turn to glass), and it
// runs before the room swaps rather than beside the build.

/// The next room's NAME, on the table under the card being dragged (prd
/// §898, 2026-09-23 — from 2026-09-06 to here this was a CARD: the room's
/// last look under a wash, with the mark on top). Its mark and word at the
/// entering edge, growing from 0.94 to 1 as the drag commits, so the
/// destination is seen before the finger lets go, and riding with the finger
/// so it is legible from the first move (centred, it sat in the off-screen
/// middle of a card for half of every drag — 2026-09-06). It draws NO ground:
/// the ground under a swipe is `SwipeGround`, the shell's coat in the brand
/// hue, and a cover that painted a page or a picture over it would hide the
/// one thing §898 put there. The picture went with the ruling — a pink table
/// cannot also be a preview — and its capture (`RoomSnapshots`,
/// `captureRestingLook`) went with the picture, §723's rule. The mark stays
/// through the flight and leaves under the landed room, which is opaque
/// (`PagerDrag`), so nothing double-exposes. Reads only the drag's own
/// values, in a body of its own.
///
/// The word is `DS.swipeTableInk` on the table (white on both tables,
/// §898e) and the page's own primary where the table stands down (a vivid
/// page or a photo, `DS.swipeTable == nil`).
/// The page beside you, real, beneath the one you drag (prd §1208l): off
/// its edge at rest, travelling with the finger toward its own place, and at
/// rest in place when the turn commits, where the landing page replaces it.
private struct PagerNeighbour<Content: View>: View {
    let label: String
    let fromRight: Bool
    @ViewBuilder let content: Content
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        let width = max(chrome.pagerFrame.width, 1)
        let side: CGFloat = fromRight ? 1 : -1
        let moving = chrome.pageDragTarget == label
        content
            .background { DS.themedPage.ignoresSafeArea() }
            .offset(x: moving ? chrome.pageDragX + side * width : side * width)
            .opacity(moving ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PagerCover: View {
    /// The neighbour mounted under the pager, which draws itself.
    var except: String? = nil
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // A swipe back to Home inside the Wallet's own pages names Home as
        // the swipe from Apps does: its mark over its word (prd §1834).
        let raw = chrome.pageDragTarget
        let target = raw == ShellChrome.backTarget && chrome.pageBackWord == PlaceTab.wallet.label
            ? CategoryFold.walletRoom : raw
        if let label = target, label != except {
            let p = min(1, abs(chrome.pageDragProgress))
            let width = max(chrome.pagerFrame.width, 1)
            // The name comes from the side the finger is pulling from: a
            // leftward pull (progress > 0) brings it in from the right.
            let side: CGFloat = chrome.pageDragProgress >= 0 ? 1 : -1
            let venues = chrome.categoryVenues[label] ?? []
            let landing = CategoryFold.isCategory(label)
                ? (CategoryFold.landing(category: label, present: venues) ?? label)
                : label
            // The page's own ground and ink (§1207 item 3 retires §898's
            // brand ground): the next page arriving, not a card dealt.
            let ink = DS.textPrimary
            let edge: Alignment = side >= 0 ? .leading : .trailing
            VStack(alignment: side >= 0 ? .leading : .trailing,
                   spacing: DS.Space.s3) {
                if label == ShellChrome.backTarget {
                    // The page this one goes back to, by its word (§1814).
                    Text(verbatim: chrome.pageBackWord ?? "")
                        .dsText(.heading40).foregroundStyle(DS.headInk)
                } else if HomeScope.contains(label) {
                    // You's places by their own words: the Feed (prd §1203,
                    // the source is "All") and, since a room opened on top
                    // goes back to the pole it came from, Notes (Markets is
                    // the Wallet's tile since prd §1337). Library is a tab too
                    // (prd §1327): named, never "Feed".
                    Text(Pinboard.isPinnedRoom(label) ? String(localized: "Notes")
                         : HomeScope.Place(source: label) == .settings ? String(localized: "Apps")
                         : HomeScope.Place(source: label) == .move ? String(localized: "Move")
                         : PhoneHome.isOn ? PlaceTab.wallet.label : PlaceTab.feed.label)
                        .dsText(.heading40).foregroundStyle(DS.headInk)
                } else {
                    // Bare, as the dock draws it — no rim, no disc (user:
                    // a white one "looks accidental", a black one too, and
                    // the word beneath already frames it).
                    if RoomAccounts.mergedRooms.contains(landing) {
                        // A merged room is its category (prd §1057): no
                        // app's mark stands for it, so its glyph does, the
                        // one the rooms tray draws.
                        Image(systemName: CategoryFold.glyph(for: landing))
                            .dsGlyph(.hero, weight: .medium)
                            .foregroundStyle(ink)
                            .frame(width: DS.Mark.hero, height: DS.Mark.hero)
                    } else {
                        BridgeIcon(name: landing, size: DS.Mark.hero, circular: true)
                    }
                    // The Wallet's place is Home (prd §1807).
                    Text(label == CategoryFold.walletRoom ? PlaceTab.wallet.label : label)
                        .dsText(.heading40)
                        .foregroundStyle(DS.headInk)
                }
            }
            .padding(.horizontal, DS.Space.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge)
            .scaleEffect(reduceMotion ? 1 : 0.94 + 0.06 * p)
            // It moves with the card it is under (2026-09-06): in from its
            // edge as the current card leaves, and on commit the rest of the
            // way to rest while the real room lands over it. Under Reduce
            // Motion it stays put and only fades.
            .offset(x: reduceMotion || chrome.pageDragCommitted
                       ? 0 : chrome.pageDragX + side * width)
            .transition(.opacity)
        }
    }
}

/// The table under the swipe (prd §898, §898c): the shell's ground while a
/// card is in the air, gone at rest — flat (the crown's `#1a1a1a` under the
/// dark card, §898e; black under the light one, `DS.swipeTable`). Rides
/// `pageDragProgress` — the ramp the card's own cardness rides (§648), so
/// the table is fully lit at the turn, holds through the flight (`deal`
/// animates the progress to ±1) and fades back over the landing spring
/// (`land` brings it home inside `DS.Motion.standard`), never a cut. A
/// rubber-band pull at the strip's end has no neighbour and a progress of
/// 0, so no table lights for a card that is not there (§648's honest-motion
/// rule). A leaf with a body of its own, because the progress is written on
/// every touch move. Draws nothing on a vivid page or a photo.
///
/// Flat on purpose: §898b's frosted sheet (`BrandSheet`, one rendered
/// picture per window size) is deleted with the pink it was lit for. A
/// charcoal or black table is a surface already; the card's shadow and lit
/// edge do the rest (§723: a feature off the surface is off the model).
private struct SwipeGround: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        if chrome.pageDragTarget != nil {
            DS.themedPage.opacity(min(1, abs(chrome.pageDragProgress) * 4))
        }
    }
}

/// `MainSurface.fallbackChips`'s memo — a class, never `@State` data, so a
/// write from a body pass schedules nothing (PERF 2026-09-08).
extension MainSurface {
    /// Resolves once the room mounted after `mountsBefore`, or after the
    /// flight's length plus the old folder margin — whichever comes first.
    @MainActor
    static func roomMounted(after mountsBefore: Int, chrome: ShellChrome) async throws {
        var waited = 0
        while chrome.roomMounts == mountsBefore, waited < flightMs + 80 {
            try await Task.sleep(for: .milliseconds(16))
            waited += 16
        }
        // One more frame so the mount's own paint is on screen before the
        // folder's spring shares a frame with anything.
        try await Task.sleep(for: .milliseconds(16))
    }
}

final class ChipFallbackBox {
    var value: (labels: [String], venues: [String: [String]], sources: [String])?
}
