// The Tide Pool (2026-12-26): Tacit's private pool of trading pairs, held by the
// same Starfish keys. ETH goes in and becomes a share of the TAC/ETH or
// SPX/ETH pair; that share earns the pair's swap fees and is private once in.
//
// Joining is one transaction from your account, handed to Casberi as a
// Starfish deposit is. Leaving sends none: the share is paid to a one-time
// box whose address is the hash of its terms (who is paid, the least, by
// when), and Tacit's relay turns it into ETH for your account.
import { configureV2Wallet, v2WalletFactory } from 'tide:starfish-v2-wallet.js';
import { keccak_256 } from '../vendor/dapp/vendor/tacit-deps.min.js';
import { slotsOf, selectorsWith, quoteJoin, planLeave, lpWorth, lpPerUnitOf, quoteAt, logsOf, settleData, canSettle, creditOf, EXIT_RELAYS, KIND, UNIT, PERMIT2 } from '../vendor/dapp/spx/tide-lp.js';
import { reader, rootOf, eachOf, gate } from './starfish.js';

// Tacit's deployment (dapp/spx/tide.js, MAINNET), the slots Casberi offers.
const DEP = Object.freeze({
  chain: '0x0000000042f1e6b752c846853c337fa0d767004d',
  boxes: '0xb71780e9333b7777b4eba3b0f1ae5af29e58057c',
  tokens: ['0x0000004e95b6bd00d318551d91a879d0c0cd06e5', '0xa43fe16908251ee70ef74718545e4fe6c5ccec9f', '0x6440f144b7e50d6a8439336510312d2f54beb01d', '0x0000000ca78696ca0b994db9def34da83b3a5df0'],
  born: 26692000n,
  weth: '0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2',
  slots: {
    1: { key: 'spxlp', name: 'SPX/ETH', tokenSymbol: 'SPX', tokenDecimals: 8, token: '0xe0f63a424a4439cbe457d80e4f4b51ad25b2c56c', pair: '0x52c77b0cb827afbad022e6d6caf2c44452edbc39',
      zap: '0x000000cedfcb50ffff83c49061a90233f0f18128', wrapper: '0x0000004e95b6bd00d318551d91a879d0c0cd06e5', exitBoxes: '0x00000021b7aab53dd3f32950aadc6079bf681a53' },
    4: { key: 'taclp', name: 'TAC/ETH', tokenSymbol: 'TAC', tokenDecimals: 18, token: '0xa1313eb9f3a445606d9583bcac3ebeb56a858279', pool: '0x0155358241411db868ba714ae7c83a27087e3d6e',
      zap: '0x00000015260cf6bca2af92b72ea04275a2a1502d', wrapper: '0x0000000ca78696ca0b994db9def34da83b3a5df0', exitBoxes: '0x00000087de4cc3f44d9a8140965636be8b040123', bps: 10 },
  },
});
const NODE = 'https://api.tacit.finance/tide', RELAY = 'https://api.tacit.finance/tide-move';
const ASSETS = [
  { id: 1, key: 'spxlp', symbol: 'SPX/ETH LP', name: 'SPX/WETH liquidity', decimals: 22 },
  { id: 2, key: 'pepelp', symbol: 'PEPE/ETH LP', name: 'PEPE/WETH liquidity', decimals: 18 },
  { id: 3, key: 'bold', symbol: 'BOLD', name: 'BOLD', decimals: 18 },
  { id: 4, key: 'taclp', symbol: 'TAC/ETH LP', name: 'TAC/ETH Precision liquidity', decimals: 17 },
];
const SLOTS = slotsOf(DEP), sel = selectorsWith(keccak_256), lc = (x) => String(x || '').toLowerCase();
const hexOf = (x) => '0x' + BigInt(x ?? 0).toString(16);
const fail = (name, why) => Object.assign(new Error(why), { name });
const slotOf = (id) => SLOTS[Number(id)] || (() => { throw fail('BadAsset', 'not a pool Casberi offers'); })();

// Room for the spends that may land before a deposit does, as Tacit's page
// leaves it: in a small pool each one moves the rate (tide.js, depositRoom).
const LEAST_FEE = [1000n, 1000000n, 2000000n, 1000n], VIRTUAL = [100000n, 100000000n, 100000000n, 100000n];
const depositRoom = (asset, chain) => {
  const i = Number(asset) - 1;
  if (!(i >= 0 && i < 4)) return 25;
  const all = BigInt(chain?.pool || 0) + VIRTUAL[i];
  return Math.max(25, Math.min(1000, Number((5n * LEAST_FEE[i] * 10000n + all - 1n) / all)));
};
// The fee a spend may cost: 5% of it, or 0.01 ETH's worth (tide.js, feeCap).
const worth = {};
const feeCap = (asset, amount) => {
  const w = worth[Number(asset)];
  if (!w || !(w.wei > 0n)) return undefined;
  const share = BigInt(amount) * 500n / 10000n, floor = 10n ** 16n * w.sample / w.wei;
  return share > floor ? share : floor;
};

function configure(nodes, extra = {}) {
  const { all, call, rpc, read } = reader(nodes);
  const g = (globalThis.__tacitTideV2 ||= {});
  g.nodeUrl = NODE;
  g.routeFetch = (url, init) => { keepProof(url, init); return fetch(url, init); };
  const zaps = {}, payTokens = {};
  for (const s of Object.values(SLOTS)) { zaps[s.id] = s.zap; payTokens[s.id] = s.token; }
  configureV2Wallet({
    chainId: 1, storeTag: 'tide', assets: ASSETS, maxTip: feeCap, depositRoomBps: depositRoom, depositRoomMax: 1000, staleReclaim: true,
    contracts: { chain: DEP.chain, boxes: DEP.boxes, zap: SLOTS[1].zap, registry: null, tokens: DEP.tokens, noCaps: true, zaps, payTokens,
      deadEnds: [...new Set([DEP.chain, DEP.boxes, DEP.weth, PERMIT2, ...DEP.tokens, ...Object.values(SLOTS).flatMap((s) => s.deadEnds)].map(lc))] },
    keccak: keccak_256, owner: undefined, sendTx: undefined, read,
    readEach: all.length > 1 ? (to, data) => eachOf(all.map((r) => r('eth_call', call(to, data)))) : undefined,
    readAt: (to, data, block = 'latest') => rpc('eth_call', [{ to, data }, block]),
    getBlock: (block = 'latest') => rpc('eth_getBlockByNumber', [block, false]),
    logSpans: true,
    getLogs: async (filter) => {
      const last = /^0x/.test(filter.toBlock || '') ? BigInt(filter.toBlock) : null, head = last ?? BigInt(await rpc('eth_blockNumber', []));
      const from = BigInt(/^0x/.test(filter.fromBlock || '') ? filter.fromBlock : 0), asks = [];
      for (let a = from > DEP.born ? from : DEP.born; a <= head; a += 9500n) {
        asks.push(rpc('eth_getLogs', [{ ...filter, fromBlock: hexOf(a), toBlock: a + 9499n < head ? hexOf(a + 9499n) : last == null ? 'latest' : filter.toBlock }]));
      }
      return (await Promise.all(asks)).flat();
    },
    ...extra,
  });
  return { rpc, read };
}
const wallets = v2WalletFactory();

// What a slot's units are worth: the ETH the pool would pay for them now, its
// own quote, naming nobody. The two sides are never doubled into a price: the
// TAC/ETH pool holds them unevenly.
async function priced(c, slot, units) {
  const u = BigInt(units), per = await lpPerUnitOf(c, slot, sel);
  if (!(per > 0n)) throw new Error('the pool did not answer');
  const head = BigInt(await c.rpc('eth_blockNumber', []));
  const [sides, out] = await Promise.all([lpWorth(c, DEP, slot, u * per, sel), quoteAt(c, slot, u * UNIT, KIND.eth, head, sel)]);
  if (!(out > 0n)) throw new Error('the pool gave no price');
  return { ...sides, out };
}
async function price(c, slot) {
  const sample = 10n ** 6n;
  worth[slot.id] = { sample, wei: (await priced(c, slot, sample)).out };
}

// The deposits the pool's contract still holds for `owner`, found with nothing
// kept on this phone: the whole list is read and matched here, so no node is
// told whose is looked for. Null when it could not be read, never "none".
const DEPOSITED = '0x6d416aa11f7b944874fb73a05959b85779562f9bec1bcfe93dfa8ad5ad743c37';
async function waitingFor(c, owner) {
  const strip = (x) => String(x || '').replace(/^0x/, '').toLowerCase(), found = new Map();
  for (const l of await logsOf(c, DEP, { address: DEP.chain, topics: [DEPOSITED] })) {
    const d = strip(l.data), asset = strip(l.topics?.[1]);
    if (d.length < 256 || asset.length !== 64 || '0x' + d.slice(216, 256) !== owner) continue;
    found.set(asset + d.slice(0, 256), { asset: '0x' + asset, shares: String(BigInt('0x' + d.slice(0, 64))), amount: String(BigInt('0x' + d.slice(64, 128))), body: '0x' + d.slice(128, 192), refund: owner });
  }
  const out = await Promise.all([...found.values()].map(async (reclaim) => ({ slot: Number(BigInt(reclaim.asset)), ...(await depositAt(c, reclaim)), reclaim })));
  return out.filter((x) => x.held).map(({ held, ...x }) => x);
}
const wordsOf = ({ asset, shares, amount, body, refund }) => {
  const strip = (x) => String(x).replace(/^0x/, '').toLowerCase(), w = (x) => BigInt(x).toString(16).padStart(64, '0');
  if (!/^[0-9a-f]{64}$/.test(strip(asset)) || !/^[0-9a-f]{64}$/.test(strip(body)) || !/^[0-9a-f]{40}$/.test(strip(refund))) throw fail('BadReply', 'the deposit record is not whole');
  return `${strip(asset)}${w(shares)}${w(amount)}${strip(body)}${strip(refund).padStart(64, '0')}`;
};
async function depositAt(c, reclaim) {
  const strip = (x) => String(x || '').replace(/^0x/, '');
  const key = strip(await c.read(DEP.chain, '0x0aea3f4f' + wordsOf(reclaim))), record = strip(await c.read(DEP.chain, '0x1808eeb8' + key));
  if (record.length < 192) throw new Error('a deposit could not be read');
  return { held: !/^0+$/.test(record.slice(24, 64)), madeAt: Number(BigInt('0x' + record.slice(64, 128))) };
}

// Your share of each pool: its two sides as they stand now.
export async function tideRead({ root, nodes, owner = null }) {
  const c = configure(nodes), t = performance.now();
  const balances = await wallets.forRoot(rootOf(root)).balances();
  const held = [];
  for (const slot of Object.values(SLOTS)) {
    const units = BigInt(balances?.[slot.id] ?? 0);
    if (units <= 0n) continue;
    const w = await priced(c, slot, units);
    held.push({ slot: slot.id, units: hexOf(units), worth: hexOf(w.out), eth: hexOf(w.eth), token: hexOf(w.token), decimals: slot.tokenDecimals });
  }
  return { held, waiting: owner ? await waitingFor(c, lc(owner)).catch(() => null) : null, ms: Math.round(performance.now() - t) };
}

let flow = null, proof = null;
const keepProof = (url, init) => {
  if (/\/spend$/.test(String(url)) && typeof init?.body === 'string') { try { proof = JSON.parse(init.body).payload ?? null; } catch { /* asked again */ } }
};
const first = (p, run) => Promise.race([p, run.then(() => { throw new Error('it ended before it was sent'); })]);
export async function tideCancel() {
  if (flow) { flow.go(false); flow.sent?.no(Object.assign(new Error('cancelled'), { code: 4001 })); flow = null; }
  return {};
}

// ETH into a pool: what it buys, stopped at Tacit's fee.
export async function tideJoinStart({ root, nodes, owner, slot: id, wei }) {
  await tideCancel();
  if (!/^0x[0-9a-f]{40}$/i.test(String(owner || ''))) throw fail('BadAddress', 'no account to pay from');
  const slot = slotOf(id), amount = BigInt(wei);
  if (amount <= 0n) throw fail('BadAsset', 'nothing to put in');
  const [quoted, quote] = gate(), [decided, go] = gate(), [handed, hand] = gate();
  let sent;
  const hash = new Promise((ok, no) => { sent = { ok, no }; });
  hash.catch(() => {});
  const c = configure(nodes, { owner: lc(owner), sendTx: async (tx) => { hand(tx); return hash; } });
  await price(c, slot);
  const wallet = wallets.forRoot(rootOf(root));
  await wallet.balances();
  const q = await quoteJoin({ c, dep: DEP, slot, pay: 'eth', amount, sel });
  const f = { go, handed, sent, pending: null, wei: amount, zap: lc(slot.zap) };
  f.run = wallet.zapDeposit(slot.id, q.units, {
    pay: { kind: 'eth', amount },
    confirm: async (info) => { quote(info); return decided; },
    onStage: (stage, info) => { if (stage === 'wallet' && info?.id) f.pending = info; },
  });
  f.run.catch(() => {});
  flow = f;
  const info = await first(quoted, f.run);
  const w = await priced(c, slot, BigInt(info.lands));
  return { units: hexOf(info.lands), worth: hexOf(w.out), eth: hexOf(w.eth), token: hexOf(w.token), decimals: slot.tokenDecimals, wei: hexOf(amount) };
}

// Go: proved, handed to the pool's leader, and the transaction to send.
export async function tideJoinGo() {
  if (!flow?.handed) throw new Error('nothing is waiting');
  const f = flow;
  f.go(true);
  const tx = await first(f.handed, f.run), r = f.pending?.reclaim;
  if (lc(tx.to) !== f.zap || BigInt(tx.value) !== f.wei) { await tideCancel(); throw fail('Unchecked', 'the deposit is not the one quoted'); }
  return {
    to: lc(tx.to), data: String(tx.data), value: hexOf(tx.value), id: f.pending?.id ? String(f.pending.id) : null,
    reclaim: r ? { asset: String(r.asset), shares: String(r.shares), amount: String(r.amount), body: String(r.body), refund: String(r.refund) } : null,
  };
}
export async function tideJoinSent({ hash, error }) {
  const f = flow;
  flow = null;
  if (!f?.sent) return {};
  if (hash) f.sent.ok(hash);
  else f.sent.no(Object.assign(new Error(String(error || 'cancelled')), error ? {} : { code: 4001 }));
  return {};
}

const relay = async (path, init) => {
  const r = await fetch(RELAY + path, init), j = await r.json().catch(() => null);
  return { ok: r.ok, status: r.status, j };
};

// Out again as ETH, to your account. The limit is 1% under the pool's price
// where Tacit's page keeps 0.1 to 0.3%, and the wait 5 hours where it keeps
// 2: past either, the pool pays its own share token instead, which your
// account could not use here. The relay sends the settle out of public view.
const LEAVE_BPS = 100n, LEAVE_SECS = 5 * 3600;
const planOut = (c, wallet, slot, { units, owner, relay: r, k }) => planLeave({
  c, dep: DEP, slot, units: BigInt(units), kind: 'eth', recipient: lc(owner), settler: lc(owner), relay: { address: r.relay, need: BigInt(r.tip) },
  trim: (value, mod, rest) => wallet.exitTrim(slot.id, value, mod, rest), saltOf: (n) => wallet.exitSalt(n), k, keccak: keccak_256, sel, deadlineSecs: LEAVE_SECS,
});
const termsOut = (t) => ({ kind: t.kind, recipient: t.recipient, minOut: String(t.minOut), deadline: String(t.deadline), salt: t.salt, tip: String(t.tip), settler: t.settler });
// `percent` of the share, or as much of it as one spend carries: a spend takes
// two of its pieces at most, and `partial` says more is left for another.
export async function tideLeaveStart({ root, nodes, owner, slot: id, percent, k }) {
  await tideCancel();
  if (!/^0x[0-9a-f]{40}$/i.test(String(owner || ''))) throw fail('BadAddress', 'no account to pay');
  if (!Number.isSafeInteger(k) || k < 0) throw fail('BadAsset', 'no number for this withdrawal');
  const slot = Object.freeze({ ...slotOf(id), bps: LEAVE_BPS }), c = configure(nodes);
  await price(c, slot);
  const { ok, j } = await relay(`/exit-quote-${slot.id}`);
  if (!ok || !j?.ready || !EXIT_RELAYS.includes(lc(j.relay)) || !/^\d+$/.test(String(j.tip))) throw fail('NoRelay', 'the relay is not taking withdrawals now');
  const wallet = wallets.forRoot(rootOf(root));
  const most = await wallet.sendable(slot.id), part = BigInt(most.gross) * BigInt(percent) / 100n, send = BigInt(most.send);
  if (!Number.isInteger(percent) || percent < 1 || percent > 100 || send <= 0n) throw fail('TooSmall', 'nothing there covers the fee');
  const units = part < send ? part : send;
  const plan = await planOut(c, wallet, slot, { units, owner, relay: j, k });
  // Too small for a relay, your own account would have to settle it, which
  // would tie the two together where anyone can see.
  if (!plan.relayed) throw fail('TooSmall', 'too small for the relay');
  const t = plan.terms;
  const terms = termsOut(t);
  if (t.kind !== KIND.eth || t.recipient !== lc(owner)) throw fail('Unchecked', 'the withdrawal is not to your account');
  const [quoted, quote] = gate(), [decided, go] = gate();
  proof = null;
  const run = wallet.send(slot.id, plan.units, plan.box, {
    postWindowMs: 60000, exitShares: plan.shares, exitPaid: plan.paid,
    confirm: async (info) => { quote(info); return decided; },
  });
  run.catch(() => {});
  flow = { go, run, leaving: true };
  const info = await first(quoted, run);
  if (!info.exit || lc(info.recipient) !== plan.box) { await tideCancel(); throw fail('BadAddress', 'the withdrawal is not to its box'); }
  return {
    slot: slot.id, box: plan.box, terms, least: hexOf(t.minOut), fee: hexOf(info.fee), units: hexOf(plan.units), partial: percent === 100 && most.partial === true,
    about: hexOf(plan.quote * (plan.amount - plan.tip) / plan.amount), deadline: Number(t.deadline),
  };
}
export async function tideLeaveGo() {
  if (!flow?.leaving || flow.went) throw new Error('nothing is waiting');
  const f = flow;
  f.went = true;
  f.go(true);
  try {
    const posted = await f.run;
    return { id: String(posted?.pending?.id ?? posted?.id ?? ''), payload: posted?.payload ? String(posted.payload) : proof, silent: false };
  } catch (e) {
    const status = Number(e?.status || 0);
    if (!proof || (status >= 400 && status < 500)) throw e;
    return { id: '', payload: proof, silent: true };
  } finally { proof = null; if (flow === f) flow = null; }
}

const termsOf = (t) => ({ kind: Number(t.kind), recipient: lc(t.recipient), minOut: BigInt(t.minOut), deadline: BigInt(t.deadline), salt: lc(t.salt), tip: BigInt(t.tip), settler: lc(t.settler) });
// A withdrawal's terms, given to the relay: asked again freely, since the box
// is the terms' hash and changed terms name another box. With no key.
export async function tideExitHand({ slot: id, terms }) {
  const { ok, status, j } = await relay('/exit', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ slot: slotOf(id).id, terms }) });
  if (!ok || !j?.state) throw fail(status >= 400 && status < 500 ? 'Refused' : 'NoRelay', String(j?.error || 'the relay did not answer'));
  return { state: String(j.state), hash: j.txHash ? String(j.txHash) : null };
}
// Where it stands, asked of Ethereum: what its box holds, and your own way to
// settle it (`settle`), which pays the terms' account whoever sends it.
export async function tideExitState({ nodes, slot: id, box, terms, from }) {
  const slot = slotOf(id), c = reader(nodes), t = termsOf(terms);
  const held = await creditOf(c, DEP, slot, lc(box), sel);
  if (held == null) throw new Error('Ethereum could not be read just now');
  const can = held > 0n ? await canSettle({ c, dep: DEP, slot, rec: { box: lc(box), terms, state: 'sent' }, from: lc(from), sel }) : { ok: false };
  return { held: hexOf(held), can: can.ok === true, to: lc(slot.exitBoxes), data: settleData(t, sel) };
}

// A deposit no block took, back to the account that paid it, and whether the
// contract still holds it (a block took it, or it already came back).
export async function tideReclaimCall({ nodes, reclaim }) {
  const { held, madeAt } = await depositAt(reader(nodes), reclaim);
  return { to: DEP.chain, data: '0x1daa57fb' + wordsOf(reclaim), held, madeAt };
}
// ADDRESSES ANY WALLET CAN PAY, INTO A POOL: a plain transfer of ETH, the
// pair's token or its share, in any mix. Each is a box only your keys sign
// for, numbered as Tacit's page numbers them (tide.js, `inboxFrom`), so either
// finds the other's. What arrives goes in with one transaction Tacit's relay
// sends, paid from the box.
const MOVE_BASE = 0x54500000, INBOX = 0x10000, INBOX_MOST = 256, ROOM = 10n, QUOTE_MINT = 'f69efc19', PRICE_MARK = '1fa8f8cf';
const inboxFrom = (slot) => MOVE_BASE + INBOX * slot.id;
const word = (x) => BigInt(x).toString(16).padStart(64, '0');
const asWord = (x) => {
  if (!/^0x[0-9a-f]{64}/i.test(String(x))) throw new Error('Ethereum could not be read just now');
  return BigInt(String(x).slice(0, 66));
};
async function inboxBox(c, slot, address) {
  const bal = (t) => (t ? c.read(t, '0x70a08231' + word(address)).then(asWord) : 0n), lp = slot.pool || slot.pair;
  const [code, eth, token, share, wrapped] = await Promise.all([
    c.rpc('eth_getCode', [address, 'latest']), c.rpc('eth_getBalance', [address, 'latest']).then(BigInt),
    bal(slot.token), lc(lp) === lc(slot.wrapper) ? 0n : bal(lp), bal(slot.wrapper),
  ]);
  if (typeof code !== 'string') throw new Error('Ethereum could not be read just now');
  const any = eth > 0n || token > 0n || share > 0n || wrapped > 0n;
  return { address: lc(address), eth, token, share, wrapped, any, created: code !== '0x', used: code !== '0x' || any };
}
// The slot's token a box's contents make, by the zap's own quote.
async function inboxMakes(c, slot, b) {
  const per = await lpPerUnitOf(c, slot, sel);
  if (!(per > 0n)) throw new Error('the pool did not answer');
  const minted = b.eth > 0n || b.token > 0n ? asWord(await c.read(slot.zap, `0x${QUOTE_MINT}${word(b.eth)}${word(b.token)}`)) : 0n;
  return b.wrapped + (b.share + minted) * UNIT / per;
}
const inboxUnits = (made, tip) => { const usable = made * (10000n - ROOM) / 10000n; return usable > tip ? (usable - tip) / UNIT : 0n; };
async function inboxQuote(slot) {
  const { ok, j } = await relay(slot.id === 1 ? '/quote' : `/quote-${slot.id}`);
  if (!ok || !j?.ready || !/^0x[0-9a-f]{40}$/i.test(String(j.relay)) || !/^\d+$/.test(String(j.tip))) throw fail('NoRelay', 'the relay is not taking moves now');
  return { relay: lc(j.relay), tip: BigInt(j.tip) };
}
// In ETH, what `made` of the slot's token is worth now, from one public sample.
const ethOf = (slot, made) => made * worth[slot.id].wei / (worth[slot.id].sample * UNIT);

export async function tideInboxState({ root, nodes, slot: id }) {
  const slot = slotOf(id), c = configure(nodes), w = wallets.forRoot(rootOf(root)), from = inboxFrom(slot);
  const [quote] = await Promise.all([inboxQuote(slot).catch(() => null), price(c, slot)]);
  const used = [];
  let next = null;
  for (let k = 0, misses = 0; misses < 3 && k < INBOX_MOST; k += 3) {
    const got = await Promise.all([k, k + 1, k + 2].map(async (i) => ({ n: from + i, ...await inboxBox(c, slot, lc(await w.boxAt(from + i, slot.id))) })));
    for (const b of got) { if (b.used) { used.push(b); misses = 0; } else { next ??= b; misses++; } }
  }
  if (!next) throw new Error('no unused address was found');
  const waiting = [];
  for (const b of used.filter((x) => x.any)) {
    const made = await inboxMakes(c, slot, b);
    // Only the sliver a finish leaves behind: nothing to offer.
    if (ethOf(slot, made) < 10n ** 14n) continue;
    waiting.push({ n: b.n, address: b.address, held: hexOf(ethOf(slot, made)), small: quote ? inboxUnits(made, quote.tip) <= 0n || quote.tip * 10n > made : false });
  }
  return { next: { n: next.n, address: next.address }, waiting, tip: quote ? hexOf(ethOf(slot, quote.tip)) : null, tipMost: quote ? String(quote.tip * 3n / 2n) : null };
}

// One address asked after with no key: what it holds, in ETH.
export async function tideInboxBox({ nodes, slot: id, address }) {
  if (!/^0x[0-9a-f]{40}$/i.test(String(address || ''))) throw fail('BadAddress', 'not a box');
  const slot = slotOf(id), c = reader(nodes), b = await inboxBox(c, slot, lc(address));
  if (!b.any) return { held: '0x0', ready: false, created: b.created };
  if (!worth[slot.id]) await price(c, slot);
  const held = ethOf(slot, await inboxMakes(c, slot, b));
  return { held: hexOf(held), ready: held >= 10n ** 14n, created: b.created };
}

// What address `n` holds, into the pool. `tideInboxStart` stops at the figures
// (nothing proved); `tideInboxGo` proves it and hands back the record that
// brings it back if no block takes it; `tideInboxSend` gives it to the relay.
let filling = null;
export async function tideInboxStart({ root, nodes, slot: id, n, maxTip }) {
  await tideCancel();
  if (filling) { filling.go(false); filling.hand(false); filling = null; }
  const slot = slotOf(id), from = inboxFrom(slot);
  if (!Number.isSafeInteger(n) || n < from || n >= from + INBOX_MOST) throw fail('BadAsset', 'not a box');
  const c = configure(nodes), w = wallets.forRoot(rootOf(root)), address = lc(await w.boxAt(n, slot.id));
  await price(c, slot);
  const [quote, b] = await Promise.all([inboxQuote(slot), inboxBox(c, slot, address)]), made = await inboxMakes(c, slot, b);
  const units = inboxUnits(made, quote.tip);
  if (quote.tip > BigInt(maxTip)) throw fail('RelayMore', 'the relay asks more now');
  if (!b.any) throw fail('BoxEmpty', 'nothing is waiting there');
  if (units <= 0n || quote.tip * 10n > made) throw fail('TooSmall', 'too little for the relay');
  const priceMark = BigInt(await c.read(DEP.boxes, '0x' + PRICE_MARK + word(slot.id)));
  const [quoted, tell] = gate(), [decided, go] = gate(), [proved, prove] = gate(), [handed, hand] = gate();
  const f = { go, hand, proved, address, short: String(await w.shortAddress()), record: null, mined: false, posted: false };
  f.run = w.completeBox(n, slot.id, units, {
    refund: address, tip: quote.tip, tipTo: quote.relay, read: c.read, timeoutMs: 1, priceMark,
    confirm: async (info) => { tell(info); return decided; },
    submit: async (data) => {
      prove();
      if (!await handed) throw new Error('not sent');
      f.posted = true;
      const hash = await inboxSubmit(data);
      f.mined = true;
      return hash;
    },
  });
  f.run.catch(() => {});
  const info = await first(quoted, f.run);
  if (info.kind !== 'complete-box' || lc(info.refund) !== address) { go(false); throw fail('Unchecked', 'not this address'); }
  filling = f;
  const lands = BigInt(info.amount) - BigInt(info.fee);
  const at = (u) => hexOf(u * worth[slot.id].wei / worth[slot.id].sample);
  return { held: hexOf(ethOf(slot, made)), worth: at(lands), tip: hexOf(ethOf(slot, quote.tip)), fee: at(BigInt(info.fee)) };
}
// The wallet's own record of the deposit that comes back to `address`.
const keptFor = (short, address) => {
  try {
    return JSON.parse(globalThis.localStorage.getItem(`tide|tacit-v2-pending:${short}`) || '[]')
      .filter((x) => x?.id && x.reclaim && lc(x.reclaim.refund).slice(-40) === address.slice(-40))
      .sort((x, y) => Number(y.acceptedAt || 0) - Number(x.acceptedAt || 0))[0] ?? null;
  } catch { return null; }
};
export async function tideInboxGo() {
  const f = filling;
  if (!f) throw new Error('nothing is waiting');
  f.go(true);
  await first(f.proved, f.run);
  const r = (f.record = keptFor(f.short, f.address))?.reclaim;
  if (!f.record?.id || !r) { filling = null; f.hand(false); throw new Error('the deposit has no record to follow'); }
  return { id: String(f.record.id), reclaim: { asset: String(r.asset), shares: String(r.shares), amount: String(r.amount), body: String(r.body), refund: String(r.refund) } };
}
export async function tideInboxSend() {
  const f = filling;
  filling = null;
  if (!f) return { sent: false };
  f.hand(true);
  try { await f.run; } catch (e) { if (!f.mined && !e?.ambiguous) return { sent: false }; }
  return { sent: true };
}
export async function tideInboxCancel() {
  if (filling && !filling.posted) { filling.go(false); filling.hand(false); filling = null; }
  return {};
}
// To the relay, then until Ethereum has it. Only a plain no is a no.
async function inboxSubmit(data) {
  const no = (why) => { throw new Error(why); }, unsure = () => { throw Object.assign(new Error('not confirmed yet'), { ambiguous: true }); };
  let job = null;
  const r = await relay('/complete', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ data }) }).catch(() => null);
  if (r?.ok && r.j?.state) job = r.j;
  else if (r && [400, 402, 409, 413, 429, 503].includes(r.status) && r.j?.error) no(String(r.j.error));
  for (const until = Date.now() + 4 * 60e3; ;) {
    if (job?.state === 'mined') return job.txHash;
    if (job && ['reverted', 'refused', 'dropped'].includes(job.state)) no('Ethereum did not take it');
    if (Date.now() >= until) unsure();
    await new Promise((ok) => setTimeout(ok, 4000));
    const s = job?.id ? await relay(`/status/${job.id}`).catch(() => null) : null;
    if (s?.ok && s.j?.state) job = s.j;
  }
}
export const __test = { DEP, SLOTS, configure, wallets, planOut, termsOut, LEAVE_BPS, UNIT };
