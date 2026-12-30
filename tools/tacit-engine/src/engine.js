// The Tacit engine: Tacit's own standalone private-ETH wallet
// (vendor/tacit-evm-pool-wallet.js, MIT), opened VIEW-ONLY.
//
// It is given no provider, so it has nothing to send with: `open` derives the
// account from a 32-byte key, `read` finds its notes on one network and adds
// them up. The prove worker (snarkjs) is never started, because nothing here
// proves. Making money private, sending and taking out are not built.
import './net.js';
import './scan-store.js';
import { makeEvmPoolWallet, CHAINS, POOL, ROUTER } from '../vendor/tacit-evm-pool-wallet.js';
// The Tacit chain, where private TAC is held as shares of one pool: Tacit's
// own chain wallet (vendor/dapp/, MIT), for its key derivation and its note
// scan ONLY. It is given no prover, so it cannot spend; nothing here calls
// `spend`, `publish` or `makeNote`.
import { makeChainWallet, worthOf } from '../vendor/dapp/tacit-chain-wallet.js';
import { stretched } from './stretch.js';
import { bitcoinTac, bitcoinAddress, tokenNames, assetIdFor } from './btc-tac.js';
import { CONFIDENTIAL_DEPLOYMENTS } from '../vendor/dapp/confidential-deployments.js';
import { spentList } from './spent.js';
import { chainSeed, chainLane } from '../vendor/dapp/tacit-chain-lane.js';
import { unifiedAddress } from '../vendor/dapp/tacit-unified.js';
import { zapQuote, zapRun, looseShares, readReserves, assetRow, marketOf, ackKind } from '../vendor/dapp/farm/zap.js';
import { secp, keccak_256, sha256, hexToBytes, bytesToHex } from '../vendor/dapp/vendor/tacit-deps.min.js';
// Tacit's DeFi pool, its private pool on Ethereum: Tacit's own pool library
// (vendor/dapp/confidential-pool-ux.js, MIT), for its `balance` read and,
// the three steps that leave a farm.
// It is where a Tacit-chain deposit the chain does not take goes back to.
import { makeConfidentialPoolUx } from '../vendor/dapp/confidential-pool-ux.js';
import { setActiveNetwork } from '../vendor/dapp/confidential-deployments.js';
import { poseidon2, poseidon3, poseidon4, poseidon5 } from '../vendor/dapp/vendor/tacit-poseidon.min.js';
// Making TAC private: Tacit's own chain client proves a
// deposit with Tacit's own prover on this phone, and hands it, with the
// permit your co-signer signs, to the Tacit chain's leader. The engine never
// signs and never sends a transaction: the permit is the wallet's, checked
// by the app before it is asked for (`TacitShield`).
import { makeChainClient } from '../vendor/dapp/tacit-chain-client.js';
import { feeHeld, leaderFetch } from './fee-held.js';
import { makeTacitAddress } from '../vendor/dapp/tacit-address.js';
import { makeHalo2System } from '../vendor/dapp/btc-pool-halo2-prover.js';
import pin from '../vendor/dapp/btc-pool/pin.json';
// Leaving a farm: Tacit's own farm steps, as its Earn tab takes
// them. Each step is built and signed here with the account's key and
// proved and sent by Tacit's relay; the app's own account sends nothing.
import * as farmOps from '../vendor/dapp/farm-ops.js';
import { starfishRead, starfishHeldDeposits, starfishTime, starfishDepositStart, starfishDepositGo, starfishDepositSent, starfishDepositCancel, starfishAddress, starfishExitStart, starfishExitGo, starfishExitSeen, starfishForceCall, starfishGiftLink, starfishGiftState, starfishGiftBack, starfishTerms, starfishReclaimCall, starfishMoveState, starfishMoveComplete, starfishBox, starfishMoveDry, starfishCombineStart, starfishReceiveState, starfishReceiveBox, starfishReceiveFinish, starfishReceiveSend, starfishSwapQuote, starfishSwapStart, starfishSwapGo, starfishSwapState, starfishSwapBack, starfishSwapRecover, starfishExitPost, starfishOutState, starfishOutBack, starfishSwapAhead } from './starfish.js';
import { tideRead, tideJoinStart, tideJoinGo, tideJoinSent, tideLeaveStart, tideLeaveGo, tideCancel, tideExitHand, tideExitState, tideReclaimCall, tideInboxState, tideInboxBox, tideInboxStart, tideInboxGo, tideInboxSend, tideInboxCancel } from './tide.js';

const POSEIDON = { 2: poseidon2, 3: poseidon3, 4: poseidon4, 5: poseidon5 };
const poseidon = (xs) => POSEIDON[xs.length](xs);
const strip = (h) => String(h ?? '').replace(/^0x/, '');

const now = () => performance.now();
const hex = (n) => '0x' + BigInt(n).toString(16);

// One wallet per network, all from the one key. The key is held only inside
// Tacit's wallet objects, and goes when the page does (`close`, or the app
// dropping the web view).
let wallets = new Map();
let nodes = new Map();
// The key, for the chain read: the chain's keys are made from it
// (`chainSeed`). Zeroed and dropped by `close`.
let identity = null;
let pool = null;
// The chain client for a deposit, and the one deposit being made: proved,
// waiting for the co-signer's permit. Both go with `close`.
let client = null;
let pending = null;
// The return path's next free slot, asked for as soon as a deposit is
// quoted: reading it takes about a minute, the proof about ten seconds.
let backIndex = null;
// The DeFi read in flight. Its pass of the pool holds every Wrap log, so the
// return path's slot waits for it and reads only what came after; asked at
// once, the two passes read the whole pool twice through Tor, and on a phone
// the second never ended (user, 2026-11-25: "just stays on this screen
// forever spinning").
let defiRead = null;
// The pool's whole pass has been read on this page (`readDefi`): its Wrap
// logs are in hand, so a wrap's slot is found at once. Without it Tacit's
// library walks the pool's history range by range over Tor, which on a
// phone never finished (2026-12-08: Swap sat at "Tacit is proving the swap").
let poolWalked = false;
async function poolReady(kind) {
  if (defiRead) { say(`${kind} waits for the DeFi read`); await defiRead.catch(() => {}); }
  if (poolWalked || !identity) return;
  say(`${kind} reads the pool first`);
  await methods.defi().catch(() => {});
}
// A spend's proof in flight: the farm read waits for it.
let proving = null;
let outPending = null;
// The pool's PUBLIC logs, kept by the app between launches (the page keeps
// nothing: its store is non-persistent), so a read fetches only the blocks
// after the last one. Tacit's library checks what it is handed against the
// chain's trees and drops a store that does not add up. No key, note or memo
// passes through here.
const logStore = (() => {
  const h = globalThis.webkit?.messageHandlers?.engineLogs;
  if (!h) return null;
  const ask = async (m) => { const r = await h.postMessage(JSON.stringify(m)); return r ? JSON.parse(r) : undefined; };
  return {
    get: (key) => ask({ op: 'get', key }).catch(() => undefined),
    put: (key, value) => ask({ op: 'put', key, value }),
    del: (key) => ask({ op: 'del', key }),
  };
})();
function forget() { identity?.fill(0); identity = null; client = null; pending = null; backIndex = null; defiRead = null; outPending = null; join?.sent?.rej(Object.assign(new Error('closed'), { code: 4001 })); join = null; if (swap) swap.ready = null; }

// **ETH INTO A FARM (2026-12-08), Tacit's own zap (`vendor/dapp/farm/zap.js`)
// whole.** The relay proves your share note while nothing has left; the
// phone sends one transaction to Tacit's router (it adds the ETH to the
// pool, shields the share it mints and settles that proof; run as a call
// first, so exactly that share or nothing); the relay then bonds the note
// to the farm. `join` is the one in hand: its quote, the transaction the
// phone is asked to send, and the step it is on.
let join = null;
// Share notes taken out since this page opened: the pool's history can still
// show one unspent for a few seconds after.
const takenOut = new Set();
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const rpcAt = (rpcUrl) => async (method, params) => {
  const r = await fetch(rpcUrl, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) });
  const j = await r.json();
  if (j.error) throw Object.assign(new Error(String(j.error.message || 'the node refused')), { revert: j.error.code === 3 || /revert/i.test(String(j.error.message || '')) });
  return j.result;
};
// TAC, cUSD and cBTC are registered with the pool at its deployment, as
// Tacit's farm page has it (`dapp/farm/app.js` BUILTIN_ROW).
const BUILTIN_ROW = { underlying: null, unitScale: 10n ** 10n, poolMinted: true, decimals: 18 };
// The private swap's one quote in hand (`swapQuote`), and its proof once made.
let swap = null;
// What Swap's private choice buys, by the name the phone says it in.
const SWAP_TO = { TAC: 'TAC', USD: 'cUSD', BTC: 'cBTC' };
const SWAP_FEE_BPS = 30;
// The router's wrap-and-settle at most (`wrapSettleCall`'s gas limit).
const SWAP_GAS = 750000n;
// The relay's tip addresses Tacit publishes (`dapp/teth/read.js`
// RELAY_TIP_TO, RELAY_TIP_SPLITTER): any other is refused.
const RELAY_TIP_ADDRESSES = ['0x006cd14f36f65ecbb29b2519ccbe63a0dc8549f2', '0xf5ebbe5db610f64d29a0dc5e9534074af12834f9'];

// `ownFetch`: the reads that name your own (a receipt, a lock's spent flag,
// your deposits). Tacit sends them through its private route when a page
// names no fetch, and otherwise to the first two nodes of its list, neither
// of which the engine declares. Here each goes to the Ethereum node the app
// opened the engine with (`nodes`: MEV Blocker, or your own node), through
// the engine's one door (net.js: Tor, the receipts ledger).
const ownFetch = (_url, init) => {
  const at = nodes.get(1);
  return at ? fetch(at, init) : Promise.reject(Object.assign(new Error('Ethereum is not open'), { name: 'NotOpen' }));
};

function poolUx() {
  setActiveNetwork('mainnet');
  return (pool ||= makeConfidentialPoolUx({ secp, keccak256: keccak_256, sha256, ownFetch, network: 'mainnet', logStore }));
}

// A line in the app's log (`tacitEngine| page |`), never a key or a note.
function say(line) { try { globalThis.webkit.messageHandlers.engineLog.postMessage(String(line)); } catch {} }

// A spend's stages with their times, so a phone's slow prove says where it
// stands: the note tree read from the leader, the prover loaded, the proof.
function stages(kind, t) {
  say(`spend ${kind} begins: notes and tree`);
  return (stage) => say(`spend ${kind} ${stage} at ${Math.round(now() - t)} ms`);
}

// A spend proves on the page's one thread, so it waits for the DeFi read in
// flight (the reads that held Make private) rather than
// share the thread with it.
async function settle(kind) {
  if (!defiRead) return;
  const t = now();
  say(`spend ${kind} waits for the DeFi read`);
  await defiRead.catch(() => {});
  say(`spend ${kind} waited ${Math.round(now() - t)} ms`);
}

// **A SPEND PROVES TWO NOTES AT MOST (user, 2026-12-10: "Tacit didn't
// answer" over $164 in many earned notes).** Tacit's own `withdraw` merges
// notes first (`combine`); Casberi called `prepareWithdraw` alone, and the
// client refused any amount past the two largest notes. The quote says how
// many merges and their fee (`merge`), the receipt shows it before the hold,
// and the prove merges first, each merge a pay to yourself on Tacit's chain.
function mergeOf(q) {
  return q?.merge?.steps ? { steps: Number(q.merge.steps), fee: hex(q.merge.fee ?? 0n) } : null;
}

// `check` (fee-held.js) before each round, which reads the fee anew.
async function merged(c, kind, units, check) {
  const t = now();
  const done = await named(c.combine(kind, BigInt(units), {
    onProgress: check,
    onCombine: (s) => check() ?? say(s.done ? `spend ${kind} merged ${s.done} at ${Math.round(now() - t)} ms` : `spend ${kind} merge ${s.step} of ${s.steps}`),
  }));
  return done;
}

// The proof on its way: kept for `outHand` only once the fee it pays is held.
async function provedOut(made, kind, t, check) {
  outPending = null;
  proving = made;
  try { const p = await made; check(); outPending = p; } finally { if (proving === made) proving = null; }
  say(`spend ${kind} proved in ${Math.round(now() - t)} ms`);
  return { proveMs: Math.round(now() - t) };
}

// The client's refusals, named so the phone says each in its own words
// (`TacitAccount.actWords`), never "Tacit didn't answer".
async function named(p) {
  try { return await p; } catch (e) {
    const m = String(e?.message ?? '');
    if (e?.settling || /settling/.test(m)) throw Object.assign(new Error(m), { name: 'Settling' });
    if (/too many to merge|more than your notes carry/.test(m)) throw Object.assign(new Error(m), { name: 'TooManyNotes' });
    if (/more than you hold/.test(m)) throw Object.assign(new Error(m), { name: 'MoreThanHeld' });
    throw e;
  }
}

function nextBackIndex() {
  if (!backIndex) {
    const key = Uint8Array.from(identity);
    const warm = defiRead ? defiRead.catch(() => {}) : Promise.resolve();
    backIndex = warm.then(() => poolUx().nextWrapIndex({ walletPriv: key, ticker: 'TAC' })).finally(() => key.fill(0));
    backIndex.catch(() => { backIndex = null; });
  }
  return backIndex;
}

function wallet(chainId) {
  const w = wallets.get(Number(chainId));
  if (!w) throw Object.assign(new Error(`network ${chainId} is not open`), { name: 'NotOpen' });
  return w;
}

const methods = {
  async info() {
    return { pool: POOL, router: ROUTER, chains: Object.keys(CHAINS).map(Number) };
  },

  // `networks`: [{ chainId, rpcUrl, relayUrl }]. `relayUrl` is Tacit's history
  // feed for that network; the wallet keeps a page of it only if the tree it
  // builds is one the pool itself has held, so the feed is checked, not trusted.
  async open({ key, networks }) {
    if (!/^0x[0-9a-fA-F]{64}$/.test(key ?? '')) throw Object.assign(new Error('the key must be 32 bytes'), { name: 'BadKey' });
    for (const w of wallets.values()) w.terminate();
    wallets = new Map();
    nodes = new Map();
    forget();
    identity = hexToBytes(key.slice(2));
    const opened = [];
    for (const n of networks ?? []) {
      const chainId = Number(n.chainId);
      if (!Object.hasOwn(CHAINS, chainId)) throw Object.assign(new Error(`Tacit has no pool on network ${chainId}`), { name: 'UnknownNetwork' });
      const t = now();
      const w = await makeEvmPoolWallet({ chainId, identityKey: key, rpc: n.rpcUrl, relay: n.relayUrl ?? null });
      wallets.set(chainId, w);
      nodes.set(chainId, n.rpcUrl);
      opened.push({ chainId, address: String(w.address), receive: String(w.receive.address), ms: Math.round(now() - t) });
    }
    // One key, one address: every network answers with the same one.
    return { address: opened[0]?.address ?? null, networks: opened };
  },

  // Your notes on one network, from the pool's own history.
  async read({ chainId }) {
    const w = wallet(chainId);
    const t = now();
    const s = await w.sync();
    const notes = (w.notes() ?? []).length;
    let waiting = 0n;
    try { waiting = BigInt(await w.receive.waiting()); } catch {}
    // What the whole pool holds on this network: how much there is to hide
    // among. One public read of the pool's own balance; it names no one.
    let pool = null;
    try {
      const r = await fetch(nodes.get(Number(chainId)), { method: 'POST', headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_getBalance', params: [POOL, 'latest'] }) });
      const j = await r.json();
      if (typeof j.result === 'string') pool = hex(BigInt(j.result));
    } catch {}
    return {
      chainId: Number(chainId), balance: hex(s.balance ?? 0n), waiting: hex(waiting), pool, notes,
      leaves: Number(s.leaves ?? 0), block: Number(s.block ?? 0), behind: Number(s.behind ?? 0),
      ms: Math.round(now() - t),
    };
  },

  // Your private TAC on the Tacit chain. `blocks` is the chain's contract on
  // Ethereum, read at `rpcUrl`; `leader` is Tacit's server for the chain's
  // notes. Every note's memo is tried with your key, and a note counts only
  // if the leaf it opens to is the leaf the leader listed. The notes are
  // SHARES of one pool; `worth` is what they are worth in TAC (8 decimals) at
  // the pool's rate, read from the contract.
  //
  // The leader is believed for which notes exist and which are spent: this
  // read does not rebuild the chain's note tree to check it. A read, so a
  // lying leader could show a wrong figure and could move nothing.
  // `from` and `known` resume a scan where the last one stopped: the notes it
  // found, kept by the app on this phone, and the next entry to try. Each
  // known note is checked again against the leader's spent list.
  async chain({ rpcUrl, blocks, leader, from = 0, known = [], upTo = 0 }) {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    if (!/^0x[0-9a-fA-F]{40}$/.test(blocks ?? '') || !/^https:\/\//.test(leader ?? '')) throw Object.assign(new Error('the chain is not named'), { name: 'BadChain' });
    const t = now();
    const selector = (sig) => bytesToHex(keccak_256(new TextEncoder().encode(sig))).slice(0, 8);
    const call = async (sig) => {
      const r = await fetch(rpcUrl, { method: 'POST', headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_call', params: [{ to: blocks, data: '0x' + selector(sig) }, 'latest'] }) });
      const j = await r.json();
      if (typeof j.result !== 'string' || strip(j.result).length !== 64) throw Object.assign(new Error(`the chain's contract did not answer ${sig}`), { name: 'ChainRead' });
      return strip(j.result);
    };
    const [chain, asset, pool, shares] = [await call('CHAIN()'), await call('TAC_ASSET()'), await call('pool()'), await call('shares()')];
    const w = makeChainWallet({ poseidon, prover: null, chain: '0x' + chain, asset: BigInt('0x' + asset) });
    const get = async (path) => {
      const r = await fetch(leader.replace(/\/$/, '') + path);
      if (!r.ok) throw Object.assign(new Error(`the leader answered ${r.status} for ${path.split('?')[0]}`), { name: 'Leader' });
      return r.json();
    };
    const seed = chainSeed(identity);
    let k;
    try { k = w.keys(seed); } finally { seed.fill(0); }
    // **A SCAN IN STRETCHES (user, 2026-12-01: "my tacit balance isn't
    // showing up").** With `upTo`, this call tries at most that many notes
    // and says where it stopped: the phone keeps each stretch, so a scan
    // from the start that iOS ends part way is not begun again.
    const stretch = stretched((at, limit) => get(`/notes?from=${at}&limit=${limit}`), from, upTo);
    // Read once, after the notes (so none spent meanwhile is counted), and
    // read whether or not a note was found, so asking says nothing.
    let list;
    const spent = () => (list ||= spentList(w, get, chain));
    const found = await w.scan(k, {
      notes: stretch.notes,
      spent: async (nullifier) => (await spent()).has(nullifier.toLowerCase()),
    }, { from: Number(from) || 0, keep: false, known: (known || []).map((n) => ({ index: Number(n.index), value: BigInt(n.value), s: hexToBytes(strip(n.s)), leaf: BigInt(n.leaf) })) });
    await spent();
    const held = found.notes.reduce((a, n) => a + BigInt(n.value), 0n);
    const rate = { pool: BigInt('0x' + pool), shares: BigInt('0x' + shares) };
    // A PQ ID: the key's own record names another chain address, whose notes
    // are under a root this page does not hold. Said, never guessed at.
    let elsewhere = false;
    try {
      const record = await get(`/address/key/${bytesToHex(secp.getPublicKey(identity, true))}`);
      if (record?.address && 'tc1' + strip(record.address) !== w.encodeAddress(w.address(k))) elsewhere = true;
    } catch {}
    return {
      shares: hex(held), worth: hex(worthOf(held, rate)), notes: found.notes.length, spent: found.spent.length,
      next: Number(found.next), done: stretch.seen() === null || Number(found.next) >= stretch.seen(),
      kept: found.notes.map((n) => ({ index: n.index, value: hex(n.value), s: '0x' + bytesToHex(n.s), leaf: hex(n.leaf) })),
      chainAddress: w.encodeAddress(w.address(k)),
      // Your whole Tacit address (`tacit1…`), as Tacit's page shows it: what
      // a payment link names, so a payer on Tacit's site finds your chain
      // lane. Without a post-quantum key: the plain address, still paid.
      tacitAddress: unifiedAddress(identity, chainLane(identity)).address,
      leaves: Number(found.next), pool: hex(rate.pool), allShares: hex(rate.shares), elsewhere,
      ms: Math.round(now() - t),
    };
  },

  // Your private TAC in Tacit's DeFi pool (cTAC), as Tacit's own page reads
  // it: the pool's notes tried with your key, in passes until the library
  // says it has read them all. 8 decimals, as on the Tacit chain.
  async defi() {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    const read = readDefi();
    defiRead = read;
    try { const r = await read; poolWalked = true; return r; } finally { if (defiRead === read) defiRead = null; }
  },

  // The key's own Bitcoin address, where Tacit's TAC on Bitcoin is held. The
  // app asks a public explorer what is there and hands the answer to
  // `bitcoinTac`; this page reaches no explorer itself.
  async bitcoinAddress() {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    return { address: bitcoinAddress(identity) };
  },

  // TAC held on Bitcoin, READ ONLY (src/btc-tac.js): nothing is signed or
  // sent. `utxos` is the explorer's list of the address's unspent outputs and
  // `txs` the transaction of each, both as the explorer's own JSON text. A
  // note counts only when the key opens it AND Tacit's set of live notes,
  // checked against the digest the pool on Ethereum holds (read at `rpcUrl`),
  // has it at that commitment. 8 decimals, as on the Tacit chain.
  async bitcoinTac({ rpcUrl, utxos, txs }) {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    const t = now();
    const list = JSON.parse(utxos), byId = new Map(JSON.parse(txs).map((x) => [x.txid, x]));
    const address = bitcoinAddress(identity);
    const pool = CONFIDENTIAL_DEPLOYMENTS.mainnet.pool;
    const r = await bitcoinTac({
      priv: identity,
      explorer: async (path) => {
        if (path === `/address/${address}/utxo`) return list;
        const tx = byId.get(path.replace(/^\/tx\//, ''));
        if (!tx) throw Object.assign(new Error('a transaction was not given'), { name: 'Explorer' });
        return tx;
      },
      live: async () => {
        const res = await fetch('https://api.tacit.finance/reflection/live?network=mainnet');
        if (!res.ok) throw new Error(`reflection/live ${res.status}`);
        return res.json();
      },
      attested: async () => {
        const res = await fetch(rpcUrl, { method: 'POST', headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_call',
            params: [{ to: pool, data: '0x' + bytesToHex(keccak_256(new TextEncoder().encode('attestedReflectionDigest()'))).slice(0, 8) }, 'latest'] }) });
        return (await res.json()).result;
      },
    });
    // Where each other token was made, as Tacit says it; kept only when it
    // hashes to the token's own id. The name is read from Bitcoin after.
    const others = [];
    for (const o of r.others) {
      try {
        const res = await fetch(`https://api.tacit.finance/assets/${o.asset}?network=mainnet`);
        const j = res.ok ? await res.json() : null;
        if (j && typeof j.etch_txid === 'string' && assetIdFor(j.etch_txid, j.etch_vout) === o.asset)
          others.push({ asset: o.asset, units: hex(o.units), notes: o.notes, etchTxid: j.etch_txid, etchVout: j.etch_vout });
      } catch { /* left out */ }
    }
    return { address: r.address, units: hex(r.units), notes: r.notes, unverified: hex(r.unverified), unverifiedNotes: r.unverifiedNotes,
      unread: r.unread, attested: r.attested, height: r.height, sats: hex(r.sats), others, unnamed: r.others.length - others.length,
      ms: Math.round(now() - t) };
  },

  // THE NAMES OF THE OTHER TOKENS, READ FROM BITCOIN: `tokens` are the
  // `others` above, `txs` the transactions that made them (the explorer's
  // JSON text). A token whose transaction does not check out has no name.
  async bitcoinTokenNames({ tokens, txs }) {
    const byId = new Map(JSON.parse(txs).map((x) => [x.txid, x]));
    const names = await tokenNames({ tokens, explorer: async (path) => byId.get(path.replace(/^\/tx\//, '')) });
    return { names };
  },

  // THE POOL'S PUBLIC WRAP LOGS, READ AHEAD: the slot a Make
  // private's return path needs comes from every TAC Wrap log, and a phone
  // fetching them at the hold waited minutes (user, 2026-12-06: "it took
  // 260s"). No key: the same query the slot asks, kept in the app's log
  // store, so the slot then fetches only the blocks after this.
  async warm() {
    const t = now();
    say('warm begins');
    await poolUx().warmWrapLogs({ ticker: 'TAC' });
    const ms = Math.round(now() - t);
    say(`warm done at ${ms} ms`);
    return { ms };
  },

  // Tacit's farms: each LP pool's TAC emission over a year, the
  // shares staked in it, and the pool's own reserves, as Tacit's farm
  // program reads them for anyone. No key: the account need not be open.
  // Value units are 8 decimals, every asset the farms pair alike.
  async farms() {
    const t = now();
    const ux = poolUx();
    const program = ux.farmProgram();
    // Each farm's own last day, past ones too: a farm with a controller of its
    // own ends on its own day, and an ended one says when it did.
    const [a, p0] = await Promise.all([program.aprInputs(), program.program()]);
    const ends = new Map(p0.pools.map((p) => [p.pid, Number(p.epoch ? p.epoch.periodFinish : p0.epoch.periodFinish) || null]));
    return {
      pools: a.pools.filter((p) => p.amm).map((p) => ({
        pair: String(p.pair || ''), lpAsset: String(p.lpAsset).toLowerCase(),
        perYear: hex(p.tacPerYearUnits), staked: hex(p.stakedShares), shares: hex(p.amm.totalShares),
        a: String(ux.tickerOf(p.amm.assetA) || ''), b: String(ux.tickerOf(p.amm.assetB) || ''),
        reserveA: hex(p.amm.reserveA), reserveB: hex(p.amm.reserveB),
        ends: ends.get(p.pid) ?? null,
      })),
      ms: Math.round(now() - t),
    };
  },

  // Your farm positions: the LP shares you have bonded into a
  // farm and the TAC each has earned and not yet claimed, found with your
  // key as Tacit's own Earn tab finds them. Read only: nothing is claimed.
  async farmed() {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    const t = now();
    const key = Uint8Array.from(identity);
    // After the DeFi read, as the return path's slot (it reads the same
    // pool logs), and never beside a spend's proof on the page's one thread.
    if (defiRead) await defiRead.catch(() => {});
    if (proving) await proving.catch(() => {});
    try {
      const ux = poolUx();
      const list = await ux.farmPositions({ walletPriv: key });
      const positions = list.map((p) => ({ pair: String(p.pair || ''), lpAsset: String(p.lpAsset).toLowerCase(), shares: hex(p.shares), pending: hex(p.pendingUnits) }));
      // Shares in no farm: a deposit the relay did not finish, or a
      // withdrawal stopped before its take-out. Yours all the same, so they
      // stand with the farm they are of. Read after the positions, so one
      // just bonded is never counted twice, and not while one is on its way in.
      // Farms with a controller of their own (SPX's) are listed apart.
      if (!join?.run || join.done || join.error) {
        const loose = await looseShares({ t: ux, priv: () => Uint8Array.from(key), pools: [...(ux.cfg?.farm?.pools || []), ...(ux.cfg?.farm?.standalone || [])] });
        for (const { pool: farm, note } of loose) {
          if (takenOut.has(note.nullifier)) continue;
          const lpAsset = String(farm.lpAsset).toLowerCase();
          const bonded = positions.find((p) => p.lpAsset === lpAsset);
          if (bonded) bonded.shares = hex(BigInt(bonded.shares) + BigInt(note.value));
          else positions.push({ pair: String(farm.pair || ''), lpAsset, shares: hex(note.value), pending: '0x0', loose: true });
        }
      }
      return { positions, ms: Math.round(now() - t) };
    } finally { key.fill(0); }
  },

  // LEAVING A FARM, in Tacit's own three steps, each its own
  // call so the app can say where it stands and pick up where it stopped:
  // 1. `farmClaim`: harvest what the position has earned, as a wTAC note.
  //    A harvest re-stamps the position, so it goes first: an unbond pays
  //    out nothing unharvested.
  // 2. `farmRelease`: unbond the position's shares back as an LP-share note.
  //    The few seconds earned since the claim, under 0.01 TAC, are left to
  //    the farm (Tacit's own rule, `HARVEST_WORTH`).
  // 3. `farmTakeOut`: take each LP-share note of that pool out of the pool
  //    as its two coins, the relay's fee from the first.
  // Every step is signed here and proved and sent by Tacit's relay, which
  // sees the step's witness; nothing is sent from your Casberi account.
  // What taking a farm's shares out costs now: Tacit's relay fee,
  // in the pool's first coin, which the take-out pays from that coin. A read:
  // nothing is built or signed. The coins themselves the app works out from
  // the pool's reserves, which the farm read already holds.
  async farmQuote({ lpAsset }) {
    const ux = poolUx();
    const row = await farmPoolRow(lpAsset);
    let a = row.reserves.assetA, b = row.reserves.assetB;
    if (BigInt(a) > BigInt(b)) [a, b] = [b, a];
    const ticker = ux.poolTickerOf(String(a).toLowerCase());
    const fee = await ux.gasAwareMinFee(ticker, 'lpremove');
    const coin = heldRow(a, fee);
    return { fee: hex(fee), ticker: coin ? coin.ticker : String(ticker || ''), decimals: coin ? coin.decimals : 8 };
  },

  async farmClaim({ lpAsset }) {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    await settle('farm claim');
    const key = Uint8Array.from(identity);
    try {
      const pos = await farmPosition(key, lpAsset);
      if (!pos) return { claimed: '0x0', position: false };
      if (!farmOps.unharvested(pos)) return { claimed: '0x0', position: true };
      const t = now();
      say('farm claim begins');
      const r = await farmOps.harvest(poolUx(), key, pos).catch(farmStep('Claim'));
      say(`farm claim settled at ${Math.round(now() - t)} ms`);
      return { claimed: hex(r.net ?? r.reward ?? 0n), position: true, tx: String(r.txHash || '') };
    } finally { key.fill(0); }
  },

  async farmRelease({ lpAsset }) {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    await settle('farm release');
    const key = Uint8Array.from(identity);
    try {
      const pos = await farmPosition(key, lpAsset);
      if (!pos) return { shares: '0x0', position: false };
      const t = now();
      say('farm release begins');
      const r = await farmOps.unbond(poolUx(), key, pos).catch(farmStep('Release'));
      say(`farm release settled at ${Math.round(now() - t)} ms`);
      return { shares: hex(r.shares ?? pos.shares ?? 0n), position: true, tx: String(r.txHash || '') };
    } finally { key.fill(0); }
  },

  // `shares`: what `farmRelease` just let go, waited for by its amount, so an
  // older loose share alone is never taken for all of it. `fee`: the relay's
  // fee you were shown, held as the chain leader's is (fee-held.js).
  async farmTakeOut({ lpAsset, shares = null, fee = null }) {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    await settle('farm take out');
    const key = Uint8Array.from(identity);
    try {
      const row = await farmPoolRow(lpAsset);
      const ux = poolUx();
      // The released note, read fresh with its witness: a scan right after
      // the release may not have it yet, so a few passes, a few seconds apart.
      const freed = BigInt(shares || 0), isFreed = (n) => freed > 0n && BigInt(n.value) === freed;
      let notes = [];
      const read = () => notes.length > 0 && (!freed || notes.some(isFreed));
      for (let pass = 0; pass < 6 && !read(); pass++) {
        if (pass) await sleep(5000);
        const b = await ux.balance(key, { spent: true, positions: false, recent: 150 });
        notes = farmOps.lpNotes(b.notes, row).filter((n) => !takenOut.has(n.nullifier));
      }
      if (!read()) return { out: [], found: false };
      notes.sort((a, b) => Number(isFreed(b)) - Number(isFreed(a)));
      const t = now();
      const out = [];
      for (const note of notes) {
        say('farm take out begins');
        let r;
        try { r = await farmOps.takeOut(await relayHeld(ux, row, fee), key, row, note).catch(farmStep('TakeOut')); }
        catch (e) {
          // What was released is out. An older share that would not go (one
          // worth less than the fee) stays, shown with its farm.
          if (freed && note !== notes[0]) { say('farm take out: an older share stays'); continue; }
          throw e;
        }
        takenOut.add(note.nullifier);
        say(`farm take out settled at ${Math.round(now() - t)} ms`);
        out.push(heldRow(r.assetA, r.netA), heldRow(r.assetB, r.dB));
      }
      return { out: out.filter(Boolean), found: true };
    } finally { key.fill(0); }
  },

  // What a deposit of `units` (TAC, 8 decimals) costs and lands as now.
  // **BEFORE ANY SIGNATURE (user, 2026-11-27: "you sign before
  // you read the fee"):** the fee is the chain's, the same for every
  // account, so with no account open it is asked through a client on a
  // throwaway key that proves nothing and is never handed anything.
  // **A PRIVATE SWAP FROM ETH (2026-12-08), as Tacit's own swap page makes
  // it (`dapp/swap/private.js`, one hop).** What `wei` of ETH from `from`
  // buys of `to` (TAC, cUSD, cBTC) in Tacit's DeFi pool: the pool's own
  // quote, the relay's tip (its own quote, paid to an address Tacit
  // publishes or nothing is sent), the network fee, and what it gives up
  // against the market. The swap is fixed to the pool as it stands when
  // proved: a pool that moves first makes the call fail before it is sent.
  async swapQuote({ rpcUrl, to, wei, from, tacEth = 0, ethUsd = 0, btcUsd = 0 }) {
    if (!/^0x[0-9a-fA-F]{40}$/.test(from ?? '')) throw Object.assign(new Error('no account pays'), { name: 'BadAccount' });
    const ux = poolUx(), rpc = rpcAt(rpcUrl), w = BigInt(wei);
    const into = SWAP_TO[to], meta = into && ux.assetByTicker[into], eth = ux.assetByTicker.cETH;
    if (!meta || !eth) throw Object.assign(new Error('Tacit does not swap into that'), { name: 'BadSwap' });
    const units = w / 10n ** 10n;
    if (units <= 0n) throw Object.assign(new Error('too little to swap'), { name: 'TooLittle' });
    const [q, tq, gp, bal] = await Promise.all([
      ux.quoteRoute({ asset0: eth.assetId, amountIn: units, path: [{ assetNext: meta.assetId, feeBps: SWAP_FEE_BPS }] }),
      fetch(`https://api.tacit.finance/confidential/quote?asset=cETH&amountWei=${w}`).then((r) => (r.ok ? r.json() : null)),
      rpc('eth_gasPrice', []).then(BigInt).catch(() => 0n),
      rpc('eth_getBalance', [from, 'latest']).then(BigInt).catch(() => null),
    ]);
    if (!q || !(q.amountOut > 0n)) throw Object.assign(new Error('Tacit\'s pool for that is not open'), { name: 'NoPool' });
    const tipTo = String(tq?.tipSplitter || tq?.recommendedTipRecipient || '');
    if (!/^\d+$/.test(String(tq?.recommendedWrapTipWei ?? ''))) throw Object.assign(new Error('Tacit\'s relay did not quote. Try again in a moment'), { name: 'Relay' });
    if (!RELAY_TIP_ADDRESSES.includes(tipTo.toLowerCase())) throw Object.assign(new Error('Tacit\'s relay named a tip address Casberi does not know, so nothing will be sent'), { name: 'Relay' });
    const tip = BigInt(tq.recommendedWrapTipWei);
    // What comes out, in the coin's own decimals (pool units are 8 places).
    const out = Number(q.amountOut) / 1e8;
    const inEth = Number(w) / 1e18;
    const outEth = to === 'TAC' ? out * Number(tacEth) : to === 'USD' ? (ethUsd > 0 ? out / Number(ethUsd) : 0) : (ethUsd > 0 ? out * Number(btcUsd) / Number(ethUsd) : 0);
    const checked = outEth > 0;
    const fee = SWAP_GAS * gp;
    swap = { to, wei: w, tip, tipTo, rpcUrl, from, out: q.amountOut, toAsset: meta.assetId, ready: null };
    return {
      out: String(out), tip: hex(tip), fee: hex(fee), value: hex(w + tip),
      over: bal != null && w + tip + fee > bal, checked, cost: checked ? Math.max(0, (1 - outEth / inEth) * 100) : null,
    };
  },

  // Proves the quoted swap (Tacit's relay, about a minute) and answers with
  // the one transaction: Tacit's router wraps the ETH and settles the swap,
  // the relay's tip in it. Checked as a call first; a proof that does not
  // pay what was quoted (within 2%) is not used.
  async swapStart() {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    const s = swap;
    if (!s) throw Object.assign(new Error('nothing is quoted'), { name: 'NothingQuoted' });
    const ux = poolUx(), rpc = rpcAt(s.rpcUrl);
    const priv = () => Uint8Array.from(identity);
    let index = null;
    try {
      if (!s.ready) {
        await poolReady('swap');
        index = await ux.nextWrapIndex({ walletPriv: priv(), ticker: 'cETH' });
        say('swap proving');
        s.ready = await ux.proveWrapSwap({ walletPriv: priv(), toAsset: s.toAsset, amountWei: s.wei, feeBps: SWAP_FEE_BPS, index,
          waitOpts: { viaRelay: true, timeoutMs: 6 * 60e3, intervalMs: 3000 } });
      }
      const got = BigInt(s.ready.built.amountOut);
      if (got * 100n < s.out * 98n) { s.ready = null; throw Object.assign(new Error('The pool moved since the quote. Check the new figures'), { name: 'Moved' }); }
      const call = ux.wrapSettleCall({ built: s.ready.built, proven: s.ready.proven, ethFeeWei: s.tip, feeRecipient: s.tipTo });
      const value = '0x' + BigInt(call.value).toString(16);
      try { await rpc('eth_call', [{ from: s.from, to: call.to, value, data: call.data }, 'latest']); }
      catch (e) { s.ready = null; throw Object.assign(new Error(e?.revert ? 'The swap would not go through as the pool stands, so nothing was sent. Try again' : 'The swap could not be checked, so nothing was sent. Try again in a moment'), { name: 'Check' }); }
      say('swap checked');
      return { to: call.to, data: call.data, value, out: String(Number(got) / 1e8) };
    } catch (e) {
      if (index != null && !s.ready) { try { ux.releaseWrapIndex?.({ walletPriv: priv(), ticker: 'cETH', index }); } catch {} }
      throw e;
    }
  },

  // The phone sent the swap: Tacit's relay is told where it landed.
  async swapSent({ hash }) {
    if (!/^0x[0-9a-fA-F]{64}$/.test(hash ?? '')) throw Object.assign(new Error('not a transaction hash'), { name: 'BadHash' });
    const job = swap?.ready?.proven?.jobId;
    if (job) await Promise.resolve(poolUx().relay.landed?.(job, hash.toLowerCase())).catch(() => {});
    swap = null;
    return {};
  },

  // Not sent: the proof is let go (its slot costs nothing).
  async swapStopped() {
    if (swap?.ready && identity) { try { poolUx().releaseWrapIndex?.({ walletPriv: Uint8Array.from(identity), ticker: 'cETH', index: swap.ready.built.index }); } catch {} }
    if (swap) swap.ready = null;
    return {};
  },

  // What `wei` of ETH from `from` buys in the farm whose share is `lpAsset`:
  // the ETH it takes, the shares, the network fee, what it gives up against
  // the market (`cost`, %), and what that asks of you first (`ack`: nil,
  // "box" a tick, "type" the number typed), Tacit's thresholds.
  // No key: the account opens at the hold, after the quote.
  async farmJoinQuote({ rpcUrl, lpAsset, wei, from, tacEth = 0, ethUsd = 0, btcUsd = 0 }) {
    if (!/^0x[0-9a-fA-F]{40}$/.test(from ?? '')) throw Object.assign(new Error('no account pays'), { name: 'BadAccount' });
    const ux = poolUx(), rpc = rpcAt(rpcUrl);
    const call = ({ to, data, from: f }) => rpc('eth_call', [{ to: to.toLowerCase(), data, ...(f ? { from: f.toLowerCase() } : {}) }, 'latest']);
    const a = await ux.farmProgram().aprInputs();
    const p = a.pools.find((x) => String(x.lpAsset).toLowerCase() === String(lpAsset).toLowerCase());
    if (!p?.poolId || !p.amm) throw Object.assign(new Error('that farm takes no ETH'), { name: 'BadFarm' });
    const pool = { pid: p.pid, poolId: p.poolId, lpAsset: p.lpAsset, pair: p.pair, totalShares: p.stakedShares, tacPerDayForPool: 0 };
    const builtIn = marketOf(p.pair, { tacEth: 1, ethUsd: 1, btcUsd: 1 }) != null;
    const q = await zapQuote({
      pool, wei: BigInt(wei), live: false,
      reserves: () => readReserves(call, ux.cfg.pool, p.poolId),
      gasPrice: () => rpc('eth_gasPrice', []).then(BigInt),
      balance: async () => BigInt(await rpc('eth_getBalance', [from, 'latest'])),
      market: marketOf(p.pair, { tacEth: Number(tacEth) || 0, ethUsd: Number(ethUsd) || 0, btcUsd: Number(btcUsd) || 0 }),
      asset: (res) => assetRow(call, ux.cfg.pool, res.assetB).catch(() => null).then((row) => row || (builtIn ? BUILTIN_ROW : null)),
    });
    join?.sent?.rej(Object.assign(new Error('quoted again'), { code: 4001 }));
    join = { q, pool, rpcUrl, from, ready: join?.ready && join.ready.pid === pool.pid && join.ready.wei === q.wei ? join.ready : null };
    if (!q.plan) return { plan: false };
    return {
      plan: true, value: hex(q.plan.value), shares: hex(q.plan.shares), fee: hex(q.fee), over: !!q.over,
      cost: Number(q.cost || 0), off: q.off ? Number(q.off.gap || 0) : null, ack: ackKind(q), checked: !!q.checked,
    };
  },

  // Starts the zap on the quote in hand and answers with the one
  // transaction once the share is proved and the call checks: `to` (Tacit's
  // router), `data`, `value`. The phone sends it and says `farmJoinSent`;
  // the zap then waits for it to land and the relay bonds the share. A stop
  // before the send keeps the proof for another press of the same amount.
  async farmJoinStart() {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    const j = join;
    if (!j?.q?.plan) throw Object.assign(new Error('nothing is quoted'), { name: 'NothingQuoted' });
    const rpc = rpcAt(j.rpcUrl);
    await poolReady('farm join');
    j.step = 'prepare'; j.error = null; j.done = null; j.hash = null;
    let asked;
    const tx = new Promise((res, rej) => { asked = { res, rej }; });
    const wallet = {
      sendTx: ({ to, data, value }) => new Promise((res, rej) => { j.sent = { res, rej }; asked.res({ to, data, value: '0x' + BigInt(value).toString(16) }); }),
      receipt: async (hash) => {
        for (let i = 0; i < 450; i++) {
          const r = await rpc('eth_getTransactionReceipt', [hash]).catch(() => null);
          if (r) return r;
          await sleep(4000);
        }
        throw Object.assign(new Error('the transaction has not landed after half an hour'), { name: 'NotLanded' });
      },
    };
    const priv = () => Uint8Array.from(identity);
    j.run = zapRun({ t: poolUx(), rpc, wallet, from: j.from, priv, pool: j.pool, q: j.q, ready: j.ready,
      say: (step, detail) => { j.step = step; if (step === 'sent') j.hash = detail; say(`farm join ${step}`); } })
      .then((out) => { j.done = { hash: out.hash, bond: out.bond?.txHash || null }; j.ready = null; },
        (e) => { j.error = e; if (e?.ready) j.ready = e.ready; asked.rej(e); });
    return await tx;
  },

  // The phone sent the transaction `farmJoinStart` answered with: its hash.
  async farmJoinSent({ hash }) {
    if (!join?.sent) throw Object.assign(new Error('nothing waits to be sent'), { name: 'NothingProved' });
    if (!/^0x[0-9a-fA-F]{64}$/.test(hash ?? '')) throw Object.assign(new Error('not a transaction hash'), { name: 'BadHash' });
    join.sent.res(hash.toLowerCase());
    return {};
  },

  // The phone did not send it (you stopped, or the send failed): the proof
  // is kept for another press of the same amount.
  async farmJoinStopped() {
    join?.sent?.rej(Object.assign(new Error('not sent'), { code: 4001 }));
    return {};
  },

  // Where the zap stands: `step` (prepare, proving, check, confirm, sent,
  // landed, bonding, done), `done` once bonded, `error` in Tacit's own words
  // when it said them, `share` when the ETH is already a private share.
  async farmJoinStatus() {
    const j = join;
    if (!j) return { step: null };
    const e = j.error;
    return {
      step: j.step ?? null, hash: j.hash ?? null, done: j.done ?? null,
      error: e ? (e.said ? String(e.message) : String(e?.shortMessage || e?.message || e)) : null,
      said: !!e?.said, share: !!e?.share, stopped: e?.code === 4001, kept: !!j.ready,
    };
  },

  async shieldQuote({ rpcUrl, blocks, leader, units }) {
    const c = identity ? await chainClient({ rpcUrl, blocks, leader }) : quoteClient({ rpcUrl, blocks, leader });
    if (identity) nextBackIndex();
    const q = await c.quote('shield', BigInt(units));
    return { fee: hex(q.fee), arrives: hex(q.arrives), cap: q.cap == null ? null : hex(q.cap), sweepFee: hex(q.sweepFee ?? 0n) };
  },

  // Proves a deposit of `units` on this phone and works out where it goes:
  // the inbox the permit names, and the return path ("back") a deposit the
  // chain does not take is given back to, in Tacit's DeFi pool under your
  // key. Nothing leaves the phone but reads.
  // `fee`: the leader's fee you were shown (fee-held.js), as every proof's.
  async shieldProve({ rpcUrl, blocks, leader, units, fee }) {
    if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
    // The return path's slot waits for the DeFi read (it reads the same pool
    // logs), which takes minutes on a phone: ask for it now, so that wait
    // runs beside the proof, not after it. Each stage is logged.
    const t = now();
    say(`shield begins${defiRead ? ', DeFi read in flight' : ''}`);
    const slot = nextBackIndex();
    slot.then(() => say(`shield slot at ${Math.round(now() - t)} ms`), () => {});
    const c = await chainClient({ rpcUrl, blocks, leader });
    const s = await feeHeld(c, fee, (check) => c.shield(BigInt(units), { onProgress: check }));
    const proveMs = Math.round(now() - t);
    say(`shield proved at ${proveMs} ms`);
    const index = await slot;
    backIndex = null;
    const key = Uint8Array.from(identity);
    let back;
    try {
      back = '0x' + strip(poolUx().buildWrap({ walletPriv: key, amountWei: (BigInt(units) * 10n ** 10n).toString(), ticker: 'TAC', index }).commit).toLowerCase();
    } finally { key.fill(0); }
    const inbox = await s.inbox(back);
    say(`shield inbox at ${Math.round(now() - t)} ms`);
    const deadline = BigInt(Math.floor(Date.now() / 1000) + 3600);
    const sweepFee = BigInt(s.sweepFee ?? 0n);
    pending = { s, back, inbox, deadline, sweepFee, units: BigInt(units) };
    return {
      inbox, back, index, deadline: Number(deadline), value: hex(s.permitValue(sweepFee)), sweepFee: hex(sweepFee),
      fee: hex(s.fee ?? 0n), shares: hex(s.deposit.shares), units: hex(BigInt(units)), proveMs,
      // The deposit's own words, so the app can ask the chain itself which
      // inbox they make before the permit names it.
      deposit: { shares: hex(s.deposit.shares), amount: hex(s.deposit.amount), cx: s.deposit.cx, cy: s.deposit.cy, body: s.deposit.body },
    };
  },

  // Hands the proved deposit to the leader with your co-signer's permit.
  // The leader sweeps exactly the permit's value into the inbox and puts
  // the deposit in a block; `kept` is what to ask again with if it is lost.
  async shieldHand({ owner, v, r, s: sig }) {
    if (!pending) throw Object.assign(new Error('nothing is proved'), { name: 'NothingProved' });
    const p = pending;
    const permit = { owner: String(owner).toLowerCase(), fee: String(p.sweepFee), deadline: String(p.deadline), v: Number(v), r, s: sig, back: p.back };
    const { id, kept } = await p.s.offer({ back: p.back, permit, meta: { inbox: p.inbox, src: 'casberi' } });
    pending = null;
    return { id, kept: JSON.stringify(kept) };
  },

  // The same hand-off with no permit, for TAC your Casberi account pays
  // into the inbox itself: the leader holds the deposit until the inbox is
  // funded, then puts it in a block. Asked BEFORE the account pays, so a
  // refusal costs nothing.
  async shieldOffer() {
    if (!pending) throw Object.assign(new Error('nothing is proved'), { name: 'NothingProved' });
    const p = pending;
    const { id, kept } = await p.s.offer({ back: p.back, meta: { inbox: p.inbox, src: 'casberi-account' } });
    pending = null;
    return { id, kept: JSON.stringify(kept) };
  },

  // BACK TO PUBLIC. Your private TAC on the Tacit chain, out to
  // an Ethereum address: proved on this phone with the Tacit key, handed to
  // the leader, and once it lands in a block the address is OWED it on
  // Tacit's contract, which anyone may pay out with `withdraw(address)`.
  // No wallet signs: the proof is the spend.
  //
  // What a withdrawal of `units` costs now, and the most that can go, after
  // the account's notes are read (the client keeps its own, in memory).
  // **BEFORE THE ACCOUNT OPENS:** the fee and the holders' cut
  // are the chain's, the same for everyone, so with no account open they
  // are asked through the keyless quoter; `most`, which needs your notes,
  // is then null and the app holds the amount to what you hold.
  async outQuote({ rpcUrl, blocks, leader, units }) {
    if (!identity) return keylessOut('withdraw', { rpcUrl, blocks, leader, units });
    const c = await chainClient({ rpcUrl, blocks, leader });
    await c.scan();
    const q = await c.quote('withdraw', BigInt(units || 0));
    return { fee: hex(q.fee), holders: hex(q.holders ?? 0n), most: hex(q.most ?? 0n), merge: mergeOf(q) };
  },

  // Proves the withdrawal of `units` to `to`; nothing leaves the phone.
  async outProve({ rpcUrl, blocks, leader, to, units, fee }) {
    const c = await chainClient({ rpcUrl, blocks, leader });
    await settle('withdraw');
    return await feeHeld(c, fee, async (check) => {
      await merged(c, 'withdraw', units, check);
      const t = now(), stage = stages('withdraw', t);
      const made = named(c.prepareWithdraw(String(to), BigInt(units), { onProgress: (s) => { check(); stage(s); } }));
      return await provedOut(made, 'withdraw', t, check);
    });
  },

  // Hands the proved withdrawal to the leader; answers once it is queued
  // (the client keeps watching it land on its own).
  async outHand() {
    if (!outPending || !client) throw Object.assign(new Error('nothing is proved'), { name: 'NothingProved' });
    const p = outPending;
    outPending = null;
    return await new Promise((resolve, reject) => {
      let told = false;
      client.send(p, { onStatus: (st) => {
        if (!told && st && st.status === 'queued') { told = true; resolve({ id: String(st.id), kept: JSON.stringify(st.kept ?? null, (_, v) => (typeof v === 'bigint' ? v.toString() : v)) }); }
      } }).catch((e) => { if (!told) { told = true; reject(e); } });
    });
  },

  // SEND PRIVATELY. Private TAC on the Tacit chain to another
  // Tacit account: its chain address (`tc1…`) or its whole Tacit address
  // (`tacit1…`, whose chain lane names it). Proved with the Tacit key, handed
  // to the leader like a withdrawal (`outHand`), and nothing to collect: the
  // note is theirs once a block takes it.
  async payQuote({ rpcUrl, blocks, leader, units }) {
    if (!identity) return keylessOut('pay', { rpcUrl, blocks, leader, units });
    const c = await chainClient({ rpcUrl, blocks, leader });
    await c.scan();
    const q = await c.quote('pay', BigInt(units || 0));
    return { fee: hex(q.fee), holders: hex(q.holders ?? 0n), most: hex(q.most ?? 0n), merge: mergeOf(q) };
  },

  async payProve({ rpcUrl, blocks, leader, to, units, fee }) {
    const c = await chainClient({ rpcUrl, blocks, leader });
    const recipient = await payRecipient(c, String(to).trim());
    await settle('pay');
    return await feeHeld(c, fee, async (check) => {
      await merged(c, 'pay', units, check);
      const t = now(), stage = stages('pay', t);
      const made = named(c.preparePay(recipient, BigInt(units), { onProgress: (s) => { check(); stage(s); } }));
      return await provedOut(made, 'pay', t, check);
    });
  },

  // Whether `to` names a Tacit account this send can reach, and its chain
  // lane's address, without proving anything.
  async payCheck({ rpcUrl, blocks, leader, to }) {
    const c = await chainClient({ rpcUrl, blocks, leader });
    await payRecipient(c, String(to).trim());
    return {};
  },

  // TAC Tacit's contract owes `address`, in wei, waiting for `withdraw`.
  async owed({ rpcUrl, blocks, leader, address }) {
    const c = await chainClient({ rpcUrl, blocks, leader });
    return { wei: hex(await c.owed(String(address))) };
  },

  // A handed deposit's state at the leader: queued, landed or refused.
  // The same hand-off again, word for word, of a deposit the leader no
  // longer has: what `offer` posted, kept by the app (`kept`). Asked first
  // whether its note already landed, so nothing is handed twice. Needs no
  // key and proves nothing; a deposit's place in the chain is its own, so
  // the same one can land once.
  async shieldAgain({ leader, kept }) {
    const base = leader.replace(/\/$/, '');
    const e = JSON.parse(kept);
    if (!e?.submission?.publics || !e?.deposit || !e?.extra?.back) throw new Error('not a kept deposit');
    const at = await Promise.all((e.leaves || []).map((l) => fetch(`${base}/leaf/${l}`).then((r) => r.ok, () => false)));
    if (at.includes(true)) return { landed: true };
    const r = await fetch(base + '/spend', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ ...e.submission, ...e.extra }),
    });
    if (!r.ok) {
      const j = await r.json().catch(() => ({}));
      throw new Error(j.error || `the leader refused it (${r.status})`);
    }
    return { landed: false };
  },

  async shieldStatus({ leader, id }) {
    const r = await fetch(leader.replace(/\/$/, '') + '/receipt/' + encodeURIComponent(id));
    const j = await r.json().catch(() => ({}));
    return { ok: r.ok, http: r.status, status: j.status ?? null, error: j.error ?? null, height: Number.isSafeInteger(j.height) ? j.height : null };
  },

  // Starfish, Tacit's second chain: what its account holds, read only.
  starfishRead,
  starfishHeldDeposits,
  starfishTime,
  starfishAddress,
  starfishDepositStart,
  starfishDepositGo,
  starfishDepositSent,
  starfishDepositCancel,
  starfishExitStart,
  starfishTerms,
  starfishReclaimCall,
  starfishMoveState,
  starfishMoveComplete,
  starfishBox,
  starfishMoveDry,
  starfishExitGo,
  starfishExitSeen,
  starfishCombineStart, starfishReceiveState, starfishReceiveBox, starfishReceiveFinish, starfishReceiveSend,
  starfishSwapQuote, starfishSwapStart, starfishSwapGo, starfishSwapState, starfishSwapBack, starfishSwapRecover,
  starfishExitPost, starfishOutState, starfishOutBack, starfishSwapAhead,
  tideRead, tideJoinStart, tideJoinGo, tideJoinSent, tideLeaveStart, tideLeaveGo, tideCancel, tideExitHand, tideExitState, tideReclaimCall,
  tideInboxState, tideInboxBox, tideInboxStart, tideInboxGo, tideInboxSend, tideInboxCancel,
  starfishForceCall, starfishGiftLink, starfishGiftState, starfishGiftBack,

  async close() {
    for (const w of wallets.values()) w.terminate();
    wallets = new Map();
    nodes = new Map();
    forget();
    return {};
  },
};

// Tacit's chain client, made once per open account. Its prover loads its
// wasm, parameters and key from the app's own scheme; the key is checked
// against Tacit's pinned hash before it proves anything.
async function chainClient({ rpcUrl, blocks, leader }) {
  if (!identity) throw Object.assign(new Error('the account is not open'), { name: 'NotOpen' });
  if (client) return client;
  const bytes = async (name) => new Uint8Array(await (await fetch('casberi-tacit://engine/btc-pool/' + name)).arrayBuffer());
  const system = () => makeHalo2System({ wasm: () => bytes(pin.wasm), params: () => bytes(pin.params), vk: () => bytes(pin.vk), pinnedVkHash: pin.vk_hash, worker: null });
  const rpcCall = async (method, params) => {
    const r = await fetch(rpcUrl, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) });
    const j = await r.json();
    if (j.error) throw new Error(j.error.message || 'rpc error');
    return j.result;
  };
  const mem = new Map();
  const storage = { getItem: (k) => mem.get(k) ?? null, setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) };
  client = makeChainClient({ cfg: { blocks, leader }, rpcCall, priv: Uint8Array.from(identity), system, storage, fetchImpl: leaderFetch });
  return client;
}

// A chain client for a quote alone, before an account is open: a random
// key, no prover, kept only for quotes (`shieldQuote`). It reads the
// chain's fee and cap and nothing of anyone's.
let quoter = null;
function quoteClient({ rpcUrl, blocks, leader }) {
  if (quoter) return quoter;
  const rpcCall = async (method, params) => {
    const r = await fetch(rpcUrl, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) });
    const j = await r.json();
    if (j.error) throw new Error(j.error.message || 'rpc error');
    return j.result;
  };
  const mem = new Map();
  const storage = { getItem: (k) => mem.get(k) ?? null, setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) };
  const system = () => { throw new Error('a quote proves nothing'); };
  quoter = makeChainClient({ cfg: { blocks, leader }, rpcCall, priv: secp.utils.randomPrivateKey(), system, storage });
  return quoter;
}

// A withdrawal's or a pay's fee with no account open: the chain's fee and
// the holders' cut, which need no notes; never `most`, which does.
async function keylessOut(kind, { rpcUrl, blocks, leader, units }) {
  const q = await quoteClient({ rpcUrl, blocks, leader }).quote(kind, BigInt(units || 0));
  return { fee: hex(q.fee), holders: hex(q.holders ?? 0n), most: null };
}

// The DeFi read itself (`defi`), in passes until the library says it has
// read the whole pool.
async function readDefi() {
  const t = now();
  poolUx();
  const key = Uint8Array.from(identity);
  try {
    // USDC and wstETH are registered on the pool but not in its asset list,
    // so a note in either was read and dropped: name them first (two RPC
    // reads, once per page). A failed read leaves them unnamed, as before.
    if (!pool._casberiOutside) {
      pool._casberiOutside = true;
      await pool.externalAssets(OUTSIDE_TOKENS).catch(() => {});
    }
    let r = await pool.balance(key, { spent: true, positions: false, recent: 150 });
    let passes = 1;
    while (r.reading && passes < 6) { r = await pool.balance(key, { spent: true, positions: false, recent: 0 }); passes++; }
    const id = String(pool.assetByTicker.cTAC?.assetId || '').toLowerCase();
    const held = id ? r.byAsset?.[id] : null;
    return {
      worth: hex(held ? held.value : 0n), notes: held?.notes?.length ?? 0, leaves: Number(r.leafCount ?? 0),
      whole: !r.reading, errors: Object.keys(r.diag?.errors || {}), passes, ms: Math.round(now() - t),
      // Everything else the pool holds for you, by asset: what a farm you
      // left paid back (the pair's two coins, and its reward as wTAC).
      // `decimals` is the asset's in-pool unit; an LP share is left out.
      held: Object.values(r.byAsset || {}).map((x) => heldRow(x.asset, x.value)).filter(Boolean),
    };
  } finally { key.fill(0); }
}

// One asset the DeFi pool holds for you, named: wTAC, the farms' reward, by
// its id; an LP share or an asset with no ticker, nothing.
function heldRow(asset, value) {
  const id = String(asset || '').toLowerCase();
  const farm = pool?.cfg?.farm;
  if (farm?.rewardAsset && id === String(farm.rewardAsset).toLowerCase()) return { ticker: 'wTAC', value: hex(value), decimals: 8 };
  const ticker = pool?.tickerOf?.(id);
  if (!ticker) return null;
  const row = pool.assetByTicker?.[ticker];
  // An outside token the pool lists as `x:0x…` goes by its own symbol, and
  // only the ones named in OUTSIDE_TOKENS: a symbol is the token's to claim.
  const name = String(ticker).startsWith('x:') ? OUTSIDE_TOKENS_NAMES[String(row?.underlying || '').toLowerCase()] : String(ticker);
  if (!name) return null;
  return { ticker: name, value: hex(value), decimals: Number(row?.tacitDecimals ?? 8) };
}

// The outside tokens Tacit's DeFi pool registered that its asset list leaves
// out, by their Ethereum contract.
const OUTSIDE_TOKENS_NAMES = {
  '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48': 'USDC',
  '0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0': 'wstETH',
};
const OUTSIDE_TOKENS = Object.keys(OUTSIDE_TOKENS_NAMES);

// Your farm position in the pool `lpAsset` names, as the farm reads it now.
async function farmPosition(key, lpAsset) {
  const list = await poolUx().farmPositions({ walletPriv: key });
  return list.find((p) => String(p.lpAsset).toLowerCase() === String(lpAsset).toLowerCase()) || null;
}

// The farm's pool row (its two coins and fee tier), for taking shares out.
async function farmPoolRow(lpAsset) {
  const ux = poolUx();
  const a = await ux.farmProgram().aprInputs();
  const p = a.pools.find((x) => String(x.lpAsset).toLowerCase() === String(lpAsset).toLowerCase());
  if (!p?.amm) throw Object.assign(new Error('the farm has no pool for that share'), { name: 'NoFarm' });
  const tier = (ux.cfg?.farm?.pools || []).find((x) => String(x.lpAsset).toLowerCase() === String(lpAsset).toLowerCase());
  return { lpAsset: p.lpAsset, reserves: { assetA: p.amm.assetA, assetB: p.amm.assetB }, feeBps: Number(tier?.feeBps ?? 30) };
}

// The pool as a take-out asks it, paying the relay's fee as it stands and
// never one above what was shown and a fifth. With none shown, Tacit's own.
async function relayHeld(ux, row, shown) {
  if (shown == null) return ux;
  const fee = BigInt(await ux.gasAwareMinFee(farmCoin(ux, row), 'lpremove')), most = BigInt(shown) + BigInt(shown) / 5n;
  if (fee > most) throw Object.assign(new Error('the relay asks more than the fee shown'), { name: 'FeeRose' });
  return { lpRemove: (args) => ux.lpRemove({ ...args, fee }) };
}

// The coin a take-out's fee comes from: the pool's first, by asset id.
function farmCoin(ux, row) {
  const { assetA: a, assetB: b } = row.reserves;
  return ux.poolTickerOf(String(BigInt(a) > BigInt(b) ? b : a).toLowerCase());
}

// A step the relay would not send for free names itself, so the app can say
// "Tacit's relay is busy" instead of a raw error: Casberi does not send it
// from your account (Tacit's page would, for a network fee).
function farmStep(name) {
  return (e) => {
    if (farmOps.ownSend(e)) throw Object.assign(new Error(String(e?.message || 'the relay will not send this now')), { name: 'RelayBusy' });
    throw Object.assign(new Error(String(e?.message || e)), { name: e?.name && e.name !== 'Error' ? e.name : name });
  };
}

const bigintSafe = (_, v) => (typeof v === 'bigint' ? hex(v) : v);
globalThis.casberiEngine = {
  async call(method, paramsJSON) {
    try {
      const fn = Object.hasOwn(methods, method) ? methods[method] : null;
      if (!fn) throw Object.assign(new Error(`no method ${method}`), { name: 'UnknownMethod' });
      const value = await fn(paramsJSON ? JSON.parse(paramsJSON) : {});
      return JSON.stringify({ ok: true, value }, bigintSafe);
    } catch (error) {
      return JSON.stringify({ ok: false, error: { name: String(error?.name ?? 'Error'), message: String(error?.message ?? error).slice(0, 600) } });
    }
  },
};
try { globalThis.webkit.messageHandlers.engineLog.postMessage('ready'); } catch {}

// A Tacit address as the chain client's recipient: a chain address decoded
// as it stands, a whole Tacit address through its chain lane (the key's
// record first, then the leader's directory, as Tacit's own payer asks).
async function payRecipient(c, to) {
  if (/^tc1[0-9a-f]+$/i.test(to)) {
    const w = makeChainWallet({ poseidon, prover: null, chain: '0x' + '0'.repeat(64), asset: 0n });
    return w.decodeAddress(to.toLowerCase());
  }
  if (/^tacit1[02-9ac-hj-np-z]+$/i.test(to)) {
    const d = makeTacitAddress({ secp }).decodeTacitAddress(to.toLowerCase());
    if (!d.lanes.chain && !d.lanes.evm && !d.lanes.btc) throw Object.assign(new Error('that Tacit address has no chain lane'), { name: 'BadAddress' });
    return await c.recipientOf(d.lanes);
  }
  throw Object.assign(new Error('not a Tacit address'), { name: 'BadAddress' });
}
