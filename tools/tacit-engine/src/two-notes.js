// Starfish spends two notes at a time (its refusal: "not enough in two notes
// of the asset"), and says so only while proving. The most one spend can pay,
// in the token's units: the two largest unspent notes, less the fee, at the
// pool's rate. A thousandth is held back for rounding. `fee` is /fee's entry:
// `pool` units against `shares`, the spend fee in shares.
export function twoNoteMax(notes, asset, fee) {
  const held = notes.filter((n) => Number(n.asset) === Number(asset) && n.spent == null)
    .map((n) => BigInt(n.value)).sort((a, b) => (a < b ? 1 : a > b ? -1 : 0));
  const shares = BigInt(fee.shares), pool = BigInt(fee.pool);
  const two = (held[0] ?? 0n) + (held[1] ?? 0n) - BigInt(fee.fee ?? 0);
  if (held.length <= 2 || two <= 0n || shares <= 0n) return null;
  return two * pool / shares * 999n / 1000n;
}
