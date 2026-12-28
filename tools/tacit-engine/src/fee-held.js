// THE FEE YOU WERE SHOWN IS THE MOST THE LEADER TAKES. Tacit's chain client
// asks its leader for the fee again for every merge and every proof and holds
// it to nothing, so a leader could name one fee on the page and take another
// out of a deposit, or out of a send's change. While a move is held, every fee
// the leader names passes here too: past the shown one and a fifth (the room
// the sweep fee has), or past Tacit's own ceiling, nothing more is merged or
// proved, and what was proved is not handed over.
import { leaderTerms, FEE_CEILING } from '../vendor/dapp/tacit-chain-client.js';

const held = new Set();

/// The chain client's `fetch`: every answer to `/fee` is read for the moves held.
export async function leaderFetch(url, init) {
  const r = await fetch(url, init);
  if (held.size && r.ok && /\/fee$/.test(String(url))) {
    const terms = await r.clone().json().then(leaderTerms, () => null);
    for (const h of held) if (terms && terms.fee > h.most) h.over = true;
  }
  return r;
}

/// The most a move may pay after `shown`, both in the chain's units.
export function feeMost(shown) {
  const most = shown + shown / 5n;
  return most < FEE_CEILING ? most : FEE_CEILING;
}

/// Runs `move(check)` with the leader held to `shown` (0x-hex): its fee is
/// read once more before anything, and `check` throws once one was over.
export async function feeHeld(client, shown, move) {
  if (!/^0x[0-9a-f]+$/i.test(shown ?? '')) throw Object.assign(new Error('no fee was shown'), { name: 'NothingQuoted' });
  const h = { most: feeMost(BigInt(shown)), over: false };
  const check = () => { if (h.over) throw Object.assign(new Error('the leader asks more than the fee shown'), { name: 'FeeRose' }); };
  held.add(h);
  try {
    await client.fee();
    check();
    const made = await move(check);
    check();
    return made;
  } catch (e) { check(); throw e; } finally { held.delete(h); }
}
