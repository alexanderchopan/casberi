// PADDING (2026-12-11). A transaction's counts of note hashes, nullifiers and
// private logs are public, and unpadded they say which action ran: a send to
// one person, to five, a gas mint. Aztec v6.1.0's PXE pads them for a wallet
// that asks, through its `resolveExpirationAndPadding` hook, with random values
// that look like real ones. Aztec's own wallet guide (aztec-skill §4.8) makes
// it a rule for every wallet: pad each count up to a target other wallets
// share, each phase on its own, and publish the PXE's default expiry until
// wallets agree on another.
//
// No service publishes shared shapes yet, so the targets are the proposed
// fingerprint standard's tranches (§4.8, Options). Padding costs a little
// more gas, measured in the same simulation that sizes the fee.
//
// Pure: no Aztec import, so `scripts/aztec-padding-selftest.sh` runs it under
// plain node.

export const TRANCHES = [0, 4, 8, 16, 32, 64];
export const PER_TX = 64; // MAX_NOTE_HASHES_PER_TX = MAX_NULLIFIERS_PER_TX = MAX_PRIVATE_LOGS_PER_TX
const KINDS = ['noteHashes', 'nullifiers', 'privateLogs'];

export function tranche(n) {
  return TRANCHES.find(t => t >= n) ?? n;
}

// The padded counts for a transaction's real ones. A private-only transaction
// pads each count up to its tranche; one with public calls pads its two phases
// apart, because a revert drops the revertible half and its padding with it.
// Two phases that together pass the per-transaction maximum give back from
// the revertible half first, never below what is really there.
export function padCounts(min) {
  if (min.isPrivateOnlyTx) {
    const out = { isPrivateOnlyTx: true };
    for (const k of KINDS) out[k] = Math.min(PER_TX, tranche(min[k]));
    return out;
  }
  const nonRevertible = {}, revertible = {};
  for (const k of KINDS) {
    let a = tranche(min.nonRevertible[k]);
    let b = tranche(min.revertible[k]);
    if (a + b > PER_TX) b = Math.max(min.revertible[k], PER_TX - a);
    if (a + b > PER_TX) a = Math.max(min.nonRevertible[k], PER_TX - b);
    nonRevertible[k] = a;
    revertible[k] = b;
  }
  return { isPrivateOnlyTx: false, nonRevertible, revertible };
}

// The PXE's own default expiry (`roundDownTxExpirationTimestamp`, not exported
// by its package), kept so this wallet publishes what every wallet without a
// hook does: the biggest crowd until wallets agree on a standard.
export function defaultExpiry(anchor, max, lifetime) {
  const cap = anchor + BigInt(lifetime);
  if (max >= cap) return cap;
  let at = 0n;
  for (const d of [3600n, 1800n, 1n]) {
    if (at <= anchor) {
      const span = max - anchor;
      at = anchor + (span - span % d);
    }
  }
  if (at <= anchor) throw new Error('Expiration timestamp must be after the anchor block');
  return at;
}

// The hook itself, for `BrowserEmbeddedWallet.create(…, { pxe: { hooks } })`.
export function paddingHook(lifetime) {
  return async ({ anchorBlockTimestamp, maxExpirationTimestamp, minSideEffects }) => ({
    expirationTimestamp: defaultExpiry(BigInt(anchorBlockTimestamp), BigInt(maxExpirationTimestamp), lifetime),
    sideEffects: padCounts(minSideEffects),
  });
}
