#!/bin/zsh
[[ -n "${SELFTEST_LOCK_HELD:-}${CI:-}" || ! -x "${0%/*}/selftest-lock.sh" ]] || exec "${0%/*}/selftest-lock.sh" "$0" "$@"
# Casberi single-NFT approval self-test — runs the SHIPPED
# Casberi/Casberi/Model/NFTApproval.swift with a driver appended: which log is
# a one-token grant, whether getApproved's reply still names the spender (a
# clear never stands), the revoke's calldata, and the token number drawn.
# Pure, local, deterministic. Exit non-zero on failure.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Casberi/Casberi/Model/NFTApproval.swift"
[[ -f "$SRC" ]] || { echo "✗ $SRC not found"; exit 1; }

TMP=$(mktemp /tmp/nft-approval-selftest.XXXXXX).swift
trap 'rm -f "$TMP"' EXIT

cat "$SRC" > "$TMP"
cat >> "$TMP" <<'SWIFT'

// --- self-test driver (appended by scripts/nft-approval-selftest.sh) ---
var failures = 0
func expect<T: Equatable>(_ label: String, _ got: T, _ want: T) {
    if got == want { print("  \u{2713} \(label)") }
    else { print("  \u{2717} \(label): got \(got) want \(want)"); failures += 1 }
}

let topic0 = "0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925"
let owner = "0x000000000000000000000000" + "1111111111111111111111111111111111111111"
let spender = "0x000000000000000000000000" + "2222222222222222222222222222222222222222"
let id4021 = "0x" + String(repeating: "0", count: 61) + "fb5"

// Which log is a one-token grant.
expect("ERC-20 approval (three topics) is not one", NFTApproval.tokenWord(topics: [topic0, owner, spender]), nil)
expect("ERC-721 approval (four topics) carries its id",
       NFTApproval.tokenWord(topics: [topic0, owner, spender, id4021]),
       String(repeating: "0", count: 61) + "fb5")
expect("a short id word is refused", NFTApproval.tokenWord(topics: [topic0, owner, spender, "0x12"]), nil)

// Whether the grant stands.
let word = String(repeating: "0", count: 24) + "2222222222222222222222222222222222222222"
expect("getApproved names the spender: stands",
       NFTApproval.stands(reply: "0x" + word, spender: "0x2222222222222222222222222222222222222222"), true)
expect("checksummed spender still matches",
       NFTApproval.stands(reply: "0x" + word, spender: "0x2222222222222222222222222222222222222222".uppercased().replacingOccurrences(of: "0X", with: "0x")), true)
expect("getApproved names another: gone",
       NFTApproval.stands(reply: "0x" + word, spender: "0x3333333333333333333333333333333333333333"), false)
expect("a clear (zero address) never stands, even for a zero spender",
       NFTApproval.stands(reply: "0x" + String(repeating: "0", count: 64), spender: "0x" + String(repeating: "0", count: 40)), false)
expect("an empty reply is not an answer", NFTApproval.stands(reply: "0x", spender: "0x2222222222222222222222222222222222222222"), false)

// The revoke and the read.
let w = String(repeating: "0", count: 61) + "fb5"
expect("revoke is approve(address(0), id)",
       NFTApproval.revokeCall(tokenWord: w),
       "0x095ea7b3" + String(repeating: "0", count: 64) + w)
expect("state read is getApproved(id)", NFTApproval.stateCall(tokenWord: w), "0x081812fc" + w)

// The number drawn.
expect("small id in decimal", NFTApproval.number(tokenWord: w), "#4021")
expect("id zero", NFTApproval.number(tokenWord: String(repeating: "0", count: 64)), "#0")
expect("a hash-sized id is shortened",
       NFTApproval.number(tokenWord: "8f2a" + String(repeating: "7", count: 56) + "c41d"), "#…c41d")

if failures > 0 {
    print("\n\(failures) FAILURE(S)")
    exit(1)
} else {
    print("\nALL PASS — NFTApproval.swift")
}
SWIFT

swift "$TMP"
