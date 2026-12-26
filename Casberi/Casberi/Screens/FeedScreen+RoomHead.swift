import SwiftUI
import SwiftData

// The room's head: the memoised heads, the kind tiles, the per-source heads, split out of
// FeedScreen.swift. Nothing here changed but the file it lives
// in and, where another file reads a member, its access level.
extension FeedScreen {
    /// The two `@Query`-staleness safety nets' id (PERF 2026-09-01).
    ///
    /// Those nets compare a real SQL `COUNT` against `things.count` and fetch on
    /// a mismatch. `rowBudget` is the swipe's transient bound, so while it is
    /// set the mismatch is GUARANTEED and manufactured by us — 150 rows against
    /// a room of thousands — and the recovery fetch they then run is the largest
    /// single main-actor cost in this file, landing inside the frames the slide
    /// animation needs. That is the "lag swiping between screens" report.
    ///
    /// **The guard alone would be a correctness bug, and this key is why it is
    /// not.** `scenePhase` does not move when the budget lifts, so a net that
    /// declined mid-swipe would never re-run for the life of the mount — and a
    /// room entered by swiping is most rooms. The net would not be deferred but
    /// DISABLED, on exactly the device it exists to save (FB14619787). So the budget is in the id, and
    /// the check follows a few hundred ms later on its own.
    ///
    /// **EMPTINESS IS IN THE KEY.** The
    /// two terms above move on a scene change and on a swipe, and a room that
    /// is populated when it mounts and goes empty LATER moves neither — so the
    /// net that exists to catch exactly that never looked again for the life of
    /// the mount. That is the reported sequence: a Wallet room drawing rows,
    /// one tap, and an empty room that stays empty until you leave it.
    ///
    /// A room that is HONESTLY empty re-runs one bounded fetch and returns
    /// without writing anything — the net's own `guard !scoped.isEmpty` is what
    /// makes that free — and the value flips at most twice in a room's life.
    ///
    /// **IT NO LONGER COSTS NOTHING TO ASK, AND THAT PREMISE WAS THIS KEY'S
    /// (build 537's watchdog, 2026-09-08).** This paragraph used to read "it
    /// costs nothing: `roomBody` already reads `things` on this pass
    /// (`Corpus.hasSurfaced`), so the query is materialised either way". That
    /// was true when it was written and is false now: `roomBody` binds the
    /// room's array ONCE and answers its own emptiness test from it, so on
    /// every pass where the room has rows nothing else reads `things` at all.
    /// A shared read is only free while somebody else is paying for it; the
    /// guard in the body below is what replaces the subsidy.
    /// **THE EMPTINESS TERM SHORT-CIRCUITS ON WHAT IS ALREADY DRAWN (PERF
    /// 2026-09-04).** This key is evaluated on EVERY body pass — that
    /// is what a `.task(id:)` key is — and `things.isEmpty` is the `@Query`
    /// getter, so asking it materialised the room every time, twice per pass
    /// (both nets share this key). It was added on 2026-09-03 with the
    /// emptiness fix and is the newest per-body-pass materialisation on this
    /// screen.
    ///
    /// ONE-DIRECTIONAL, exactly like `roomBody`'s own `roomHasContent` test and
    /// for the same reason: a NON-EMPTY snapshot proves the room has rows, so
    /// the answer is `|rows` with no read at all; an empty or absent snapshot
    /// still asks the query, because a snapshot narrowed by a tag or a scope
    /// can be empty over a room that is not. Same answer in every case; the
    /// expensive read just stops happening whenever there is anything on
    /// screen, which is the case a person is in while they scroll.
    var safetyNetKey: String {
        let base = "\(scenePhase)" + (rowBudget == nil ? "|full" : "|bounded")
        // **A KEY FOR TWO TASKS THAT CANNOT RUN MUST NOT MATERIALISE THE ROOM
        // (crash report 2026-09-08, build 537).** This is `corpusRevision`'s own
        // ruling — "the room guard lives HERE rather than at the `.task(id:)`
        // below, so a per-source room doesn't even run the COUNT" — owed to this
        // key too, and it is the more expensive of the two: `things.isEmpty` is
        // the `@Query` getter, TWO tasks share this key so SwiftUI evaluates it
        // twice, and every page the pager has ever built keeps evaluating it
        // (`everBuilt` latches) on every graph update.
        //
        // `served` is exactly the conjunction of the guards the two task bodies
        // already apply — the All net wants `source == "All" && filter.tag ==
        // "All"`, the per-source net wants a non-All, non-pinned room, and both
        // want `scenePhase == .active` and `rowBudget == nil`. When it is false
        // both bodies return before touching anything, so the key's value is
        // free; `|idle` differs from both `|rows` and `|empty`, so crossing the
        // boundary in either direction still changes the key and still restarts
        // the nets. Behaviour is unchanged; the read is not paid.
        //
        // It also takes the read off the BACKGROUNDING path, which is where the
        // other half of this pair of reports died: leaving the app moves
        // `scenePhase`, the body re-evaluates, and until now that pass
        // materialised the room twice for two tasks that were both about to
        // return — main-thread work inside the exact scene update the
        // scene-update watchdog is timing (the watchdog-timing family).
        let served = scenePhase == .active && rowBudget == nil
            && (source == "All" ? filter.tag == "All" : !Pinboard.isPinnedRoom(source))
        guard served else { return base + "|idle" }
        let drawn = (debouncedAllSnapshot.map { !$0.isEmpty } ?? false)
            || (sourceRoomFallbackSnapshot.map { !$0.isEmpty } ?? false)
        return base + (drawn || !things.isEmpty ? "|rows" : "|empty")
    }

    /// Everything the room draws ABOVE its rows — the source chrome, the
    /// per-source heroes and heads, the ledes.
    ///
    /// Extracted for `populatedRoom`'s reason (see below), and it took three
    /// passes to find the real boundary: pulling out the day sections did not
    /// help, pulling out the whole content chain did not help, because the
    /// cost was never in one branch — `listBody`'s List is ONE expression and
    /// the solver closes it whole. Splitting it at its two natural halves,
    /// head and body, is what brought it back under budget.
    @ViewBuilder
    var roomHead: some View {
        Group {
            // The source chips moved to the shell's fixed header
            // (MainSurface / SourceChips) — the app is one surface now.
            // The kind-clear "× Links" chip that used to sit here is GONE
            // (user, 2026-08-01: "i do not want to see the x chips those
            // are supposed to be internal only"). A kind filter still
            // exists — the agent sets it when an ask names a kind ("show
            // my links") — it just never asks the person to manage it: the
            // day-section header already names it (`filterLabel`), and any
            // source chip tap clears it, INCLUDING a re-tap of the source
            // already showing, which is the one-gesture way out that the
            // chip used to be (see `MainSurface.go(to:)`).
            // The source header CAPSULE is gone (user ruling 2026-08-11,
            // retired) — managing a source happens in the app catalogue.
            // What survives is COMPOSE, and only because it is a different
            // verb: "New event" / "New task" leaves for another app, which
            // the catalogue is not a door to. See `sourceComposeRow`.
            if let bridge = activeSourceBridge,
               let action = SourceActions.action(forSource: bridge.name),
               case .openURL = action.run {
                sourceComposeRow(action)
            }
            // GitHub's source feed leads with its contribution graph (moved
            // **THE GITHUB ROOM DRAWS NO HEAD AT ALL** (user ruling,
            // 2026-09-11: *"the room needs to be one equal list. it can't be a
            // row of words at top different than below. only a chart could be
            // at the top, otherwise whole room needs to be rows"*, then *"it is
            // just a row no sections… just a feed and those are tags"*).
            //
            // Two things went, and for one reason between them. The "what
            // is waiting on you" card drew RANKED ENTRIES — a face, a title, a
            // sub-line — which is a SECOND ROW ANATOMY stacked on top of the
            // room's own rows, against the 2026-07-06 band ruling that every
            // kind wears one. And the contributions heatmap is a chart, which
            // the ruling does allow at the top, but it answers "how much did I
            // write this year" and the room is opened to see what moved; it
            // draws on the account page now, where facts about the account sit.
            //
            // What the head was saying is carried by the ROWS instead: the ask
            // is already the first words of a notification's title, and the
            // TYPE of every row is now the tag under its timestamp
            // (`GitHubRowTag`), which is what made the head's ranking legible
            // as a list in the first place.
        }
        .feedRowBackground()
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())

        // A live-room source paints its book above, so the corpus being
        // empty is NOT an empty room — "Let's fill this feed" over a
        // full market book would be nonsense.
        // `hasSurfaced` short-circuits — no full `Corpus.surfaced` alloc
        // just to test emptiness (PERF 2026-07-29), and it was allocated
        // twice here per body eval.
        // A NON-EMPTY debounced snapshot already proves the room has
        // content, so the query is never touched in the case that matters
        // (PERF 2026-08-11): `things` materialises its whole bounded fetch
        // in the getter, and this line ran on every body evaluation.
        //
        // Deliberately one-directional — a non-empty snapshot short-
        // circuits, an empty or absent one still asks `hasSurfaced`. The
        // snapshot is narrowed by the tag and wallet/person scopes and
        // `things` is not, so treating an EMPTY snapshot as an empty room
        // would put "Let's fill this feed" over a room that is merely
        // filtered. Same answer as before, in every case; the expensive
        // read just stops happening whenever there is anything to draw.
    }
}
