import SwiftUI

/// A Safe multisig thing's live queue card (2026-07-20, rebuilt 2026-07-30) —
/// the same shape as `ApprovalPrepareCard`: a read-only recheck, rendered only
/// once it's answered (no spinner theater).
///
/// The 2026-07-30 rebuild is about ONE idea: a Safe is the only object in this
/// app where other people act on your behalf and you wait on them. Every other
/// bridge is solo. So the queue is drawn as the PEOPLE it's waiting on — each
/// owner's own `WalletFace`, lit when they've signed and dim when they
/// haven't, yours marked — instead of the bare fraction "2 of 3", which says
/// nothing about who to go ask. Now that is a `SheetCard` named
/// Signatures, the fraction trailing its name, one row per owner in the From
/// rows' anatomy; the head sentence and the disc left the sheet. Names come from `WalletIngest.knownLabel`'s
/// existing chain (address-book name → linked contact → short hex), so a
/// person who has named their co-signers sees people, not hex.
///
/// Two facts the old card couldn't state, both cheap and both the kind almost
/// no interface surfaces: a same-nonce CONFLICT (a Safe executes exactly one
/// transaction per nonce, so signing this one may be wasted), and the door out
/// to the person's own Safe app — the one action this app deliberately can't
/// do, and until now had no way to hand off.
struct SafeQueueCard: View {
    let check: SafeBridge.Check
    /// True when `SafeSignBlock` renders directly below this card — i.e. this
    /// phone holds a signer key for a still-pending transaction.
    ///
    /// It suppresses the closing hand-off line, which is FALSE in exactly that
    /// case: signing really does happen here, and the block below says the
    /// true, narrower thing ("Casberi signs; it can't execute"). Shipped as
    /// both sentences stacked, the second contradicting the first. Defaults to
    /// false, so every other caller renders as before.
    var signable: Bool = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        // ONE BLOCK IN THE SHEET'S COLUMN: the queue is a
        // `SheetCard` named Signatures, the fraction its trailing figure, and
        // every owner a row in the From rows' anatomy — so it stands where
        // Account and From stand, instead of a head and a roster at their own
        // two sizes one column out.
        SheetCard(name: String(localized: "Signatures"), trailing: trailing) {
            switch check.status {
            case .pending:
                if check.readyToExecute {
                    statusLine(icon: "checkmark.circle", tone: DS.confirmInk,
                               text: "Fully signed — anyone can execute it now.")
                }
                roster
                if check.conflicts > 0 { conflictNote }
            case .executed:
                statusLine(icon: "checkmark.circle", tone: DS.confirmInk,
                           text: "Executed.")
                roster
            case .failed:
                statusLine(icon: "xmark.circle", tone: DS.destructiveInk,
                           text: "It ran on-chain and failed.")
                roster
            case .replaced:
                statusLine(icon: "arrow.triangle.2.circlepath", tone: DS.textTertiary,
                           text: "Replaced — another transaction executed at this position.")
            }
            // No "Open in Safe" and no hand-off footnote here:
            // the sheet's first tile is Safe.
        }
        // The sheet pads the column (s4) and the card its rows (s4): the rows
        // land at 36pt, where Account and From stand.
    }

    /// The figure beside the name: the fraction while it collects, else the
    /// state word. The disc that carried the fraction left the sheet with the Signatures block
    /// and was deleted with the Safe head.
    private var trailing: String? {
        switch check.status {
        case .pending(let have, let required):
            return required > 0 ? String(localized: "\(have) of \(required)") : nil
        case .executed: return String(localized: "Executed")
        case .failed: return String(localized: "Failed")
        case .replaced: return String(localized: "Replaced")
        }
    }

    // MARK: - The people

    /// One row per owner, in the From rows' anatomy (`DSPushRowLabel`, no
    /// chevron: a fact, not a door). Yours leads with the ask as its trailing
    /// fact in the attention ink, a signed row says when, a waiting
    /// row is dim.
    private var roster: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(check.roster) { signer in
                DSPushRowLabel(
                    title: Text(verbatim: signer.displayName),
                    subtitle: Text(verbatim: subtitle(signer)),
                    fact: signer.isYou && !signer.signed
                        ? Text("Waiting on you") : nil,
                    factTone: DS.attentionInk,
                    tint: signer.signed || signer.isYou ? DS.textPrimary : DS.textTertiary,
                    opens: false,
                    factFits: true
                ) {
                    WalletFace(address: signer.address, size: DS.Face.row, circular: true)
                        .opacity(signer.signed ? 1 : 0.38)
                        .overlay(alignment: .bottomTrailing) {
                            if signer.signed {
                                Image(systemName: "checkmark.circle.fill")
                                    .dsGlyph(.tick, weight: .bold)
                                    .foregroundStyle(DS.confirm)
                                    .background(Circle().fill(DS.page).padding(DS.Space.hair))
                                    .offset(x: 2, y: 2)
                            }
                        }
                }
                .frame(minHeight: DSFeed.headHeight)
            }
        }
    }

    private func subtitle(_ signer: SafeBridge.Signer) -> String {
        if signer.signed { return signedLabel(signer) }
        return signer.isYou ? String(localized: "You") : String(localized: "Waiting")
    }

    /// When they signed, relative — "2h ago". A confirmation with an
    /// unparseable stamp still counts as signed (the signature is the fact);
    /// it just doesn't claim a time it doesn't have.
    private func signedLabel(_ signer: SafeBridge.Signer) -> String {
        guard let at = signer.signedAt, at != .distantPast else {
            return String(localized: "Signed")
        }
        return String(localized: "Signed \(at.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))")
    }

    // MARK: - Conflict

    /// A Safe executes exactly one transaction per nonce. Two live at the
    /// same one means only one can ever land — so a signature spent on the
    /// loser is spent for nothing. Stated plainly, not as an alarm: it's a
    /// fact about how Safes work, not a sign anything is wrong.
    private var conflictNote: some View {
        HStack(alignment: .top, spacing: DS.Space.s2) {
            Image(systemName: "arrow.triangle.branch")
                .dsGlyph(.caption, weight: .regular)
                .foregroundStyle(DS.textSecondary)
                .frame(width: 18)
            Text(check.conflicts == 1
                 ? "Another transaction is queued at the same position — only one of the two can execute."
                 : "\(check.conflicts) other transactions are queued at the same position — only one of them can execute.")
                .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Bits

    private func statusLine(icon: String, tone: Color, text: LocalizedStringKey) -> some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: icon)
                .dsGlyph(.subhead, weight: .regular)
                .foregroundStyle(tone)
            Text(text)
                .dsText(.body20).foregroundStyle(tone)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // `doorRow` was HERE and is `DSDoorRow` (2026-09-01) — this
    // file's copy is the one the shared component was drawn from.
}

// MARK: - Signing, when this phone is an owner

/// The ask (`docs/specs/signer-spec.md` §9), drawn under the queue card it belongs
/// to rather than as a screen of its own — the pending transaction is already
/// on screen as a money receipt with a flat bottom edge (`MoneyReceipt` has
/// meant "still in the machine" by that edge), and the one thing
/// missing was a way to say yes.
///
/// **It draws nothing at all until the chain has answered**, and that is the
/// design rather than a loading state: every refusal in `SafeSigner` is read
/// from the chain, so a Sign button rendered optimistically would be a button
/// that might turn out to be a lie. `ApprovalPrepareCard`'s rule — no spinner
/// theater, render once it is answered.
///
/// **A refusal is a sentence, never a hidden button.** A co-signer that
/// silently declines is indistinguishable from one that is broken, and the
/// person's next move differs for every case: a threshold of 1 needs an
/// on-chain change, "not an owner" needs the address pasted into their other
/// wallet, and a hash mismatch needs them to not sign anywhere.
struct SafeSignBlock: View {
    /// Where the transaction came from. A landed row carries its
    /// ref and the service is asked by hash; a request in hand — from a
    /// paired app, or pasted — carries its fields, and the requester's own
    /// digest stands where the service's hash would.
    enum Source: Equatable {
        case landed(ref: String)
        case inHand(chainId: Int, safe: String, tx: SafeTransaction, requesterHash: [UInt8])
    }
    let source: Source
    /// For an in-hand request: who takes the 65 bytes. nil means the
    /// clipboard (tier 0); a paired app's sheet delivers them itself.
    var onSigned: ((String) -> Void)? = nil

    /// `wallet:safe:<seg>:<safeTxHash>` — the thing's own ref.
    init(sourceRef: String) {
        self.source = .landed(ref: sourceRef)
    }

    init(inHand chainId: Int, safe: String, tx: SafeTransaction, requesterHash: [UInt8],
         onSigned: ((String) -> Void)?) {
        self.source = .inHand(chainId: chainId, safe: safe, tx: tx, requesterHash: requesterHash)
        self.onSigned = onSigned
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ShellChrome.self) private var chrome

    @State private var phase: Phase = .checking
    @State private var signing = false
    /// What the transaction would do to the Safe's balances —
    /// asked in the check's `.task` once the refusals have passed, never in
    /// a body. nil while asking: nothing is drawn until it answers, the
    /// no-spinner-theater rule the block itself keeps.
    @State private var simulation: SafeSimulator.Outcome?
    /// Bumped by "Try again" on an unreachable chain. It is the
    /// check's `.task` id, so a retry re-runs the SAME read-from-chain check
    /// and nothing else — it never signs, and every refusal still stands.
    @State private var attempt = 0

    private enum Phase {
        case checking
        case ready(SafeSigner.Ready)
        case refused(SafeSigner.Refusal)
        case keyDestroyed
        case done
    }

    private var parts: (seg: String, hash: String)? {
        guard case .landed(let sourceRef) = source else { return nil }
        let bits = sourceRef.split(separator: ":", maxSplits: 3).map(String.init)
        guard bits.count == 4, bits[0] == "wallet", bits[1] == "safe" else { return nil }
        return (bits[2], bits[3])
    }

    /// The prepare for whichever source this is — one `Ready` either way.
    private func prepare() async -> Result<SafeSigner.Ready, SafeSigner.Refusal>? {
        switch source {
        case .landed:
            guard let parts else { return nil }
            return await SafeSigner.prepare(seg: parts.seg, safeTxHash: parts.hash)
        case .inHand(let chainId, let safe, let tx, let requesterHash):
            return await SafeSigner.prepare(chainId: chainId, safe: safe, tx: tx, requesterHash: requesterHash)
        }
    }

    var body: some View {
        Group {
            switch phase {
            case .checking:
                EmptyView()
            case .ready(let ready):
                readyBody(ready)
            case .refused(let refusal):
                // Only the refusals that are ABOUT this phone are worth a
                // sentence. "No key" and "nothing to do" are the ordinary
                // states of almost every Safe row in the corpus, and a
                // paragraph explaining them on each one is noise.
                if let sentence = sentence(for: refusal) {
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        Text(verbatim: sentence)
                            .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                        // The one refusal that is the NETWORK's, not the
                        // transaction's — a mismatch, a missing owner or a
                        // threshold of 1 is not answered by asking again.
                        if case .chainUnreadable = refusal {
                            DSSlabDoor(title: String(localized: "Try again"),
                                       systemImage: "arrow.clockwise", opens: false) {
                                phase = .checking
                                attempt += 1
                            }
                        }
                    }
                }
            case .keyDestroyed:
                DSProse.text("Re-enrolling Face ID erased this key. Make a new one in Safe.")
                    .dsText(.subhead15).foregroundStyle(DS.destructiveInk)
                    .fixedSize(horizontal: false, vertical: true)
            case .done:
                HStack(spacing: DS.Space.s2) {
                    Image(systemName: "checkmark.circle.fill").dsGlyph(.subhead)
                        .foregroundStyle(DS.confirm)
                    Text("Signed from this phone.")
                        .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                }
                .settleIn()
            }
        }
        .task(id: attempt) {
            // The key can be GONE rather than merely locked — `.biometryCurrentSet`
            // destroys the item when the enrolled set changes. Said here as well
            // as on the setup screen, because this is where somebody is standing
            // when they find out.
            // The other key may still sign, so it is asked first.
            let erased = SignerKey.presence() == .destroyed || SafeEnclaveKey.presence() == .destroyed
            guard SafeSigner.hasAnyKey, let verdict = await prepare() else { return }
            switch verdict {
            case .failure(.noKey) where erased, .failure(.notAnOwner) where erased:
                phase = .keyDestroyed
            case .success(let ready):
                phase = .ready(ready)
                simulation = nil
                simulation = await SafeSimulator.simulate(chainId: ready.chainId, safe: ready.safeAddress,
                                                          tx: ready.tx, reading: ready.reading)
            case .failure(let refusal): phase = .refused(refusal)
            }
        }
    }

    @ViewBuilder private func readyBody(_ ready: SafeSigner.Ready) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // WHAT IT DOES TO THE BALANCES, above the calls that
            // say how: the one question a signer asks first, answered by a
            // simulation of the Safe's own call — or a line saying why not.
            if let simulation { simulationBlock(simulation) }
            Text(verbatim: reading(ready))
                .dsText(.body20).foregroundStyle(Self.ink(for: ready.reading))
                .fixedSize(horizontal: false, vertical: true)
            // A LONE CALL IN ITS PROTOCOL'S WORDS: every value the
            // descriptor shows, then who wrote the words — they are the
            // protocol's, published to the Ethereum Foundation's registry,
            // not Casberi's and not checked by it.
            if case .described(let described) = ready.reading {
                describedLines(described)
            }
            // THE BATCH, ITEMISED (2026-09-07). A measurement found 96 of a real
            // Safe's last 100 transactions as `multiSend`, so this is not a
            // branch for an exotic case — it is the one most people meet.
            batchList(ready)
            // The co-signer's checks: an unlimited approval in
            // red words, then Details — the nonce, the EIP-712 Digest, the
            // Domain and Message Hashes, Raw transaction.
            SafeSignDetails(chainId: ready.chainId, safe: ready.safeAddress, tx: ready.tx,
                            calls: signCalls(ready), words: signWords(ready))
            // An N-of-N Safe is stated, never REFUSED over (the signer build's
            // amendment). Declining to sign here would be the lock itself: in
            // a 2-of-2 that names this phone, our refusal is what stops the
            // Safe reaching its threshold. So the honest move is to say what
            // is true and keep signing — and to say the opposite when the
            // transaction in front of us is the repair.
            if ready.standing.hasNoSpareOwner {
                Text(verbatim: ready.addsASpareOwner
                     ? String(localized: "This is the fix — the Safe gets an owner to spare.")
                     : String(localized: "This Safe needs every owner. Lose this phone and it's locked for good."))
                    .dsText(.subhead15)
                    .foregroundStyle(ready.addsASpareOwner ? DS.confirmInk : DS.destructiveInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // THE HERO VERB — the highest-stakes single act in the
            // app, wearing the identity the devnet Home panels set: the verb
            // at `price40` on the filled tile, the faceid disc saying how it
            // confirms. The reading above is information; this is the point.
            DSActVerb(title: signing ? String(localized: "Signing…")
                                     : String(localized: "Sign"),
                      glyph: "faceid",
                      busy: signing) {
                Task { await sign(ready) }
            }
        }
    }

    /// The calls the transaction makes: a batch's entries, else the one.
    private func signCalls(_ ready: SafeSigner.Ready) -> [(to: String, data: String)] {
        let batch = ready.reading.numberedCalls
        return batch.isEmpty ? [(ready.tx.to, ready.tx.data)] : batch.map { ($0.call.to, $0.call.data) }
    }

    /// The same calls in this block's own words, for Raw transaction.
    private func signWords(_ ready: SafeSigner.Ready) -> [String] {
        let batch = ready.reading.numberedCalls
        guard !batch.isEmpty else { return [reading(ready)] }
        return batch.map { sentence(for: $0.call, hash: ready.safeTxHash) }
    }

    /// What the calldata SAYS, or an honest refusal to say (§8.5). A fluent
    /// wrong summary is the one failure here that costs real money, so an
    /// unrecognised selector shows the four bytes and the hash instead of a
    /// guess.
    ///
    /// **Amounts stay in base units, and that is deliberate on this one
    /// screen.** Everywhere else in this app a figure is divided by its
    /// decimals and rounded for reading — `SafeBridge.describe` does exactly
    /// that for the feed row. Here the number is what somebody is about to
    /// authorize, an ERC-20's decimals are a property of a contract we have
    /// not read, and `Double` loses precision above 2^53 (which a wei figure
    /// crosses at 0.009 ETH). Precise and awkward beats pretty and slightly
    /// wrong; the money receipt above this block carries the readable
    /// version, and the unit is named in words so the two cannot be confused.
    ///
    /// It composes only from what `SafeCalldata` READ out of the bytes — never
    /// from the title or from the service's `dataDecoded`.
    private func reading(_ ready: SafeSigner.Ready) -> String {
        // A BATCH IS THE ONE READING THAT IS NOT ONE SENTENCE. It gets a
        // count here and a line per call below; the count is stated even
        // when the walk failed, because "a batch" with no number is the
        // uninformative refusal this pass exists to end.
        if case .batch(let calls) = ready.reading {
            guard !calls.isEmpty else {
                return String(localized: "Unread batch. Open it in Safe before signing.")
            }
            // A nested batch that walked is counted by its own calls.
            let unreadable = ready.reading.numberedCalls
                .filter { $0.call.reading.batchCalls.isEmpty && !$0.call.reading.isFullyReadable }.count
            let head = calls.count == 1
                ? String(localized: "A batch of 1 call.")
                : String(localized: "A batch of \(calls.count) calls.")
            guard unreadable > 0 else { return head }
            return unreadable == 1
                ? head + " " + String(localized: "1 call unread. Check it in Safe before signing.")
                : head + " " + String(localized: "\(unreadable) calls unread. Check them in Safe before signing.")
        }
        let said = sentence(for: ready.reading, to: ready.tx.to,
                            value: ready.tx.value, hash: ready.safeTxHash)
        // Its protocol's words, with something left out of them, are counted
        // unread as they would be inside a batch.
        guard case .described = ready.reading, !ready.reading.isFullyReadable else { return said }
        return said + " " + String(localized: "1 call unread. Check it in Safe before signing.")
    }

    /// A described call's labelled values and its author. Values stay
    /// verbatim — an amount whose decimals the descriptor does not name reads
    /// "N base units of …abcd", the rule `sentence(for:)` keeps for a plain
    /// transfer on this screen.
    @ViewBuilder private func describedLines(_ described: ClearSign.Reading) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            ForEach(Array(described.lines.prefix(Self.batchDrawCap).enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    Text(verbatim: line.label)
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    Spacer(minLength: DS.Space.s2)
                    Text(verbatim: line.value)
                        .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // The same display bound as a batch, and never a silent one: an
            // array argument can carry thousands of values.
            if described.lines.count > Self.batchDrawCap {
                let hidden = described.lines.count - Self.batchDrawCap
                DSProse.text("\(hidden) more aren't shown. Open your Safe app before signing.")
                    .dsText(.subhead15).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The drawn calls of a batch, one line each, and the count of any this
    /// list does not draw.
    ///
    /// **The cap is a display bound, never a silent one.** A batch longer than
    /// this states how many are not shown and sends the reader to the Safe
    /// app; nothing is simply absent. `SafeCalldata.maxBatchCalls` (512) is
    /// the decoder's own refusal bound and is a different number for a
    /// different reason — that one is "we did not understand these bytes",
    /// this one is "a phone screen cannot carry this many lines".
    private static let batchDrawCap = 25

    @ViewBuilder private func batchList(_ ready: SafeSigner.Ready) -> some View {
        let calls = ready.reading.numberedCalls
        if !calls.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                ForEach(Array(calls.prefix(Self.batchDrawCap)), id: \.position) { position, call in
                    batchRow(position: position, call: call, ready: ready)
                }
                if calls.count > Self.batchDrawCap {
                    let hidden = calls.count - Self.batchDrawCap
                    Text(verbatim: hidden == 1
                         ? String(localized: "1 more call hidden. Open it in Safe before signing.")
                         : String(localized: "\(hidden) more calls hidden. Open them in Safe before signing."))
                        .dsText(.subhead15).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// One call inside a batch. The number leads because a person checking a
    /// batch against their own Safe app is matching positions, and the
    /// delegatecall warning sits ABOVE the sentence rather than after it —
    /// what the call claims to do is not the point when it can rewrite the
    /// owner list regardless.
    @ViewBuilder private func batchRow(position: String, call: SafeCalldata.BatchCall,
                                       ready: SafeSigner.Ready) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Text(verbatim: position)
                .dsText(.label15).foregroundStyle(DS.textTertiary)
                .frame(minWidth: 16, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                if call.runsForeignCode {
                    // The sharpest fact this decoder can state. A delegatecall
                    // runs someone else's code in the SAFE's own storage, so
                    // it can rewrite owners and threshold whatever else the
                    // batch appears to do. Into a known MultiSend it is a
                    // nested batch, the ordinary shape, and is not this
                    // warning.
                    Text("Runs code as the Safe itself — it can change the owners.")
                        .dsText(.subhead15).foregroundStyle(DS.destructiveInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(verbatim: sentence(for: call, hash: ready.safeTxHash))
                    .dsText(.subhead15)
                    .foregroundStyle(Self.rowInk(for: call.reading))
                    .fixedSize(horizontal: false, vertical: true)
                // Its values, as a lone call draws them: who is paid, and any
                // amount the sentence had to leave out, are only here.
                if case .described(let described) = call.reading {
                    describedLines(described)
                }
            }
        }
    }

    /// One call of a batch. A DELEGATECALL sends nothing of its own.
    private func sentence(for call: SafeCalldata.BatchCall, hash: String) -> String {
        call.isDelegateCall
            ? words(for: call.reading, to: call.to, value: call.value, hash: hash)
            : sentence(for: call.reading, to: call.to, value: call.value, hash: hash)
    }

    /// What a call says it does, and what it sends along when the words don't
    /// name it.
    private func sentence(for reading: SafeCalldata, to: String,
                          value: String, hash: String) -> String {
        let said = words(for: reading, to: to, value: value, hash: hash)
        guard reading.leavesOutValue(value) else { return said }
        return said + " " + String(localized: "Sends \(value) wei to \(WalletStore.shortAddress(to)).")
    }

    /// One reading as one sentence, for a lone transaction and for a call
    /// inside a batch alike — ONE function, because two would eventually
    /// describe the same bytes two different ways depending on how deep they
    /// sat, and the batch is where a wrong summary is least likely to be
    /// noticed.
    private func words(for reading: SafeCalldata, to: String,
                       value: String, hash: String) -> String {
        switch reading {
        case .send:
            return String(localized: "Sends \(value) wei to \(WalletStore.shortAddress(to)).")
        case .rejection:
            return String(localized: "Cancels anything else at this position. Moves nothing.")
        case .erc20Transfer(let recipient, let amount):
            return String(localized: "Transfers \(amount) base units of \(WalletStore.shortAddress(to)) to \(WalletStore.shortAddress(recipient)).")
        case .erc20Approve(let spender, let amount):
            // A canonical spender is named: every CoW swap opens
            // with an approval to its relayer.
            let who = WalletIngest.canonicalName(for: spender).map { "\($0) (\(WalletStore.shortAddress(spender)))" }
                ?? WalletStore.shortAddress(spender)
            return String(localized: "Lets \(who) spend up to \(amount) base units of \(WalletStore.shortAddress(to)).")
        case .erc20IncreaseAllowance(let spender, let amount):
            // Added to what the spender may already take, so "more", never
            // "up to": the total is not in these bytes.
            let who = WalletIngest.canonicalName(for: spender).map { "\($0) (\(WalletStore.shortAddress(spender)))" }
                ?? WalletStore.shortAddress(spender)
            return String(localized: "Lets \(who) spend \(amount) more base units of \(WalletStore.shortAddress(to)).")
        case .erc20TransferFrom(let from, let recipient, let amount):
            // An NFT moves by this same call, its number where an amount
            // would stand, and the bytes don't say which contract this is.
            return String(localized: "Moves \(amount) base units, or NFT #\(amount), of \(WalletStore.shortAddress(to)) from \(WalletStore.shortAddress(from)) to \(WalletStore.shortAddress(recipient)).")
        case .addOwner(let owner, let threshold):
            return String(localized: "Adds \(WalletStore.shortAddress(owner)) as an owner and sets the threshold to \(threshold).")
        case .removeOwner(let owner, let threshold):
            return String(localized: "Removes \(WalletStore.shortAddress(owner)) as an owner and sets the threshold to \(threshold).")
        case .swapOwner(let old, let new):
            return String(localized: "Replaces owner \(WalletStore.shortAddress(old)) with \(WalletStore.shortAddress(new)).")
        case .changeThreshold(let threshold):
            return String(localized: "Changes how many signatures this Safe needs to \(threshold).")
        case .enableModule(let module):
            return String(localized: "Lets \(WalletStore.shortAddress(module)) move funds without any signature at all.")
        case .disableModule(let module):
            return String(localized: "Stops \(WalletStore.shortAddress(module)) from moving funds without a signature.")
        case .setGuard(let guardAddress):
            return String(localized: "Puts \(WalletStore.shortAddress(guardAddress)) in front of every transaction.")
        case .setFallbackHandler(let handler):
            return String(localized: "Makes \(WalletStore.shortAddress(handler)) answer all other calls, signature checks included.")
        case .changeMasterCopy(let code):
            return String(localized: "Replaces this Safe's code with \(WalletStore.shortAddress(code))'s.")
        case .delegateCall(let target):
            // The top-level twin of the batch row's warning,
            // with the target named, because it is the whole reading.
            return String(localized: "Runs other code as the Safe (\(WalletStore.shortAddress(target))); it can change owners.")
        case .batch(let calls):
            // Reached only for a batch NESTED inside a batch — the outer one
            // is answered by `reading(_:)` above, which draws the list. A
            // nested batch is named and counted, and its own calls are the
            // rows after it, numbered under it, so the outer positions stay
            // the ones a person is matching against their Safe app.
            guard !calls.isEmpty else {
                return String(localized: "Unread batch inside a batch. Open it in Safe.")
            }
            return calls.count == 1
                ? String(localized: "A batch of 1 call inside this one.")
                : String(localized: "A batch of \(calls.count) calls inside this one.")
        case .described(let described):
            // The protocol's own words. Its sentence when every
            // value in it could be stated, else its intent and the contract;
            // the lone-call body below adds the labelled values and who wrote
            // the words.
            if described.sentence == nil, let contract = described.contract {
                return String(localized: "\(described.intent) on \(contract).")
            }
            return described.headline.hasSuffix(".") ? described.headline : described.headline + "."
        case .undecoded(let selector):
            return String(localized: "Casberi can't read what this does. It calls \(selector) on \(WalletStore.shortAddress(to)). Hash \(hash).")
        }
    }

    /// The ink a reading is drawn in: a top-level DELEGATECALL in
    /// the destructive ink, any other change to who controls the Safe in the
    /// attention ink, an unreadable call in the attention ink, the rest
    /// plain. A batch's headline stays plain — its rows carry their own.
    static func ink(for reading: SafeCalldata) -> Color {
        switch reading {
        case .delegateCall: return DS.destructiveInk
        case .batch: return DS.textPrimary
        default:
            return reading.changesControl || !reading.isFullyReadable ? DS.attentionInk : DS.textPrimary
        }
    }

    /// The same rule for a call inside a batch, whose plain ink is the
    /// secondary one: anything unread or control-changing in the attention
    /// ink, a delegatecall reading in the destructive one.
    static func rowInk(for reading: SafeCalldata) -> Color {
        if case .delegateCall = reading { return DS.destructiveInk }
        return reading.isFullyReadable && !reading.changesControl ? DS.textSecondary : DS.attentionInk
    }

    // MARK: - The simulation

    /// The balance changes, or the reverted call, or why it was not
    /// simulated. ONE footnote under a simulated answer; none under a line
    /// that says it was not simulated, which has nothing to qualify.
    @ViewBuilder private func simulationBlock(_ outcome: SafeSimulator.Outcome) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            switch outcome {
            case .simulated(.changes(let lines)):
                if lines.isEmpty {
                    Text(verbatim: String(localized: "No balance of this Safe changes."))
                        .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                } else {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: Self.changeText(line))
                            .dsText(.body20).monospacedDigit()
                            .foregroundStyle(Self.changeInk(line))
                            .lineLimit(1)
                    }
                }
            case .simulated(.reverted(let reason)):
                Text(verbatim: reason.map { String(localized: "The simulation reverted: \($0)") }
                     ?? String(localized: "The simulation reverted."))
                    .dsText(.subhead15).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            case .notSimulated(let why):
                Text(verbatim: Self.notSimulatedLine(why))
                    .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "−12,000 USDC · …abcd" / "+3.1 ETH" — the app's one amount formatter,
    /// through the hide-balances gate (`WalletValue.token`, so Hide balances masks the
    /// figure and keeps the asset). A token line names its contract, because
    /// a symbol is whatever a token calls itself and "+12,000 USDC" from a
    /// look-alike is the one line on this screen a scam would write. A change
    /// that rounds to nothing carries no sign.
    static func changeText(_ line: SafeSimulation.Line) -> String {
        let sign = roundsAway(line.amount) ? "" : (line.amount < 0 ? "−" : "+")
        let base = sign + WalletValue.token(abs(line.amount), line.symbol)
        guard let contract = line.contract else { return base }
        return base + " · " + WalletStore.shortAddress(contract)
    }

    /// Out in the destructive ink, in in the confirm ink, a rounded-away
    /// change in neither.
    static func changeInk(_ line: SafeSimulation.Line) -> Color {
        if roundsAway(line.amount) { return DS.textSecondary }
        return line.amount < 0 ? DS.destructiveInk : DS.confirmInk
    }

    /// Below what `WalletIngest.format` can print (four decimals under one),
    /// a change reads "0.0000" — and a sign on that would claim a direction
    /// the figure cannot show.
    private static func roundsAway(_ amount: Double) -> Bool {
        abs(amount) < 0.00005
    }

    /// One line whatever the reason.
    static func notSimulatedLine(_ why: SafeSimulation.Skip) -> String {
        String(localized: "Not simulated")
    }

    private func sentence(for refusal: SafeSigner.Refusal) -> String? {
        switch refusal {
        case .noKey, .nothingToDo:
            return nil
        case .chainUnsupported:
            return String(localized: "Can't re-check the Safe on this chain, and won't sign unchecked.")
        case .thresholdTooLow(let threshold):
            return String(localized: "This Safe needs \(threshold) signature, so this key could spend alone. Set 2 first.")
        case .notAnOwner:
            return String(localized: "Not an owner yet. Add this address from your other wallet.")
        case .chainUnreadable:
            return String(localized: "Couldn't re-check on-chain. Retry.")
        case .proposalUnreadable:
            return String(localized: "Couldn't read this proposal well enough to sign it.")
        case .serviceThrottled(let until):
            // No "Try again": the gate answers every retry the same way until
            // the reset, so the door would be a control that cannot work.
            guard let until else {
                return String(localized: "Safe paused reads; not checked.")
            }
            return String(localized: "Safe paused reads until \(until.formatted(date: .abbreviated, time: .shortened)); not checked.")
        case .hashMismatch, .serviceHashMismatch, .requesterHashMismatch:
            return String(localized: "The Safe's hash doesn't match Casberi's. Sign it nowhere until you know why.")
        case .signerNotDeployed:
            return String(localized: "This phone's key isn't set up on the Safe yet. Finish it from your other wallet first.")
        case .signatureNotAccepted:
            return String(localized: "The Safe didn't accept this phone's signature.")
        case .paysRefund:
            return String(localized: "This pays a gas refund from the Safe. Propose it again from Safe.")
        }
    }

    private func sign(_ ready: SafeSigner.Ready) async {
        signing = true
        defer { signing = false }
        let outcome: SafeSigner.Outcome
        switch source {
        case .landed:
            guard let parts else { return }
            outcome = await SafeSigner.sign(seg: parts.seg, safeTxHash: parts.hash)
        case .inHand(let chainId, let safe, let tx, let requesterHash):
            outcome = await SafeSigner.sign(chainId: chainId, safe: safe, tx: tx, requesterHash: requesterHash)
        }
        switch outcome {
        case .posted:
            phase = .done
            SafeSigner.land(context: modelContext, ready: ready, posted: true)
            chrome.flash(String(localized: "Signed"), tone: .success)
        case .signedNotPosted(let signature, let status):
            phase = .done
            if let onSigned {
                // A paired app asked: it delivers the bytes, and
                // the row says the signature happened here.
                SafeSigner.land(context: modelContext, ready: ready, posted: true)
                onSigned(signature)
                return
            }
            // The signature EXISTS — a service outage must never throw away a
            // Face ID the person already gave, so it goes to the clipboard for
            // tier 0 (paste it into the Safe app) and lands as a thing.
            SafeSigner.land(context: modelContext, ready: ready, posted: status != 0)
            DSPasteboard.copySensitive(signature)
            chrome.flash(status == 0 ? String(localized: "Signed") : String(localized: "Signed, not sent to Safe"),
                         detail: String(localized: "Signature copied"),
                         tone: status == 0 ? .success : .failure)
        case .refused(let refusal):
            phase = .refused(refusal)
        case .keyRefused(let failure):
            phase = .refused(.noKey)
            chrome.flash(keySentence(failure), tone: .failure)
        case .enclaveRefused(let failure):
            phase = .refused(.noKey)
            chrome.flash(enclaveSentence(failure), tone: .failure)
        }
    }

    private func enclaveSentence(_ failure: SafeEnclaveKey.Failure) -> String {
        switch failure {
        case .signingRefused:
            return String(localized: "Face ID didn't unlock the Secure Enclave key.")
        case .noKey:
            return String(localized: "This phone's Secure Enclave key is gone.")
        default:
            return String(localized: "Couldn't sign with the Secure Enclave key on this device.")
        }
    }

    private func keySentence(_ failure: SignerKey.Failure) -> String {
        switch failure {
        case .locked:
            // The likeliest case by far is a cancelled prompt; the other is an
            // item invalidated because the biometric enrollment changed, which
            // the setup copy warned about. Neither is recoverable here.
            return String(localized: "Face ID didn't unlock the key.")
        case .missing:
            return String(localized: "This phone has no signing key.")
        case .selfCheck:
            return String(localized: "Signature wasn't this phone's. Discarded.")
        default:
            return String(localized: "Couldn't sign on this device.")
        }
    }
}
