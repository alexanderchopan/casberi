// A SCAN IN STRETCHES (user, 2026-12-01: "my tacit balance isn't showing up").
// Wraps a leader's `notes` so one scan tries at most `upTo` notes from
// `from`: the page's total is said to end there, so the wallet's scan stops
// at it. `seen()` is the chain's real total, null before a page answered.
export function stretched(notes, from, upTo) {
  let total = null;
  const cap = Number(upTo) > 0 ? (Number(from) || 0) + Number(upTo) : Infinity;
  return {
    seen: () => total,
    notes: async (at, limit) => {
      if (at >= cap) return { from: at, leaves: [], memos: [], next: at, total: at };
      const page = await notes(at, Math.min(limit, cap - at));
      total = Number(page.total);
      return page.total > cap ? { ...page, total: cap } : page;
    },
  };
}
