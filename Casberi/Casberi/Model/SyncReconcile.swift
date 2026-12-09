import Foundation
import SwiftData

/// CloudKit sync (M1) can land the same thing twice — two devices insert it
/// before they've synced, and CloudKit has no unique constraint to stop it. This
/// collapses duplicates that share a `sourceRef` (the stable source identity
/// ingestion already dedupes on), keeping the earliest and removing the rest.
///
/// A manual capture (a typed note, a voice memo, a composer paste) has no
/// `sourceRef` — nothing ties it to a stable source identity — so it fell
/// through this reconciliation entirely; the same capture made just before a
/// sync landed could duplicate across devices with no cleanup. Below the
/// sourceRef pass, a second, deliberately narrow pass catches only an EXACT
/// title+content+kind+source match within a few seconds: tight enough that
/// it should only ever fire on the literal same capture racing, never on two
/// genuinely different things that happen to look alike — an over-eager
/// heuristic here would silently delete real, distinct user data, which is
/// worse than leaving a rare duplicate in place.
///
/// Inert until sync is on: nothing makes duplicates on a single local device, so
/// the guard returns immediately and this never touches the store pre-sync.
@MainActor
enum SyncReconcile {
    /// How close together two sourceRef-less captures with identical content
    /// must land to be treated as the same write racing across devices,
    /// rather than a coincidence.
    private static let exactMatchWindow: TimeInterval = 5

    /// Two passes, not one (2026-07-31 perf). This runs on the main actor at
    /// every launch, and its single unqualified `fetch` materialized the WHOLE
    /// corpus with every column — including `content`/`enrichedText`/`postText`,
    /// the heavy inline text — to read, for almost every row, one short string.
    /// The two passes want genuinely different columns, so asking for the union
    /// of them made the common case pay for the rare one: things WITH a
    /// sourceRef (every bridge row, i.e. nearly the entire corpus) `continue`
    /// before the text is ever touched, and only the ref-LESS handful (manual
    /// notes, voice memos, composer pastes) need it.
    ///
    /// Splitting them changes no outcome: the two groups never compare against
    /// each other, so running them separately is the same walk in two parts.
    ///
    /// OFF THE MAIN THREAD since 2026-12-09 (see the body): the chunked walk
    /// of 2026-09-01 (perf-spec P5.4) sliced the walk but still fetched the
    /// whole corpus as models on the main actor.
    static func dedupeBySourceRef(context: ModelContext) async {
        guard SharedStore.syncEnabled else { return }
        // **THE WALK IS OFF THE MAIN THREAD (2026-12-09).** The chunked walk
        // above (P5.4) sliced the WALK but not the FETCH: every row in the
        // corpus came back as a model on the main actor in one call, and a
        // Time Profiler trace on the owner's iPhone put it at 1.06 s, the
        // worst freeze of the launch. Both passes now read a context of
        // their own on a background task and hand back only the duplicates'
        // ids; the main thread fetches those few and deletes them.
        let container = context.container
        let window = exactMatchWindow
        let doomedIDs = await Task.detached(priority: .utility) { () -> [UUID] in
            Self.duplicateIDs(in: ModelContext(container), window: window)
        }.value
        guard !doomedIDs.isEmpty else { return }

        // Fetched fresh here, so every row is live at this point and nothing
        // below suspends (corollary 6's own condition).
        let ids = doomedIDs
        let doomed = (try? context.fetch(FetchDescriptor<Thing>(
            predicate: #Predicate<Thing> { ids.contains($0.id) }))) ?? []
        guard !doomed.isEmpty else { return }
        SpotlightIndex.remove(ids: doomed.map(\.id))
        for duplicate in doomed { context.delete(duplicate) }
        context.saveHonestly()
    }

    /// The two passes, on a context nothing else touches. Pass 1: the
    /// sourceRef duplicates, three columns, no text (`createdAt` is the sort
    /// key, and a sort on an unfetched property would fault every row back
    /// in). Pass 2: the ref-less captures, fully hydrated because the
    /// signature IS their text, scoped by predicate to the small set.
    nonisolated private static func duplicateIDs(in context: ModelContext,
                                                 window: TimeInterval) -> [UUID] {
        var refDescriptor = FetchDescriptor<Thing>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)])
        refDescriptor.propertiesToFetch = [\.id, \.sourceRef, \.createdAt]
        var seenRefs: Set<String> = []
        var out: [UUID] = []
        for thing in (try? context.fetch(refDescriptor)) ?? [] {
            guard let ref = thing.sourceRef, !ref.isEmpty else { continue }
            if seenRefs.contains(ref) { out.append(thing.id) } else { seenRefs.insert(ref) }
        }

        var looseDescriptor = FetchDescriptor<Thing>(
            predicate: #Predicate { $0.sourceRef == nil || $0.sourceRef == "" },
            sortBy: [SortDescriptor(\.createdAt, order: .forward)])
        looseDescriptor.propertiesToFetch = [
            \.id, \.createdAt, \.kind, \.source, \.title, \.content,
        ]
        var seenSignatures: [String: Date] = [:]
        for thing in (try? context.fetch(looseDescriptor)) ?? [] {
            // Nothing meaningful to compare (an empty note) — never collapse.
            guard !thing.title.isEmpty || !thing.content.isEmpty else { continue }
            let signature = "\(thing.kind.rawValue)|\(thing.source)|\(thing.title)|\(thing.content)"
            if let priorCreatedAt = seenSignatures[signature],
               abs(thing.createdAt.timeIntervalSince(priorCreatedAt)) < window {
                out.append(thing.id)
            } else {
                seenSignatures[signature] = thing.createdAt
            }
        }
        return out
    }
}
