import SwiftUI
import SwiftData

/// The composer — the hero (principle 4). Full width above the tab bar, glass.
///
/// RULING (2026-07-04): typed text is never saved — typing is TALKING to the
/// assistant, and every send streams an answer. Things enter Casberi through
/// the capture paths: the Paste chip, the mic, the share sheet, screenshots,
/// drop, and bridges. Saving is an OUTCOME those paths report (toast), never
/// a verb the person chooses. The one button is send (↑).
struct Composer: View {
    @Binding var isOpen: Bool
    @Binding var draft: String
    /// Hosted inside a tab (the Actions screen) rather than floating — sheds the
    /// bubble's card surface and morph so the field, chips, and tools read as
    /// native page content, not a stranded card.
    var embedded: Bool = false
    // `onHeight` was HERE and is deleted (prd §669). It reported the content's
    // natural height so a hosting sheet could hug it, defaulted to a no-op,
    // and NO CALL SITE EVER PASSED IT — including the one embedded host there
    // is. §581 then made this surface FILL rather than hug, so the reading had
    // nothing left to be for either. What it still cost was a
    // `.onGeometryChange` firing on every layout of the agent surface to hand
    // a number to nobody.
    /// Answers a query, returning the final AnswerStream document (engine
    /// grammar). While a synthesis answer streams, it calls `onProseDoc` with
    /// each growing doc so prose renders live; lookups and the non-AI fallback
    /// never call it and just return the doc to reveal at once.
    ///
    /// `onPartialDoc` is a SECOND channel, and the split is not tidiness
    /// (2026-08-12). Both paint a document snapshot, but `onProseDoc` also
    /// means "a model wrote this": it marks the answer a real synthesis, which
    /// is what offers the Keep-this-text button. The Today brief paints its
    /// corpus half early too, and it is deterministic and keeps as a standing
    /// ASK (`keepableAskKind`), so routing it through the prose channel would
    /// put a second Keep on screen that keeps a different thing.
    var answer: (_ query: String,
                 _ onProseDoc: @escaping ([String]) -> Void,
                 _ onPartialDoc: @escaping ([String]) -> Void) async -> [String] = { _, _, _ in [] }
    /// The connected sources ("Gmail", "Steam") — navigation asks match them.
    var knownSources: () -> [String] = { [] }
    /// The source the person is looking at right now (a Feed filtered to one
    /// app), or nil — lets the ask chips lead with that source's recap so the
    /// composer meets you where you are.
    var contextSource: () -> String? = { nil }
    /// A typed ask that names a place ("show my work stuff") — the shell
    /// closes the composer and goes there.
    var onNavigate: (NavigateIntent) -> Void = { _ in }
    /// Keep a synthesis answer — lands it as a note in the feed so the recap
    /// isn't ephemeral. The composer hands over the answer's plain text.
    /// Labelled "Save as a note" on the button (docs/archive/agent-brief.md, the
    /// 2026-07-19 rename): "Keep" itself is reserved for minting a standing
    /// kept-ask chip — a different verb now, see `onKeep` below.
    var onKeepAnswer: (String) -> Void = { _ in }
    /// The shell's glass namespace — pill and bubble share one glass identity,
    /// so open/close is a morph of the same substance, not a swap.
    var glassNamespace: Namespace.ID? = nil
    /// Resolves a thing id to a real `Thing` for the agent's own drill-down
    /// (docs/archive/agent-brief.md ruling 8 — the Stack session model: tapping
    /// content inside an answer PUSHES a thing-view rather than presenting a
    /// sheet). nil ids, or ids that no longer resolve, render nothing.
    var resolveThing: (String) -> Thing? = { _ in nil }
    /// Lowers the agent (docs/archive/agent-brief.md ruling 9: staying is the
    /// default; a bare tap never ejects you — this is the ONE thing "Open in
    /// app" from inside a pushed thing-view is allowed to do to the agent
    /// itself). Called at the end of every `close()`, so both new exits (✕,
    /// ⌄) and every pre-existing close path lower the agent uniformly.
    var onLowerAgent: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme

    /// The date NSDataDetector found in the draft (nil when none) — feeds the
    /// Send-to band's receipt line and Calendar's calshow timestamp.
    @State private var detectedDate: Date?
    @FocusState private var fieldFocused: Bool
    @State private var answerStream = GenStream()
    /// The agent's own navigation trail (ruling 8 — the Stack session model).
    /// A thing id pushed here opens a real generative thing-view; the ✕/⌄
    /// exits and the top-trailing ✕ button only show at `path.isEmpty` (the
    /// agent's own root) — a pushed screen's system back chevron pops it.
    @State private var path = NavigationPath()
    /// The composer is a CONVERSATION now (2026-07-12): each answered ask
    /// becomes a turn that stays in view, so you can keep asking follow-ups
    /// without re-opening — the Q&A stacks until you close.
    private struct ConvoTurn: Identifiable {
        let id = UUID()
        let question: String
        let els: GenEls
        /// Apple's model on Private Cloud Compute wrote it (prd §833), not the
        /// one on this iPhone — carried like the rest, so the badge on a turn
        /// you scroll back to still says where the question went.
        var cloud = false
        /// This turn is a failure notice, not an answer — so it wears NO
        /// provenance badge.
        var failed = false
        /// A FIND, not an answer (2026-07-25) — `Retriever.rank` ran and the
        /// matches are painted as they are. No model saw the question, so the
        /// badge says "Matched" rather than "Answered": the difference between
        /// a ranked list of your own things and a sentence something wrote is
        /// exactly the kind of thing the honesty rule exists to keep visible.
        var found = false
        /// When this answer landed. The roll's dividers are dated, so a turn
        /// that does not know its own moment cannot be placed on one.
        var landedAt = Date()
    }
    @State private var turns: [ConvoTurn] = []
    /// Which settled answer the paper is showing — nil is the newest, which is
    /// where every new answer puts it back. §581's roll is retired: one turn
    /// on the paper, and this is the only way to another (prd §581a item 6).
    @State private var browsing: Int?
    /// The question currently being answered — shown above the live answer
    /// until it settles into a turn.
    @State private var currentQuestion = ""
    /// One-shot: the current answer has been kept, so its Keep affordance
    /// retires (no dead re-tap, no duplicate note). Resets on the next ask.
    @State private var keptCurrent = false
    /// True once the current answer STREAMED as prose — only a real synthesis
    /// is keepable, never a lookup or a "nothing matches" fallback (both of
    /// which are also Insights). Resets on the next ask.
    @State private var currentStreamed = false
    /// True while an answer is actually being produced (model running) — the
    /// after-answer verb (Keep) waits for the settle.
    @State private var inFlight = false
    /// Whether the CURRENT answer came from Private Cloud Compute (prd §833).
    /// Read off `AskModel` once the answer settles — what answered, never what
    /// the seat asked for.
    @State private var cloudCurrent = false
    /// The current "answer" is really a failure notice — no provenance badge
    /// belongs on it (2026-07-21). Reset at the start of every ask.
    @State private var answerFailed = false
    /// The current result came from Find, not from an answer (2026-07-25) —
    /// `Retriever.rank` alone, no model. Drives the badge's wording and is
    /// carried onto the settled turn, so scrolling back never relabels a
    /// deterministic match as something that was written for you.
    @State private var foundCurrent = false
    /// The exact doc the last Find painted — kept only so `-findProbe` can log
    /// it verbatim. Never read by the UI.
    @State private var lastFindDoc: [String] = []
    /// Monotonic ask generation — every new ask (and close) bumps it, and an
    /// answer Task that finishes after a newer ask started must not paint
    /// over the live answer (review 2026-07-13: a slow first answer was
    /// clobbering the follow-up that overtook it).
    @State private var askGeneration = 0
    /// The keepable text of a synthesis answer — a synthesis is one Insight
    /// carrying the prose (RootShell's proseDoc). Only that shape is worth
    /// keeping: a lookup answer IS the things, which already live in the feed;
    /// a short status line or "Thinking…" isn't a recap. nil otherwise.
    private func keepableText(_ els: GenEls) -> String? {
        guard let insight = els.values.first(where: { $0.comp == "Insight" }) else { return nil }
        let text = insight.str(0)
        return text.count >= 40 ? text : nil
    }

    /// True when the settled doc is RootShell's honest "nothing matches"
    /// fallback (`retrievalDoc`'s empty branch) — both its lines start
    /// "Nothing " (genSafe strips quotes/newlines, never the leading word).
    /// Gates the settle haptic and the away-haul rain (delight, 2026-07-21):
    /// a real find earns the tick, a miss earns nothing.
    private func docHasFallback(_ lines: [String]) -> Bool {
        lines.contains { $0.contains("Insight(\"Nothing ") }
    }

    @State private var proseStreaming = false
    @State private var answering = false
    /// A door raised the composer WITH its question already in hand — the FAB
    /// (which seeds the brief), the whisper capsule, the quick action, the
    /// `casberi://brief` and `casberi://ask` links. See `handingOff`, which
    /// this is the second half of; set the moment the request is consumed and
    /// cleared once the answer owns the screen.
    @State private var pendingHandoff = false

    /// The rising frame really painted for THIS handoff (PERF 2026-08-21), so
    /// the live turn that replaces it must not also play the question lift.
    ///
    /// That lift is the felt hand-off from FIELD to answer — right for a typed
    /// ask, wrong here, because the header is already standing in the exact
    /// place it would slide up to. Animating it anyway is the pop this whole
    /// pass removes, one layer in. Written from `consumeAskRequest` rather than
    /// derived in the body: state written from the body path is the loop the
    /// 2026-08-11 source-rail fix was made of.
    @State private var risingFramePainted = false

    /// When this open began — the zero of every `risePhase|` line.
    @State private var riseT0: Date?
    @State private var voice = VoiceCapture()
    /// DEBUG: guards the one-shot auto-send used to screenshot the in-app
    /// answer render without a physical keyboard.
    @State private var didAutoSend = false

    // MARK: - Find's live read (2026-08-13)

    /// The filters `Retriever.find` would apply to the draft as it stands, and
    /// how many things would match. Recomputed on a debounce, and BOTH are
    /// honestly absent rather than stale: a superseded pass writes nothing.
    @State private var liveScopes: [Retriever.Scope] = []
    @State private var liveCount: Int?
    /// Filters the person has waved off. Survives editing the draft (so a
    /// dropped scope stays dropped while you refine the words) and is cleared
    /// when the field is.
    ///
    /// The whole `Scope` is kept, not just the `Kind` the engine needs, so the
    /// chip can be offered BACK. A control that can only ever be turned off is
    /// a trap: dropping the wrong one would otherwise mean retyping the query
    /// to get the filter back, which is the problem this feature exists to end.
    @State private var droppedScopes: [Retriever.Scope] = []
    private var droppedKinds: Set<Retriever.Scope.Kind> { Set(droppedScopes.map(\.kind)) }
    /// Debounce for the live read. 400ms of quiet, because the read is not
    /// cheap — see `liveReadCeiling`.
    @State private var liveReadTask: Task<Void, Never>?

    /// The corpus size past which the draft's live read is SKIPPED — the chip
    /// shows its plain "Find" and no scope chips appear until a find has run.
    ///
    /// MEASURED 2026-08-13, `-O`, on a synthetic corpus with realistic body
    /// text: `Retriever.find` costs roughly **77ms per 1,000 things** for a
    /// two-word query and scales with term count (500 → 38ms, 2,000 → 152ms,
    /// 5,000 → 384ms, 10,000 → 769ms; six terms over 5,000 things → 1,137ms).
    /// A phone is slower and this runs on the main actor, where SwiftData
    /// lives — so per-keystroke ranking over a real archive would freeze
    /// typing outright, which is a far worse bug than the missing number.
    ///
    /// 1,200 keeps a live pass near ~90ms on the measuring machine. It is a
    /// bound on OUR cost, not a claim about the corpus: above it the feature
    /// simply says nothing rather than saying something slow or wrong.
    ///
    /// TO RAISE IT, make the engine cheaper rather than moving this number:
    /// the hot spot is the phrase-adjacency bonus, which runs a substring scan
    /// over every candidate's whole body once PER adjacent query pair (hence
    /// the term-count scaling above), and the per-thing tokenization, which is
    /// redone on every call even though the corpus is identical between
    /// keystrokes.
    private static let liveReadCeiling = 1_200

    /// A question was in hand BEFORE the surface existed, so this open owes an
    /// answer and nothing else (2026-08-16, reported: "when i click on the fab,
    /// it momentarily opens a composer screen then jankily goes to the daily
    /// brief").
    ///
    /// The FAB seeds `chrome.askRequest` and only then raises the composer, so
    /// on the very first frame `answering` is still false and `draft` is still
    /// empty — which is exactly the rest surface's own condition. The greeting,
    /// the day card and the chips therefore painted, then `fillDraft` flipped
    /// it to the typed-draft bands, and only then did the commit land. Three
    /// surfaces for one tap.
    ///
    /// Read straight off `chrome` so it is true on that first frame — a `.task`
    /// runs after it, which is one frame too late — and held by `pendingHandoff`
    /// across the window between consuming the request and the commit that
    /// makes `answering` true.
    private var handingOff: Bool {
        chrome.askRequest != nil || pendingHandoff
    }

    /// The question this open OWES an answer to, before `commit()` has made it
    /// `currentQuestion` (PERF 2026-08-21).
    ///
    /// Two spellings because the request is handed over in two steps and there
    /// is a window between them: `chrome.askRequest` holds it from the raise
    /// until `consumeAskRequest` clears it, and from that instant `draft` holds
    /// it (`fillDraft(query)` is the very next line) until `commit()` runs.
    /// `pendingHandoff` is what says the second half is genuinely a handoff
    /// rather than something typed — the same flag `handingOff` already reads,
    /// so the two can never disagree about whether an answer is owed.
    private var pendingAsk: String? {
        if let request = chrome.askRequest { return request }
        guard pendingHandoff else { return nil }
        let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? nil : typed
    }

    /// THE OPEN RISES INTO THE ANSWER'S OWN FRAME (PERF 2026-08-21, prd §434
    /// ruling 3, reported:
    /// "for a split second it tries to launch the composer only and you see a
    /// greeting glitch on top of the composer before the brief shows").
    ///
    /// Three surfaces were being shown for one tap, and the fixes that removed
    /// the first two are what made the third visible. `handingOff` (2026-08-16)
    /// and the greeting's own `!handingOff` gate (2026-08-17) correctly stopped
    /// the REST surface painting into the handoff window — but what they left
    /// behind is an EMPTY bubble, because every band in `openBubble` is gated on
    /// either `restChrome` or `answering` and during the handoff neither holds.
    /// Then `commit()` flips `answering` and the brief's masthead mounts — the
    /// greeting and its date, alone above a skeleton, as a NEW band appearing in
    /// its own transaction. That is the reported glitch: empty, then a greeting,
    /// then the document, one tap.
    ///
    /// So the handoff window renders the ANSWER'S frame rather than nothing: the
    /// same header the live turn will wear, over the same skeleton it will wear,
    /// from the first frame. `commit()` then changes only the CONTENT inside a
    /// frame that is already standing, which is what the rise was always meant to
    /// look like. Both halves come from one shared view apiece (`turnHeader`,
    /// `answerSkeleton`), so the rising frame and the real one cannot drift into
    /// looking like two different screens — which would be this bug wearing a
    /// smaller costume.
    ///
    /// It used to STAND DOWN FOR THE WHISPER (`chrome.risingBriefTitle == nil`),
    /// because the capsule's tap flew a proxy title RootShell rendered with
    /// `matchedGeometryEffect(id: "whisperTitleMorph")` in the SAME namespace
    /// this header uses, and two live views sharing one matched id is
    /// undefined. That whole choreography is deleted with the capsule's day
    /// content (prd §550) — nothing mints a proxy title now — so the term was
    /// vacuously true and is gone with it. The frame simply always paints for
    /// an open that owes an answer, which is what it was always for.
    private var risingHandoff: Bool {
        isOpen && !answering && !isRecording && pendingAsk != nil
    }

    /// THE FOCUS DOOR IS CLOSED (user, 2026-08-31: the composer "opens at first
    /// at bottom of screen but then text is entered in middle of screen, feels
    /// suboptimal for a user and like it's broken").
    ///
    /// `|| fieldFocused` used to bring the whole rest surface back — greeting,
    /// day card, ask chips — on top of a finished answer the moment somebody
    /// tapped the field to write a follow-up. Two things went wrong at once and
    /// both read as breakage rather than as design: the answer VANISHED, and
    /// the field appeared to jump from the bottom of the screen to the middle,
    /// because what actually sits above it changed from a document anchored at
    /// the bottom to a 40pt greeting anchored at the top.
    ///
    /// The rest surface is now what it says it is — what this screen shows when
    /// it is at REST, with nothing answered and nothing answering. Tapping the
    /// field over an answer raises the keyboard and does nothing else.
    private var atRest: Bool {
        // The `!onTint` term is GONE (prd §577c). It made seven bands mount
        // and unmount from the field's own focus, and the field lives inside
        // them — see `askPanel` for the watchdog hang that caused. The brief
        // LANDING (§181) also counted as rest, until the brief went with the
        // ask (2026-10-01).
        isOpen && !hasDraft && !isRecording && !handingOff && !answering
    }

    /// One-shot guard: a programmatic fill inserts more than 8 characters
    /// at once, which the draft onChange would read as a paste — and paste
    /// CAPTURES on send. fillDraft() sets it; onChange consumes it.
    @State private var prefilled = false

    /// The one door for setting the draft from code — tag completion and
    /// the debug hooks. Writing `draft` directly trips the paste heuristic
    /// (review 2026-07-10: a completed long tag turned a typed command into
    /// a captured note).
    private func fillDraft(_ text: String) {
        prefilled = true
        draft = text
    }

    /// Starting counts (`VoiceCapture.isLive`): the key reads Stop from the
    /// first tap, so a second tap can never start a second recorder.
    private var isRecording: Bool { voice.isLive }
    private var hasDraft: Bool { !draft.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: - The ask panel's readings (prd §577, restructured §577c)
    //
    // `askSurface` is DELETED. It was a second container holding a second copy
    // of the field, switched in when `asking` flipped — and that switch is
    // what rebuilt the `UITextView` and hung the app (§577c). Its parts were
    // not the problem and all survive, inside the one panel: the rail is the
    // panel's head, the invitation is the field at the head rung, the send
    // pill is the control row's trailing item, and the reading below is
    // `askSubline`, unchanged.



    /// The shape of an answer that hasn't come — as ONE view, shared by the
    /// live turn and the rising frame above it (2026-08-21, the `turnHeader`
    /// reasoning: the two must be the same pixels or the handoff pops).
    ///
    /// Three shapes, not one (2026-08-09, user: "i'd rather see it look like
    /// generative UI preparing to populate") — a short lede-shaped line, a tall
    /// hero-shaped block, then note-shaped rows, echoing the real brief's own
    /// layout (`DayLede` → `MoneyHero`/`TagMap` → `DayNotes`) rather than one
    /// undifferentiated rectangle. Each pulses on its own clock
    /// (`GenSkeletonPulse`), so the group breathes like something is assembling.
    private var answerSkeleton: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            GenSkeletonBlock(minHeight: 26)
            GenSkeletonBlock(minHeight: 120)
            GenSkeletonRow()
            GenSkeletonRow()
        }
        .transition(.opacity)
        .accessibilityLabel("Working")
    }

    // The bubble's asymmetric corners: 24 / 24 / 10 / 24 (TL/TR/BR/BL).
    private var bubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 24, bottomLeadingRadius: 24,
            bottomTrailingRadius: 10, topTrailingRadius: 24,
            style: .continuous
        )
    }

    var body: some View {
        // The agent's own Stack (ruling 8): a real NavigationStack, not a
        // sheet — tapping content inside an answer pushes a generative
        // thing-view; the system back chevron pops it. genThingOpen is the
        // SAME environment hook Home's pinned rows already use (GenRenderer),
        // so every existing doc shape gets tap-to-drill-down for free.
        NavigationStack(path: $path) {
            Group {
                if isOpen { openBubble }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Opens UNFOCUSED (2026-07-12): the tray leads with the field's
            // invitation and the ask chips visible — tapping the field is
            // what raises the keyboard to ask.
            // THE ✕ IS DELETED (prd §575, 2026-09-02). It and the chevron in
            // the control row both called `close()` — one surface, one verb,
            // two controls, which is exactly the duplication §543 removed from
            // the send row hours after shipping it. The chevron survives
            // because it is in the bottom-right thumb zone the whole floating
            // cluster was moved to (`AgentBar`'s 2026-08-07 corner ruling),
            // where this one sat in the hardest corner to reach on a phone.
            //
            // Nothing else changes about closing: `close()` has the same six
            // callers it had, the swipe-down dismiss is the sheet's own, and a
            // pushed thing-view still relies on its system back chevron.
            .navigationDestination(for: String.self) { id in
                // Real generative thing-view — the real `ThingSheetView`,
                // reused as-is rather than a slimmer push-only variant (it
                // already dispatches every kind; a lighter copy would drift).
                // "Open in app" (its own existing verb machinery,
                // VerbDerivation) is the one thing allowed to lower the
                // agent from inside pushed content (ruling 9) — wrapping its
                // openURL environment is a plain SwiftUI hook, zero
                // ThingSheetView changes needed.
                if let thing = resolveThing(id) {
                    ThingSheetView(thing: thing)
                        .environment(\.openURL, OpenURLAction { url in
                            openURL(url)
                            onLowerAgent()
                            return .handled
                        })
                        .dsSheetStep()
                }
            }
        }
        .environment(\.genThingOpen) { id in path.append(id) }
    }

    // MARK: - Open

    private var openBubble: some View {
        // THE TERMINAL (prd §581, 2026-09-03). Three parts and no fourth: the
        // ROLL of answers, the words, and the FOOT that holds every
        // destination and the one verb that is available.
        //
        // What was here before was a chat that had been fixed four times by
        // adding a part — a greeting, a deck, an offer banner, kept-ask pills,
        // Send-to chips, a receipt, a tile row, a provenance paragraph, a
        // brief nav — and the user's verdict was that it was "confusing…
        // force fitting these large tiles". Everything above the foot is
        // PAPER now: blank at rest, your words while typing, a stopwatch while
        // working, the answer once it lands. Nothing above the foot has a
        // fixed height, which is the whole point — the answer can take all of
        // it, which is what the tiles could not allow.
        VStack(alignment: .leading, spacing: 0) {
            // THE WAY BACK (2026-09-03, reported in capitals: "THERE IS NO WAY
            // TO GO BACK TO THE APP"). §581 deleted the ✕ and the chevron as
            // duplicated exits and replaced them with a swipe — which was
            // written in a mockup caption and never built, so the risen agent
            // had NO exit at all and the app was a trap from the moment it
            // opened. A gesture would not have been enough either: an
            // invisible way out is indistinguishable from none for anyone who
            // has not been told, which is everyone.
            //
            // A visible control AND the swipe, in that order of trust.
            HStack(spacing: 0) {
                Button {
                    DSHaptic.tap()
                    close()
                } label: {
                    Image(systemName: "chevron.down")
                        .dsGlyph(.body, weight: .semibold)
                        .foregroundStyle(DS.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(DS.fillFaint, in: Circle())
                        .dsTapTarget(Circle())
                        .dsHover()
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel("Back to your things")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, DS.Space.s2)
            // AND THE SWIPE, on the strip that carries the button rather than
            // on the paper — a drag on the paper fights the scroll view, and
            // the one thing worse than no exit is an exit that fires while you
            // are reading.
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { drag in
                        guard drag.translation.height > 60,
                              abs(drag.translation.height) > abs(drag.translation.width)
                        else { return }
                        DSHaptic.tap()
                        close()
                    }
            )

            terminalRoll

            if isRecording { recordingBand }
            if voice.phase == .denied {
                Text("No mic access — allow Casberi in \(DS.settingsAppName)")
                    .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    .padding(.horizontal, DS.Space.s4)
                    .padding(.top, DS.Space.s2)
            }

            agentFoot
        }
        // THE SURFACE FILLS (prd §581). It used to HUG, which was right when
        // the body was a stack of chrome bands and is wrong now: the terminal
        // is paper over a foot, so at rest — blank paper — a hugging column
        // floats the invitation and the keys in the middle of the screen
        // instead of standing them on the bottom edge. Filling is what makes
        // the paper's `Spacer` push the foot down.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The bubble's surface, restructured (2026-07-11, device report:
        // keyboard up, no bubble — this time on Home; prd 44's underlay
        // didn't hold). Root cause: glassEffect renders the whole modified
        // view AS the glass element's content, so when the hardware morph
        // glitches, the content — and prd 44's underlay riding the same
        // view — vanish with it. Now the field and chips never enter the
        // glass: the solid ink is one background layer, the glass a clear
        // VENEER above it carrying the morph id. A failed morph can only
        // lose the veneer — the composer itself cannot disappear. Same
        // look (glass over ink), same FAB→bubble morph when it works.
        // The bubble's surface, third pass (2026-07-11): SOLID ink, no glass.
        // prd 44 put glass ON the content (device: bubble vanished — a
        // glitched morph loses the glass element's whole content); prd 52
        // split the glass into a clear veneer behind the content (sim: the
        // veneer FROSTS the bubble — iOS 26 hoists glass into its own layer
        // above app content, so "behind" isn't behind). Both failures are
        // the same lesson: the open composer cannot depend on the glass
        // pipeline. The FAB keeps its glass; the bubble is ink, and the
        // scale animation carries the open. Glass on the floating layer is
        // permitted, not required (§8).
        // BLACK, not the sheet grey (2026-08-15, user: "make the agent brief
        // go back to black background too"). `surfaceSheet` is the CARD
        // token (#111113 dark), and using it as the whole surface's ground
        // left the section cards — themselves `surfaceRaised` — one tonal
        // step above a ground that was already one step above black: three
        // greys and no anchor. `inkGround` is the detail-surface extreme
        // (2026-08-12 ruling: pure #000 in dark, pure white in light), which
        // is what the approved reference screenshot shows and what gives the
        // cards a real floor to sit on. Opaque now too — the 0.97 was
        // letting the feed glow through a surface that claims to be a room.
        // THE BLUE (prd §577) — under the surface's own ground rather than
        // THE BLUE GROUND IS GONE (prd §581). §577 turned the whole surface
        // `DS.tint` while a keyed ask was out, and §577b had already pulled it
        // back to the wait alone after the user's "we really went overkill with
        // all this blue". The terminal retires the last of it: the wait is a
        // white stopwatch on ink, so the ONE saturated block on this surface is
        // the armed verb in the foot, which is §563's budget spent where it
        // says something you can act on.
        .background(embedded ? Color.clear : DS.inkGround, in: bubbleShape)
        .clipShape(embedded ? AnyShape(Rectangle()) : AnyShape(bubbleShape))
        .scaleEffect(embedded ? 1 : (isOpen ? 1 : 0.3), anchor: .bottomTrailing)
        // THE MORPH LEFT THIS CONTAINER (2026-08-22, prd §445, user: "the
        // agent still opens in a janky way"). It was
        // `.modifier(MorphMatch(ns: embedded ? glassNamespace : nil))` here,
        // and the ruling it kept — a plain frame interpolation, never a
        // glass-pipeline morph (prd 44/52 broke on real devices twice tying
        // the open to `glassEffect`/`glassEffectID`) — is untouched and still
        // the reason the morph is a `matchedGeometryEffect`. What changed is
        // WHAT it is applied to.
        //
        // `matchedGeometryEffect` matches SIZE, not just position: it proposes
        // the paired frame to the view it modifies. Applied here it proposed
        // the agent bar's capsule to THIS container — so for every frame of
        // the rise the whole risen surface (masthead, the brief's document,
        // every section, the chip rows, the input bar) was laid out at an
        // interpolating size, from roughly a capsule up to the full screen, on
        // the main actor, inside the frames the animation needed. A full
        // layout pass of the document per frame, growing with the brief. Four
        // prior passes fixed WHEN work happens (memoised heads, the persisted
        // doc, the rising frame) and none could reach this, which is why the
        // report survived all four.
        //
        // The morph now rides a SHAPE instead — `RootShell`'s agent layer
        // paints the surface's own ground as a matched rounded rectangle that
        // grows out of the bar's frame, while this container is laid out ONCE
        // at full size and crossfades in over it. Same origin, same
        // interpolation, no per-frame relayout. It is the lesson the glass
        // pass already wrote down one modifier above, in a second place: the
        // content never enters the effect.
        .task(id: isOpen) {
            if isOpen {
                riseT0 = .now
                risePhase("raise")
                // Flip BEFORE the heavy synchronous work, then yield once —
                // guarantees SwiftUI gets one real render pass with the
                // skeleton board visible before `computeSuggestions()`
                // occupies the main actor for ~700ms+ with no yield point of
                // its own (2026-08-09). Without the yield, the state flip and
                // the expensive call are back-to-back in the same run-loop
                // turn and nothing paints in between — the exact "black
                // screen, then everything at once" this exists to fix.
                // The skeleton is for a board that has never been built, not
                // for one being refreshed (PERF 2026-08-11). `composition` is
                // `@State` on a view that lives for the whole session, so on
                // every open after the first it still holds the last board —
                // and tearing that down to show a skeleton meant the panel's
                // full rebuild cost (measured 2.3s of a 3.0s open on a
                // 12,000-row corpus) was paid as BLANK time on every single
                // open, including the ones a second apart.
                //
                // Now: first open skeletons, every later open shows the board
                await Task.yield()
                // THE HANDOFF GOES FIRST (2026-08-17, reported again: "it
                // briefly opens the composer then switches to the brief").
                // §386's fix hid the rest surface for the handoff window; it
                // did not shorten it, and this is what made that window long.
                // Everything below — `computeSuggestions()` (measured ~700ms
                // on a 12,000-row corpus, main-actor with no yield of its
                // own), the chip stagger's own 90ms, a full corpus fetch for
                // the digests — ran BEFORE the ask was even read, so a FAB tap
                // sat on an empty composer for the better part of a second and
                // only then started composing the brief.
                //
                // None of that work is visible during a handoff: the chips,
                // the day card and the scope row are all behind `restChrome`,
                // which is false for the whole window. So it is not skipped
                // (the docked suggestions need it when the brief lands, ~20s
                // later) — it simply runs after the answer is on its way.
                // `commit()` sets `answering` synchronously and streams from
                // its own Task, so by the time the line below is reached the
                // skeleton is already on screen.
                //
                // A no-op when nothing was handed off: `consumeAskRequest`
                // returns immediately on a nil request, which is every ordinary
                // open. The call further down stays for the same reason it was
                // written — it releases the hold for a request that arrives
                // during this prep — and double-consumption is safe.
                await consumeAskRequest()
                // Raised by the bar's magnifier (2026-07-30): the field takes
                // focus and nothing else happens — no brief, no ask. Cleared
                // on read so an ordinary later open doesn't inherit it.
                // THE RISE LANDS YOU TYPING (prd §577b, user: "we want it to
                // be super fast when it opens too").
                //
                // The hold used to land on the ink rest surface, and the blue
                // ask surface — the one §577 built, and the only thing on this
                // screen you can act on — needed a second tap on the field to
                // reach. Two moments for one intention, the first of them a
                // mostly-empty screen. The agent is raised to ASK, so it
                // arrives asking: focused, blue from the first frame, keyboard
                // rising with the surface rather than after it.
                //
                // Every other landing is untouched, and each is a real one: an
                // open that owes an answer (`handingOff`), one that already has
                // a document (`answering`/`turns`), and a live capture all keep
                // what they had. `focusDraftOnOpen` still forces it for the
                // paths that ask for it by name.
                if chrome.focusDraftOnOpen {
                    chrome.focusDraftOnOpen = false
                    fieldFocused = true
                }
                // Raised by HOLDING the magnifier (prd §384): the mic is
                // already live when the surface lands. Same verb as the mic
                // button — `voice.start()` and stop-and-keep — just reached
                // in one gesture. Cleared on read for the same reason
                // `focusDraftOnOpen` is: no later open may inherit a live mic.
                if chrome.voiceOnOpen {
                    chrome.voiceOnOpen = false
                    Task { await voice.start() }
                }
                #if DEBUG
                // `-composerDraft "<text>"` pre-fills the field on open —
                // headless reach for the typed state (the Open-in chips)
                // for screenshots and the screen sweep.
                if draft.isEmpty,
                   let text = UserDefaults.standard.string(forKey: "composerDraft"),
                   !text.isEmpty {
                    fillDraft(text)
                }
                #endif
            }
            await consumeAskRequest()
            consumeFindRequest()
            await autoSendIfProbed()
            await pushIfProbed()
        }
        // An ask that arrives while the composer is ALREADY up (2026-08-16).
        // The task above is keyed on `isOpen`, so it cannot fire for one — and
        // `RootShell`'s own `onChange` only sets `composerOpen = true`, which
        // is a no-op when it already is. So a "Ask about this" from a thing
        // sheet pushed onto the composer's own stack set `askRequest` and
        // nothing ever read it.
        //
        // Now load-bearing for a second reason: `handingOff` is derived from
        // that pending request, so a request nobody consumes would hold the
        // rest surface down for the rest of the session. Consuming it is what
        // guarantees the hold is always released. Double-consumption is safe —
        // `consumeAskRequest` clears the request before its first await.
        .onChange(of: chrome.askRequest) { _, request in
            guard isOpen, request != nil else { return }
            Task { await consumeAskRequest() }
        }
        // The instrument's closing bracket (PERF 2026-08-21) — the first pixel
        // of a real document, which is the only end of the rise that matters.
        // `els` going non-empty is the same signal the skeleton's own gate
        // reads, so the line lands exactly when the scaffolding stands down.
        .onChange(of: answerStream.els.isEmpty) { _, empty in
            if !empty { risePhase("firstDoc") }
        }
        // The placeholder cycler retired with the cycle itself (2026-08-15) —
        // see the field's own note. It was also the composer's one piece of
        // permanently-looping motion, which the motion law only ever
        // sanctions while something real is pending; nothing was.
    }

    // MARK: - The roll (prd §581)

    /// ONE ANSWER ON THE PAPER, and history behind a control.
    ///
    /// §581 made this a ROLL — every answer in one column, newest at the
    /// bottom, dated rules between them — and the device verdict was that "you
    /// can't tell what is history and what isn't" and "scrolling up is
    /// confusing to a user" (2026-09-03). Both are true and they are the same
    /// fault: a settled answer and an earlier one were drawn identically, so
    /// the only thing saying where you were in the stack was a thin rule you
    /// had already scrolled past, and the gesture that reached the stack was
    /// the same gesture that reads one long answer.
    ///
    /// So the paper holds exactly one turn. The scroll view survives for the
    /// ordinary reason — a single answer can be longer than the screen — and
    /// it no longer means two things at once. Moving between answers is an
    /// explicit control that says how many there are and where you are, which
    /// is the fact the roll could not carry.
    ///
    /// This is the pager that was mocked and passed over on the way to the
    /// roll. The roll was the better idea and it did not survive contact.
    @ViewBuilder
    private var terminalRoll: some View {
        if turns.isEmpty, !answering, !risingHandoff {
            // BLANK PAPER, and nothing drawn on it. The invitation belongs
            // to the FIELD; a second copy here rendered "Ask or search" TWICE
            // on one screen, at two sizes, over a screen-tall void — seen on
            // the simulator on 2026-09-03, which is the first time anybody
            // looked at this surface instead of reasoning about it.
            Spacer(minLength: 0)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        if answering || risingHandoff {
                            liveBlock
                        } else if let turn = shownTurn {
                            turnBlock(question: turn.question, els: turn.els,
                                      failed: turn.failed, cloud: turn.cloud,
                                      found: turn.found, live: false)
                            historyPager
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DS.Space.s4)
                    .padding(.top, DS.Space.s3)
                    // THE PAPER ENDS ABOVE THE FOOT (2026-09-03, reported:
                    // "the responses shouldn't be clipping the 'ask about
                    // this' it should have clear separattioh"). The content
                    // ran flush to the field, so the last card of a document
                    // was cut by the placeholder beneath it and the two read
                    // as one collided block. The fade below is a soft edge on
                    // scrolling content and was never a gap; this is the gap.
                    .padding(.bottom, DS.Space.s8)
                }
                // THE PAPER ANCHORS TO ITS TOP, ALWAYS (2026-09-03, reported:
                // "the response is clipped and off screen").
                //
                // Anchoring to the BOTTOM is a chat rule: in a thread the
                // newest words are the last words, so the bottom is where you
                // look. §581 kept it and then made it wrong twice over — the
                // paper holds ONE turn rather than a growing thread, and that
                // turn's FIRST SENTENCE is the answer, set at the display
                // rung. Landing at the bottom scrolled the headline off the
                // top and left you reading the tail beside the pager, which
                // from the outside is an answer that is clipped and off
                // screen. §288's document rule is not amended — it said a
                // document is read from its beginning, and this makes every
                // answer one.
                .defaultScrollAnchor(.top)
                .scrollDismissesKeyboard(.interactively)
                .onTapGesture { fieldFocused = false }
                // AND IT DOES NOT CHASE THE STREAM. Following the tail as
                // text arrives is the same chat rule by another route: it
                // walks the lead off the top the moment the reply runs past
                // one screen. The lead paints first and is the answer; what
                // grows below it is the detail, and it waits.
                // A NEW ANSWER ALWAYS WINS THE PAPER. Browsing back and then
                // asking again must not leave you reading last week while the
                // thing you just asked for sits behind a control.
                // A NEW ANSWER ALWAYS WINS THE PAPER, and you land on its
                // head. Browsing back and then asking again must not leave you
                // reading last week while the thing you just asked for sits
                // behind a control.
                .onChange(of: turns.count) { _, _ in
                    browsing = nil
                    withAnimation(DS.Motion.standard) { proxy.scrollTo("top", anchor: .top) }
                }
                // Paging to another answer lands on ITS head too, or the
                // second answer you look at opens part-way down.
                .onChange(of: browsing) { _, _ in
                    withAnimation(DS.Motion.standard) { proxy.scrollTo("top", anchor: .top) }
                }
                .frame(maxHeight: .infinity)
                // NO BOTTOM FADE (2026-09-03, reported: "when you type a
                // second response it overlaps w the past one and is hard to
                // read"). It was not an overlap — the gradient was painting
                // `DS.page` over the last 40pt of the paper, and the last 40pt
                // is where the newest sentence of the answer sits, so the one
                // line you most want to read was the one being dimmed.
                //
                // A fade earns its place where content runs UNDER floating
                // chrome, which is what this surface used to be. The foot is
                // opaque and adjacent now: the field's own bar is the boundary,
                // and content simply ends above it.
            }
        }
    }

    /// The turn the paper is showing: the one you browsed to, else the newest.
    private var shownTurn: ConvoTurn? {
        guard !turns.isEmpty else { return nil }
        let index = min(max(browsing ?? turns.count - 1, 0), turns.count - 1)
        return turns[index]
    }

    /// Where you are in the stack, and the only way through it.
    ///
    /// Drawn ONLY when there is more than one answer — with a single turn
    /// there is no history and a control saying "1 of 1" is chrome for a fact
    /// nobody needs. It states the position rather than merely offering
    /// arrows, because "you can't tell what is history and what isn't" is a
    /// complaint about not knowing WHERE you are, which an arrow alone does
    /// not answer.
    @ViewBuilder
    private var historyPager: some View {
        if turns.count > 1 {
            let index = min(max(browsing ?? turns.count - 1, 0), turns.count - 1)
            HStack(spacing: DS.Space.s2) {
                pagerStep(glyph: "chevron.left", enabled: index > 0) {
                    browsing = index - 1
                }
                Text("\(index + 1) of \(turns.count)")
                    .dsText(.label15)
                    .foregroundStyle(DS.textTertiary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                pagerStep(glyph: "chevron.right", enabled: index < turns.count - 1) {
                    browsing = index + 1
                }
                Spacer(minLength: 0)
            }
            .padding(.top, DS.Space.s3)
            .animation(DS.Motion.standard, value: index)
        }
    }

    private func pagerStep(glyph: String, enabled: Bool,
                           _ action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            action()
        } label: {
            Image(systemName: glyph)
                .dsGlyph(.subhead, weight: .semibold)
                .foregroundStyle(enabled ? DS.textSecondary : DS.textTertiary.opacity(0.4))
                .frame(width: 34, height: 34)
                .background(DS.fillFaint, in: Circle())
                .dsTapTarget(Circle())
                .dsHover()
        }
        .buttonStyle(PressSpring())
        .disabled(!enabled)
        .accessibilityLabel(glyph == "chevron.left" ? "Earlier answer" : "Later answer")
    }

    /// The turn being answered — the stopwatch while it runs, the answer once
    /// it lands.
    @ViewBuilder
    private var liveBlock: some View {
        if inFlight, answerStream.els.isEmpty, !currentQuestion.isEmpty {
            // THE WAIT IS THE QUESTION AND NOTHING ELSE. The 64pt stopwatch is
            // deleted: the breathing mark in the foot says it is working, the
            // destination line says who and for how long, and the paper stays
            // the shape it will be when the answer lands — which is the whole
            // of "the screen can't change shape 900 times".
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                AgentAskedCaption(question: currentQuestion)
                answerSkeleton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, DS.Space.s4)
        } else {
            turnBlock(question: foundCurrent ? "" : currentQuestion,
                      els: answerStream.els,
                      failed: answerFailed,
                      cloud: cloudCurrent,
                      found: foundCurrent, live: true)
        }
    }

    /// One answer on the roll: the question as a caption, the reply, the
    /// receipt.
    ///
    /// **The reply is SET rather than poured** when it is prose and nothing
    /// else — `AgentReply.prose` recognises that one shape and
    /// `AgentProseAnswer` gives its first sentence the display rung. A
    /// document (a brief, a Find, an answer with things attached) keeps going
    /// through `GenRender`, because there its rows ARE the answer.
    @ViewBuilder
    private func turnBlock(question: String, els: GenEls, failed: Bool,
                           cloud: Bool = false, found: Bool, live: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            if !question.isEmpty { AgentAskedCaption(question: question) }
            if live, inFlight, els.isEmpty {
                answerSkeleton
            } else if let prose = AgentReply.prose(els) {
                AgentProseAnswer(text: prose, attention: failed)
            } else {
                GenRender(id: "root", els: els)
                    .textSelection(.enabled)
                    .environment(\.genProseStreaming, live ? proseStreaming : false)
                    .environment(\.genCitationGlint, live)
                    .environment(\.genAgentAnswerContext, true)
            }
            if !failed, !(live && inFlight) {
                provenanceBadge(cloud: cloud, found: found)
            }
            if live, !proseStreaming, !inFlight { keepVerbs }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The reading cap. A front page (the Today brief on a wide window)
        // took the wide one, until the brief went with the ask (2026-10-01).
        .dsAdaptiveContentWidth(.reading)
        .padding(.bottom, DS.Space.s4)
    }

    /// Save as a note — what you can do with an answer, under the answer it
    /// belongs to rather than in the chrome. "Keep this ask" went with the
    /// kept asks (2026-10-01).
    @ViewBuilder
    private var keepVerbs: some View {
        // VERBS, so rows (prd §746) — they were a flow of chips.
        VStack(alignment: .leading, spacing: 0) {
            if !keptCurrent, currentStreamed, let text = keepableText(answerStream.els) {
                DSDoorRow(icon: "tray.and.arrow.down", label: "Save as a note") {
                    DSHaptic.tap()
                    keptCurrent = true
                    onKeepAnswer(text)
                }
            }
        }
    }

    /// The live mic, above the foot — the one band the note sheet draws too
    /// (`VoiceListeningBand`, prd §970).
    private var recordingBand: some View {
        VoiceListeningBand(voice: voice)
    }

    // MARK: - The foot (prd §581)

    /// The words, and under them every destination beside the one verb that is
    /// available.
    ///
    /// **One row, one height, one position** — 88pt keys and an 88pt capsule,
    /// so what is under your thumb is always what acts. The destination keys
    /// live HERE rather than above the words (user, 2026-09-03: "i like the
    /// switcher at the footer"), which is what lets the paper above be free.
    private var agentFoot: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // ONE LINE, ALWAYS, AT ONE SIZE. It grew to eight lines while
            // writing and shrank back after, and its placeholder was at the
            // display rung — three ways for the bottom of the screen to
            // resize under your thumb while you read ("the screen can't change
            // shape 900 times"). The invitation moved to the empty paper, so
            // nothing is lost by holding this still.
            // THE FIELD IS A BAR, NOT LOOSE TEXT (2026-09-03, reported: "even
            // the 'ask about this' by itself ends up looking like part of the
            // response"). It was grey type on the same ink as the answer,
            // directly under a fading card — nothing in it said "this is where
            // you type" rather than "this is one more line of the reply".
            //
            // A container is the separation, and it is the ONE box on this
            // surface. §578's slab is not coming back: that was a raised card
            // behind the whole panel INCLUDING the keys, which is what made
            // "the boxes touching each other like an error". This is around
            // the field alone, which is the shape every other text input in
            // the app already has.
            draftField
                .lineLimit(1...3)
                .padding(.horizontal, DS.Space.s3)
                .padding(.vertical, DS.Space.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsWell(cornerRadius: DS.Radius.sheet)
            // WHO ANSWERS, IN WORDS (2026-09-03, reported: "you can't tell
            // when you selected which agent"). A brand mark is opaque and
            // full-bleed, so a lit key's fill survives only as a ring around
            // it — the dimming above makes the row read at a glance, and this
            // line is what makes it read with certainty. It also carries the
            // GROUND, which is the disclosure §529 requires anyway, so it
            // REPLACES the draft-gated note rather than joining it: one line,
            // always present, instead of a second one that appeared as you
            // typed. Drawn from `AskSubject` so the key and the words can
            // never disagree about whose account Bankr uses.
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                Text(destinationLine(now: tick.date))
                    .dsText(.label15)
                    .foregroundStyle(DS.textTertiary)
                    .lineLimit(1)
                    .monospacedDigit()
                    .padding(.horizontal, DS.Space.s1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 18)
            .padding(.bottom, DS.Space.s2)
            HStack(spacing: DS.Space.s2) {
                footSlot
            }
            .animation(DS.Motion.standard, value: hasDraft)
            .animation(DS.Motion.standard, value: inFlight)
            // Recording is the third state the foot moves between (prd §973);
            // mic to Stop snapped while the other two animated.
            .animation(DS.Motion.standard, value: isRecording)
            // The Live Activity's Stop (`StopVoiceRecordingIntent`): the words
            // land in the field, as the mic's own Stop lands them.
            .onReceive(NotificationCenter.default.publisher(for: .voiceRecordingStopRequested)) { _ in
                if isRecording { endDictation() }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s2)
        .padding(.bottom, DS.Space.s3)
    }

    /// Who answers, and what they answer FROM — one line, always.
    ///
    /// Two facts and no more: the destination's name, which is the thing the
    /// keys below could not say on their own, and its ground, which is the
    /// disclosure Bankr's seat owes on every screen that can reach it.
    private func destinationLine(now: Date) -> String {
        let who = AskDestination.deviceLabel(isMac: DS.isMac, isPad: DS.isPad)
        let ground: String
        switch AskSubject.ground(forAgent: nil) {
        case .corpus, .search: ground = String(localized: "on your things")
        }
        return "\(who) · \(ground)"
    }

    /// End a dictation: the words go to the field, nothing is asked and
    /// nothing is written.
    ///
    /// The transcript is read BEFORE the stop — `VoiceCapture.stop` clears it
    /// in a `defer` and returns nil under `keep: false`, so reading it
    /// afterwards gets an empty string and the dictation silently does
    /// nothing (§581c's own near-miss, kept from recurring by being in one
    /// function rather than at each call site).
    ///
    /// The recognizer SETTLES first (prd §972): the input ends and it gets up
    /// to a second to hand over its last words, so the field never receives a
    /// sentence missing its end. A second Stop while it settles does nothing.
    private func endDictation() {
        let capture = voice
        Task { @MainActor in
            guard await capture.settle() else {
                // Still starting: nothing to settle, so end the start.
                if capture.starting { capture.stop(keep: false) }
                return
            }
            let spoken = capture.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            capture.stop(keep: false)
            guard !spoken.isEmpty else { return }
            draft = spoken
            fieldFocused = true
        }
    }

    /// The verb that is available, and only that one.
    ///
    /// A dim Send with nothing to send is a dead control, so at rest the slot
    /// carries **Record** — the voice-note capture path, a thing that really
    /// enters the corpus. Icon only, at the user's ruling: the mic and the
    /// magnifier say what they are without a word beside them.
    ///
    /// **Find is offered on the DEVICE alone**, because Bankr cannot search
    /// your things and a Find key beside it would be the dead control §83
    /// bans. It is also the one place two verbs are right where §529's
    /// Ask/Do pair was not: Ask reaches a model and Find provably reaches
    /// none, which is a difference somebody can act on.
    /// The foot's one key (prd §581), drawn ONCE (prd §973): the verb changes
    /// and the key stays, so its glyph morphs — mic to stop — instead of one
    /// key hard-cutting to another. `footVerb` below chooses the verb, and
    /// every reason for every choice stays with it.
    private var footSlot: some View {
        let verb = footVerb
        return AgentWideKey(title: verb.title, glyph: verb.glyph, tone: verb.tone,
                            spoken: verb.spoken, action: verb.act)
            .layoutPriority(1)
    }

    private var footVerb: FootVerb {
        if inFlight || handingOff {
            return FootVerb(title: String(localized: "Stop"), glyph: "stop.fill",
                            tone: .ink) { stopAsk() }
        } else if isRecording {
            // "STOP AND KEEP" IS GONE (2026-09-03, reported in capitals). The
            // word `keep` promised the thing §581c just retired — filing what
            // you said — and it survived the retirement because the label
            // lived in the foot while the behaviour lived in `commit`.
            //
            // Stopping now ENDS THE DICTATION AND NOTHING ELSE: your words land
            // in the field and the ordinary Ask or Send appears beneath them.
            // Deliberately not "stop and ask": a transcript is the one input
            // you have not read yet, and sending it unseen is how a
            // misheard word becomes an instruction to an agent with a wallet.
            return FootVerb(title: String(localized: "Stop"),
                            glyph: "stop.fill", tone: .tint) { endDictation() }
        } else if hasDraft {
            // ONE VERB, ALWAYS (2026-09-03, user: "i think we need to
            // simpolify it somehow too"). The device used to add a second
            // round key for Find, which put four controls in a row that is
            // supposed to be read without looking — two destinations, a
            // magnifier and a pill — on the surface whose whole complaint was
            // that it is busy.
            //
            // SAID PLAINLY: this DELETES Find as a verb, it does not re-home
            // it. Mac's "Find…" menu item never ran one — `openFind` raises
            // the composer with the field focused and nothing else — so the
            // foot key was its only door, and `runFind` now survives for
            // `-findProbe` alone. What is NOT lost is the engine: every
            // device answer is still grounded by `Retriever.rank` over your
            // own things, which is what the destination's own ground line
            // says. What is lost is §215's separate promise that nothing was
            // written and no model ran. One line brings the key back.
            return FootVerb(title: String(localized: "Ask"), tone: .tint) { commit() }
        } else {
            // A ROUND MIC READS AS A FOURTH DESTINATION. Seen on the
            // simulator: three circles and then a fourth circle beside them,
            // with nothing in the shape saying the last one is a verb. The
            // slot is always a capsule now, in every state — the "screen can't
            // change shape" rule applied to the foot itself.
            return FootVerb(glyph: "mic", tone: .ink,
                            spoken: String(localized: "Dictate your question")) {
                DSHaptic.tap()
                Task { await voice.start() }
            }
        }
    }


    /// A doc trivial enough to land WITHOUT the typewriter — a root `Stack`
    /// over exactly one `Insight` and nothing else (2026-07-22). Structural,
    /// not a kind whitelist: any deterministic answer that composes to a
    /// single bare line ("Nothing overdue.", a status count) qualifies, and
    /// nothing with rows/charts/a treemap ever does — those still stream so
    /// their modules assemble one by one. Parses the SHAPE (via `GenParser`,
    /// the same engine the renderer uses) rather than sniffing line strings,
    /// so it's indifferent to the ref name or line count — `keepableText`
    /// already checks a doc's Insight-ness this way one screen up.
    private func isInstantDoc(_ doc: [String]) -> Bool {
        let joined = doc.joined(separator: "\n")
        let els = GenParser.parse(prefix: joined[...], isComplete: true)
        guard let root = els["root"], root.comp == "Stack" else { return false }
        let refs = root.refs(0)
        guard refs.count == 1, els[refs[0]]?.comp == "Insight" else { return false }
        return true
    }

    /// A surface handed the shell an ask (chrome.ask — the weekend cover's
    /// week synthesis, prd 54): consume it once the bubble is up and send
    /// through the real answer path. fillDraft keeps the paste heuristic
    /// from reading the programmatic set as a capture.
    /// The rooms tray's "Search your things" (prd §1133e): the words typed
    /// there, filled and found, the same Find a typed query and Return run.
    private func consumeFindRequest() {
        guard isOpen, let query = chrome.findRequest else { return }
        chrome.findRequest = nil
        fillDraft(query)
        runFind()
    }

    private func consumeAskRequest() async {
        guard isOpen, let query = chrome.askRequest else { return }
        // Take the hold BEFORE clearing the request, or `handingOff` reads
        // false for the window below and the rest surface paints into it.
        pendingHandoff = true
        // Read BEFORE the request is cleared and BEFORE the turn commits: this
        // is the one moment the rising frame's own condition is knowable from
        // an action rather than from the body. `turns.isEmpty` is the frame's
        // other gate, restated here so a follow-up inside a conversation still
        // gets its lift (nothing scaffolded it).
        risingFramePainted = turns.isEmpty
            && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        chrome.askRequest = nil
        risePhase("consumed")
        fillDraft(query)
        // AN ASK WITH NO QUESTION YET (2026-08-20). A surface can hand the
        // shell context without a query — a thing sheet carrying an imported
        // conversation on, where the transcript ends on the agent's answer and
        // there is no question left hanging. Inventing one would be the app
        // putting words in somebody's mouth, so the composer rises FOCUSED with
        // whatever context came with the request still armed, and waits.
        //
        // It also closes a real hole: `commit()` on an empty draft is the
        // stranded-"Thinking…" failure the guard below already exists to
        // prevent, and until now the only thing stopping an empty `chrome.ask`
        // reaching it was that nothing sent one.
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fieldFocused = true
            pendingHandoff = false
            risingFramePainted = false
            return
        }
        // 400ms → 120ms (2026-08-16). The old wait was "let the bubble settle",
        // but what settled into it was the draft band: long enough to read
        // "What's going on" appear in the field under a Find chip before the
        // answer replaced it. `handingOff` hides that now, so this only has to
        // clear the morph's own first frames — starting the compose inside them
        // is what made the transition stutter, since `TodayBrief.compose` is
        // @MainActor and the morph is animating on the same thread.
        try? await Task.sleep(for: .milliseconds(120))
        // Closing the bubble inside the settle window cancels this task; the
        // try? above swallows that CancellationError, so without this guard
        // commit() would fire an empty ask into a CLOSED composer and strand
        // "Thinking…" for the next open (review 2026-07-11).
        guard !Task.isCancelled, isOpen else {
            pendingHandoff = false
            risingFramePainted = false
            return
        }
        risePhase("commit")
        commit()
        // Released only now: `commit()` sets `answering`, so from here the
        // answer itself keeps the rest surface down and the hold is spent.
        pendingHandoff = false
    }

    /// `risePhase|` — what is actually on screen, ms by ms, from the raise to
    /// the first pixel of a document (PERF 2026-08-21). DEBUG only.
    ///
    /// It exists because the reported jank ("it tries to launch the composer
    /// only and you see a greeting glitch") is a SEQUENCE OF STATES, and no
    /// instrument in this app could show one. `perf.sh`'s answer latency starts
    /// inside the answer path; `askPerf|` brackets entry→paint. Neither can say
    /// what stood on screen in between, which is the entire complaint — so
    /// three passes each correctly removed a cost and the surface still read as
    /// three screens for one tap.
    ///
    /// One NSLog per flip (the `-todayProbe` truncation lesson), each carrying
    /// the ms since the raise plus the four flags that decide what draws. A
    /// missing `firstDoc` line is a finding, not a gap: it means this open
    /// showed scaffolding until it was completely finished.
    private func risePhase(_ event: String) {
        #if DEBUG
        guard let t0 = riseT0 else { return }
        NSLog("[Casberi] risePhase| %@ at=%dms handingOff=%d rising=%d answering=%d turns=%d",
              event, Int(Date.now.timeIntervalSince(t0) * 1000),
              handingOff ? 1 : 0, risingHandoff ? 1 : 0,
              answering ? 1 : 0, turns.count)
        #endif
    }

    /// DEBUG hook: `simctl launch ... -uiAnswerProbe "what's my week"` opens
    /// the composer and sends that query through the real send path, so the
    /// in-app answer render can be screenshotted without a keyboard. Empty in
    /// release builds.
    private func autoSendIfProbed() async {
        #if DEBUG
        // `-composerDraft "…"` fills the field and stops — for a screenshot of
        // the typed text, before it's sent (no answer yet).
        if isOpen, !didAutoSend,
           let d = UserDefaults.standard.string(forKey: "composerDraft") {
            didAutoSend = true
            fillDraft(d)
            return
        }
        // `-composerType "…"` types the string character by character (for a
        // screen recording of real typing), then sends after a beat.
        if isOpen, !didAutoSend,
           let t = UserDefaults.standard.string(forKey: "composerType") {
            didAutoSend = true
            try? await Task.sleep(for: .milliseconds(700))   // let the bubble settle
            for ch in t {
                draft.append(ch)
                try? await Task.sleep(for: .milliseconds(70))
            }
            try? await Task.sleep(for: .milliseconds(700))
            commit()
            return
        }
        // `-findProbe "<query>"` fills the field and fires FIND — the
        // deterministic door, headless. NSLogs the doc it painted, so the
        // "nothing was synthesized" promise is checkable: a `findProbe:` line
        // carrying Row(...) entries and no prose IS the guarantee, and the
        // same run proves the chip's action is wired to `Retriever.rank` and
        // not quietly to the answer path.
        if isOpen, !didAutoSend,
           let q = UserDefaults.standard.string(forKey: "findProbe"), !q.isEmpty {
            didAutoSend = true
            fillDraft(q)
            try? await Task.sleep(for: .milliseconds(500))
            runFind()
            try? await Task.sleep(for: .milliseconds(300))
            NSLog("[Casberi] findProbe: query=%@", q)
            // One NSLog PER LINE — a joined multi-line message gets truncated
            // mid-document by the log reader (the lesson `-todayProbe` paid
            // for on 2026-07-22).
            for line in lastFindDoc { NSLog("[Casberi] findDoc| %@", line) }
            return
        }
        guard isOpen, !didAutoSend,
              let q = UserDefaults.standard.string(forKey: "uiAnswerProbe") else { return }
        didAutoSend = true
        // The probe is an utterance — answer, never save. fillDraft keeps
        // the paste heuristic from reading the one-shot set as a capture.
        fillDraft(q)
        try? await Task.sleep(for: .milliseconds(500))
        commit()
        #endif
    }

    /// DEBUG hook: `-agentThingProbe "<title prefix>"` pushes the agent's own
    /// Stack straight to a real thing's drill-down (`resolveThing` → the same
    /// `genThingOpen` path a tapped row takes) — the headless route to verify
    /// the NavigationStack push + real `ThingSheetView` render without a
    /// keyboard or a tap (mirrors RootShell's own `-openThing` title-prefix
    /// match, since a UUID changes every install but a title doesn't).
    private func pushIfProbed() async {
        #if DEBUG
        guard isOpen, path.isEmpty,
              let prefix = UserDefaults.standard.string(forKey: "agentThingProbe"),
              !prefix.isEmpty else { return }
        let all = (try? modelContext.fetch(FetchDescriptor<Thing>(
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]))) ?? []
        guard let match = all.first(where: { $0.title.hasPrefix(prefix) }) else {
            NSLog("[Casberi] agentThingProbe: no match for \"%@\"", prefix)
            return
        }
        NSLog("[Casberi] agentThingProbe: pushing \"%@\" (%@)", match.title, match.id.uuidString)
        path.append(match.id.uuidString)
        #endif
    }

    // MARK: - Actions

    private func close() {
        if isRecording { voice.stop(keep: false) }   // the chevron discards
        fieldFocused = false
        withAnimation(DS.Motion.standard) { isOpen = false }
        draft = ""      // close clears the draft (composer spec)
        answering = false
        pendingHandoff = false
        risingFramePainted = false
        riseT0 = nil
        turns = []
        currentQuestion = ""
        keptCurrent = false
        cloudCurrent = false
        answerFailed = false
        foundCurrent = false
        inFlight = false
        askGeneration += 1   // any in-flight answer Task retires silently
        path = NavigationPath()
        onLowerAgent()
    }

    /// FIND — the deterministic door (2026-07-25, the composer's third exit).
    ///
    /// The corpus has always been searchable: `Retriever.rank` is the engine
    /// behind every free-text ask, and a kept `search:<query>` re-runs it
    /// verbatim. What it never had was a way to ASK FOR IT. Typing "climate
    /// links" into the composer offered to send those two words to Messages,
    /// Mail or Google — the outbound exits — while the one thing the app is
    /// actually for, finding it in your own things, had no affordance at all.
    /// Spotlight, Visual Intelligence and Shortcuts all reach this corpus from
    /// OUTSIDE; inside, it was reachable only by phrasing a question and
    /// hoping. This is that door, named.
    ///
    /// It is deliberately NOT the Ask button with a different label. Ask routes
    /// through `RootShell.answerDocument`, which may reach the on-device model
    /// or the person's own key. Find runs `KeptAskComposers.search` and nothing
    /// else: the same deterministic engine, on the same terms, painting the
    /// matches as they are. Instant, no model, nothing synthesized — and the
    /// badge says so. That distinction is the whole reason it earns a control
    /// of its own instead of being folded into Ask.
    ///
    /// The result is keepable through the existing Keep affordance, which mints
    /// exactly the `search:<query>` kind this engine already serves — so a
    /// find that proves useful becomes a standing search with one more tap, and
    /// no new machinery.
    /// What the draft WOULD find, before you commit to finding it — the match
    /// count and, more importantly, the filters the engine resolved out of
    /// your sentence (2026-08-13).
    ///
    /// The chips are the point and the count is the confirmation. Five hard
    /// filters can silently remove things (`Retriever.Scope`), and until now
    /// the only way to discover one had fired wrongly was to read a result
    /// that made no sense. Showing them BEFORE the tap is strictly better than
    /// after: the query is still in the field, so correcting is dropping a
    /// chip rather than re-deriving what you meant.
    ///
    /// Debounced and cancellable, and it writes NOTHING when superseded — a
    /// count from two keystrokes ago is worse than no count. Skipped entirely
    /// above `liveReadCeiling`; see that constant for the measurement.
    private func scheduleLiveRead(immediate: Bool = false) {
        liveReadTask?.cancel()
        let query = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        // A paste is searchable exactly like typed text now (2026-08-30) —
        // only the HANDOFF exclusion survives: the draft is a seeded question
        // already on its way to commit, and the band that would show these
        // scopes is hidden for the whole window — so the read is a corpus
        // walk nothing can display, paid on the main actor while the open is
        // still animating.
        guard !query.isEmpty, !handingOff else {
            liveScopes = []
            liveCount = nil
            droppedScopes = []
            return
        }
        let dropped = droppedKinds
        liveReadTask = Task { @MainActor in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
            }
            // The COUNT first, which SQLite answers without materializing a
            // single row — so an oversized corpus costs one cheap query
            // rather than the fetch it is too big for.
            let total = (try? modelContext.fetchCount(FetchDescriptor<Thing>())) ?? 0
            guard total > 0, total <= Self.liveReadCeiling else {
                liveScopes = []
                liveCount = nil
                return
            }
            let things = ((try? modelContext.fetch(FetchDescriptor<Thing>(
                sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
            ))) ?? []).live
            guard !Task.isCancelled else { return }
            let outcome = Retriever.find(query, in: things, dropping: dropped)
            guard !Task.isCancelled else { return }
            liveScopes = outcome.scopes
            liveCount = outcome.hits.count
        }
    }

    private func runFind() {
        let query = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !inFlight else { return }
        DSHaptic.selection()
        let things = ((try? modelContext.fetch(FetchDescriptor<Thing>(
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
        ))) ?? []).live
        guard let result = KeptAskComposers.search(query, things: things,
                                                   dropping: droppedKinds) else { return }

        withAnimation(DS.Motion.standard) {
            // A find lands mid-conversation like any other turn — the one
            // already live settles first, exactly as `commit()` does.
            if answering {
                turns.append(ConvoTurn(question: currentQuestion, els: answerStream.els,
                                       cloud: cloudCurrent,
                                       failed: answerFailed,
                                       found: foundCurrent))
            }
            answering = true
            currentQuestion = query
            keptCurrent = false
            currentStreamed = false
            cloudCurrent = false
            answerFailed = false
            foundCurrent = true
            // Nothing is in flight: the retriever already ran, synchronously.
            // Leaving `inFlight` true would breathe a loading berry over a
            // result that is already complete.
            inFlight = false
        }
        // Retires any answer Task still streaming — its doc must not paint
        // over the matches that just landed.
        askGeneration += 1
        // THE DRAFT SURVIVES A FIND, unlike a committed ask (2026-08-13).
        // An ask BECOMES the question, so clearing the field is right there.
        // A search is refined, not asked once: keeping the words means the
        // band — Find, the match count, and the scope chips — stays up, so
        // narrowing is dropping a chip or editing a word rather than
        // reconstructing the whole query from the transcript. This is the
        // whole of the refinement story; there is no second mechanism.
        answerStream.paint(result.doc)
        lastFindDoc = result.doc
        // The pass that just ran is the authority on what it filtered, so the
        // chips come from it rather than from the debounced live read — which
        // above `liveReadCeiling` never runs at all. This is the only way a
        // large-corpus search ever gets droppable chips.
        if let report = result.find {
            liveReadTask?.cancel()
            liveScopes = report.scopes
            liveCount = report.total
        }
        DSHaptic.success()
    }

    /// The small honest mark every answer wears — where it was made, on the
    /// answer itself and on its settled turn.
    ///
    /// A find gets its own words, not "Answered": nothing wrote this — the
    /// retriever ranked your own things and they're shown as they are. A
    /// cloud answer (prd §833) names Apple Intelligence and Private Cloud
    /// Compute both: the first is the switch the person turned on, the second
    /// is the promise that it left this phone and where it went.
    private func provenanceBadge(cloud: Bool = false, found: Bool = false) -> some View {
        let cloudAnswer = cloud && !found
        let glyph = found ? "magnifyingglass" : (cloudAnswer ? "apple.intelligence" : "lock.iphone")
        let words = found ? String(localized: "Matched on \(DS.device) — nothing was written")
                          : (cloudAnswer ? String(localized: "Apple Intelligence · Private Cloud Compute")
                                         : String(localized: "On \(DS.device)"))
        return HStack(spacing: DS.Space.s1 + 2) {
            Image(systemName: glyph)
                .dsGlyph(.tick, weight: .regular)
                .accessibilityHidden(true)
            Text(words)
                .fixedSize(horizontal: false, vertical: true)
        }
        .dsText(.label15)
        .foregroundStyle(DS.textTertiary)
        .padding(.horizontal, DS.Space.s4)
    }

    /// STOP — leave the wait, on purpose (2026-09-02, user: "need an easy way
    /// to stop a request if you want it to when its already in progress").
    ///
    /// **A stop is an UNDO, not a result.** The first cut settled a card
    /// reading "Stopped." under the question, and the user's verdict was
    /// "this is also a weird ux" — a tombstone for something you chose not to
    /// wait for, sitting in the thread as if it were an answer. The turn is
    /// withdrawn instead; nothing you did not ask for is left on screen.
    ///
    private func stopAsk() {
        withdrawAsk(keepingWords: false)
    }

    /// The withdrawal both verbs share.
    ///
    /// The mechanism is the one this file already trusts: bumping
    /// `askGeneration` retires every partial, result and settle, so nothing
    /// can paint over the field a minute later.
    private func withdrawAsk(keepingWords: Bool) {
        guard inFlight else { return }
        DSHaptic.tap()
        askGeneration += 1
        let words = currentQuestion
        withAnimation(DS.Motion.standard) {
            proseStreaming = false
            inFlight = false
            answering = false      // the turn is withdrawn, not settled
            answerFailed = false
            currentStreamed = false
            cloudCurrent = false
            currentQuestion = ""
        }
        answerStream.paint([])
        if keepingWords {
            draft = words
            fieldFocused = true
        }
    }

    // MARK: - Ask chips + input bar (chat grammar: by the bottom)


    /// THE ASK CHIPS ARE DELETED (prd §543, 2026-08-31).
    ///
    /// `launcherChips` (Wallet / Work / Day) and the observation chip that
    /// was all the dynamic row still rendered both go here. The report was
    /// that they "don't show much difference": Work ran `TodayBrief.compose`
    /// filtered to one category and Day ran the same composer unscoped, so
    /// two chips led to one document; the day card and the lone category chip
    /// sent that document's query a third and fourth time; and Wallet offered
    /// a room the feed already reaches. Nothing about the ANSWERS was wrong —
    /// they are all still typed, still deterministic — so this deletes doors,
    /// not capability.
    ///
    /// The suggestion machinery above still runs and is deliberately not torn
    /// out in the same pass: it feeds the decay counters and the recognizers,
    /// and `dockedSuggestions` is still the definition of "an ask the brief
    /// already answers", which the docked-kept-pill rules read.




    // `categoryChipsRow` is DELETED (prd §543). It was one chip reading
    // "What's going on?", i.e. a fourth door onto the day the greeting sits
    // above and the field can ask for by name. `categoryChips` itself stays:
    // it is computed from the sources actually seen and the ask recognizers
    // read it.

    // MARK: - Input bar (chat grammar: pinned to the bottom)


    /// THE SURFACE TURNS BLUE WHILE YOU ARE ASKING (prd §577, 2026-09-02,
    /// user: "we could be using the extreme sizes b/c it's just a question…
    /// and bold", then "even using the blue and white motif").
    ///
    /// §553/§559/§563 built a language out of one saturated block carrying one
    /// act at the head rung, and §563 made a check of its budget: **the colour
    /// is the only thing saying which one the room is for.** Everywhere else in
    /// the app that block is a tile. Here it is the whole surface, because here
    /// the act is the whole surface — there is nothing else on this screen to
    /// leave uncoloured.
    ///
    /// **So blue means exactly one thing: you are asking, and it has not
    /// answered yet.** It arrives with focus, it survives the wait
    /// (`workingClock`), and it is gone the instant a single element of the
    /// answer paints. That is what makes it information rather than decoration:
    /// a person can tell across the room whether the app is still owed
    /// something.
    ///
    /// **`turns.isEmpty && !answering` is the focus door, not a new rule.**
    /// 2026-08-31 closed that door — an answer that exists is always drawn, and
    /// tapping the field over one raises the keyboard and does nothing else —
    /// so this can only ever replace an EMPTY surface, never a document.
    /// Reversing that would put the blue over a finished answer, which is the
    /// exact report ("the answer VANISHED") `restChrome` records.
    /// DELETED as a gate (prd §577c) — see `showsRail`. Deriving the
    /// surface's STRUCTURE from the field's own focus and draft is what
    /// rebuilt the text view on every keystroke boundary.



    /// What the chosen destination will actually read from.
    private var askGround: AskSubject.Ground {
        AskSubject.ground(forAgent: nil)
    }




    private var draftField: some View {
            TextField("", text: $draft, axis: .vertical)
                // The invitation cycles through what the composer can DO —
                // ask, find, recap, tag — so the empty field teaches its
                // range instead of reading as one dead line (wired to the
                // long-standing `invitations` cycle, 2026-07-16). While a doc
                // is up, it reads "Ask about this…" instead (ruling 8: a
                // follow-up grounds in the current answer, via the SAME
                // `lastAnswerHits` mechanism the answer closures already use).
                // …EXCEPT it doesn't cycle any more (user, 2026-08-15: "in the
                // bar make it say ask or search", "not 'what did i save'").
                //
                // The cycle taught the RANGE by rotating example questions,
                // which is a different job from naming the two verbs. It also
                // meant the bar never said the same thing twice, so the one
                // question it most needed to answer — what happens when I
                // type here — was answered differently every three seconds.
                // "Ask or search" names both doors at once and holds still.
                // The examples aren't lost: the ask chips below are the
                // corpus-derived specifics, and they're tappable, which a
                // placeholder never was.
                // THE INVITATION IS THE CROWN AT REST (prd §575) — see
                // `restingPanel`. `heading40` is the head rung, and this is
                // the one place on the surface that earns it: §506 allows one
                // crown per surface and at rest there is nothing else here,
                // the greeting having stepped down to the body rung in the
                // same pass for exactly that reason.
                //
                // It drops back to `body20` THE MOMENT THE FIELD IS FOCUSED,
                // not when a draft exists: the caret and the typed text are
                // body-sized, and a 40pt invitation standing beside a 17pt
                // caret reads as the field failing to match its own
                // placeholder. So the invitation shrinks as you start to
                // write, which is the honest transition — it stops being the
                // subject the instant you are.
                // THE WORDS TAKE THE HEAD RUNG ON THE BLUE (prd §577), and
                // that AMENDS §575's ruling rather than reversing it. That one
                // dropped the invitation to `body20` on focus, and its stated
                // reason was a mismatch: "a 40pt invitation standing beside a
                // 17pt caret reads as the field failing to match its own
                // placeholder." The premise was that the TYPED TEXT is
                // body-sized. On the ask surface it is not — placeholder,
                // caret and typed words are all at `heading40` — so there is
                // nothing left to mismatch, and the sentence you are writing is
                // the subject of the screen for as long as you are writing it.
                //
                // Everywhere else (the resting panel over a conversation, the
                // non-embedded bubble) §575's shrink-on-focus is untouched.
                .placeholder(when: !hasDraft) {
                    // THE ONE SIZE CHANGE THAT EARNS ITSELF (2026-09-03).
                    // §578 put the invitation at the display rung and kept it
                    // there in every state — right on an empty surface, where
                    // it is the only thing to look at, and wrong the moment
                    // there is a reply: a 64pt "Ask about this…" under a
                    // clipped answer is chrome outranking content, which is
                    // what "the response should be clearly visible" was
                    // reported over, with a screenshot.
                    //
                    // Sizing the PLACEHOLDER is safe where sizing the field is
                    // not: it is a separate view inside `.placeholder(when:)`'s
                    // ZStack, so it costs the `UITextView` nothing, while
                    // changing `.dsText` on the field itself is a rebuild and
                    // the §577c hang by a second route. The field's own rung
                    // below is a constant for exactly that reason.
                    let answered = answering || !turns.isEmpty
                    Text(answered ? String(localized: "Ask about this…")
                                  : AskSubject.invitation(ground: askGround))
                        .dsText(answered ? .heading24 : (embedded ? .price64 : .body20))
                        .foregroundStyle(DS.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .contentTransition(.opacity)
                }
                .dsText(embedded ? .heading24 : .body20)
                .foregroundStyle(DS.textPrimary)
                .tint(DS.pickInk)
                .focused($fieldFocused)
                .onChange(of: draft) { old, new in
                    // Return SENDS (chat grammar). A vertical-axis field's
                    // return key types "\n" and never submits — so hitting the
                    // keyboard's return silently did nothing, the heart of the
                    // "send rarely fires" report (2026-07-12). The one-character
                    // newline insertion IS the send gesture; a paste keeps its
                    // newlines (it inserts more than one character at once).
                    if new.count - old.count == 1, new.hasSuffix("\n") {
                        draft = String(new.dropLast())
                        if hasDraft { commit() }
                        return
                    }
                    if prefilled { prefilled = false }
                    detectDraftDate()
                    scheduleLiveRead()
                }
    }

    // `sendButton` is DELETED (prd §543, 2026-08-31). The arrow meant "ask",
    // and on a surface whose other controls were named "Ask Claude" and "Ask
    // Bankr" that made the DEVICE the one unnamed destination — asked
    // directly, the reported confusion was exactly "is the ask asking the
    // phone but the other buttons asking the agent?". Every destination is a
    // named segment of one capsule now, and a segment tap IS the send, so
    // there is nothing left for a bare arrow to mean. `SendTooltip` goes with
    // it. Return still sends to the device and only to the device (2026-08-31
    // ruling, unchanged) — the capsule's filled segment is what says so.

    // MARK: - Send to (the typed text leaves with the jump)

    /// A question is the Ask button's job — the Send-to band sits out so the
    /// one honest exit is obvious. Conservative: a trailing "?" or a leading
    /// question word.
    ///
    /// `looksPasted` (the edit-shape heuristic this file used to guess
    /// whether a draft arrived by paste) is gone with the flag it fed
    /// (2026-08-30, "paste should not save") — there is no capture path left
    /// for a false positive to misroute a typed question into, so the whole
    /// question the heuristic existed to answer no longer has a wrong answer
    /// to avoid.
    private var draftIsQuestion: Bool {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasSuffix("?") { return true }
        let first = text.split(separator: " ").first.map(String.init) ?? ""
        // Every question word's own contraction, not just "how's" (2026-08-30
        // — "what's my balance", no "?", never matched: "what's" wasn't on
        // this list while its sibling "how's" was, an inconsistency rather
        // than a deliberate omission. This is still an EXACT first-word
        // match, not fuzzy — a typo (e.g. "wahjts my balance") still won't
        // match anything here, and ending a question with "?" is the one
        // reliable way around that regardless of the first word.
        return ["what", "what's", "who", "who's", "when", "when's",
                "where", "where's", "why", "why's", "how", "how's",
                "did", "does", "do", "is", "are", "can", "show", "find"].contains(first)
    }

    /// Re-reads the draft for a date (NSDataDetector) — called on each edit.
    /// Cheap at typing cadence; cached in `detectedDate` so the band and the
    /// Calendar jump read one value.
    private func detectDraftDate() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else {
            detectedDate = nil
            return
        }
        let range = NSRange(text.startIndex..., in: text)
        detectedDate = detector.firstMatch(in: text, range: range)?.date
    }


    private func commit() {
        if isRecording {
            // VOICE ON THIS SURFACE IS DICTATION, NOT A CAPTURE (2026-09-03,
            // reported: "once you record your voice… save it to your things
            // which that's not what somebody wants if you're using her voice
            // question").
            //
            // §581 gave the resting verb to Record on the reasoning that a
            // voice note is a real thing that enters the corpus, which is true
            // and is the wrong answer HERE: you are standing on the ask
            // screen, with a destination lit and a question in mind, and
            // holding the mic to have your words FILED rather than ASKED is
            // the surface answering a question nobody asked. A voice note is
            // still a voice note from the capture paths that exist for it.
            //
            // So the transcript lands in the FIELD and the ask proceeds
            // exactly as a typed one would — same destination, same verb, same
            // everything below. Nothing is written on the way.
            // READ THE TRANSCRIPT FIRST. `VoiceCapture.stop` clears it in a
            // `defer`, and with `keep: false` it returns nil — so reading
            // `voice.transcript` after the call gets an empty string and the
            // whole dictation silently does nothing. Caught before this built.
            // The words go to the field and stop there — a transcript is the
            // one input you have not read yet, and sending it unseen is how a
            // misheard word becomes an instruction to an agent with a wallet.
            endDictation()
            return
        } else if let intent = NavigateCommand.parse(draft, tags: [],
                                                     sources: knownSources()) {
            // A place, named — go there. Reads only (a navigation), so no
            // proposal needed; the composer closes and the shell moves.
            DSHaptic.selection()
            draft = ""
            onNavigate(intent)
            close()
        } else {
            // Typed words are an utterance — the answer streams. A follow-up
            // first settles the current LIVE answer into the thread so the Q&A
            // stacks (2026-07-12); the last answer stays live until the next
            // ask or close, so its typewriter reveal never gets cut.
            if answering {
                turns.append(ConvoTurn(question: currentQuestion, els: answerStream.els,
                                       cloud: cloudCurrent,
                                       failed: answerFailed,
                                       found: foundCurrent))
            }
            // The question lift (delight, 2026-07-21): the header's entrance
            // and the berry's fade-in ride the same animated commit as the
            // rest of "a new ask just started."
            withAnimation(DS.Motion.standard) {
                answering = true
                currentQuestion = draft
                keptCurrent = false
                currentStreamed = false
                cloudCurrent = false
                answerFailed = false
                foundCurrent = false       // this is an ANSWER, not a find
                inFlight = true
            }
            askGeneration += 1
            let gen = askGeneration
            let q = draft
            // BLUR NOW, not just at `dayCard`'s own call site (2026-08-30).
            // `askSurfaceShowing` is `answering && fieldFocused && !hasDraft
            // && !isRecording` — and right here `answering` is about to go
            // true while `draft` is about to go empty, so a commit that
            // leaves focus up satisfies it immediately and hides the ENTIRE
            // document column (turns + the live answer) for as long as focus
            // stays up, which used to be exactly this comment's fear stated
            // two callers away rather than fixed here. Invisible for a fast
            // on-device answer (the window closes before anyone notices) and
            // total for a slow one. Focus is never restored
            // automatically once the answer settles either (2026-08-30, see
            // the settle-time comment below) — a follow-up costs one tap on
            // the field now, the same as every tapped ask already required.
            fieldFocused = false
            draft = ""              // clear the field so a follow-up is ready
            // No placeholder doc while in flight (fix 2026-07-20): the old
            // `Insight("Thinking…")` painted the answer card's full tintDim
            // chrome around a word — an empty-looking navy card. The
            // breathing berry beside the question header (rendered whenever
            // `inFlight`, just above the GenRender) is the whole loading
            // state now; the first real content to appear IS the answer.
            answerStream.paint([])
            Task { @MainActor in
                // One guaranteed render pass with the skeleton visible
                // before any of `answer(q:)`'s own synchronous work runs
                // (2026-08-09) — `answering`/`inFlight` just flipped above,
                // but without this yield the state change and the heavy
                // call sit in the same run-loop turn, so nothing paints in
                // between on a corpus large enough for that work to take
                // real time.
                await Task.yield()
                var streamed = false
                let paintPartial: ([String]) -> Void = { partialDoc in
                    // Prose arriving live — paint each growing snapshot; the
                    // Insight breathes its dot while this fires (§2). A stale
                    // ask's partials never paint over a newer one.
                    guard gen == askGeneration else { return }
                    streamed = true
                    currentStreamed = true   // a real synthesis — keepable
                    proseStreaming = true
                    answerStream.paint(partialDoc)
                }
                // A DOCUMENT snapshot rather than streamed prose — the Today
                // brief's corpus half, painted while its live reads are still
                // out. `proseStreaming` so the settle below doesn't
                // typewriter-reveal a document the person is already reading;
                // deliberately NOT `currentStreamed`, which would offer the
                // Keep-this-text button over an answer that keeps as an ask.
                //
                // `painted` is what the settle actually reads (2026-08-14).
                // The line above claimed `proseStreaming` did that job, and it
                // never could: `proseStreaming` is reset to false in the
                // settle's own `withAnimation` BEFORE the reveal branch runs,
                // and that branch does not consult it in any case. So every
                // brief took the `stream(finalDoc)` arm — which starts by
                // clearing `els` — and the document the person had been
                // reading for several seconds BLANKED and re-typewrote itself
                // from zero. That is the "it streams for 20-25s and looks
                // broken" report, and it is a reveal bug, not a compose one.
                //
                // Deliberately its own flag rather than reusing `streamed`:
                // that one means "a live prose synthesis painted its way in",
                // which also marks the answer keepable as text. A document
                // snapshot is neither, and one name for both reads as a bug.
                var painted = false
                let paintDocument: ([String]) -> Void = { partialDoc in
                    guard gen == askGeneration else { return }
                    painted = true
                    proseStreaming = true
                    answerStream.paint(partialDoc)
                }
                // Cleared before the answer runs, so an answer no model wrote
                // (the scoring doc) never inherits the last turn's cloud badge.
                AskModel.markAnswered(cloud: false)
                let finalDoc = await answer(q, paintPartial, paintDocument)
                // A newer ask (or close) overtook this one — its answer owns
                // the stream now; this one retires silently.
                guard gen == askGeneration else { return }
                // What answered, read once (prd §833).
                cloudCurrent = AskModel.lastAnsweredInCloud
                // Prose already painted its way in; settle on the final text.
                // A lookup or the fallback never streamed, so reveal it with
                // the typewriter (unchanged behaviour).
                withAnimation(DS.Motion.standard) {
                    proseStreaming = false
                    inFlight = false
                }
                // The settle haptic is keyed to honesty (delight, 2026-07-21):
                // real content earns the tick, the "nothing matches" fallback
                // earns nothing — celebrating a miss would violate the
                // honesty rule. (A large away haul used to earn a berry
                // shower here too — retired 2026-08-11, user ruling: the
                // rain is pull-to-refresh's payoff alone.)
                if !docHasFallback(finalDoc) {
                    DSHaptic.success()
                }
                // A cheap deterministic ONE-LINER lands instantly (2026-07-22)
                // — a chip whose whole answer is a single Insight ("Nothing
                // overdue.", a status count) has nothing to assemble, so the
                // typewriter only adds a beat of latency before an answer the
                // person could already have read. A real composition (the day
                // brief, a rows doc) still streams module by module. `streamed`
                // marks a LIVE prose synthesis (paints as it arrives); this
                // handles the opposite end — the trivially-short deterministic
                // doc — and everything between still streams as before.
                // `painted` joins them (2026-08-14): a document already on
                // screen is SWAPPED for its finished self, never re-revealed.
                if streamed || painted { answerStream.paint(finalDoc) }
                else if isInstantDoc(finalDoc) { answerStream.paint(finalDoc) }
                else { answerStream.stream(finalDoc) }
                // THE SETTLE-TIME REFOCUS IS GONE (2026-08-30). It restored
                // `fieldFocused` for a TYPED ask so the keyboard "readied the
                // field for a follow-up" (2026-08-11, its own report: a
                // TAPPED chip's answer had the keyboard popping up over it
                // uninvited — `askedByTyping` existed to spare only the
                // person who already had it up). That fix was real and
                // stays: a tapped ask never got the keyboard back either way.
                // What nobody connected until today is that restoring focus
                // ALSO satisfies `askSurfaceShowing` (`answering &&
                // fieldFocused && !hasDraft && !isRecording && !inFlight`)
                // the instant it happens — `inFlight` had just gone false one
                // paragraph up, so this refocus was the LAST term flipping
                // true, and it hid the document column it had just finished
                // filling ("shows me and then refreshes back"). Restoring
                // focus automatically is retired — a follow-up costs one tap
                // on the field, same as it already did for every tapped ask.
            }
        }
    }
}

/// The send button's pointer tooltip, present only in its GLYPH-ONLY states —
/// empty field, or a live recording. With a draft the capsule already wears
/// the word "Ask", and a tooltip repeating a word that's on screen is noise.
/// A modifier rather than a ternary because `dsTooltip` takes a String: the
/// alternative is naming an empty one, which on Mac is a blank tooltip.

// MARK: - Placeholder helper

private extension View {
    @ViewBuilder
    func placeholder<P: View>(when show: Bool, @ViewBuilder _ placeholder: () -> P) -> some View {
        ZStack(alignment: .leading) {
            if show { placeholder() }
            self
        }
    }
}

/// One verb for the composer's foot key (prd §973) — what `footSlot` draws.
/// A value, so the foot holds ONE `AgentWideKey` whose content changes.
private struct FootVerb {
    var title: String? = nil
    var glyph: String? = nil
    var tone: AgentWideKey.Tone = .ink
    var spoken: String? = nil
    let act: () -> Void
}
