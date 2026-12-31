// Privacy Pools points: the notes the SDK found, as its `computePoints`
// takes them. The SDK owns the formula; this file only says, for each note,
// its status and when it stopped earning. Pure: no network, no clock.
//
// WHEN A SPENT NOTE STOPPED EARNING. 0xBow's site reads it from a bulk note
// index the engine does not hold. Here it is the creation time of the change
// note that the same send made: a send leaves its rest under the deposit's
// label, stamped at that block, so the newest later note under a label marks
// when the one before it was spent. A spend with no rest (all of a note sent,
// swapped or taken back) has no such mark: the note goes as "unknown", which
// the SDK counts nothing for. So the total is never above 0xBow's, and is
// below it by what such notes earned before they left.
//
// An exit (taken back) also counts only if its deposit was approved, which
// needs the pool-wide approved set: it is left out the same way.

const statusOf = (n) => String(n.status).toUpperCase();

export function pointsInputs(notes) {
  const byLabel = new Map();
  for (const n of notes) {
    const at = n.createdAtBlock == null ? null : BigInt(n.createdAtBlock);
    if (at === null) continue;
    const key = String(n.label).toLowerCase();
    (byLabel.get(key) ?? byLabel.set(key, []).get(key)).push(at);
  }
  const spentAt = (n) => {
    const own = n.createdAtBlock == null ? null : BigInt(n.createdAtBlock);
    if (own === null) return 'unknown';
    const later = (byLabel.get(String(n.label).toLowerCase()) ?? []).filter((t) => t > own);
    return later.length ? later.reduce((a, b) => (b < a ? b : a)) : 'unknown';
  };
  const out = [];
  for (const n of notes) {
    const status = statusOf(n);
    let aspStatus, spent = false;
    if (status === 'ACTIVE') aspStatus = 'approved';
    else if (status === 'PENDING') aspStatus = 'pending';
    else if (status === 'REJECTED') aspStatus = 'declined';
    else if (status === 'SPENT') { aspStatus = 'approved'; spent = true; }
    else if (status === 'EXITED' || status === 'EXIT_PENDING') { aspStatus = 'approved'; spent = true; }
    else continue;
    let value;
    try { value = BigInt(n.value); } catch { continue; }
    if (value <= 0n) continue;
    const exited = status === 'EXITED' || status === 'EXIT_PENDING';
    out.push({
      commitment: n.commitment,
      tokenId: String(n.tokenId),
      value,
      createdAt: n.createdAtBlock == null ? 0n : BigInt(n.createdAtBlock),
      spentAt: spent ? (exited ? 'unknown' : spentAt(n)) : null,
      aspStatus,
    });
  }
  return out;
}

// What the app shows: the total (claimable + under review + since the last
// epoch, in points-wei, 18 decimals), what it grows by a day, the early-rate
// multiplier range over notes still earning (basis points, null at 1×), and
// how many notes could not be counted.
export function pointsAnswer(summary) {
  const open = summary.notes.filter((n) => n.status === 'accruing' || n.status === 'activating');
  const bps = open.map((n) => n.cohortBps).filter((b) => b > 0);
  const max = bps.length ? Math.max(...bps) : 0;
  return {
    total: summary.total,
    pointsPerDay: summary.pointsPerDay,
    earlyRate: max > 10_000 ? { min: Math.min(...bps), max } : null,
    unknown: summary.notes.filter((n) => n.status === 'unknown-time').length,
    open: open.length,
  };
}
