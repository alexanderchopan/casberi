// STARFISH, TACIT'S SECOND CHAIN, READ ONLY (2026-12-16). Tacit's own wallet
// for it (vendor/dapp/starfish/wallet/, MIT, pinned by hash) opens the
// account a root makes and adds up its notes. It fetches every block the
// same way for every wallet, and holds each one to the record the landing
// contract published on Ethereum before it takes it, so Tacit's server
// cannot hide, invent or spend a note unseen.
//
// Reading is configured with no owner, no signer and no `sendTx`. A deposit
// (below) is the one move: ETH from your Casberi account, whose transaction
// this file never sends. It hands it to Casberi, which checks it, runs it
// against Ethereum and asks for Face ID.
import { configureV2Wallet, v2WalletFactory, swapOutCheck, anyOutCheck, swapPairs, feeCap, __test as wm } from '../vendor/dapp/starfish/wallet/starfish-v2-wallet.js';
import { V2_ASSETS, V2_CONTRACTS, readV2Fee } from '../vendor/dapp/starfish/wallet/starfish-v2.js';
import { keccak_256 } from '../vendor/dapp/vendor/tacit-deps.min.js';
import { twoNoteMax } from './two-notes.js';
import { scanBoxes, boxState, relayQuote, relaySubmit, completeMove, DUST, MOVE_BASE, TAC as MOVE_TAC, TAC_TOKEN } from '../vendor/dapp/starfish/wallet/move.js';
import { tacRoom } from '../vendor/dapp/starfish/wallet/move-guard.js';
import { swapQuote, swapQuoteAny, swapHand, swapAsk, swapTip, swapArrive } from '../vendor/dapp/starfish/wallet/swap.js';
import { giftAt, giftIndexOf, giftSecretAt, giftUrl, giftContents, sweepGift } from '../vendor/dapp/starfish/wallet/gift.js';

// The block the beta's landing contract was deployed in (Tacit's
// `dapp/starfish/wallet/page.js`), and the span one node answers for logs.
const BORN = 26645808n;
const SPAN = 9500n;

// A public node turns a burst away with a page that is not JSON, so calls go
// to each one three at a time and a turned-away call waits and asks again.
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
// Over Tor one request can stall for a minute (measured 63 s, 2026-12-19):
// a try is given up and asked again, or asked of another node.
const SLOW_MS = 15000, LOGS_MS = 30000, AGREE_GRACE_MS = 2000;
const within = (ms, p) => new Promise((ok, no) => {
  const t = setTimeout(() => no(new Error('the node did not answer in time')), ms);
  p.then((v) => { clearTimeout(t); ok(v); }, (e) => { clearTimeout(t); no(e); });
});

function rpcAt(url, tries = 4) {
  let live = 0;
  const queue = [];
  const turn = () => (live < 3 ? (live++, Promise.resolve()) : new Promise((r) => queue.push(r)));
  const done = () => { const next = queue.shift(); if (next) next(); else live--; };
  const once = async (method, params) => {
    const r = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) });
    const j = await r.json();
    if (j.error) throw new Error(String(j.error.message || 'the node refused'));
    return j.result;
  };
  return async (method, params) => {
    await turn();
    try {
      for (let i = 0; ; i++) {
        try { return await within(method === 'eth_getLogs' ? LOGS_MS : SLOW_MS, once(method, params)); }
        catch (e) { if (i === tries - 1) throw e; await wait(600 * 2 ** i); }
      }
    } finally { done(); }
  };
}

// Every node's answer, without waiting on a stalled one once two have come:
// Tacit's wallet needs two that agree, and reads a missing one as no answer.
export const eachOf = (asks) => new Promise((ok) => {
  const out = asks.map(() => null);
  let left = asks.length, got = 0, grace = null;
  const end = () => { clearTimeout(grace); ok(out.slice()); };
  asks.forEach((ask, i) => ask.then((v) => { out[i] = v; got++; }, () => {}).finally(() => {
    if (--left === 0) end();
    else if (got >= 2 && grace === null) grace = setTimeout(end, AGREE_GRACE_MS);
  }));
});

// `nodes`: the Ethereum nodes to read. Two or more and Tacit's wallet wants
// two of them to agree on the contract's settings and the pool's rate; one
// is your own node, read alone.
// The last proven spend handed to Starfish's leader, as it left. Tacit's
// wallet gives it back only once the leader has answered, and the time it is
// needed most is when the leader does not (`starfishForceCall`).
let proven = null;
function keepSpend(url, init) {
  if (!/\/spend$/.test(String(url)) || typeof init?.body !== 'string') return;
  try { proven = String(JSON.parse(init.body).payload || '') || null; } catch { proven = null; }
}

// The leader's list of what is on its way did not come: Tacit's wallet then
// says nothing is, which is not what it read.
let notesMissed = 0;
async function noteMiss(url, asked) {
  if (!/\/pending-notes$/.test(String(url))) return asked;
  try { const r = await asked; if (!r.ok) notesMissed++; return r; } catch (e) { notesMissed++; throw e; }
}

// Every request leaves through the engine's one door (net.js).
const door = (url, init) => { keepSpend(url, init); return noteMiss(url, fetch(url, init)); };

// Reads alone, the wallet's own setup left as it is: what asks in the
// background must never take a deposit's account away while it proves.
export function reader(nodes) {
  // The box reads go by this door too (`own`, vendor/.../move.js).
  (globalThis.__tacitV2 ||= {}).moveFetch = (url, init) => fetch(url, init);
  const all = nodes.map((url) => rpcAt(url, nodes.length > 1 ? 2 : 4));
  // A read one node answers goes to the next when it cannot.
  const first = async (method, params) => {
    let last;
    for (const r of all) { try { return await r(method, params); } catch (e) { last = e; } }
    throw last;
  };
  const call = (to, data) => [{ to, data }, 'latest'];
  // The range Tacit's wallet names is the range read (`logSpans` below): a
  // return visit asks from the last block it knows, not from the start.
  const getLogs = async (filter) => {
    const last = /^0x/.test(filter.toBlock || '') ? BigInt(filter.toBlock) : null;
    const head = last ?? BigInt(await first('eth_blockNumber', []));
    const from = /^0x/.test(filter.fromBlock || '') ? BigInt(filter.fromBlock) : 0n, asks = [];
    for (let a = from > BORN ? from : BORN; a <= head; a += SPAN) {
      const b = a + SPAN - 1n;
      asks.push(first('eth_getLogs', [{ ...filter, fromBlock: '0x' + a.toString(16), toBlock: b < head ? '0x' + b.toString(16) : filter.toBlock || 'latest' }]));
    }
    return (await Promise.all(asks)).flat();
  };
  return { all, call, rpc: first, read: (to, data) => first('eth_call', call(to, data)), getLogs };
}

function configure(nodes, extra = {}) {
  const { all, call, rpc, read, getLogs } = reader(nodes);
  (globalThis.__tacitV2 ||= {}).routeFetch = door;
  configureV2Wallet({
    chainId: 1,
    read,
    readEach: all.length > 1
      ? (to, data) => eachOf(all.map((r) => r('eth_call', call(to, data))))
      : undefined,
    getLogs,
    logSpans: true,
    // Tacit's wallet checks an exit's address against Starfish's own
    // contracts and writes it EIP-55, both by keccak.
    keccak: keccak_256,
    owner: undefined,
    sendTx: undefined,
    ...extra,
  });
  return { rpc, read, getLogs };
}

export const rootOf = (hex) => {
  const s = String(hex || '').replace(/^0x/, '');
  if (!/^[0-9a-f]{64}$/i.test(s)) throw Object.assign(new Error('the root must be 32 bytes'), { name: 'BadKey' });
  return Uint8Array.from(s.match(/../g), (x) => parseInt(x, 16));
};

const wallets = v2WalletFactory();

// What the account holds, each asset in 1e-8 of a token, as Tacit's own
// wallet says it: what its shares would pay out now.
export async function starfishRead({ root, nodes }) {
  const t = performance.now();
  configure(nodes);
  // Tacit's own `view`: the balances and what each has earned from the
  // pool's rate since it came in, from one scan.
  const v = await wallets.forRoot(rootOf(root)).view();
  const hexOf = (x) => '0x' + BigInt(x ?? 0).toString(16);
  return {
    held: V2_ASSETS.map((a) => ({ symbol: a.symbol, units: hexOf(v.balances?.[a.id]), earned: v.earned?.[a.id] != null ? hexOf(v.earned[a.id]) : null })),
    ms: Math.round(performance.now() - t),
  };
}

// What Starfish takes in now, asked of its leader with no key: each
// token's room under its cap and its deposit fee, in 1e-8 of the token,
// and how long a block takes. Nothing about the person is sent.
export async function starfishTerms() {
  (globalThis.__tacitV2 ||= {}).routeFetch = door;
  const f = await readV2Fee();
  const hexOf = (x) => '0x' + (x < 0n ? 0n : x).toString(16);
  return {
    seconds: Number.isSafeInteger(f.estimateSeconds) ? f.estimateSeconds : 300,
    assets: (f.assets || []).map((a) => {
      const pool = BigInt(a.pool), shares = BigInt(a.shares), worth = (x) => (shares > 0n ? BigInt(x) * pool / shares : BigInt(x));
      // A share's worth in the token, 1e-18: its rise over days is the
      // rate Starfish pays, which it publishes nowhere.
      const price = shares > 0n ? hexOf(pool * 10n ** 18n / shares) : null;
      return { asset: Number(a.asset), room: hexOf(BigInt(a.cap) - pool), fee: hexOf(worth(a.depositFee ?? a.fee ?? 0)), spendFee: hexOf(worth(a.fee ?? 0)), price };
    }),
  };
}

// A deposit no block took in, back to the account that paid it: the
// landing contract's `reclaim`, built from the record its deposit kept
// (Tacit's `reclaim`, whose record lives in a page that is gone by then).
export function starfishReclaimCall({ reclaim: r }) {
  const strip = (x) => String(x).replace(/^0x/, '').toLowerCase();
  const w = (x) => BigInt(x).toString(16).padStart(64, '0');
  if (!/^[0-9a-f]{64}$/.test(strip(r.asset)) || !/^[0-9a-f]+$/.test(strip(r.body)) || !/^[0-9a-f]{40}$/.test(strip(r.refund))) {
    throw Object.assign(new Error('the deposit record is not whole'), { name: 'BadReply' });
  }
  return { to: V2_CONTRACTS.chain.toLowerCase(), data: `0x1daa57fb${strip(r.asset)}${w(r.shares)}${w(r.amount)}${strip(r.body)}${strip(r.refund).padStart(64, '0')}` };
}

// How long this device takes to prove one Starfish spend: Tacit's own
// `benchmark`, a deposit proved and thrown away. Nothing is handed to anyone.
export async function starfishTime({ root, nodes }) {
  configure(nodes);
  const b = await wallets.forRoot(rootOf(root)).benchmark(2, 100000000n);
  return { proveMs: Math.round(b.elapsedMs), memory: Number(b.memoryBytes || 0), bytes: Number(b.payloadBytes || 0) };
}

// ── A deposit of ETH from your Casberi account (2026-12-16) ──────────────
// Tacit's own `deposit`, stopped twice: at its fee, until you say go, and at
// its Ethereum transaction, which Casberi sends. Between the two, Tacit's
// wallet proves the deposit and hands the proof to Starfish's leader first,
// so a transaction that goes out can never strand it.
let flow = null;
const ETH = 1;
const DEPOSIT_ASSETS = new Set([1, 2, 3, 4]);

export const gate = () => { let open; const p = new Promise((r) => { open = r; }); return [p, open]; };
const first = (p, run) => Promise.race([p, run.then(() => { throw new Error('the deposit ended before it was sent'); })]);

// DAI from your own account (2026-12-21): Casberi swaps your stablecoin to
// DAI, approves exactly this deposit and makes it in one operation, so the
// DAI and its approval are not there yet when Tacit's wallet looks. Those
// two reads, of this owner's DAI alone, are answered as they will stand;
// the operation is run against Ethereum whole before it is signed.
const DAI = '0x6b175474e89094c44da98b954eedeac495271d0f';
const daiReady = (owner, read) => {
  const pad = (a) => a.slice(2).toLowerCase().padStart(64, '0');
  const asked = new Set([`70a08231${pad(owner)}`, `dd62ed3e${pad(owner)}${pad(V2_CONTRACTS.chain)}`]);
  return (to, data) => (String(to).toLowerCase() === DAI && asked.has(String(data).replace(/^0x/, '').toLowerCase())
    ? Promise.resolve('0x' + 'f'.repeat(64)) : read(to, data));
};

// TAC from your own account: Tacit's wallet pays with a token signature, which
// a Safe can't give, so it is handed a blank one and the call it writes, to its
// zap, is never sent. The zap's first five words are the deposit itself; they
// go to Starfish's contract, which pulls the TAC on the approval your account
// makes beside it, as with DAI. Read again against the record a reclaim needs.
const BLANK = '0x' + '00'.repeat(64) + '1b';
const ownCall = (tx, reclaim) => {
  const data = String(tx.data).toLowerCase(), w = (x) => String(x).toLowerCase().replace(/^0x/, '').padStart(64, '0');
  const five = data.slice(10, 330), r = reclaim;
  const same = r && five === w(r.asset) + w(BigInt(r.shares).toString(16)) + w(BigInt(r.amount).toString(16)) + w(r.body) + w(r.refund);
  if (String(tx.to).toLowerCase() !== V2_CONTRACTS.zap.toLowerCase() || !data.startsWith('0xe26b203f') || BigInt(tx.value) !== 0n || !same) {
    throw Object.assign(new Error('the deposit is not the one quoted'), { name: 'BadReply' });
  }
  return { to: V2_CONTRACTS.chain, data: '0xc86a63b1' + five, value: 0n };
};

export async function starfishDepositStart({ root, nodes, owner, units, asset = ETH, own = false }) {
  if (flow) flow.go(false);
  if (!/^0x[0-9a-f]{40}$/i.test(String(owner || ''))) throw Object.assign(new Error('no account to pay from'), { name: 'BadAddress' });
  if (!DEPOSIT_ASSETS.has(Number(asset))) throw Object.assign(new Error('not a Starfish token'), { name: 'BadAsset' });
  if (own && ![2, 3].includes(Number(asset))) throw Object.assign(new Error('only DAI and TAC are paid from your own'), { name: 'BadAsset' });
  const [quoted, quote] = gate(), [decided, go] = gate(), [handed, hand] = gate();
  let sent;
  const hash = new Promise((ok, no) => { sent = { ok, no }; });
  const { read } = configure(nodes);
  configure(nodes, {
    ...(own && Number(asset) === 3 ? { read: daiReady(String(owner), read) } : {}),
    ...(own && Number(asset) === 2 ? { signErc2612: async () => BLANK } : {}),
    owner: String(owner).toLowerCase(),
    // The transaction, handed to Casberi; its hash comes back once sent.
    sendTx: async (tx) => { hand(tx); return hash; },
  });
  const wallet = wallets.forRoot(rootOf(root));
  // Read first: the wallet skips a deposit number already landed.
  await wallet.balances();
  const f = { go, handed, sent, pending: null, ownTAC: own && Number(asset) === 2 };
  // What is not yours already is bought with ETH in the same transaction
  // (Tacit's `eth-swap`, 2026-12-17): your account is a Safe, which signs
  // no token permit.
  const kind = Number(asset) === ETH || own ? undefined : 'eth-swap';
  const run = wallet.deposit(Number(asset), BigInt(units), {
    kind,
    confirm: async (info) => { quote(info); return decided; },
    // The spend's id and what a reclaim would need, before the transaction.
    onStage: (stage, info) => { if (stage === 'wallet' && info?.id) f.pending = info; },
  });
  run.catch(() => {});
  f.run = run;
  flow = f;
  const info = await first(quoted, run);
  // Paying with ETH, the most it may cost is in Tacit's own note; a note
  // that does not say it is not a quote.
  let payMax = null;
  if (kind) {
    const m = /You pay at most ([0-9]+(?:\.[0-9]+)?) ETH/.exec(String(info.note || ''));
    if (!m) { f.go(false); flow = null; throw Object.assign(new Error('the price could not be read'), { name: 'BadReply' }); }
    const [w, fr = ''] = m[1].split('.');
    payMax = '0x' + (BigInt(w) * 10n ** 18n + BigInt((fr + '0'.repeat(18)).slice(0, 18))).toString(16);
  }
  return { amount: '0x' + BigInt(info.amount).toString(16), fee: '0x' + BigInt(info.fee).toString(16), payMax };
}

// Go: proved, handed to the leader, and the transaction to send.
export async function starfishDepositGo() {
  if (!flow) throw new Error('no deposit is waiting');
  flow.go(true);
  const written = await first(flow.handed, flow.run);
  const p = flow.pending;
  const tx = flow.ownTAC ? ownCall(written, p?.reclaim) : written;
  return {
    to: String(tx.to).toLowerCase(), data: String(tx.data), value: '0x' + BigInt(tx.value).toString(16),
    id: p?.id ? String(p.id) : null,
    reclaim: p?.reclaim ? { asset: String(p.reclaim.asset), shares: String(p.reclaim.shares), amount: String(p.reclaim.amount), body: String(p.reclaim.body), refund: String(p.reclaim.refund) } : null,
  };
}

// Sent (its hash) or not (why): a deposit not sent is dropped at once.
export async function starfishDepositSent({ hash, error }) {
  const f = flow;
  flow = null;
  if (!f) return {};
  if (hash) f.sent.ok(hash);
  else f.sent.no(Object.assign(new Error(String(error || 'cancelled')), error ? {} : { code: 4001 }));
  return {};
}

export async function starfishDepositCancel() {
  if (flow) { flow.go(false); flow.keep?.(false); flow.sent?.no(Object.assign(new Error('cancelled'), { code: 4001 })); flow = null; }
  return {};
}

// Take out: an exit to your own Ethereum account (2026-12-16). Tacit's
// wallet proves it and hands it to Starfish's leader; the block that takes
// it pays the address. No transaction is sent from this phone, so the
// wallet is handed no `sendTx` and no `owner`. Only to a 0x address: a
// `tacit2:` or name would be a private send, which this does not offer.
//
// AS ANOTHER TOKEN (Tacit's `exitToAny`): `out` names the token to receive,
// `{ token, symbol, decimals }`. What leaves Starfish goes to a one-time
// address only these terms can open; Tacit's relay trades it there, along a
// route it picks when it runs, and the trade pays `to` or does not happen.
// The least it may pay is set here, from Uniswap's quoter on the phone's own
// nodes, never on the relay's word. A price past it for two hours and the
// token that left goes to `to` instead. TAC has no Uniswap market: Tacit's
// wallet prices it against ETH from Tacit's own TAC pool, two nodes agreeing,
// so TAC can leave as another token and another token can arrive as TAC.
const EXIT_ASSETS = new Set([1, 2, 3, 4]);
const OUT_ASSETS = new Set([1, 2, 3, 4]);
const same = (a, b) => String(a).toLowerCase() === String(b).toLowerCase();
export async function starfishExitStart({ root, nodes, asset, units, to, gift = false, out = null, maxBounty = null, maxFee = null }) {
  if (flow) flow.go(false);
  // A claim link (`starfishGift…` below): paid to the link's own address.
  let given = null;
  if (gift) {
    configure(nodes);
    const w = wallets.forRoot(rootOf(root));
    await w.balances();
    given = await giftAt(giftEnv(root, w), giftIndexOf(await w.notes()), false);
    to = given.address;
  }
  const priv = !!given || /^tacit2:[0-9a-f]{64}$/i.test(String(to || '')) || /^[a-z0-9-]+(\.[a-z0-9-]+)*\.(wei|gwei|eth)$/.test(String(to || ''));
  if (!priv && !/^0x[0-9a-f]{40}$/i.test(String(to || ''))) throw Object.assign(new Error('not an Ethereum address'), { name: 'BadAddress' });
  if (!EXIT_ASSETS.has(Number(asset))) throw Object.assign(new Error('not a Starfish token'), { name: 'BadAsset' });
  if (out && (gift || priv || !OUT_ASSETS.has(Number(asset)) || !/^0x[0-9a-f]{40}$/i.test(String(out.token || '')) || !Number.isInteger(out.decimals) || out.decimals < 0 || out.decimals > 36)) {
    throw Object.assign(new Error('not a token Starfish takes out as'), { name: 'BadAsset' });
  }
  const [quoted, quote] = gate(), [decided, go] = gate(), [taken, take] = gate();
  let keeper = null;
  if (out) {
    moveEnv(nodes);
    keeper = await swapQuoteAny(Number(asset)).catch((e) => { throw relayNo(e); });
    // The contract the relay trades through is the one Tacit's wallet names.
    if (!same(keeper.helper, V2_CONTRACTS.liveRoute)) throw named('NoRelay', 'the relay names another contract');
    if (maxBounty !== null && keeper.bounty > BigInt(maxBounty)) throw named('RelayMore', 'the relay asks more now');
  }
  configure(nodes, out ? { exitAndCall: true } : {});
  const wallet = wallets.forRoot(rootOf(root));
  const opts = {
    // A leader that is restarting is asked again for a minute, not Tacit's
    // five: after that the proven spend is kept, to try again or to send
    // through Ethereum.
    postWindowMs: 60000,
    onStage: (stage, info) => { if (stage === 'accepted') take(info); },
    confirm: async (info) => { quote(info); return decided; },
  };
  const [handed, hand] = gate(), [kept, keep] = gate();
  const f = { go, run: null, taken, link: given ? { index: given.index, url: giftUrl(GIFT_SITE, given.link) } : null, out: null, handed, keep };
  f.run = out
    ? wallet.exitToAny(Number(asset), BigInt(units), { token: String(out.token).toLowerCase(), symbol: String(out.symbol || ''), decimals: out.decimals }, String(to).toLowerCase(), {
      ...opts, keeper: { relay: keeper.relay, bounty: String(keeper.bounty) },
      // Starfish's fee is held to the most the page showed.
      ...(maxFee !== null ? { maxTip: BigInt(maxFee) } : {}),
      // Its terms are handed to Casberi and kept before anyone hears of it
      // (`starfishExitGo`, then `starfishExitPost`): they are the way back
      // if the relay is gone. Then the relay takes them, before the spend is
      // sent: a refusal, and nothing leaves.
      handOver: async ({ intent }) => {
        hand(JSON.stringify({ escrow: f.out.escrow, asset: Number(asset), intent }, (_, v) => (typeof v === 'bigint' ? String(v) : v)));
        if (!await kept) throw new Error('not sent');
        try { await swapHand(intent); } catch (e) { throw relayNo(e); }
      },
    })
    : wallet.send(Number(asset), BigInt(units), given ? to : String(to).toLowerCase(), opts);
  const run = f.run;
  run.catch(() => {});
  flow = f;
  // Tacit's wallet turns one away in its own sentences: an amount the relay's
  // cut would eat, pools too thin for it, a token Uniswap has no price for.
  const info = await first(quoted, run).catch((e) => {
    const m = String(e?.message || '');
    if (flow === f) flow = null;
    throw !out ? e : /too little to swap|more than this wallet pays/i.test(m) ? named('Small', m) : /too thin/i.test(m) ? named('Thin', m) : /no price for/i.test(m) ? named('NoPrice', m) : e;
  });
  if (out) {
    // Held to the address and the token asked, at a least the wallet set.
    const o = info.outputs?.length === 1 ? info.outputs[0] : null;
    if (info.kind !== 'exit-and-call' || !same(info.to, to) || !same(info.refund, to) || !o || !same(o.token, out.token)
      || BigInt(o.min) <= 0n || BigInt(o.min) !== BigInt(info.swap?.floor ?? 0) || BigInt(info.bounty) !== keeper.bounty) {
      flow.go(false); flow = null;
      throw Object.assign(new Error('the exit is not the one asked for'), { name: 'BadAddress' });
    }
    const entry = (await readV2Fee()).assets?.find((a) => Number(a.asset) === Number(asset));
    const most = entry ? twoNoteMax(await wallet.notes(), asset, entry) : null;
    if (most !== null && BigInt(units) > most) {
      flow.go(false); flow = null;
      throw Object.assign(new Error('0x' + most.toString(16)), { name: 'TwoNotes' });
    }
    f.out = { escrow: String(info.escrow).toLowerCase(), deadline: Number(info.deadline) };
    return {
      amount: hexed(info.amount), fee: '0x0', arrives: hexed(info.exitProceeds ?? info.amount), gift: null,
      gets: hexed(info.swap.quoted), floor: hexed(info.swap.floor), bounty: hexed(keeper.bounty), escrow: f.out.escrow, deadline: f.out.deadline,
    };
  }
  // A take-out pays exactly the address asked; a private send stays inside
  // and names exactly the Starfish address or .wei name asked (Tacit's
  // wallet checks a short address against the whole one its node returns).
  if (given ? (info.exit || String(info.recipient) !== longName(to)) : priv ? (info.exit || String(info.recipient).toLowerCase() !== String(to).toLowerCase())
    : (!info.exit || String(info.recipient).toLowerCase() !== String(to).toLowerCase())) {
    flow.go(false); flow = null;
    throw Object.assign(new Error('the exit is not to your account'), { name: 'BadAddress' });
  }
  // More than two notes cover is refused only while proving, after the hold:
  // say it now, with what does go.
  const entry = (await readV2Fee()).assets?.find((a) => Number(a.asset) === Number(asset));
  const most = entry ? twoNoteMax(await wallet.notes(), asset, entry) : null;
  if (most !== null && BigInt(units) > most) {
    flow.go(false); flow = null;
    throw Object.assign(new Error('0x' + most.toString(16)), { name: 'TwoNotes' });
  }
  return {
    amount: '0x' + BigInt(info.amount).toString(16),
    fee: '0x' + BigInt(info.fee).toString(16),
    arrives: '0x' + BigInt(info.exitProceeds ?? info.amount).toString(16),
    gift: given ? given.index : null,
  };
}

// ── Combining what came in small (2026-12-23) ────────────────────────────
// A spend takes two notes at most, so money that arrived in many parts goes
// out in parts. Tacit's own `combine` pays the two largest to these keys' own
// address as one, for one spend's fee. Quoted here, proved and handed to the
// leader by `starfishExitGo`, as any private send.
export async function starfishCombineStart({ root, nodes, asset }) {
  if (flow) flow.go(false);
  if (!EXIT_ASSETS.has(Number(asset))) throw Object.assign(new Error('not a Starfish token'), { name: 'BadAsset' });
  const [quoted, quote] = gate(), [decided, go] = gate(), [taken, take] = gate();
  configure(nodes);
  const wallet = wallets.forRoot(rootOf(root));
  const run = wallet.combine(Number(asset), {
    postWindowMs: 60000,
    onStage: (stage, info) => { if (stage === 'accepted') take(info); },
    confirm: async (info) => { quote(info); return decided; },
  });
  run.catch(() => {});
  flow = { go, run, taken, link: null };
  const info = await first(quoted, run);
  if (info.kind !== 'combine' || info.exit) {
    flow.go(false); flow = null;
    throw Object.assign(new Error('not a combining'), { name: 'BadAddress' });
  }
  return { amount: '0x' + BigInt(info.amount).toString(16), fee: '0x' + BigInt(info.fee).toString(16), parts: Number(info.notes) };
}

// ── A claim link (2026-12-21) ────────────────────────────────────────────
// Tacit's own gift (vendor/.../gift.js): an ordinary private send to a
// one-time Starfish account whose keys are in the link, so whoever opens it
// on tacit.finance claims it with no app, to their Starfish account or to an
// Ethereum address. The link is made again from these keys and its number,
// so Casberi keeps the number and never the link; until it is claimed the
// same keys take it back.
const GIFT_SITE = 'https://tacit.finance';
const giftEnv = (root, wallet) => ({ root: () => rootOf(root), factory: wallets, wallet: () => wallet });
// How Tacit's wallet names a whole address when it asks to go ahead.
const longName = (x) => (String(x).length > 80 ? `${String(x).slice(0, 24)}…${String(x).slice(-12)} (${String(x).length} characters)` : String(x));
const giftNumber = (n) => { if (!Number.isSafeInteger(n) || n < 0) throw Object.assign(new Error('not a link'), { name: 'BadAsset' }); return n; };

export async function starfishGiftLink({ root, index }) {
  return { url: giftUrl(GIFT_SITE, { secret: await giftSecretAt(rootOf(root), giftNumber(index)), pinned: false }) };
}

// What link `index` holds of `asset` now, and what is on its way to it. A
// read that failed is an error, never "nothing": on nothing, the app lets go
// of the link's number.
export async function starfishGiftState({ root, nodes, index, asset }) {
  configure(nodes);
  const g = await giftAt(giftEnv(root, null), giftNumber(index), false);
  const missed = notesMissed;
  // Asked here first: `giftContents` takes a failed ask for "nothing".
  const coming = (await g.adapter.pendingIncoming()).filter((x) => Number(x.asset) === Number(asset)).reduce((n, x) => n + BigInt(x.value), 0n);
  const c = await giftContents(g.adapter);
  if (notesMissed !== missed) throw new Error('what is on its way to the link could not be read');
  const hexOf = (x) => '0x' + BigInt(x ?? 0).toString(16);
  return { have: hexOf(c.have[asset]), coming: hexOf(coming || c.coming[asset]) };
}

// Taken back: all the link holds, less Starfish's fee, to these keys' own
// address. Proved here and handed to the leader, as any private send.
export async function starfishGiftBack({ root, nodes, index, asset }) {
  configure(nodes);
  if (!EXIT_ASSETS.has(Number(asset))) throw Object.assign(new Error('not a Starfish token'), { name: 'BadAsset' });
  const mine = String(await wallets.forRoot(rootOf(root)).address());
  const g = await giftAt(giftEnv(root, null), giftNumber(index), false);
  const a = (await readV2Fee()).assets?.find((x) => Number(x.asset) === Number(asset));
  if (!a) throw new Error('no fee');
  const pool = BigInt(a.pool), shares = BigInt(a.shares), fee = BigInt(a.fee ?? 0);
  const posted = await sweepGift(g.adapter, {
    asset: Number(asset), to: mine, feeUnits: shares > 0n ? fee * pool / shares : fee,
    hooks: { confirm: async (info) => !info.exit && String(info.recipient) === longName(mine) },
  });
  return { id: String(posted?.pending?.id ?? posted?.id ?? '') };
}

// Go: proved and handed to the leader. Its id, once Starfish took it, and
// the proven spend itself, which Casberi keeps until it lands: this page's
// storage is gone when the app is. A leader that did not answer (never one
// that refused, a 4xx) leaves the spend too, `silent`.
export async function starfishExitGo() {
  if (!flow || flow.sent) throw new Error('no exit is waiting');
  const f = flow;
  proven = null;
  f.go(true);
  // As another token: proved, and stopped with its terms, for Casberi to keep.
  if (f.out) {
    try { return { id: '', payload: null, silent: false, link: null, record: await first(f.handed, f.run) }; }
    catch (e) { if (flow === f) flow = null; throw e; }
  }
  return exitPosted(f);
}

// The terms are kept: to the relay, then Starfish's leader.
export async function starfishExitPost() {
  const f = flow;
  if (!f?.out) throw new Error('no exit is waiting');
  f.keep(true);
  return exitPosted(f);
}

async function exitPosted(f) {
  try {
    // Answered once the leader has it, before the wait for its block: a page
    // that stopped in those minutes took the spend's number and proof with it.
    const posted = await Promise.race([f.run, f.taken]);
    exitRun = f.run;
    return { id: String(posted?.pending?.id ?? posted?.id ?? ''), payload: posted?.payload ? String(posted.payload) : proven, silent: false, link: f.link?.url ?? null };
  } catch (e) {
    const status = Number(e?.status || 0);
    if (!proven || (status >= 400 && status < 500)) throw e;
    return { id: '', payload: proven, silent: true, link: f.link?.url ?? null };
  } finally { proven = null; if (flow === f) flow = null; }
}

// The rest of that wait, up to three minutes: the number the leader has it
// under at the end, which a leader asked again may have changed.
let exitRun = null;
export async function starfishExitSeen() {
  const run = exitRun;
  exitRun = null;
  const posted = await run?.catch(() => null);
  return { id: String(posted?.pending?.id ?? '') };
}

// ── A spend the leader has not landed, through Ethereum (2026-12-21) ─────
// The landing contract's own way round its leader: `force(bytes)` queues the
// proven spend, and an hour later blocks must take it in order. Needs no key
// and hands the leader nothing. The value is an escrow for whoever lands it,
// never given back: what the contract asks now with Tacit's own margin
// (`forceFee`, 30% and 1e11 wei), a whole number of 1e10 wei, never above the
// contract's 0.01 ETH. Your account sends it, so Ethereum shows it did.
const FORCE_UNIT = 10n ** 10n, FORCE_CAP = 10n ** 16n, FORCE_MOST = 126976, FORCE_GAS = 6_000_000n;
export async function starfishForceCall({ nodes, payload }) {
  const p = String(payload || '').replace(/^0x/, '').toLowerCase();
  if (!/^(?:[0-9a-f]{2})+$/.test(p) || p.length < 130 || p.length / 2 > FORCE_MOST) throw Object.assign(new Error('the kept spend is not whole'), { name: 'BadReply' });
  const env = configure(nodes);
  const ask = async (selector) => {
    const out = String(await env.read(V2_CONTRACTS.chain, selector)).replace(/^0x/, '');
    if (!/^[0-9a-f]{64}$/i.test(out)) throw new Error('no fee');
    return BigInt('0x' + out);
  };
  let value;
  try {
    const now = await ask('0xe6a772b5');
    value = (now + now * 30n / 100n + 10n * FORCE_UNIT + FORCE_UNIT - 1n) / FORCE_UNIT * FORCE_UNIT;
    if (now > FORCE_CAP || now % FORCE_UNIT !== 0n) throw new Error('not a fee this chain asks');
  } catch (e) { throw Object.assign(new Error(String(e?.message || e)), { name: 'ForceFee' }); }
  if (value > FORCE_CAP) value = FORCE_CAP;
  // What the send itself costs: 125 KB of proof, measured at 5.05M gas for the
  // call (2026-12-21) and rounded up for your account's own part.
  let network = null;
  try { network = '0x' + (BigInt(await env.rpc('eth_gasPrice', [])) * FORCE_GAS).toString(16); } catch { /* said as unread */ }
  const w = (x) => BigInt(x).toString(16).padStart(64, '0');
  return { to: V2_CONTRACTS.chain.toLowerCase(), data: `0x4965c9d5${w(32)}${w(p.length / 2)}${p.padEnd(Math.ceil(p.length / 64) * 64, '0')}`, value: '0x' + value.toString(16), network };
}

// What Starfish holds and the account's own address, for Receive.
export async function starfishAddress({ root, nodes }) {
  configure(nodes);
  const wallet = wallets.forRoot(rootOf(root));
  return { address: String(await wallet.address()), short: String(await wallet.shortAddress()) };
}

// ── TAC from Tacit's first chain into Starfish (2026-12-17) ──────────────
// Tacit's own move (vendor/.../move.js): the TAC leaves the first chain by
// an ordinary private take-out to a deposit box of these Starfish keys, and
// a relay completes the box into a Starfish deposit, paid from the box.
// Your account sends nothing on Ethereum for it. Its reads and the relay go
// through the engine's one door (`moveFetch`, net.js).
function moveEnv(nodes) {
  const env = configure(nodes);
  globalThis.__tacitV2.moveFetch = (url, init) => fetch(url, init);
  return env;
}

// The next box to send to, the boxes already holding TAC to complete, the
// room under Starfish's TAC cap, and the relay's tip. Amounts: TAC's base
// units (1e-18) for what a box holds and the tip; 1e-8 for the room.
export async function starfishMoveState({ root, nodes }) {
  const env = moveEnv(nodes);
  const w = wallets.forRoot(rootOf(root));
  const [{ used, next }, room, quote] = await Promise.all([scanBoxes(env, w), tacRoom(env.read), relayQuote().catch(() => null)]);
  const hexOf = (x) => '0x' + BigInt(x).toString(16);
  return {
    next: { n: next.n, address: next.address },
    waiting: used.filter((b) => b.held > DUST).map((b) => ({ n: b.n, address: b.address, held: hexOf(b.held) })),
    room: hexOf(room.room),
    tip: quote ? hexOf(quote.tip) : null,
  };
}

// Complete box `n`: proved here, handed to the relay, which sends it to
// Ethereum and takes half again the quoted `maxTip` at most (gas moves
// between the quote and the hold; Tacit's own resume allows the same).
// The page shows that ceiling. Nothing is asked twice: a tip or a
// Starfish fee above what was shown stops it, the TAC staying in the box.
export async function starfishMoveComplete({ root, nodes, n, maxTip, maxFee }) {
  const env = moveEnv(nodes);
  const w = wallets.forRoot(rootOf(root));
  if (!Number.isSafeInteger(n) || n < 0) throw Object.assign(new Error('not a box'), { name: 'BadAsset' });
  const address = String(await w.boxAt(MOVE_BASE + n, MOVE_TAC)).toLowerCase();
  const tx = await completeMove(env, w, { n, address }, {
    maxTip: BigInt(maxTip) * 3n / 2n, maxFee: maxFee != null ? BigInt(maxFee) : null, confirm: () => false,
  });
  return { hash: String(tx || '') };
}

// What one box holds now, TAC's base units, with no key: read through the
// engine's door, so no node sees this phone ask about it in the open.
export async function starfishBox({ nodes, address }) {
  if (!/^0x[0-9a-f]{40}$/i.test(String(address || ''))) throw Object.assign(new Error('not a box'), { name: 'BadAddress' });
  const b = await boxState(reader(nodes), String(address).toLowerCase());
  return { held: '0x' + b.held.toString(16), ready: b.held > DUST };
}

// ── An address any wallet can pay, into Starfish (2026-12-23) ────────────
// Tacit's Receive: a deposit box of these keys, a plain Ethereum address for
// one token. What reaches it is completed into a Starfish deposit here, and a
// relay sends that and is paid out of it, so your account sends nothing.
//
// Boxes are found again from the keys alone, so they sit at numbers of
// Casberi's own, away from Tacit's move and its Tornado box. One that earns
// Tacit's rewards is publicly tied to the co-signer, so those have a range to
// themselves: an address given without rewards can never be a tied one.
const RECEIVE_BASE = 0x43420000, REWARDS_BASE = 0x43520000;
// Where Tacit's private swaps land (its own SWAP_BASE): one number a swap.
const SWAPS_BASE = wm.SWAP_BASE, SWAPS_MOST = 0xffff;
const isSwapBox = (n) => Number.isSafeInteger(n) && n >= SWAPS_BASE && n < SWAPS_BASE + SWAPS_MOST;
const RECEIVE_MISSES = 3, RECEIVE_MOST = 256;
// `dust`: under it a box holds what a past deposit paid back, not a payment;
// about twice what the relay and Starfish take.
const RECEIVES = {
  1: { quote: '/starfish-move/quote-eth', token: null, dust: 2n * 10n ** 15n },
  2: { quote: '/starfish-move/quote', token: TAC_TOKEN, dust: 2n * 10n ** 18n },
  3: { quote: '/starfish-move/quote-dai', token: DAI, dust: 3n * 10n ** 18n },
  4: { quote: '/starfish-move/quote-wsteth', token: '0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0', dust: 2n * 10n ** 15n },
};
const receiveOf = (asset) => {
  const r = RECEIVES[Number(asset)];
  if (!r) throw Object.assign(new Error('not a Starfish token'), { name: 'BadAsset' });
  return r;
};
const pad32 = (x) => String(x).replace(/^0x/, '').toLowerCase().padStart(64, '0');

// What a box holds of its token, and whether it was ever used.
async function receiveBox(env, asset, address) {
  // TAC also counts what Tacit's first chain owes the box, as Tacit's move does.
  if (Number(asset) === MOVE_TAC) return boxState(env, address);
  const { token } = receiveOf(asset);
  const [code, bal] = await Promise.all([
    env.rpc('eth_getCode', [address, 'latest']),
    token ? env.read(token, `0x70a08231${pad32(address)}`) : env.rpc('eth_getBalance', [address, 'latest']),
  ]);
  if (typeof code !== 'string' || !/^0x[0-9a-f]+$/i.test(String(bal))) throw new Error('Ethereum could not be read just now');
  const held = BigInt(bal);
  return { address: String(address).toLowerCase(), held, created: code !== '0x', used: code !== '0x' || held > 0n };
}

async function receiveScan(env, w, asset, base) {
  const used = [];
  let next = null;
  for (let n = 0, misses = 0; misses < RECEIVE_MISSES && n < RECEIVE_MOST; n += RECEIVE_MISSES) {
    const states = await Promise.all(Array.from({ length: RECEIVE_MISSES }, (_, i) => n + i).map(async (k) => (
      { n: base + k, ...await receiveBox(env, asset, await w.boxAt(base + k, Number(asset))) })));
    for (const s of states) {
      if (s.used) { used.push(s); misses = 0; } else { next ??= s; misses++; }
    }
  }
  if (!next) throw new Error('no unused address was found');
  return { used, next };
}

// The contract's own room under a token's cap, in 1e-8 of it: the leader's
// figure leaves out deposits still waiting for a block.
async function receiveRoom(read, asset) {
  const ask = async (sel) => {
    const r = String(await read(V2_CONTRACTS.chain, `0x${sel}${pad32(Number(asset).toString(16))}`)).replace(/^0x/, '');
    if (r.length < 64) throw new Error('no room could be read');
    return BigInt('0x' + r.slice(0, 64));
  };
  const [cap, inChain, waiting] = await Promise.all([ask('6cc6a48c'), ask('72245946'), ask('8e9f8087')]);
  const left = cap - inChain - waiting;
  return left > 0n ? left : 0n;
}

// The address to give for `asset`, and every one already holding a payment
// (both ranges, so a new phone finds them all).
// `also`: swap addresses this phone knows of, looked at beside them.
export async function starfishReceiveState({ root, nodes, asset, rewards = false, also = [] }) {
  const env = moveEnv(nodes), r = receiveOf(asset);
  const w = wallets.forRoot(rootOf(root));
  const [swapped, plain, earning, room, quote] = await Promise.all([
    Promise.all((also || []).filter(isSwapBox).map(async (n) => ({ n, ...await receiveBox(env, asset, await w.boxAt(n, Number(asset))) }))),
    receiveScan(env, w, asset, RECEIVE_BASE), receiveScan(env, w, asset, REWARDS_BASE),
    receiveRoom(env.read, asset), relayQuote(r.quote).catch(() => null),
  ]);
  const hexOf = (x) => '0x' + BigInt(x).toString(16);
  const { next } = rewards ? earning : plain;
  return {
    next: { n: next.n, address: next.address },
    waiting: [...plain.used, ...earning.used, ...swapped].filter((b) => b.held > r.dust).map((b) => ({ n: b.n, address: b.address, held: hexOf(b.held), rewards: b.n >= REWARDS_BASE && !isSwapBox(b.n) })),
    room: hexOf(room),
    tip: quote ? hexOf(quote.tip) : null,
  };
}

// Deposits Starfish's contract still holds for you, found from Ethereum alone:
// the record that brings one back lives on the phone that made it, and a new
// phone has none. The contract's whole list is read and matched here, so no
// node is asked about your account; only a match is then looked up.
//
// A paid address finished from here pays back to that address, and so does
// TAC moved from Tacit's first chain, so those of these keys are matched too.
const DEPOSITED = '0x6d416aa11f7b944874fb73a05959b85779562f9bec1bcfe93dfa8ad5ad743c37';
const HELD_BOXES = 24;
export async function starfishHeldDeposits({ root, nodes, owner }) {
  if (!/^0x[0-9a-f]{40}$/i.test(String(owner || ''))) throw Object.assign(new Error('no account to look for'), { name: 'BadAddress' });
  // Its own reader, never `configure`: that would reset a deposit under way.
  const { getLogs, read } = reader(nodes), strip = (x) => String(x || '').replace(/^0x/, '').toLowerCase();
  const logs = await getLogs({ address: V2_CONTRACTS.chain, topics: [DEPOSITED] });
  const w = wallets.forRoot(rootOf(root)), mine = new Set([String(owner).toLowerCase()]);
  const ranges = [...Object.keys(RECEIVES).flatMap((a) => [[RECEIVE_BASE, Number(a)], [REWARDS_BASE, Number(a)]]), ...[1, 3, 4].map((a) => [SWAPS_BASE, a]), [MOVE_BASE, MOVE_TAC]];
  for (const [base, asset] of ranges) {
    for (let n = 0; n < HELD_BOXES; n++) mine.add(String(await w.boxAt(base + n, asset)).toLowerCase());
  }
  const found = new Map();
  for (const l of logs) {
    // shares, amount, body, refund: what the contract keys a deposit by.
    const d = strip(l.data), asset = strip(l.topics?.[1]);
    if (d.length < 256 || asset.length !== 64 || !mine.has('0x' + d.slice(216, 256))) continue;
    found.set(asset + d.slice(0, 256), {
      asset: '0x' + asset, shares: String(BigInt('0x' + d.slice(0, 64))), amount: String(BigInt('0x' + d.slice(64, 128))),
      body: '0x' + d.slice(128, 192), refund: '0x' + d.slice(216, 256),
    });
  }
  const held = await Promise.all([...found].map(async ([args, reclaim]) => {
    const key = strip(await read(V2_CONTRACTS.chain, '0x0aea3f4f' + args));
    if (key.length !== 64) throw new Error('a deposit could not be read');
    const record = strip(await read(V2_CONTRACTS.chain, '0x1808eeb8' + key));
    if (record.length < 192) throw new Error('a deposit could not be read');
    // No depositor: a block took it, or it was already given back.
    if (/^0+$/.test(record.slice(24, 64))) return null;
    return { asset: Number(BigInt(reclaim.asset)), madeAt: Number(BigInt('0x' + record.slice(64, 128))), reclaim };
  }));
  return { held: held.filter(Boolean) };
}

// What one given address holds now, with no key.
export async function starfishReceiveBox({ nodes, asset, address }) {
  if (!/^0x[0-9a-f]{40}$/i.test(String(address || ''))) throw Object.assign(new Error('not a box'), { name: 'BadAddress' });
  const r = receiveOf(asset);
  const b = await receiveBox(reader(nodes), asset, String(address).toLowerCase());
  // `created`: something was completed or taken back there once.
  return { held: '0x' + b.held.toString(16), ready: b.held > r.dust, created: b.created };
}

// Everything address `n` holds into Starfish, in two parts as a deposit is:
// proved here first, with the record that brings it back if no block takes it,
// then handed to the relay (`starfishReceiveSend`), so that record is kept
// before anything can leave. `maxTip` and `maxFee` are the ceilings the page
// showed; a relay or Starfish asking more stops it, the money staying put.
let paying = null;
// Tacit's wallet keeps the record once the leader has the proof, and says so
// nowhere else before the relay is asked: the newest that pays this box back.
const keptRecord = (short, address) => {
  try {
    return JSON.parse(globalThis.localStorage.getItem(`tacit-v2-pending:${short}`) || '[]')
      .filter((x) => x?.id && x.reclaim && String(x.reclaim.refund).toLowerCase() === address)
      .sort((x, y) => Number(y.acceptedAt || 0) - Number(x.acceptedAt || 0))[0] ?? null;
  } catch { return null; }
};
export async function starfishReceiveFinish({ root, nodes, asset, n, maxTip, maxFee }) {
  if (paying) { paying.go(false); paying = null; }
  const env = moveEnv(nodes), r = receiveOf(asset), id = Number(asset);
  if (!isSwapBox(n) && (!Number.isSafeInteger(n) || ![RECEIVE_BASE, REWARDS_BASE].some((b) => n >= b && n < b + RECEIVE_MOST))) {
    throw Object.assign(new Error('not a box'), { name: 'BadAsset' });
  }
  const w = wallets.forRoot(rootOf(root));
  const address = String(await w.boxAt(n, id)).toLowerCase();
  const [quote, b, room] = await Promise.all([relayQuote(r.quote), receiveBox(env, id, address), receiveRoom(env.read, id)]);
  if (quote.tip > BigInt(maxTip)) throw Object.assign(new Error('the relay asks more now'), { name: 'RelayMore' });
  const units = b.held > quote.tip ? (b.held - quote.tip) / 10n ** 10n : 0n;
  if (units <= 0n) throw Object.assign(new Error('nothing is waiting there'), { name: 'BoxEmpty' });
  if (units > room) throw new Error('over the cap right now');
  const short = String(await w.shortAddress());
  const [proved, prove] = gate(), [decided, go] = gate();
  const p = { go, record: null, mined: false, run: null };
  p.run = w.completeBox(n, id, units, {
    refund: address, tip: quote.tip, tipTo: quote.relay, read: env.read, timeoutMs: 1, maxTip: BigInt(maxFee),
    confirm: async (info) => info.kind === 'complete-box' && String(info.refund).toLowerCase() === address && BigInt(info.fee) <= BigInt(maxFee),
    submit: async (data) => {
      p.record = keptRecord(short, address);
      prove();
      if (!await decided) throw new Error('not sent');
      const hash = await relaySubmit(data);
      p.mined = true;
      return hash;
    },
  });
  p.run.catch(() => {});
  await first(proved, p.run);
  const k = p.record?.reclaim;
  if (!p.record?.id || !k) { go(false); throw new Error('the deposit has no record to follow'); }
  paying = p;
  return {
    id: String(p.record.id),
    reclaim: { asset: String(k.asset), shares: String(k.shares), amount: String(k.amount), body: String(k.body), refund: String(k.refund) },
  };
}

// To the relay. `sent` false only when it said no, or Ethereum did: anything
// less certain may still land, and is never called not sent.
export async function starfishReceiveSend() {
  const p = paying;
  paying = null;
  if (!p) return { sent: false };
  p.go(true);
  try { await p.run; } catch (e) {
    if (!p.mined && !e?.ambiguous) return { sent: false };
  }
  return { sent: true };
}

// ── A swap inside Starfish: ETH, DAI and wstETH for each other ───────────
// Tacit's own private swap (`swapPrivate`): the token held leaves for a
// one-time address only this swap's terms can open, Tacit's relay runs one
// Uniswap call from it, and what was bought lands at an address of these
// keys, finished into Starfish as any paid address is
// (`starfishReceiveFinish`). A price past the floor for two hours and the
// token that left comes to the keys' other address instead. No account of
// yours signs or sends. Ethereum shows that someone swapped this much.
//
// Tacit's page keeps the terms and runs the rest itself. This page is gone
// when the app is, so Casberi is handed the terms before anything leaves
// (`starfishSwapStart`), and asks after it with no key (`starfishSwapState`).
const named = (name, message) => Object.assign(new Error(message), { name });
const swapAsset = (x) => {
  if (![1, 3, 4].includes(Number(x))) throw named('BadAsset', 'not a token Starfish swaps');
  return Number(x);
};
const hexed = (x) => '0x' + BigInt(x).toString(16);
const relayNo = (e) => (/gas moved/i.test(String(e?.message)) ? named('RelayMore', e.message) : /did not take/i.test(String(e?.message)) ? named('RelayNo', e.message) : named('NoRelay', String(e?.message || e)));

export async function starfishSwapQuote({ nodes, from, to, units }) {
  from = swapAsset(from); to = swapAsset(to);
  if (!swapPairs().some(([a, b]) => a === from && b === to)) throw named('BadAsset', 'not a pair Starfish swaps');
  moveEnv(nodes);
  const n = BigInt(units), wei = n * 10n ** 10n;
  const [run, tip, tipBack] = await Promise.all([swapQuote(from, to), swapTip(to), swapTip(from)]).catch((e) => { throw relayNo(e); });
  // A thousandth less than was typed: what an exit may pay under the rate.
  const paid = (n - n / 1000n) * 10n ** 10n - run.bounty;
  // The wallet pays no relay more than its own ceiling, whatever was held to.
  const dear = run.bounty / 10n ** 10n > feeCap(from, n);
  const small = dear || paid <= 0n || wei <= 5n * tipBack || wei <= RECEIVES[from].dust * 11n / 10n;
  const q = small ? { quoted: 0n, floor: 0n, thin: false } : await swapOutCheck(from, to, paid);
  return {
    gets: hexed(q.quoted), floor: hexed(q.floor), thin: q.thin,
    small: small || q.floor <= 5n * tip || q.floor <= RECEIVES[to].dust * 11n / 10n,
    bounty: hexed(run.bounty), tip: hexed(tip), tipBack: hexed(tipBack),
    // Tacit's relay brings what was bought in itself (`starfishSwapAhead`).
    brings: run.arrive === true,
  };
}

// The terms as Casberi keeps them: Tacit's own backup shape for one swap,
// with the copy sealed for these keys that the relay publishes, so a relay
// that lost the swap can be handed it again with no key.
const swapTerms = (row, seal) => ({
  escrow: String(row.escrow).toLowerCase(), n: SWAPS_BASE + row.swap.n, from: Number(row.swap.from), to: Number(row.swap.to),
  toBox: String(row.swap.toBox).toLowerCase(), fromBox: String(row.swap.fromBox).toLowerCase(), deadline: Number(row.intent.deadline), amount: hexed(row.intent.amount),
  gets: hexed(row.swap.quoted || row.swap.floor), found: row.swap.found === true,
  record: JSON.stringify({ escrow: row.escrow, intent: row.intent, swap: row.swap, seal }, (_, v) => (typeof v === 'bigint' ? String(v) : v)),
});
const swapRecord = (text) => {
  let r; try { r = JSON.parse(text); } catch { r = null; }
  if (!r?.intent || !r.swap || !/^0x[0-9a-f]{40}$/i.test(String(r.escrow))) throw named('BadReply', 'the swap record is not whole');
  const i = r.intent, big = (o, keys) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, keys.includes(k) ? BigInt(v) : v]));
  return { ...r, intent: { ...big(i, ['amount', 'bounty', 'deadline', 'nonce']), calls: i.calls.map((c) => big(c, ['value', 'amount'])), minOuts: i.minOuts.map(BigInt) } };
};

// Proved, and stopped before the relay or Starfish's leader hears of it, with
// the terms to keep. `least`: under this for the token bought and it stops, a
// price that moved since the page showed it. `maxFee` (1e-8) and `maxBounty`
// (1e-18): what the page showed Starfish and the relay taking. `next`: the
// first swap number this phone has not used.
export async function starfishSwapStart({ root, nodes, from, to, units, least, maxFee, maxBounty, next }) {
  if (flow) { flow.go(false); flow = null; }
  from = swapAsset(from); to = swapAsset(to);
  moveEnv(nodes);
  configure(nodes, { exitAndCall: true });
  const w = wallets.forRoot(rootOf(root)), short = String(await w.shortAddress());
  const key = `tacit-v2-swap-next:${short}`, had = Number(globalThis.localStorage.getItem(key) || 0);
  const from0 = Number.isSafeInteger(next) && isSwapBox(next) ? next - SWAPS_BASE : 0;
  if (from0 > had) globalThis.localStorage.setItem(key, String(from0));
  const keeper = await swapQuote(from, to).catch((e) => { throw relayNo(e); });
  if (keeper.bounty > BigInt(maxBounty)) throw named('RelayMore', 'the relay asks more now');
  // More than two notes cover is otherwise refused only while proving.
  await w.balances();
  const entry = (await readV2Fee()).assets?.find((a) => Number(a.asset) === from), most = entry ? twoNoteMax(await w.notes(), from, entry) : null;
  if (most !== null && BigInt(units) > most) throw named('TwoNotes', hexed(most));
  const [handed, hand] = gate(), [decided, go] = gate();
  const f = { go, run: null, proved: false };
  let moved = false;
  f.run = w.swapPrivate(from, BigInt(units), to, {
    keeper, maxTip: BigInt(maxFee), postWindowMs: 60000,
    confirm: async (info) => { moved = !(BigInt(info.swap?.quoted ?? 0) >= BigInt(least)); return !moved; },
    handOver: async ({ intent, escrow, seal }) => {
      const row = (await w.intents()).find((r) => String(r.escrow).toLowerCase() === String(escrow).toLowerCase());
      if (!row?.swap || !seal) throw new Error('the swap was not kept');
      hand(swapTerms(row, seal));
      if (!await decided) throw new Error('not sent');
      try { await swapHand(intent, seal); } catch (e) { throw relayNo(e); }
      f.proved = true;
    },
  });
  f.run.catch(() => {});
  flow = f;
  try { return await first(handed, f.run); } catch (e) {
    if (flow === f) flow = null;
    throw moved ? named('PriceMoved', 'less than the page showed') : e;
  }
}

// To the relay, then Starfish's leader. An error means nothing left, except
// `silent`: the leader did not answer, and may yet have taken it.
export async function starfishSwapGo() {
  const f = flow;
  if (!f || f.proved !== false) throw new Error('no swap is waiting');
  proven = null;
  f.go(true);
  try {
    const posted = await f.run;
    return { id: String(posted?.pending?.id ?? posted?.id ?? ''), silent: false };
  } catch (e) {
    const status = Number(e?.status || 0);
    if (!f.proved || !proven || (status >= 400 && status < 500)) throw e;
    return { id: '', silent: true };
  } finally { proven = null; if (flow === f) flow = null; }
}

// Where a swap stands, read with no key and without `configure`. `stage`:
// waiting (its token has not left Starfish), ready (the relay may run it),
// arrived, returned, late (time ran out with the token still at its one-time
// address), or done (both addresses were emptied, on this phone or another).
const swapAsked = new Map();
export async function starfishSwapState({ nodes, record }) {
  const r = swapRecord(record), env = reader(nodes), m = r.swap, i = r.intent;
  const [held, owed, got, back] = await Promise.all([
    receiveBox(env, m.from, r.escrow).then((b) => b.held),
    env.read(V2_CONTRACTS.chain, `0xa7bd6f1b${pad32(Number(m.from).toString(16))}${pad32(r.escrow)}`).then((x) => BigInt(x)),
    receiveBox(env, m.to, m.toBox), receiveBox(env, m.from, m.fromBox),
  ]);
  const have = held + owed, late = Math.floor(Date.now() / 1000) > Number(i.deadline) + 120;
  const floor = BigInt(m.floor || 0);
  // Half of what was due: the few units a swap leaves behind are not it.
  const stage = floor > 0n && got.held * 2n >= floor ? 'arrived' : back.held * 2n >= i.amount ? 'returned'
    : have > 0n ? (late || have < i.amount ? 'late' : 'ready') : got.created || back.created ? 'done' : 'waiting';
  let relay = null;
  if (['waiting', 'ready', 'late'].includes(stage)) {
    const ask = await swapAsk(r.escrow);
    relay = ask?.state ?? null;
    // Lost by the relay, or called over while the token is still there.
    const lost = ask === null || (have > 0n && ['ran', 'returned'].includes(relay));
    if (lost && (stage !== 'waiting' || !late) && Date.now() - (swapAsked.get(r.escrow) || 0) > 60000) {
      swapAsked.set(r.escrow, Date.now());
      relay = (await swapHand(i, r.seal ?? null).catch(() => null))?.state ?? relay;
    }
  }
  return { stage, got: hexed(got.held), back: hexed(back.held), relay, came: got.created ? 'to' : back.created ? 'back' : null };
}

// The way back when the relay has not sent one whose time ran out: the
// router's own refund, which pays only this swap's address. Anyone may send it.
export function starfishSwapBack({ record }) {
  const r = swapRecord(record);
  return { to: V2_CONTRACTS.calls.toLowerCase(), data: '0x' + String(wm.refundCall(r.intent, RECEIVES[r.swap.from].token || '0x' + '0'.repeat(40))).replace(/^0x/, '') };
}

// ── A take-out as another token, followed with no key ────────────────────
const outRecord = (text) => {
  let r; try { r = JSON.parse(text); } catch { r = null; }
  if (!r?.intent || !OUT_ASSETS.has(Number(r.asset)) || !/^0x[0-9a-f]{40}$/i.test(String(r.escrow))) throw named('BadReply', 'the take-out record is not whole');
  const i = r.intent, big = (o, keys) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, keys.includes(k) ? BigInt(v) : v]));
  return { ...r, asset: Number(r.asset), intent: { ...big(i, ['amount', 'bounty', 'deadline', 'nonce']), calls: i.calls.map((c) => big(c, ['value', 'amount'])), minOuts: i.minOuts.map(BigInt) } };
};

// What its one-time address still holds of the token that left (`have`),
// whether its time ran out, and where Tacit's relay says it is: `ran`,
// `returned` (the price stayed past its least, and the token that left went
// to the address instead), or null. A relay that lost it is handed it again.
const outAsked = new Map();
export async function starfishOutState({ nodes, record }) {
  const r = outRecord(record), env = reader(nodes), i = r.intent;
  const [held, owed] = await Promise.all([
    receiveBox(env, r.asset, r.escrow).then((b) => b.held),
    env.read(V2_CONTRACTS.chain, `0xa7bd6f1b${pad32(r.asset.toString(16))}${pad32(r.escrow)}`).then((x) => BigInt(x)),
  ]);
  const have = held + owed, late = Math.floor(Date.now() / 1000) > Number(i.deadline) + 120;
  const ask = await swapAsk(r.escrow);
  let relay = ask?.state ?? null;
  if ((ask === null || (have > 0n && ['ran', 'returned'].includes(relay))) && !late && Date.now() - (outAsked.get(r.escrow) || 0) > 60000) {
    outAsked.set(r.escrow, Date.now());
    relay = (await swapHand(i).catch(() => null))?.state ?? relay;
  }
  return { have: hexed(have), late, relay };
}

// The way back when the relay has not sent one whose time ran out: the
// router's own refund, which pays only the address it was going to.
export function starfishOutBack({ record }) {
  const r = outRecord(record);
  return { to: V2_CONTRACTS.calls.toLowerCase(), data: '0x' + String(wm.refundCall(r.intent, RECEIVES[r.asset].token || '0x' + '0'.repeat(40))).replace(/^0x/, '') };
}

// ── A swap brought in by Tacit's relay, so it takes one hold ─────────────
// Tacit's own (`prepare` in vendor/.../swap.js): right after a swap starts,
// while these keys are open, deposits of the swap's own address are proved
// ahead, one for each of a few amounts round the quote, one at its least,
// and one for the token that left, should the price run away. Each is the
// address's signed `complete` call and the spend Starfish takes it in by,
// good for nothing else. The relay sends the largest that fits once the
// trade has run. What arrives above it stays at the address, yours to add.
// `maxTip`, `maxTipBack`: the most the relay may be paid to bring each in,
// in the token's base units. → how many it holds for each side.
const AHEAD_STEADY = [0, -4, 4], AHEAD_MOVING = [0, -25, 25];
const AHEAD_SIGN_SECS = 6000n;
export async function starfishSwapAhead({ root, nodes, record, maxTip, maxTipBack }) {
  const r = swapRecord(record), m = r.swap, i = r.intent, none = { to: 0, back: 0 };
  const env = moveEnv(nodes);
  configure(nodes, { exitAndCall: true });
  const w = wallets.forRoot(rootOf(root));
  const terms = await swapQuote(Number(m.from), Number(m.to)).catch(() => null);
  if (!terms?.arrive || !m.relay || !same(terms.relay, m.relay) || typeof w.prepareBox !== 'function') return none;
  const holds = await swapAsk(r.escrow);
  if (!holds?.state || ['ran', 'returned'].includes(holds.state)) return none;
  if (BigInt(Math.floor(Date.now() / 1000)) >= BigInt(i.deadline)) return none;
  const quoted = BigInt(m.quoted || 0), floor = BigInt(m.floor || 0), UNIT = 10n ** 10n;
  const rungs = [];
  const side = async (name, asset, box, targets, max) => {
    const q = await swapTip(asset).catch(() => null);
    if (q === null) return [];
    // A fifth over the tip asked now: gas may rise before the swap runs.
    const tip = q * 6n / 5n, seen = new Set();
    if (tip > BigInt(max)) return [];
    return targets.filter((t) => t > tip && tip * 5n <= t).map((t) => String((t - tip) / UNIT))
      .filter((a) => a !== '0' && !seen.has(a) && seen.add(a)).map((amount) => ({ name, asset, box, amount, tip }));
  };
  if (quoted > 0n && floor > 0n) {
    const steady = (Number(m.from) === 1 && Number(m.to) === 4) || (Number(m.from) === 4 && Number(m.to) === 1);
    const [nearest, ...rest] = (steady ? AHEAD_STEADY : AHEAD_MOVING).map((b) => quoted * BigInt(10000 + b) / 10000n).filter((t) => t > floor);
    const to = await side('to', Number(m.to), m.toBox, nearest === undefined ? [floor] : [nearest, floor, ...rest], maxTip);
    const back = await side('back', Number(m.from), m.fromBox, [BigInt(i.amount)], maxTipBack);
    // The likeliest, its least, the way back, then the rest.
    rungs.push(...to.slice(0, 2), ...back, ...to.slice(2));
  }
  const made = { to: 0, back: 0 };
  if (!rungs.some((x) => x.name === 'to')) return made;
  for (const x of rungs) {
    try {
      const dep = await w.prepareBox(w.swapBase + Number(m.n), x.asset, x.amount, { refund: x.box, tip: x.tip, tipTo: m.relay, validUntil: BigInt(i.deadline) + AHEAD_SIGN_SECS, read: env.read });
      await swapArrive(r.escrow, dep.data, dep.payload);
      made[x.name]++;
    } catch (e) {
      // A relay that takes none is not asked again; one proof that failed leaves the rest.
      if (Number(e?.status) === 503 || Number(e?.status) === 404) break;
    }
  }
  return made;
}

// For a phone that kept nothing: swaps still on their way, opened from the
// sealed copies on Ethereum, and any token waiting at a swap's address.
export async function starfishSwapRecover({ root, nodes }) {
  configure(nodes, { exitAndCall: true });
  const w = wallets.forRoot(rootOf(root));
  await w.swapRecover();
  const swaps = [];
  for (const row of (await w.intents()).filter((r) => r.swap?.found)) {
    if ((await w.swapStatus(row)).stage !== 'done') swaps.push(swapTerms(row, await w.swapSeal(row)));
  }
  const boxes = (await w.swapScan()).filter((b) => b.held > RECEIVES[b.asset].dust)
    .map((b) => ({ n: b.index, asset: b.asset, address: String(b.box).toLowerCase(), held: hexed(b.held) }));
  return { swaps, boxes };
}

// The move walked with nothing sent (2026-12-18), for `-tacitEngineProbe
// starfishmove`: the boxes scanned, the next one read, the relay's tip and
// Starfish's TAC room, then a completion of the next box proved here and
// stopped at its proof, before Starfish's leader or the relay hears of it.
// Two stops: the wallet's own `proof` stage throws, and every request that
// would hand a spend or a transaction to anyone is refused at the door.
const SENDS = /\/spend\b|\/forced\b|\/starfish-move\/complete|eth_sendRawTransaction|eth_sendTransaction/;
export async function starfishMoveDry({ root, nodes, units }) {
  const env = moveEnv(nodes);
  const w = wallets.forRoot(rootOf(root));
  const door = globalThis.fetch;
  let refused = 0;
  globalThis.fetch = async (input, init = {}) => {
    const url = input instanceof Request ? input.url : String(input);
    const body = typeof init.body === 'string' ? init.body : '';
    if (SENDS.test(url) || SENDS.test(body)) { refused++; throw new Error('the probe sends nothing'); }
    return door(input, init);
  };
  const hexOf = (x) => '0x' + BigInt(x).toString(16);
  const t = performance.now();
  try {
    const [{ used, next }, room, quote] = await Promise.all([scanBoxes(env, w), tacRoom(env.read), relayQuote()]);
    const box = await boxState(env, next.address);
    const scanned = Math.round(performance.now() - t);
    const value = BigInt(units ?? 10_000_000_000);
    const stop = Object.assign(new Error('stopped at the proof'), { name: 'ProbeStop' });
    let proof = null, fee = null, asked = null;
    const p = performance.now();
    try {
      await w.completeBox(MOVE_BASE + next.n, MOVE_TAC, value, {
        refund: next.address, tip: quote.tip, tipTo: quote.relay, read: env.read, timeoutMs: 1,
        maxTip: value,
        confirm: async (info) => { asked = info; return true; },
        onStage: (stage, info) => {
          if (stage === 'fee') fee = info?.units ?? null;
          if (stage === 'proof') { proof = info; if (info?.fits !== false) throw stop; }
        },
        submit: async () => { throw stop; },
      });
      throw new Error('the completion did not stop at its proof');
    } catch (e) {
      if (e !== stop) throw e;
    }
    return {
      next: { n: next.n, address: next.address, held: hexOf(box.held), created: box.created },
      used: used.length,
      room: hexOf(room.room),
      tip: hexOf(quote.tip),
      relay: quote.relay,
      fee: fee != null ? hexOf(fee) : null,
      kind: asked?.kind ?? null,
      proveMs: Math.round(performance.now() - p),
      bytes: Number(proof?.bytes ?? 0),
      limit: Number(proof?.limit ?? 0),
      scanMs: scanned,
      refused,
    };
  } finally {
    globalThis.fetch = door;
  }
}
