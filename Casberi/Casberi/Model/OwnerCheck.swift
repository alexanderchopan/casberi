import LocalAuthentication
import os

/// The device owner, as money asks for them (security review 2026-12-18):
/// Face ID or Touch ID wherever either is set up, and the passcode only on
/// a phone with neither. A passcode seen over a shoulder must not spend,
/// reveal a key or move the account; the device keys already hold to this
/// (`SafeEnclaveKey`, "a passcode fallback would let anyone holding an
/// unlocked phone sign").
///
/// **Locked out is still set up.** After five failed faces iOS answers
/// "biometry locked out", and a check that read that as "no biometry" handed
/// the passcode holder the very prompt this exists to refuse. Locked out,
/// the answer is no until a face unlocks it again.
enum OwnerCheck {
    /// Whether this phone has Face ID or Touch ID set up, locked out or not.
    static func hasBiometry(_ context: LAContext) -> Bool {
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) { return true }
        return (error as? LAError)?.code == .biometryLockout
    }

    /// Asks once; true when the owner said yes. With biometrics set up there
    /// is no "Enter Passcode" button, and a lockout is a no.
    static func ask(_ context: LAContext = LAContext(), reason: String) async -> Bool {
        waiting.withLock { $0 = nil }
        if hasBiometry(context) {
            context.localizedFallbackTitle = ""
            guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
                  (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) == true
            else { return false }
            return await enrolmentSettled(context.domainState.biometry.stateHash)
        }
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil),
              (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
        else { return false }
        // Face ID taken away is an enrolment change too (Fable review
        // 2026-12-19): a thief with the passcode could reset Face ID rather
        // than add a face. A phone that never had Face ID keeps no hash, so
        // it never waits.
        guard let known = OwnerMarks.get(OwnerMarks.faces), !known.isEmpty else { return true }
        return await enrolmentSettled(Data("no biometry".utf8))
    }

    // MARK: - A new face waits (security review 2026-12-18)

    /// **A FACE ADDED SINCE IS NOT YET THE OWNER.** Someone holding the
    /// passcode can enrol their own face, and then every Face ID here is
    /// theirs. The set of enrolled faces is remembered (its hash, in this
    /// phone's Keychain); after it changes, money and keys wait 48 hours,
    /// the same wait recovery onto this phone takes, and then the new set
    /// is the owner's.
    ///
    /// The 48 hours are the network's (`MoneyWait`). A change seen with no
    /// connection is marked at once and starts counting when a block's time
    /// is first read; until one is, the answer is no.
    static let enrolmentWait: TimeInterval = 48 * 60 * 60
    /// A change that is marked and not dated yet.
    private static let undated = "seen"
    /// What the last ask was refused for, when it was the wait.
    private static let waiting = OSAllocatedUnfairLock<String?>(initialState: nil)

    private static func enrolmentSettled(_ hash: Data?) async -> Bool {
        guard let hash else { return true }
        let now = hash.base64EncodedString()
        guard let known = OwnerMarks.get(OwnerMarks.faces), !known.isEmpty else {
            OwnerMarks.set(now, for: OwnerMarks.faces)
            return true
        }
        let mark = OwnerMarks.get(OwnerMarks.facesChanged) ?? ""
        if known == now {
            if !mark.isEmpty { OwnerMarks.set("", for: OwnerMarks.facesChanged) }
            return true
        }
        if mark.isEmpty { OwnerMarks.set(undated, for: OwnerMarks.facesChanged) }
        guard let clock = await YourAccountChain.latestBlockTime() else {
            waiting.withLock { $0 = String(localized: "Face ID changed on this iPhone. Connect to the internet and try again.") }
            return false
        }
        switch MoneyWait.step(started: MoneyWait.start(mark), clock: clock, wait: enrolmentWait) {
        case .starts(let until):
            OwnerMarks.set(MoneyWait.raw(clock), for: OwnerMarks.facesChanged)
            waiting.withLock { $0 = words(until) }
            return false
        case .holds(let until):
            waiting.withLock { $0 = words(until) }
            return false
        case .over:
            OwnerMarks.set(now, for: OwnerMarks.faces)
            OwnerMarks.set("", for: OwnerMarks.facesChanged)
            return true
        }
    }

    private static func words(_ opens: Date) -> String {
        String(localized: "Face ID changed on this iPhone, so this opens \(MoneyWait.said(opens)).")
    }

    /// The words for a no that was the wait, not a declined face.
    static var waitWords: String? { waiting.withLock { $0 } }
}
