import LocalAuthentication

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
        if hasBiometry(context) {
            context.localizedFallbackTitle = ""
            guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
                  (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) == true
            else { return false }
            return enrolmentSettled(context.domainState.biometry.stateHash)
        }
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil),
              (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
        else { return false }
        // Face ID taken away is an enrolment change too (Fable review
        // 2026-12-19): a thief with the passcode could reset Face ID rather
        // than add a face. A phone that never had Face ID keeps no hash, so
        // it never waits.
        guard let known = TokenVault.get(hashKey), !known.isEmpty else { return true }
        return enrolmentSettled(Data("no biometry".utf8))
    }

    // MARK: - A new face waits (security review 2026-12-18)

    /// **A FACE ADDED SINCE IS NOT YET THE OWNER.** Someone holding the
    /// passcode can enrol their own face, and then every Face ID here is
    /// theirs. The set of enrolled faces is remembered (its hash, in this
    /// phone's Keychain); after it changes, money and keys wait 48 hours,
    /// the same wait recovery onto this phone takes, and then the new set
    /// is the owner's.
    static let enrolmentWait: TimeInterval = 48 * 60 * 60
    private static let hashKey = "ownerCheck.biometry.hash"
    private static let changedKey = "ownerCheck.biometry.changedAt"

    /// When a changed set of faces is trusted; nil when nothing waits.
    static var enrolmentOpens: Date? {
        guard let raw = TokenVault.get(changedKey), let t = Double(raw) else { return nil }
        let opens = Date(timeIntervalSince1970: t).addingTimeInterval(enrolmentWait)
        return opens > .now ? opens : nil
    }

    private static func enrolmentSettled(_ hash: Data?) -> Bool {
        guard let hash else { return true }
        let now = hash.base64EncodedString()
        guard let known = TokenVault.get(hashKey), !known.isEmpty else {
            TokenVault.set(now, for: hashKey)
            return true
        }
        if known == now {
            TokenVault.set("", for: changedKey)
            return true
        }
        if let raw = TokenVault.get(changedKey), let t = Double(raw) {
            guard Date.now.timeIntervalSince1970 - t >= enrolmentWait else { return false }
            TokenVault.set(now, for: hashKey)
            TokenVault.set("", for: changedKey)
            return true
        }
        TokenVault.set(String(Date.now.timeIntervalSince1970), for: changedKey)
        return false
    }

    /// The words for a no that was the wait, not a declined face.
    static var waitWords: String? {
        enrolmentOpens.map {
            String(localized: "Face ID changed on this iPhone, so this opens \($0.formatted(date: .abbreviated, time: .shortened)).")
        }
    }
}
