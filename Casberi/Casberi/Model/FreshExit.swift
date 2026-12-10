import Foundation
import P256K

/// **A PRIVATE EXIT TO A FRESH ADDRESS (the app half of `FreshExitPick`).**
///
/// Railgun's take-back and Tacit's back-to-public may pay a new address of
/// yours instead of the account that shielded, so the chain does not show the
/// deposit and the exit on one address. Railgun's goes through a broadcaster
/// (or a fresh sender paid from your private ETH), Tacit's leader pays out at
/// its own cost, so the new address needs no gas.
///
/// - **ON (the owner, 2026-12-10: "ship it anyways").** Shipped before a
///   real exit had gone this way; the first one on the owner's phone is the
///   measurement. DEBUG keeps `-freshExit YES|NO` to draw either branch.
/// - **Picked, then committed.** `pick` walks the exit range for an address
///   never used (`FreshExitPick.verdict`), its key derived and made to sign.
///   `commit`, just before anything is proved, reads it all again, books the
///   index on this phone (never handed out twice) and watches the address,
///   so Home counts it the moment the money lands.
/// - **Its key is yours to take.** Export keys lists every booked exit
///   address (`exportable`), as it lists a funded receive address.
@MainActor
enum FreshExit {

    /// The one switch.
    static var enabled: Bool {
        #if DEBUG
        UserDefaults.standard.object(forKey: "freshExit") as? Bool ?? true
        #else
        true
        #endif
    }

    struct Picked: Equatable {
        let index: UInt32
        let address: String
        let root: String
    }

    enum Failure: Error, Equatable {
        case off, noFresh, watchFull, changed
    }

    // MARK: - The book

    private static let bookKey = "freshExit.book.v1"

    static var book: [FreshExitPick.Booked] {
        UserDefaults.standard.data(forKey: bookKey)
            .flatMap { try? JSONDecoder().decode([FreshExitPick.Booked].self, from: $0) } ?? []
    }

    private static func keep(_ booked: FreshExitPick.Booked) {
        var all = book
        all.append(booked)
        guard let data = try? JSONEncoder().encode(all) else { return }
        DefaultsWrite.set(data, forKey: bookKey)
    }

    /// An exit address this phone booked.
    static func isExit(_ address: String) -> Bool {
        let lower = address.lowercased()
        return book.contains { $0.address.lowercased() == lower }
    }

    /// Every booked exit address as Export keys lists a fresh address.
    static var exportable: [FreshAddress.Entry] {
        book.map { FreshAddress.Entry(index: $0.index, address: $0.address, made: $0.at, state: .waiting,
                                      root: $0.root, chainId: FreshTx.railgunChain, symbol: nil) }
    }

    // MARK: - Pick and commit

    /// A new address no exit, send or name has touched, its key made and
    /// signing. `tokens` are the contracts asked about beside ETH (the one
    /// the exit pays, at least).
    static func pick(tokens: [String]) async throws -> Picked {
        guard enabled else { throw Failure.off }
        guard let network = PrivacyNetwork.forChain(FreshTx.railgunChain) else { throw Failure.noFresh }
        let root = try PrivateRootKey.ensure()
        let booked = book
        var index = FreshExitPick.nextIndex(booked, root: root)
        var walked: [FreshExitPick.Facts] = []
        walk: for _ in 0..<FreshExitPick.walkLimit {
            let f = await facts(index, root: root, tokens: tokens, network: network)
            walked.append(f)
            switch FreshExitPick.verdict(f, book: booked) {
            case .skip: index += 1
            case .use, .unknown: break walk
            }
        }
        guard case .use(let i, let address) = FreshExitPick.first(walked, book: booked) else {
            NSLog("freshExit| no pick | %d walked", walked.count)
            throw Failure.noFresh
        }
        NSLog("freshExit| picked | %u | %@", i, AddressTail.short(address))
        return Picked(index: i, address: address, root: root)
    }

    /// Just before the exit is proved: the address read again (still unused,
    /// still signing), booked, and watched so Home counts it. Throws, and
    /// nothing is sent, when any of it fails.
    static func commit(_ picked: Picked, to destination: String, place: String, tokens: [String]) async throws {
        guard enabled else { throw Failure.off }
        guard FreshExitPick.paysPicked(to: destination, picked: picked.address) else { throw Failure.changed }
        guard let network = PrivacyNetwork.forChain(FreshTx.railgunChain) else { throw Failure.noFresh }
        let f = await facts(picked.index, root: picked.root, tokens: tokens, network: network)
        guard FreshExitPick.verdict(f, book: book) == .use(index: picked.index, address: picked.address) else {
            NSLog("freshExit| commit refused | %u", picked.index)
            throw Failure.changed
        }
        let store = WalletStore.shared
        guard store.canWatchMore || store.addresses.contains(where: { WalletWatch.sameAddress($0.address, picked.address) }) else {
            throw Failure.watchFull
        }
        keep(.init(index: picked.index, address: picked.address, root: picked.root, place: place, at: .now))
        let outcome = store.outcome(ofAdding: picked.address, label: String(localized: "New address · \(place)"))
        guard outcome == .added || outcome == .alreadyWatching else { throw Failure.watchFull }
        NSLog("freshExit| committed | %@ | %u | %@", place, picked.index, AddressTail.short(picked.address))
    }

    /// What is known of exit index `index`: its address, that its key signs,
    /// and what Ethereum says it sent and holds (each on its own circuit).
    private static func facts(_ index: UInt32, root: String, tokens: [String], network: PrivacyNetwork) async -> FreshExitPick.Facts {
        let address = try? FreshSigner.address(index, root: root)
        let signs = address.map { signsAs($0, index: index, root: root) } ?? false
        guard let address else {
            return .init(index: index, address: nil, signs: false, nonce: nil, held: nil, named: false)
        }
        let named = AddressBook.shared.entry(for: address) != nil
            || WalletStore.shared.addresses.contains { WalletWatch.sameAddress($0.address, address) }
        let isolated = address.lowercased()
        let nonce = await IngestSupport.$torIsolation.withValue(isolated) {
            try? await PrivateRPC.decimal(network, "eth_getTransactionCount", [address, "latest"])
        }.flatMap { Int($0) }
        var held: [Decimal]? = []
        let wei = await IngestSupport.$torIsolation.withValue(isolated) {
            try? await PrivateRPC.decimal(network, "eth_getBalance", [address, "latest"])
        }
        if let wei, let value = Decimal(string: wei) { held?.append(value) } else { held = nil }
        for token in Set(tokens.map { $0.lowercased() }) where held != nil && PrivateMoney.isAddress(token) {
            if let units = try? await PrivateRPC.tokenBalance(network, token: token, of: address), let value = Decimal(string: units) {
                held?.append(value)
            } else {
                held = nil
            }
        }
        return .init(index: index, address: address, signs: signs, nonce: nonce, held: held, named: named)
    }

    /// The key made again signs a digest, and its public key is `address`.
    private static func signsAs(_ address: String, index: UInt32, root: String) -> Bool {
        guard let k = try? FreshSigner.key(index, root: root),
              (try? k.signature(for: HashDigest(Array(repeating: 0x5a, count: 32)))) != nil else { return false }
        return SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8](k.publicKey.dataRepresentation))?.lowercased() == address.lowercased()
    }

    /// Said in the sheet's attention ink.
    static func words(_ error: Error) -> String {
        switch error as? Failure {
        case .off?: String(localized: "A new address isn't switched on. Nothing was sent.")
        case .watchFull?: String(localized: "You watch five wallets already, so a new address wouldn't count on Home. Nothing was sent.")
        case .changed?: String(localized: "The new address changed before it was used. Nothing was sent. Try again.")
        case .noFresh?, nil: String(localized: "No new address could be checked. Nothing was sent.")
        }
    }
}
