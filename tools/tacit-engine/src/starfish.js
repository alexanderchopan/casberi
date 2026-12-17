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
import { configureV2Wallet, v2WalletFactory } from '../vendor/dapp/starfish/wallet/starfish-v2-wallet.js';
import { V2_ASSETS } from '../vendor/dapp/starfish/wallet/starfish-v2.js';
import { keccak_256 } from '../vendor/dapp/vendor/tacit-deps.min.js';

// The block the beta's landing contract was deployed in (Tacit's
// `dapp/starfish/wallet/page.js`), and the span one node answers for logs.
const BORN = 26645808n;
const SPAN = 9500n;

// A public node turns a burst away with a page that is not JSON, so calls go
// to each one three at a time and a turned-away call waits and asks again.
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
function rpcAt(url) {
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
        try { return await once(method, params); } catch (e) { if (i === 3) throw e; await wait(600 * 2 ** i); }
      }
    } finally { done(); }
  };
}

// `nodes`: the Ethereum nodes to read. Two or more and Tacit's wallet wants
// two of them to agree on the contract's settings and the pool's rate; one
// is your own node, read alone.
function configure(nodes, extra = {}) {
  const all = nodes.map(rpcAt);
  const first = all[0];
  const call = (to, data) => [{ to, data }, 'latest'];
  // Every request leaves through the engine's one door (net.js).
  (globalThis.__tacitV2 ||= {}).routeFetch = (url, init) => fetch(url, init);
  configureV2Wallet({
    chainId: 1,
    read: (to, data) => first('eth_call', call(to, data)),
    readEach: all.length > 1
      ? async (to, data) => (await Promise.allSettled(all.map((r) => r('eth_call', call(to, data))))).map((r) => (r.status === 'fulfilled' ? r.value : null))
      : undefined,
    getLogs: async (filter) => {
      const head = BigInt(await first('eth_blockNumber', []));
      const asks = [];
      for (let a = BORN; a <= head; a += SPAN) {
        const b = a + SPAN - 1n;
        asks.push(first('eth_getLogs', [{ ...filter, fromBlock: '0x' + a.toString(16), toBlock: b < head ? '0x' + b.toString(16) : 'latest' }]));
      }
      return (await Promise.all(asks)).flat();
    },
    // Tacit's wallet checks an exit's address against Starfish's own
    // contracts and writes it EIP-55, both by keccak.
    keccak: keccak_256,
    owner: undefined,
    sendTx: undefined,
    ...extra,
  });
}

const rootOf = (hex) => {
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
  const held = await wallets.forRoot(rootOf(root)).balances();
  return {
    held: V2_ASSETS.map((a) => ({ symbol: a.symbol, units: '0x' + BigInt(held[a.id] ?? 0).toString(16) })),
    ms: Math.round(performance.now() - t),
  };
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
// so a transaction that goes out can never strand it. Only ETH: TAC and DAI
// need a permit their owner signs, and your account is a Safe.
let flow = null;
const ETH = 1;

const gate = () => { let open; const p = new Promise((r) => { open = r; }); return [p, open]; };
const first = (p, run) => Promise.race([p, run.then(() => { throw new Error('the deposit ended before it was sent'); })]);

export async function starfishDepositStart({ root, nodes, owner, units }) {
  if (flow) flow.go(false);
  if (!/^0x[0-9a-f]{40}$/i.test(String(owner || ''))) throw Object.assign(new Error('no account to pay from'), { name: 'BadAddress' });
  const [quoted, quote] = gate(), [decided, go] = gate(), [handed, hand] = gate();
  let sent;
  const hash = new Promise((ok, no) => { sent = { ok, no }; });
  configure(nodes, {
    owner: String(owner).toLowerCase(),
    // The transaction, handed to Casberi; its hash comes back once sent.
    sendTx: async (tx) => { hand(tx); return hash; },
  });
  const wallet = wallets.forRoot(rootOf(root));
  // Read first: the wallet skips a deposit number already landed.
  await wallet.balances();
  const run = wallet.deposit(ETH, BigInt(units), { confirm: async (info) => { quote(info); return decided; } });
  run.catch(() => {});
  flow = { go, handed, sent, run };
  const info = await first(quoted, run);
  return { amount: '0x' + BigInt(info.amount).toString(16), fee: '0x' + BigInt(info.fee).toString(16) };
}

// Go: proved, handed to the leader, and the transaction to send.
export async function starfishDepositGo() {
  if (!flow) throw new Error('no deposit is waiting');
  flow.go(true);
  const tx = await first(flow.handed, flow.run);
  return { to: String(tx.to).toLowerCase(), data: String(tx.data), value: '0x' + BigInt(tx.value).toString(16) };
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
  if (flow) { flow.go(false); flow.sent?.no(Object.assign(new Error('cancelled'), { code: 4001 })); flow = null; }
  return {};
}

// Take out: an exit to your own Ethereum account (2026-12-16). Tacit's
// wallet proves it and hands it to Starfish's leader; the block that takes
// it pays the address. No transaction is sent from this phone, so the
// wallet is handed no `sendTx` and no `owner`. Only to a 0x address: a
// `tacit2:` or name would be a private send, which this does not offer.
const EXIT_ASSETS = new Set([1, 2, 3, 4]);
export async function starfishExitStart({ root, nodes, asset, units, to }) {
  if (flow) flow.go(false);
  if (!/^0x[0-9a-f]{40}$/i.test(String(to || ''))) throw Object.assign(new Error('not an Ethereum address'), { name: 'BadAddress' });
  if (!EXIT_ASSETS.has(Number(asset))) throw Object.assign(new Error('not a Starfish token'), { name: 'BadAsset' });
  const [quoted, quote] = gate(), [decided, go] = gate();
  configure(nodes);
  const wallet = wallets.forRoot(rootOf(root));
  const run = wallet.send(Number(asset), BigInt(units), String(to).toLowerCase(), {
    confirm: async (info) => { quote(info); return decided; },
  });
  run.catch(() => {});
  flow = { go, run };
  const info = await first(quoted, run);
  if (!info.exit || String(info.recipient).toLowerCase() !== String(to).toLowerCase()) {
    flow.go(false); flow = null;
    throw Object.assign(new Error('the exit is not to your account'), { name: 'BadAddress' });
  }
  return {
    amount: '0x' + BigInt(info.amount).toString(16),
    fee: '0x' + BigInt(info.fee).toString(16),
    arrives: '0x' + BigInt(info.exitProceeds ?? info.amount).toString(16),
  };
}

// Go: proved and handed to the leader. Its id, once Starfish took it.
export async function starfishExitGo() {
  if (!flow || flow.sent) throw new Error('no exit is waiting');
  const f = flow;
  f.go(true);
  try {
    const posted = await f.run;
    return { id: String(posted?.pending?.id ?? posted?.id ?? '') };
  } finally { if (flow === f) flow = null; }
}

// What Starfish holds and the account's own address, for Receive.
export async function starfishAddress({ root, nodes }) {
  configure(nodes);
  const wallet = wallets.forRoot(rootOf(root));
  return { address: String(await wallet.address()), short: String(await wallet.shortAddress()) };
}
