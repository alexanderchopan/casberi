// A SCAN IN STRETCHES (user, 2026-12-01: "my tacit balance isn't showing up").
// Wraps a leader's `notes` so one scan tries at most `upTo` notes from
// `from`: the page's total is said to end there, so the wallet's scan stops
// at it. `seen()` is the chain's real total, null before a page answered.
//
// THE NEXT PAGES ARE ALREADY ON THEIR WAY (user, 2026-12-04): each page is a
// round trip, through Tor on a phone, so while one is opened the next `AHEAD`
// are asked for, never past the stretch or the list's end. As Tacit's own
// page has read since 2026-12-03.
export const AHEAD = 3;
export function stretched(notes, from, upTo) {
  let total = null;
  const cap = Number(upTo) > 0 ? (Number(from) || 0) + Number(upTo) : Infinity;
  const coming = new Map();
  const ask = (at, limit) => notes(at, Math.min(limit, cap - at));
  return {
    seen: () => total,
    notes: async (at, limit) => {
      if (at >= cap) return { from: at, leaves: [], memos: [], next: at, total: at };
      const early = coming.get(at);
      coming.delete(at);
      // A page asked early that failed is asked again, once, in its turn.
      const page = (early && await early) || await ask(at, limit);
      total = Number(page.total);
      // Only where pages come whole: a leader that sends fewer than asked
      // starts its next page somewhere else.
      if (page.leaves.length === limit && page.next === at + limit) {
        for (let i = 0, next = page.next; i < AHEAD && next < Math.min(total, cap); i++, next += limit) {
          if (!coming.has(next)) coming.set(next, ask(next, limit).catch(() => null));
        }
      }
      return page.total > cap ? { ...page, total: cap } : page;
    },
  };
}
