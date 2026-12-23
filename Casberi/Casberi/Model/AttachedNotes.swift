import Foundation
import SwiftData
import Observation

/// One note written on a thing, as Notes lists it: what you wrote, and the
/// name of what it is on. Values only, never a `Thing` (`docs/liveness.md`).
struct AttachedNote: Identifiable, Equatable {
    enum Door: Equatable {
        /// A transaction, by its record's id.
        case thing(UUID)
        /// A contact, by the name Contacts lands on.
        case person(String)
        /// An app, by its seat.
        case app(String)
    }

    let id: String
    let scope: NotesScope
    let text: String
    /// What it is on: "Received 500 USDC from sam.eth", "Sam", "Venmo".
    let name: String
    let door: Door
}

/// **THE NOTES YOU WROTE ON THINGS, GATHERED (owner, 2026-12-23: "about not
/// folders").** A transaction's, a contact's and an app's note each live on
/// their own thing (`TransactionNotes`, `AddressBook.Entry.note`,
/// `AccountNotes`); Notes reads them here, so its scopes can say what a note
/// is about and All can list them after the notes written in Notes.
///
/// Read when the Notes page appears, never in a body: one defaults read per
/// store and one bounded fetch per transaction note. A note whose
/// transaction is no longer held is left out of the list and kept in its
/// store, so it is there when the record is read again.
@MainActor
@Observable
final class AttachedNotes {
    static let shared = AttachedNotes()

    /// The most notes of one kind the page lists.
    static let window = 200

    private(set) var notes: [AttachedNote] = []
    /// The about scopes that hold a note, in the scopes' own order.
    private(set) var scopes: [NotesScope] = []

    /// What the last read was given, so a sheet closing over the page can
    /// ask for another (`reload`).
    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var seats: [(id: String, name: String)] = []

    /// Read again as the page last asked: a note written on a sheet over
    /// Notes shows when the sheet closes. Nothing if the page never read.
    func reload() {
        guard let context else { return }
        refresh(in: context, seats: seats)
    }

    func refresh(in context: ModelContext, seats: [(id: String, name: String)]) {
        self.context = context
        self.seats = seats
        var out: [AttachedNote] = []

        // Transactions, newest first.
        var dated: [(Date, AttachedNote)] = []
        for (ref, text) in TransactionNotes.all().prefix(Self.window) {
            var fetch = FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref })
            fetch.fetchLimit = 1
            guard let thing = try? context.fetch(fetch).first, thing.isLive else { continue }
            dated.append((thing.capturedAt,
                          AttachedNote(id: "tx:" + ref, scope: .transactions, text: text,
                                       name: thing.title, door: .thing(thing.id))))
        }
        out += dated.sorted { $0.0 > $1.0 }.map(\.1)

        // People, the last one edited first.
        out += AddressBook.shared.all
            .filter { !($0.note ?? "").isEmpty }
            .sorted { $0.stamp > $1.stamp }
            .prefix(Self.window)
            .map { AttachedNote(id: "person:" + $0.id, scope: .people, text: $0.note ?? "",
                                name: $0.name, door: .person($0.name)) }

        // Apps you still have, by name.
        let names = Dictionary(seats.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        out += AccountNotes.all()
            .compactMap { seat, text in
                names[seat].map { AttachedNote(id: "app:" + seat, scope: .apps, text: text,
                                               name: $0, door: .app(seat)) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let held = Set(out.map(\.scope))
        let listed = NotesScope.allCases.filter { held.contains($0) }
        if out != notes { notes = out }
        if listed != scopes { scopes = listed }
    }
}
