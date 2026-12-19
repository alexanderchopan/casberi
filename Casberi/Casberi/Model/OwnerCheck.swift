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
            guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return false }
            return (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) == true
        }
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }
}
