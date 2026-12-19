import Foundation

/// A private-money diagnostic, written in Debug builds only (security review
/// 2026-12-18): these lines name amounts, hashes and address tails, and a
/// Release sysdiagnose would tie the phone to its private sends. A function
/// rather than `#if DEBUG` at each line, because `private-money-selftest.sh`
/// rightly refuses any `#if DEBUG` in a mainnet step's file.
func privateLog(_ format: String, _ args: CVarArg...) {
    #if DEBUG
    withVaList(args) { NSLogv(format, $0) }
    #endif
}
