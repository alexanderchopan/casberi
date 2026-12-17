// STARFISH, TACIT'S SECOND CHAIN, READ ONLY (2026-12-16). Tacit's own wallet
// for it (vendor/dapp/starfish/wallet/, MIT, pinned by hash) opens the
// account a root makes and adds up its notes. It fetches every block the
// same way for every wallet, and holds each one to the record the landing
// contract published on Ethereum before it takes it, so Tacit's server
// cannot hide, invent or spend a note unseen.
//
// Read only: it is configured with no owner, no signer and no `sendTx`, so
// it has nothing to deposit or withdraw with, and nothing here sends.
import { configureV2Wallet, v2WalletFactory } from '../vendor/dapp/starfish/wallet/starfish-v2-wallet.js';
import { V2_ASSETS } from '../vendor/dapp/starfish/wallet/starfish-v2.js';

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
function configure(nodes) {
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
