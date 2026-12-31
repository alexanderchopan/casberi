// Casberi's Privacy Pools engine: 0xBow's open TypeScript SDK,
// driven from Swift through one entry point, `casberiEngine.call(method,
// paramsJSON)`, which always resolves to a JSON envelope:
//   {"ok":true,"value":…}  or  {"ok":false,"error":{"name":…,"message":…}}
// (`PrivacyEngineWire.swift` decodes it.) BigInts travel as 0x-hex strings.
//
// What crosses back to Swift is PUBLIC: transactions to sign, commitments,
// labels, amounts, timings. The seed comes in once per `open`; the protocol
// keys derived from it, note secrets and prepared proofs stay in this page's
// memory (`prepared`, the sessions) and die with it. Nothing is persisted.
//
// Two networks: Sepolia (11155111, the DEBUG build's test money) and Ethereum
// (1: your private balance, earning on Aave through 0xBow's yield
// pools). `open` refuses any other chain, here and in Swift
// (`PrivacyNetwork.check`). Nothing here signs: a prepared transaction goes
// back to Swift, which has your account send it with Face ID.
import './net.js';
import {
  AddressSchema, HTTPClient, KeystoreManager, NoteManager, NoteStatus, PoolSessionBuilder, PoseidonHashService,
  ProofService, RelayerInteractor, ViemRPCInteractor, prepareYieldSwapDeposit, MAX_INPUTS,
  LiFiSwapQuoteProvider, toYieldSwapDepositTarget, HttpASPDataProvider, yieldEarnedEventsFromSnapshot,
  HttpPointsDataProvider, computePoints, epochParamsFromRateLeaves, liveEpochParams,
} from '@0xbow/privacy-pools-v2-sdk';
import { pointsInputs, pointsAnswer } from './points.js';
import { keysFromSeed } from './keys.js';
import { syntheticInputs } from './synthetic.js';
import { checkTrees, verifyHoldings } from './verified.js';
import * as snarkjs from 'snarkjs';
import { getAddress } from 'viem';

const SDK_VERSION = '1.1.0';
const SNARKJS_VERSION = '0.7.5';
const NETWORKS = new Set([11155111, 1]);
const enc = new TextEncoder();
const now = () => performance.now();
const hex = (n) => `0x${BigInt(n).toString(16)}`;
const bytesFromHex = (h) => {
  const s = h.startsWith('0x') ? h.slice(2) : h;
  if (!/^[0-9a-fA-F]*$/.test(s) || s.length % 2) throw new Error('bad hex');
  return Uint8Array.from(s.match(/../g) ?? [], (b) => parseInt(b, 16));
};

// The engine's logger: warnings and errors reach the app's log (`engineLog`),
// with no arguments attached — an SDK object can carry a key.
function logger(service = 'sdk') {
  const say = (level) => (msg) => {
    try { globalThis.webkit.messageHandlers.engineLog.postMessage(`${level} [${service}] ${String(msg).slice(0, 300)}`); } catch {}
  };
  return { level: 'warn', child: (s) => logger(`${service}/${s}`), trace() {}, debug() {}, info() {}, warn: say('warn'), error: say('error'), fatal: say('fatal') };
}

// Circuits come from the app, which downloads each file once and checks its
// SHA-256 against the pin for this network before serving a byte
// (`PrivacyArtifacts.swift`). A file that fails the check never reaches here.
//
// Each file is fetched once per page (2026-12-10): a proof reloaded its
// circuit, 5–8 s of every send on a phone. The memo holds the fetch's promise,
// so two asks at once share one read; a failed read is forgotten. Each caller
// gets its own copy, so nothing the prover does to a buffer reaches the next.
let lastCircuit = null;
const fetched = new Map();
const artifacts = {
  async fetchBytes(name, kind) {
    if (!/^[a-z0-9_]+$/.test(name)) throw new Error(`bad circuit name ${name}`);
    lastCircuit = name;
    const key = `${name}/${kind}`;
    let read = fetched.get(key);
    if (!read) {
      read = (async () => {
        const res = await fetch(`casberi-engine://engine/artifact/${name}/${kind}`);
        if (!res.ok) throw new Error(`artifact ${name}/${kind}: ${res.status} ${await res.text()}`);
        return new Uint8Array(await res.arrayBuffer());
      })();
      fetched.set(key, read);
      read.catch(() => fetched.delete(key));
    }
    return (await read).slice();
  },
  getWasm(name) { return this.fetchBytes(name, 'wasm'); },
  getProvingKey(name) { return this.fetchBytes(name, 'zkey'); },
  getVerificationKey(name) { return this.fetchBytes(name, 'vkey'); },
};

// Every proof the SDK makes, timed: which circuit, and how long.
let proofs = [];
const timedProver = {
  async fullProve(input, wasm, zkey) {
    const circuit = lastCircuit;
    const t = now();
    const out = await snarkjs.groth16.fullProve(input, wasm, zkey);
    proofs.push({ circuit, ms: Math.round(now() - t) });
    return out;
  },
  verify(vkey, signals, proof) { return snarkjs.groth16.verify(vkey, signals, proof); },
};

let hashService = null;
async function poseidon() {
  hashService ??= await PoseidonHashService.create();
  return hashService;
}

// Poseidon(label) as a decimal string: the id 0xBow's ASP files a deposit
// under (`/labels/<id>/status`), never the label itself.
async function labelHashOf(label) {
  return BigInt((await poseidon()).hash([hex(label)])).toString(10);
}

// The open account: its keys, one session per relayer route, and the
// prepared transactions waiting for the app.
//
// A prepared handle BELONGS TO THE ACCOUNT IT WAS MADE UNDER (the review of
// 2026-10-26, finding 8): `open` no longer wipes it, and `relay` spends it
// through that account's own sessions, so a flow that opened another
// account between this one's prepare and relay cannot swap it. (The app
// also runs one flow at a time, `PrivacyEngine.exclusive`.) At most 16 are
// kept; `close` drops them all.
let account = null;
const prepared = new Map();
// Privacy Pools' published rate tables, the same for every client (`points`).
const rateTables = new Map();
let nextHandle = 1;
function keep(value) {
  const h = `p${nextHandle++}`;
  prepared.set(h, { ...value, acct: account });
  while (prepared.size > 16) prepared.delete(prepared.keys().next().value);
  return h;
}

function deriveKeys(seedHex, revocableKeyIndex) {
  return keysFromSeed(bytesFromHex(seedHex), revocableKeyIndex);
}

async function session(route, acct = account) {
  if (!acct) throw new Error('no account is open');
  if (acct.sessions[route]) return acct.sessions[route];
  const n = acct.network;
  // PoolVault.transact checks that the proof names its caller: the relayer's
  // signer for a transfer, the PrivacyPoolRelay contract for a withdrawal.
  const processorAddress = route === 'transfer' ? n.transferProcessor : n.withdrawProcessor;
  const log = logger(route);
  const builder = PoolSessionBuilder.fromConfig({
    chainId: n.chainId,
    rpcUrl: n.rpcUrl,
    ownerAddress: acct.owner,
    deployment: { poolAddress: n.pool, entrypointAddress: n.entrypoint, keystoreAddress: n.keystore, aspRegistryAddress: n.aspRegistry,
      ...(n.relaySwaps ? { relaySwapsAddress: n.relaySwaps } : {}) },
    deploymentBlock: hex(n.fromBlock),
    aspUrl: n.aspUrl,
    relayers: [{ name: 'relayer', url: n.relayerUrl, address: n.relayerAddress, processorAddress, chainId: n.chainId, chainType: 'evm', status: 'active' }],
    logger: log,
  })
    .withKeystoreManager(acct.keystore)
    .withHashService(acct.hash)
    .withRpcInteractor(acct.rpc)
    .withHttpClient(new SwapQuoteClient(acct))
    .withNoteManager(acct.notes)
    .withCircuitArtifacts(artifacts)
    .withProofService(new ProofService({ circuitArtifacts: artifacts, groth16Prover: timedProver }, { logger: log }));
  // 0xBow's yield pools: what is private earns on Aave. Each
  // share token (ppETH, ppUSDC) has its router, which wraps on the way in
  // and unwraps on the way out; ppETH's takes and pays native ETH.
  const yields = yieldDeployments(n);
  if (yields.length) builder.withYieldDeployments(yields);
  // A swap inside the pool (2026-12-14): its price and route are LI.FI's,
  // the one exchange 0xBow's swap contract allows.
  if (route === 'withdraw' && n.relaySwaps) {
    const lifi = swapQuotes(log, n.yield.filter((y) => !y.native).map((y) => y.underlying.toLowerCase()));
    acct.swapQuotes = lifi;
    builder.withSwapQuoteProvider(lifi).withSwapAndDepositQuoteProvider(lifi);
  }
  acct.sessions[route] = await builder.create();
  return acct.sessions[route];
}

function yieldDeployments(n) {
  return (n.yield ?? []).map((y) => ({
    ppRouter: y.router, zap: y.zap, ppUSDC: y.share, ppUSDCDecimals: y.shareDecimals,
    underlying: y.underlying, underlyingDecimals: y.underlyingDecimals, underlyingSymbol: y.symbol,
    nativeMode: y.native === true, apyLabel: 'Aave',
  }));
}

// The yield pool serving a token: its share, or its underlying (USDC), or
// ETH for ppETH (whose router takes native ETH).
function yieldPool(tokenId) {
  const key = String(tokenId).toLowerCase();
  return (account.network.yield ?? []).find((y) => y.share.toLowerCase() === key || y.underlying.toLowerCase() === key
    || (y.native === true && key === '0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'));
}

function relayerInfo(route) {
  const n = account.network;
  return { name: 'relayer', url: n.relayerUrl, address: n.relayerAddress,
    processorAddress: route === 'transfer' ? n.transferProcessor : n.withdrawProcessor,
    chainId: n.chainId, chainType: 'evm', status: 'active' };
}

function publicTx(tx) {
  if (!tx) return null;
  return { to: tx.to, data: tx.data, value: hex(tx.value ?? 0) };
}

// A note's token id is compared without case: the SDK keeps whatever case
// the chain's event carried, and the app names ETH in its checksum case.
// Notes this engine handed the relayer, kept out of the next send before
// Ethereum has the transaction (a send right after a send, or Max's per-note
// fallback): a note relayed and not yet seen spent would be picked again.
const relayedHere = new Set();
// Each relayed transaction's notes, so one Ethereum reverted gives them back
// (`release`; 0xBow, privacy-pools-website-v2 #125).
const relayedBy = new Map();

function activeNotes(tokenId) {
  return account.notes.getNotes({ status: NoteStatus.ACTIVE })
    .filter((n) => n.tokenId.toLowerCase() === tokenId.toLowerCase() && !relayedHere.has(String(n.commitment)));
}

// **THE COUNTS A QUOTE IS PRICED ON (2026-11-28; 0xBow's relayer since
// 2026-11-20, v2-monorepo#539).** The relayer charges gas per input note
// spent and per output note created, and refuses a relay whose proof spends
// more than its quote priced. A withdrawal spends its inputs and makes one
// change note per distinct input label (0xBow's site,
// services/quote-note-counts.ts). Quotes asked straight of the relayer carry
// them; the SDK's session quotes carry their own.
function withdrawCounts(notes) {
  return { inputs: notes.length, outputs: new Set(notes.map((n) => String(n.label))).size };
}

// **WHAT A SWAP'S QUOTE LEAVES OUT (2026-12-22).** 0xBow's relayer prices a
// swap that ends in a deposit back into the pool (`deposit: 'yield'`, about
// 1.2M gas) and each note past the first (`inputs`), and refuses a relay that
// takes more than its quote declared. SDK 1.1.0 sends neither, so every swap
// was quoted about 1.2M gas short; 1.2.0 sends both and is not on npm
// (v2-monorepo c06c4b98). Added here to the request itself, the same on the
// first quote and the signed one. Drop it when the SDK is 1.2.0 or later.
class SwapQuoteClient extends HTTPClient {
  constructor(acct) { super(); this.acct = acct; }
  post(url, body, ...rest) {
    const swap = /\/v1\/quote\/[^/]+\/\d+\/swap$/.test(url);
    return super.post(url, swap ? { ...body, ...this.acct.swapDeclares } : body, ...rest);
  }
}

function notesFor(tokenId, commitments) {
  const want = new Set(commitments.map(String));
  return activeNotes(tokenId).filter((n) => want.has(String(n.commitment)));
}

// Picks the fewest ACTIVE notes, largest first, that cover `amount`.
function inputsFor(tokenId, amount) {
  const notes = [...activeNotes(tokenId)].sort((a, b) => (BigInt(b.value) > BigInt(a.value) ? 1 : -1));
  const picked = [];
  let sum = 0n;
  for (const note of notes) {
    if (sum >= BigInt(amount)) break;
    picked.push(note.commitment); sum += BigInt(note.value);
  }
  if (sum < BigInt(amount)) throw Object.assign(new Error('the private balance does not cover this amount'), { name: 'InsufficientPrivateBalance' });
  return picked;
}

// **THE FEE NAMED IS THE FEE SIGNED.** A withdrawal's quote says its fee and
// its release twice: beside the signed terms, and inside them, which is what
// the relayer is paid by. On this route the SDK compares only the release, and
// with the relayer's own figure. So each quote is held here as the SDK's
// ordinary withdrawal holds one (`assertAmountSentMatchesAmountPlusFee`): the
// same figures in both places, and the release exactly the shares `asked` for
// and the fee. All of it is whole shares, so an honest quote matches to the last.
function heldQuote(quote, asked) {
  const signed = quote.feeCommitment;
  const fee = BigInt(signed.feeAmount), release = BigInt(signed.amountSent);
  if (fee !== BigInt(quote.feeAmount) || release !== BigInt(quote.amountSent) || release !== asked + fee) {
    throw Object.assign(new Error(`the relayer named a fee of ${quote.feeAmount} out of ${quote.amountSent} and signed ${fee} out of ${release}, for ${asked} shares`), { name: 'FeeNotAsQuoted' });
  }
  return quote;
}

// A withdrawal from the yield pool, relayed: `amount` is what the
// recipient should get in the token (ETH or USDC, base units). It is turned
// into shares at today's rate, the relayer quotes its fee in shares and signs
// the payout, and the proof binds the router as the processor, so the router
// unwraps the shares and pays the recipient the token (native ETH for
// ppETH). The relayer posts it and pays the gas; `relay` hands it over.
async function prepareYieldWithdraw({ tokenId, amount, recipient, upTo = false, oneNote = false }) {
  proofs = [];
  const t = now();
  const pool = yieldPool(tokenId);
  const s = await session('withdraw');
  const y = s.yieldFor(pool.share);
  if (!y) throw Object.assign(new Error(`the session has no yield pool for ${pool.share}`), { name: 'NoYieldPool' });
  // previewDeposit rounds down: one share more, so the recipient's ETH is
  // never a wei short of what the sentence said.
  let shares = (await y.deposit.sharesForUnderlying(BigInt(amount))) + 1n;
  const relayer = relayerInfo('withdraw');
  const ask = async (s, c) => heldQuote(await account.relayer.getWithdrawalQuote(relayer, {
    asset: pool.share, commit: true, recipient: getAddress(recipient.toLowerCase()), extraGas: false, amount: hex(s),
    inputs: c.inputs, outputs: c.outputs,
  }), s);
  // **MAX IS EVERY NOTE, IN ONE SEND (2026-11-28, 0xBow pricing by note
  // count).** `upTo`: the largest MAX_INPUTS notes not yet relayed, spent in
  // one proof, the release shrunk by exactly what the quote puts it over
  // their sum. `oneNote` is the fallback when the relayer still refuses a
  // multi-note send: the largest note alone, one per send (2026-11-27).
  let chosen = null;
  if (upTo) {
    const ranked = [...activeNotes(pool.share)].sort((a, b) => (BigInt(b.value) > BigInt(a.value) ? 1 : -1));
    chosen = ranked.slice(0, oneNote ? 1 : MAX_INPUTS);
    if (!chosen.length) throw Object.assign(new Error('the note left is worth less than the relayer\'s fee'), { name: 'NoteTooSmall' });
  }
  const counts = () => withdrawCounts(chosen ?? notesFor(pool.share, inputsFor(pool.share, shares)));
  let priced = counts();
  let quote = await ask(shares, priced);
  if (upTo) {
    const have = chosen.reduce((t, n) => t + BigInt(n.value), 0n);
    for (let i = 0; i < 3 && BigInt(quote.amountSent) > have; i++) {
      shares -= BigInt(quote.amountSent) - have;
      if (shares <= 0n) throw Object.assign(new Error('the note left is worth less than the relayer\'s fee'), { name: 'NoteTooSmall' });
      quote = await ask(shares, priced);
    }
  }
  // The fee can take the release over a note: quoted again on the notes it
  // spends, until the notes and the price agree (they settle in one or two).
  let amountSent = BigInt(quote.amountSent);
  let inputs = chosen ? chosen.map((n) => n.commitment) : inputsFor(pool.share, amountSent);
  for (let i = 0; i < 3 && !chosen; i++) {
    const spent = withdrawCounts(notesFor(pool.share, inputs));
    if (spent.inputs === priced.inputs && spent.outputs === priced.outputs) break;
    priced = spent;
    quote = await ask(shares, priced);
    amountSent = BigInt(quote.amountSent);
    inputs = inputsFor(pool.share, amountSent);
  }
  const r = await y.withdraw.prepareYieldWithdrawRelay({
    inputCommitments: inputs,
    // The whole release, the relayer's fee in it: the router pays the fee
    // out of the shares (the proof's own fee is zero on this route).
    amount: amountSent,
    amountOut: amountSent,
    recipient: getAddress(recipient.toLowerCase()),
    signedFeeCommitment: quote.feeCommitment,
    extraGas: false,
  });
  return {
    handle: keep({ kind: 'yieldWithdraw', relayer, result: r, inputs }),
    // The signed fee: it is the one paid.
    fee: { feeAmount: hex(BigInt(quote.feeCommitment.feeAmount)), amountSent: hex(amountSent), amountReceived: hex(BigInt(quote.amountReceived)),
      gasPrice: hex(BigInt(quote.gasPrice)), txCost: hex(BigInt(quote.txCost)), minUnderlyingOut: hex(r.minUnderlyingOut),
      quotedUnderlyingOut: hex(r.quotedUnderlyingOut) },
    ms: Math.round(now() - t),
    proofs,
  };
}

// **A SWAP INSIDE THE POOL (2026-12-14).** One private token becomes another
// without coming out: 0xBow's relayer withdraws the notes, swaps through
// LI.FI and deposits what came back as a new note of this account's, in one
// transaction. Both sides are yield pools: the note spent and the note made
// hold shares, and `amount` and every figure here are in the tokens.
function swapPools(from, to) {
  const a = yieldPool(from), b = yieldPool(to);
  if (!account.network.relaySwaps) throw Object.assign(new Error('this network has no swaps'), { name: 'NoSwaps' });
  if (!a || !b || a.share.toLowerCase() === b.share.toLowerCase()) throw Object.assign(new Error(`no private swap from ${from} to ${to}`), { name: 'NoYieldPool' });
  return { a, b };
}

// The shares a swap of `amount` releases, never over the notes it can spend
// (one proof spends MAX_INPUTS); `upTo` releases all of those.
async function swapShares(s, pool, amount, upTo) {
  const ranked = [...activeNotes(pool.share)].sort((x, y) => (BigInt(y.value) > BigInt(x.value) ? 1 : -1)).slice(0, MAX_INPUTS);
  const have = ranked.reduce((t, n) => t + BigInt(n.value), 0n);
  const want = upTo ? have : await s.yieldFor(pool.share).deposit.sharesForUnderlying(BigInt(amount));
  if (!have || want > have) throw Object.assign(new Error('the private balance does not cover this amount'), { name: 'InsufficientPrivateBalance' });
  return want;
}

// **WHAT IS LEFT OVER GOES TO THE RELAYER, SO LITTLE MAY BE (2026-12-14).**
// The new note's size is fixed before the swap runs, so the swap is padded to
// be sure of it, and what the padding did not use is the relayer's. The SDK
// asks LI.FI for 0.6% more than the deposit, LI.FI adds its slippage (0.5%)
// on that, and the SDK sizes the note a flat 1% under: measured on mainnet's
// state, $4 of a $200 swap. Here LI.FI is asked for the deposit itself, its
// slippage the only padding, and the note is sized to what that needs, less
// `SWAP_HEADROOM` for the price moving before the next quote. A price that
// moves past it sends nothing.
const SWAP_SLIPPAGE = 0.003;
const SWAP_SLIPPAGE_DOLLARS = 0.001;
const SWAP_HEADROOM = 10n; // of 10,000
// `composeExecutorSwapThenCall`'s own padding, taken back off its ask.
const SDK_FLOOR = 9940n;

// LI.FI for one session: keyless, about 200 questions in two hours from one
// address, so nothing is asked twice. `exact` is the last exact-output
// answer: what `out` of the token bought takes of the token sold.
function swapQuotes(log, dollars) {
  const lifi = new LiFiSwapQuoteProvider({}, { logger: log });
  const slippage = (p) => ([p.fromToken, p.toToken].every((t) => dollars.includes(String(t).toLowerCase())) ? SWAP_SLIPPAGE_DOLLARS : SWAP_SLIPPAGE);
  const quotes = {
    exact: null,
    async getSwapQuote(p) {
      if (p.amountType !== 'to') return lifi.getSwapQuote({ ...p, slippage: slippage(p) });
      const out = (BigInt(p.amount) * SDK_FLOOR) / 10000n;
      const q = await lifi.getSwapQuote({ ...p, amount: (out + out / 5000n + 1n).toString(), slippage: slippage(p) });
      quotes.exact = { out, needs: BigInt(q.fromAmount) };
      return q;
    },
    // LI.FI answers this one through its own executor, which the SDK then
    // replaces with its own call: refused here, so it composes at once.
    async getSwapAndDepositQuote() { throw Object.assign(new Error('composed here'), { name: 'SwapQuoteFailed' }); },
    getSwapStatus: (p) => lifi.getSwapStatus(p),
  };
  return quotes;
}

async function estimateSwap({ from, to, amount, upTo = false }) {
  const { a, b } = swapPools(from, to);
  const s = await session('withdraw');
  const shares = await swapShares(s, a, amount, upTo);
  const ask = { relayerInfo: swapRelayer(), amount: hex(shares), tokenId: a.share, outputToken: b.share };
  const quotes = account.swapQuotes;
  quotes.exact = null;
  // The notes `prepareSwap` hands over, so the quote prices what is spent.
  account.swapDeclares = { inputs: inputsFor(a.share, shares).length, deposit: 'yield' };
  const estimate = await s.estimateReshieldAmount(ask);
  const target = toYieldSwapDepositTarget(s.yieldFor(b.share));
  const first = BigInt(estimate.totalDepositCost), net = BigInt(estimate.netSwapAmount), most = BigInt(estimate.estimatedOutput);
  // The size the SDK settled on, grown to what is there to spend; never
  // smaller than it, never over what LI.FI expects the whole to buy.
  const { out, needs } = quotes.exact ?? { out: 0n, needs: 0n };
  const fitted = needs > 0n ? (out * net * (10000n - SWAP_HEADROOM)) / (needs * 10000n) : first;
  const gets = fitted < first ? first : fitted > most ? most : fitted;
  return { s, a, b, shares, ask, estimate, target, gets };
}

function swapRelayer() {
  return { ...relayerInfo('withdraw'), processorAddress: account.network.relaySwaps };
}

const swapFigures = (e) => ({ shares: hex(e.shares), feeShares: hex(BigInt(e.estimate.feeAmount)), sold: hex(BigInt(e.estimate.netSwapAmount)),
  // What the new note is worth: the deposit's whole budget, its vetting fee in it.
  gets: hex(e.gets), marketGets: hex(BigInt(e.estimate.estimatedOutput)) });

// ---------------------------------------------------------------- the methods
const methods = {
  async info() {
    return {
      sdk: SDK_VERSION,
      snarkjs: SNARKJS_VERSION,
      secureContext: globalThis.isSecureContext === true,
      webAssembly: typeof WebAssembly === 'object',
      workers: typeof Worker === 'function',
      cores: navigator.hardwareConcurrency ?? 0,
    };
  },

  async open({ seed, revocableKeyIndex = '0x0', owner, network }) {
    if (!NETWORKS.has(Number(network?.chainId))) throw Object.assign(new Error(`chain ${network?.chainId} is not a network this engine serves`), { name: 'NotServed' });
    const t = now();
    const keys = deriveKeys(seed, revocableKeyIndex);
    const keysMs = Math.round(now() - t);
    const hash = await poseidon();
    account = {
      owner: getAddress(owner.toLowerCase()),
      network,
      keystore: new KeystoreManager({ ...keys, revocableKeyIndex }),
      hash,
      rpc: ViemRPCInteractor.create({ rpcUrl: network.rpcUrl }, { logger: logger('rpc') }),
      notes: new NoteManager({}, { logger: logger('notes') }),
      sessions: {},
    };
    // The relayer, asked directly for a yield withdrawal's quote and handed
    // its proof: the SDK's own interactor and schemas.
    account.relayer = new RelayerInteractor({ relayers: [relayerInfo('withdraw')], httpClient: new HTTPClient(), addressSchema: AddressSchema }, { logger: logger('relayer') });
    const s = now();
    await session('withdraw');
    return { viewingPublicKey: keys.viewingPublicKey, keysMs, sessionMs: Math.round(now() - s) };
  },

  async close() {
    account = null;
    prepared.clear();
    return { closed: true };
  },

  async isRegistered() {
    const t = now();
    const registered = await (await session('withdraw')).isKeystoreRegistered();
    return { registered, ms: Math.round(now() - t) };
  },

  // The keystore's two legs (auth policy, then the viewing key), for the
  // person's own account to send. Nothing is sent here.
  async prepareRegister() {
    const t = now();
    const r = await (await session('withdraw')).prepareRegisterKeystore({ includeViewingKey: true });
    const txs = [r.keystoreCalldata, r.viewingKeyCalldata].filter(Boolean).map(publicTx);
    return { alreadyRegistered: !!r.alreadyRegistered, txs, ms: Math.round(now() - t) };
  },

  async prepareDeposit({ tokenId, value }) {
    proofs = [];
    const t = now();
    const r = await (await session('withdraw')).prepareDeposit({ tokenId, value });
    return {
      handle: keep({ kind: 'deposit', result: r }),
      tx: publicTx(r.depositTx),
      approvals: (r.approvalTxs ?? []).map(publicTx),
      commitment: r.pendingNote.commitment,
      label: hex(r.pendingNote.label),
      // The ASP keys a deposit by Poseidon(label), in decimal; asked with the
      // raw label it reads `unknown` forever.
      labelHash: await labelHashOf(r.pendingNote.label),
      ms: Math.round(now() - t),
      proofs,
    };
  },

  // Into the yield pool: what is private earns on Aave. `budget`
  // is the most of the token (ETH or USDC, base units) the deposit may
  // spend, the pool's vetting fee and the router's buffer included; the
  // shares are sized to fit it (`sizeSharesForBudget`). For ETH the router
  // takes the budget as the transaction's value and refunds what it did not
  // use; for a token the approvals come back too. Nothing is sent here.
  // A yield deposit funded from another network: the bridge's
  // handler pays the router on Ethereum, so no wallet approvals come back,
  // and it is sized with the 500 ppm headroom the SDK's own cross-chain path
  // uses, so the share price may drift while the bridge fills. The note is
  // the session's own: ownership is the proof's owner, never the payer.
  async prepareBridgedYieldDeposit({ tokenId, budget }) {
    proofs = [];
    const t = now();
    const pool = yieldPool(tokenId);
    if (!pool) throw Object.assign(new Error(`no yield pool for ${tokenId}`), { name: 'NoYieldPool' });
    const s = await session('withdraw');
    const y = s.yieldFor(pool.share);
    if (!y) throw Object.assign(new Error(`the session has no yield pool for ${pool.share}`), { name: 'NoYieldPool' });
    const r = await prepareYieldSwapDeposit(y, BigInt(budget), 500n);
    if (!r.pendingNote?.isOwned) throw Object.assign(new Error('a bridged deposit came back not owned by this session'), { name: 'NotOwned' });
    return {
      tx: publicTx(r.depositTx),
      commitment: r.pendingNote.commitment,
      label: hex(r.pendingNote.label),
      labelHash: await labelHashOf(r.pendingNote.label),
      share: pool.share,
      shares: hex(r.pendingNote.value),
      ms: Math.round(now() - t),
      proofs,
    };
  },

  async prepareYieldDeposit({ tokenId, budget }) {
    proofs = [];
    const t = now();
    const pool = yieldPool(tokenId);
    if (!pool) throw Object.assign(new Error(`no yield pool for ${tokenId}`), { name: 'NoYieldPool' });
    const s = await session('withdraw');
    const y = s.yieldFor(pool.share);
    if (!y) throw Object.assign(new Error(`the session has no yield pool for ${pool.share}`), { name: 'NoYieldPool' });
    const sized = await y.deposit.sizeSharesForBudget(BigInt(budget));
    const r = await y.deposit.prepareYieldDeposit({ value: sized.shares, maxUnderlyingIn: sized.maxUnderlyingIn });
    return {
      handle: keep({ kind: 'deposit', result: r }),
      tx: publicTx(r.depositTx),
      approvals: (r.approvalTxs ?? []).map(publicTx),
      commitment: r.pendingNote.commitment,
      label: hex(r.pendingNote.label),
      labelHash: await labelHashOf(r.pendingNote.label),
      share: pool.share,
      shares: hex(r.sharesValue),
      underlyingNeeded: hex(r.underlyingNeeded),
      maxUnderlyingIn: hex(r.maxUnderlyingIn),
      ms: Math.round(now() - t),
      proofs,
    };
  },

  async labelHash({ label }) {
    return { labelHash: await labelHashOf(BigInt(label)) };
  },

  async discover() {
    const t = now();
    const s = await session('withdraw');
    await s.discoverNotes();
    const exported = await s.exportAccount();
    const notes = (exported.notes ?? []).map((n) => ({ commitment: n.commitment, tokenId: n.tokenId, value: hex(n.value), status: n.status, label: hex(n.label),
      // The time the vault stamped into the note's leaf (`check`).
      createdAtBlock: n.createdAtBlock == null ? null : hex(n.createdAtBlock) }));
    const balances = {};
    for (const n of notes) if (n.status === NoteStatus.ACTIVE) balances[n.tokenId] = hex(BigInt(balances[n.tokenId] ?? 0) + BigInt(n.value));
    return { notes, balances: Object.entries(balances).map(([tokenId, value]) => ({ tokenId, value })), ms: Math.round(now() - t) };
  },

  // **WHAT YOUR PRIVATE MONEY HAS EARNED (spec 2026-12-14 item 13, owner
  // 2026-12-18).** 0xBow's own figure for each yield share, never one of
  // ours: the SDK's `earned.compute` over the notes `discover` just found,
  // the ASP's event snapshot (`yieldEarnedEventsFromSnapshot`), its two
  // public yield feeds and the live exchange rate. Every request is the
  // whole feed, never narrowed by a note. The SDK fails closed
  // ("unavailable"); a read that fails here says so too, and the app shows
  // nothing for it. `discover` must have run on this account.
  async yieldEarned() {
    const t = now();
    const n = account?.network;
    const pools = n?.yield ?? [];
    if (!pools.length) return { pools: [], ms: 0 };
    const s = await session('withdraw');
    const feed = new HttpASPDataProvider({ aspUrl: n.aspUrl, chainId: n.chainId, entrypointAddress: n.entrypoint, httpClient: new HTTPClient() },
      { logger: logger('earned') });
    let events = null;
    try { events = yieldEarnedEventsFromSnapshot(await feed.getEventSnapshot()); } catch (e) { logger('earned').warn(`snapshot: ${e?.name}`); }
    const out = [];
    for (const p of pools) {
      const y = s.yieldFor(p.share);
      let r = { status: 'unavailable', reason: 'read-failed' };
      if (y && events) {
        try {
          const [depositFacts, rateSeries] = await Promise.all([feed.getYieldDepositFacts(p.share), feed.getYieldRateSeries(p.share)]);
          r = await y.earned.compute({ depositFacts, rateSeries, events });
        } catch (e) { logger('earned').warn(`${p.symbol}: ${e?.name}`); }
      }
      out.push(r.status === 'ok'
        ? { share: p.share, status: 'ok', earned: r.earnedTotal.toString(10), bound: r.maxUnderstatement.toString(10) }
        : { share: p.share, status: 'unavailable', reason: String(r.reason ?? 'unknown') });
    }
    return { pools: out, ms: Math.round(now() - t) };
  },

  // **PRIVACY POOLS POINTS.** 0xBow's own figure, as its site computes it:
  // the SDK's `computePoints` over this account's notes and the ASP's
  // published epochs. The epochs and their rate tables are the same bytes
  // for every client (never narrowed by a note), each table checked against
  // its epoch's root by the SDK. The stretch since the last epoch is the
  // SDK's estimate. Spend times are src/points.js's. `discover` must have
  // run on this account. Fails closed: "unavailable" and the app shows none.
  async points({ nowSeconds }) {
    const t = now();
    const n = account?.network;
    if (!n?.yield?.length) return { status: 'unavailable', reason: 'no-pools', ms: 0 };
    try {
      const s = await session('withdraw');
      const exported = await s.exportAccount();
      const hashService = await poseidon();
      const feed = new HttpPointsDataProvider({ aspUrl: n.aspUrl, chainId: n.chainId, entrypointAddress: n.entrypoint,
        httpClient: new HTTPClient(), hashService }, { logger: logger('points') });
      const epochs = [...await feed.getEpochs()].sort((a, b) => (BigInt(a.epochNumber) < BigInt(b.epochNumber) ? -1 : 1));
      const published = [];
      let previous = null;
      for (const epoch of epochs) {
        if (!epoch.rateRoot) continue;
        // A rate table is fetched once per (chain, epoch, root, correction):
        // only the epoch list is read each time, as 0xBow's site does.
        const key = `${n.chainId}:${epoch.epochNumber}:${epoch.rateRoot}:${epoch.correctedAt ?? ''}`;
        let leaves = rateTables.get(key);
        if (!leaves) { leaves = await feed.getRateLeaves(epoch.epochNumber); rateTables.set(key, leaves); }
        const params = epochParamsFromRateLeaves(epoch, leaves, previous, hashService);
        published.push(params);
        previous = params.snapshotTime;
      }
      if (!published.length) return { status: 'unavailable', reason: 'no-epochs', ms: Math.round(now() - t) };
      const latest = published[published.length - 1];
      const summary = computePoints(pointsInputs(exported.notes ?? []), published, liveEpochParams(latest, BigInt(nowSeconds)));
      const a = pointsAnswer(summary);
      return { status: 'ok', total: a.total.toString(10), perDay: a.pointsPerDay.toString(10), earlyRate: a.earlyRate,
        unknown: a.unknown, open: a.open, epochs: published.length, ms: Math.round(now() - t) };
    } catch (e) {
      logger('points').warn(`points: ${e?.name}`);
      return { status: 'unavailable', reason: String(e?.name ?? 'unknown'), ms: Math.round(now() - t) };
    }
  },

  // The notes `discover` found, checked against Ethereum itself through
  // Kohaku's verified provider (src/verified.js). It reads no open
  // account: the app passes the network and the commitments, and calls it
  // outside the one-flow queue.
  async check({ network, notes }) {
    if (!NETWORKS.has(Number(network?.chainId))) throw Object.assign(new Error(`chain ${network?.chainId} is not a network this engine serves`), { name: 'NotServed' });
    const t = now();
    const r = await checkTrees(network, { notes: notes ?? [], hash: await poseidon(), say: logger('verified').warn, now });
    return { ...r, ms: Math.round(now() - t) };
  },

  // One wallet's Ethereum holdings, each read through Kohaku's verified
  // provider (src/verified.js). Account-free: it reads no open
  // account, takes only the wallet's public address and the tokens to read.
  async verifyHoldings(params) {
    const t = now();
    const tokens = await verifyHoldings(params, { say: logger('holdings').warn, now });
    return { tokens, ms: Math.round(now() - t) };
  },

  // Balance to balance: the recipient's own private account,
  // found by its owner's address in the keystore. The SDK reads the
  // recipient's viewing key there and refuses an address with none
  // (`RecipientViewingKeyUnregistered`), never falling back to secrets the
  // app would have to deliver. On a yield pool (Ethereum) the note holds
  // SHARES: `amount` is what the recipient should hold in the token, turned
  // into shares at today's rate (one more, so it is never a wei short).
  // 0xBow's relayer posts it and pays the gas for a fee from the change.
  async prepareTransfer({ tokenId, amount, recipient }) {
    proofs = [];
    const t = now();
    const s = await session('transfer');
    let token = tokenId;
    let value = BigInt(amount);
    const pool = yieldPool(tokenId);
    if (pool) {
      const y = (await session('withdraw')).yieldFor(pool.share);
      if (!y) throw Object.assign(new Error(`the session has no yield pool for ${pool.share}`), { name: 'NoYieldPool' });
      token = pool.share;
      value = (await y.deposit.sharesForUnderlying(value)) + 1n;
    }
    const r = await s.prepareTransfer({ inputCommitments: inputsFor(token, value), amount: hex(value), tokenId: token,
      recipientDiscoveryData: { evmAddress: getAddress(recipient.toLowerCase()) } });
    const option = r.relayOptions?.[0];
    // The fee the relayer's note is paid (its commitment's), in hex as every
    // amount here: the relayer writes it as a decimal string.
    return { handle: keep({ kind: 'transfer', result: r }), fee: option ? JSON.parse(JSON.stringify({ ...option.selectedQuote.quote, feeAmount: option.selectedQuote.quote.feeCommitment.feeAmount }, (k, v) => (typeof v === 'bigint' || k === 'feeAmount' ? hex(v) : v))) : null, ms: Math.round(now() - t), proofs };
  },

  async prepareWithdraw({ tokenId, amount, recipient, upTo = false, oneNote = false }) {
    if (yieldPool(tokenId)) return prepareYieldWithdraw({ tokenId, amount, recipient, upTo, oneNote });
    proofs = [];
    const t = now();
    const s = await session('withdraw');
    const r = await s.prepareWithdraw({ inputCommitments: inputsFor(tokenId, amount), amount, tokenId, recipientAddress: recipient });
    const option = r.relayerOptions?.[0];
    return { handle: keep({ kind: 'withdraw', result: r }), fee: option ? JSON.parse(JSON.stringify(option.selectedQuote?.quote ?? null, (_, v) => (typeof v === 'bigint' ? hex(v) : v))) : null, ms: Math.round(now() - t), proofs };
  },

  // What a swap would leave you with now; nothing is proved and no note is
  // named. LI.FI is told the tokens and the amount.
  async quoteSwap(params) {
    const t = now();
    const e = await estimateSwap(params);
    return { ...swapFigures(e), ms: Math.round(now() - t) };
  },

  // Priced again, the new note's deposit proved, LI.FI's route built around
  // it and the relayer's terms signed. `atLeast` is the least the person was
  // shown: a price that fell under it stops here, with nothing sent.
  async prepareSwap({ from, to, amount, upTo = false, atLeast }) {
    proofs = [];
    const t = now();
    const e = await estimateSwap({ from, to, amount, upTo });
    const moved = (gets) => Object.assign(new Error(`the price moved: ${gets}, at least ${atLeast}`), { name: 'PriceMoved' });
    let depositResult, quote;
    for (let tries = 1; ; tries++) {
      if (atLeast == null || e.gets < BigInt(atLeast)) throw moved(e.gets);
      depositResult = await e.target.prepareSwapDeposit(e.gets);
      try {
        quote = await e.s.prepareReshieldQuote({ ...e.ask, depositResult, totalDepositCost: hex(e.gets) });
        break;
      } catch (error) {
        // The route now needs more than there is: a little smaller, twice.
        if (tries > 2 || !/needs \d+ input but only|no longer fits|exceeds the net/i.test(String(error?.message))) throw error;
        e.gets = (e.gets * 9970n) / 10000n;
      }
    }
    const note = depositResult.pendingNote;
    return {
      handle: keep({ kind: 'swap', quote, ask: e.ask, inputs: inputsFor(e.a.share, e.shares) }),
      ...swapFigures(e),
      // Left over by LI.FI's rounding: it goes to the relayer, said so.
      dust: hex(BigInt(quote.dustAmount)),
      commitment: note.commitment,
      label: hex(note.label),
      labelHash: await labelHashOf(note.label),
      share: e.b.share,
      noteShares: hex(note.value),
      ms: Math.round(now() - t),
      proofs,
    };
  },

  // Take it back: the ragequit, a public exit of one whole note
  // to the address that owns the account (the circuit fixes the recipient).
  // It needs no approval from 0xBow, so it is the way back for a deposit
  // the ASP refused or never answered. `discover` must have run, so the note
  // is in this page's NoteManager. The transaction is for the owner to sign.
  async prepareRagequit({ commitment }) {
    proofs = [];
    const t = now();
    const s = await session('withdraw');
    const want = String(commitment).toLowerCase();
    const note = account.notes.getNotes().find((n) => String(n.commitment).toLowerCase() === want);
    if (!note) throw Object.assign(new Error('the pool holds no such note for this account'), { name: 'NoNote' });
    const r = await s.prepareRageQuit({ commitment: note.commitment });
    return {
      handle: keep({ kind: 'ragequit', result: r }),
      tx: publicTx(r.ragequitTx),
      value: hex(r.value),
      recipient: r.recipientAddress,
      ms: Math.round(now() - t),
      proofs,
    };
  },

  // **A RELAYED SEND ETHEREUM REVERTED (0xBow, privacy-pools-website-v2
  // #125: the approved set moved before it was mined).** Nothing was spent,
  // so its notes may be picked again. Returns how many came back.
  async release({ tx }) {
    const key = String(tx ?? '').toLowerCase();
    const inputs = relayedBy.get(key) ?? [];
    for (const c of inputs) relayedHere.delete(c);
    relayedBy.delete(key);
    return { released: inputs.length };
  },

  // Hands a prepared withdrawal or transfer to the relayer, which posts it
  // and pays its gas: the handle is spent either way, so a second
  // tap cannot post one proof twice. Returns the transaction's hash.
  async relay({ handle }) {
    const p = prepared.get(handle);
    if (!p || !['withdraw', 'transfer', 'yieldWithdraw', 'swap'].includes(p.kind)) throw Object.assign(new Error('nothing prepared under that handle'), { name: 'NoPrepared' });
    prepared.delete(handle);
    const t = now();
    // Through the account the handle was prepared under, never whichever
    // is open now (finding 8).
    if (p.kind === 'yieldWithdraw') {
      const tx = await p.acct.relayer.relayWithdrawal(p.relayer, p.result.relayParams);
      for (const c of p.inputs ?? []) relayedHere.add(String(c));
      relayedBy.set(String(tx).toLowerCase(), (p.inputs ?? []).map(String));
      return { tx, ms: Math.round(now() - t) };
    }
    if (p.kind === 'swap') {
      // Proves the spend, then hands it over; answered as soon as the relayer
      // takes it, the receipt being the app's to wait for.
      const s = await session('withdraw', p.acct);
      const q = p.quote;
      const tx = await new Promise((resolve, reject) => {
        s.relayReshield({ inputCommitments: p.inputs, amount: q.netAmount, tokenId: p.ask.tokenId, outputToken: p.ask.outputToken,
          swapCalldata: q.swapCalldata, selectedQuote: q.selectedQuote, dustRecipient: q.dustRecipient, swapTarget: q.swapTarget,
          approvalAddress: q.approvalAddress, depositNote: q.depositNote, executorCall: q.executorCall, onBroadcast: resolve })
          .then((r) => resolve(r.txHash), reject);
      });
      for (const c of p.inputs) relayedHere.add(String(c));
      relayedBy.set(String(tx).toLowerCase(), p.inputs.map(String));
      return { tx, ms: Math.round(now() - t) };
    }
    const s = await session(p.kind, p.acct);
    if (p.kind === 'withdraw') {
      const option = p.result.relayerOptions?.[0];
      if (!option) throw Object.assign(new Error('the relayer quoted nothing'), { name: 'NoQuote' });
      const r = await s.relayWithdraw(option);
      return { tx: r.txHash, ms: Math.round(now() - t) };
    }
    const option = p.result.relayOptions?.[0];
    if (!option) throw Object.assign(new Error('the relayer quoted nothing'), { name: 'NoQuote' });
    const r = await s.relayTransfer(option);
    return { tx: r.txReceipt.txHash, ms: Math.round(now() - t) };
  },

  // The circuits a send proves with, read into the page's memo ahead of the
  // send (`PrivacyArtifactStore.prefetchSend`): its proof then loads nothing.
  // Only what the page asks the app for, so the same pins check every byte.
  async warm({ circuits = [] }) {
    const t = now();
    let ready = 0;
    for (const circuit of circuits) {
      if (!/^(deposit|ragequit|transact_[1-5]x[1-5])$/.test(circuit)) continue;
      try {
        await Promise.all(['wasm', 'zkey', 'vkey'].map((kind) => artifacts.fetchBytes(circuit, kind)));
        ready += 1;
      } catch {}
    }
    return { ready, ms: Math.round(now() - t) };
  },

  // A proof with the network's real circuit and keys, on synthetic inputs
  // that satisfy it (own keystore, state and association trees, the trial's
  // `prove-bench.mjs`): it costs what a real one costs and verifies against
  // the circuit's key, but names roots no pool holds, so it is never sent.
  async bench({ circuit, singleThread = false }) {
    if (!/^(deposit|ragequit|transact_[1-5]x[1-5])$/.test(circuit)) throw new Error(`unknown circuit ${circuit}`);
    const t0 = now();
    const [wasm, zkey, vkeyBytes] = await Promise.all([artifacts.getWasm(circuit), artifacts.getProvingKey(circuit), artifacts.getVerificationKey(circuit)]);
    const loadMs = Math.round(now() - t0);
    const h = await poseidon();
    const input = syntheticInputs(circuit, (xs) => BigInt(h.hash(xs.map((x) => hex(x)))));
    const wtns = { type: 'mem' };
    const t1 = now();
    await snarkjs.wtns.calculate(input, wasm, wtns);
    const t2 = now();
    const { proof, publicSignals } = await snarkjs.groth16.prove(zkey, wtns, undefined, singleThread ? { singleThread: true } : undefined);
    const t3 = now();
    const verifies = await snarkjs.groth16.verify(JSON.parse(new TextDecoder().decode(vkeyBytes)), publicSignals, proof);
    return { circuit, loadMs, witnessMs: Math.round(t2 - t1), proveMs: Math.round(t3 - t2), verifies, wasmBytes: wasm.length, zkeyBytes: zkey.length };
  },
};

// ------------------------------------------------------------- the entry point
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
