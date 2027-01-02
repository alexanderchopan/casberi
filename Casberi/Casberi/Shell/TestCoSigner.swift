#if DEBUG && targetEnvironment(simulator)
import Foundation
import P256K

/// **A CO-SIGNER FOR THE TEST ACCOUNT.** Tacit, Starfish and the Tide Pool open
/// with a co-signer's signature, which a run with nobody there can't ask a
/// wallet for. While a run (`PhoneTests.runs`) is on one of those rows, one key
/// is named as the account's co-signer and signs for it; on any other row the
/// account has none, so a move that would pass to a co-signer's wallet doesn't.
///
/// Only on a simulator, only in a run, and a run on the real networks is the
/// throwaway test account's alone (`PhoneTests.realRun`). The key is derived
/// from that account's private root, so the accounts it opens are found again
/// for as long as the root is, and nothing new is stored. It is never an owner
/// of the account: it can sign nothing that moves the account's own money.
@MainActor
enum TestCoSigner {
    enum Failure: Error { case noRoot, curve, notMine }

    private static var wanted = false
    static var isOn: Bool { wanted && PhoneTests.runs }

    /// Called before each row: on for the ones a co-signer opens. A row that
    /// spends what is in there reads it first, which takes minutes over Tor; one
    /// that puts money in opens the account by itself, as its page does.
    static func ready(for id: String) async {
        // A rehearsal fills the sample co-signer's accounts, so it stays that one.
        wanted = !MoneyRehearsal.isOn && ["tide-", "tacit-", "sf-"].contains { id.hasPrefix($0) }
        guard let address else { return }
        let began = Date()
        func say(_ what: String) { NSLog("forkRun| co-signer | %@ after %ds", what, Int(Date().timeIntervalSince(began))) }
        if id == "tacit-join" { await TacitAccount.shared.readFarms(); say("\(TacitAccount.shared.farms?.pools.count ?? 0) farms") }
        guard ["tide-out", "tacit-claim", "tacit-leave"].contains(id) else { return say("on") }
        // Given up on when the run asks for something else, or after eleven
        // minutes: one read that never ended held up every row behind it.
        // What a scan found by then is kept, so the next one goes on from it.
        let work = Task { @MainActor in
            // The pool's shares are Starfish's: the account opens, unread.
            await TacitAccount.shared.open(coSigner: address, forMove: id == "tide-out")
            say(TacitAccount.shared.isMine ? "Tacit read" : "Tacit not read")
            guard id == "tide-out" else { return }
            await TacitStarfish.shared.read(coSigner: address)
            say("\(TacitTide.shared.held.count) pool shares")
        }
        let over = Flag()
        Task { @MainActor in await work.value; over.on = true }
        let file = URL.temporaryDirectory.appending(path: "fork-next.txt")
        while !over.on {
            if Date().timeIntervalSince(began) > 660 || FileManager.default.fileExists(atPath: file.path) { work.cancel(); return say("given up on") }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private final class Flag { var on = false }

    private static var kept: String?
    /// Its address, or nil when this is no run of the tests.
    static var address: String? {
        guard isOn else { return nil }
        if let kept { return kept }
        kept = (try? key()).flatMap { SignerKey.ethereumAddress(uncompressedPublicKey: [UInt8]($0.publicKey.dataRepresentation)) }
        return kept
    }

    private static func key() throws -> P256K.Recovery.PrivateKey {
        guard let id = PrivateRootKey.currentID, var root = PrivateRootKey.root(id) else { throw Failure.noRoot }
        defer { for i in root.indices { root[i] = 0 } }
        var k = Keccak256.hash(Array("casberi test co-signer v1".utf8) + root)
        defer { for i in k.indices { k[i] = 0 } }
        return try P256K.Recovery.PrivateKey(dataRepresentation: Data(k), format: .uncompressed)
    }

    /// 65 bytes, r ‖ s ‖ v, as a wallet answers; the same for the same digest.
    static func sign(_ digest: [UInt8], as signer: String) throws -> [UInt8] {
        guard let address, address.caseInsensitiveCompare(signer) == .orderedSame else { throw Failure.notMine }
        let compact = try key().signature(for: HashDigest(digest)).compactRepresentation
        let signature = [UInt8](compact.signature) + [UInt8(27 + compact.recoveryId)]
        guard signature.count == 65, EcRecover.address(digest: digest, signature: signature)?.caseInsensitiveCompare(signer) == .orderedSame else { throw Failure.curve }
        return signature
    }
}
#endif
