// Which notes are spent, from the leader's WHOLE list, the same for every
// wallet: a note of yours is never asked about on its own, which would tell the
// leader every note you hold. The list only grows, so what was read is kept
// while the page lives and a later read asks for what is new.
const kept = new Map();

export async function spentList(w, get, chain) {
  w.nullifiersKeep(kept.get(chain) ?? '');
  const set = await w.syncNullifiers({ nullifiers: (from, limit) => get(`/nullifiers?from=${from}&limit=${limit}`) });
  if (!set) throw Object.assign(new Error('the chain\'s spent list could not be read just now'), { name: 'Leader' });
  kept.set(chain, w.nullifiersKept());
  return set;
}
