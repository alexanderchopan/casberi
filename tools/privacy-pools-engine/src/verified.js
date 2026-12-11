// The private balance, checked against Ethereum itself (prd §1569a), through
// Kohaku's verified provider (`@kohaku-eth/provider`, the Ethereum
// Foundation's) and Colibri, the light client it wraps.
//
// The SDK reads its logs from one node, over Tor. A node can omit a log or
// invent one; Tor does nothing about that. So each tree the balance stands
// on is rebuilt from those logs, its root computed here, and compared with
// the root the contract held AT THE BLOCK THE LOGS WERE READ TO, read
// through a provider that checks the answer against the beacon chain's
// signatures and refuses anything it cannot prove (`Strategy.VerifiedOnly`:
// Kohaku's adapter passes no strategy, and Colibri's default answers
// unverified when a proof fails). One proven call vouches for every leaf.
// Then every note the balance counts must be a leaf of the proven state
// tree, checked here: nothing asked names a note, so the check tells no one
// which notes are yours.
//
// The CURRENT root at that block, never "a root the pool once had"
// (`isKnownRoot`, 3.0.30 to 2026-12-11): a node that held back your newest
// deposit handed over an older tree whose root the pool had once held, and
// the check said it matched (measured 2026-12-11 on Ethereum: the tree
// without its newest 4, 6 or 8 leaves, whole insertions, passed it). Kohaku's own audit found the same in its pools
// (V12 F-21, fixed in ethereum/kohaku#414). And the block is the node's
// claim, so it must sit near the head Colibri proves: a node that stops its
// logs at an old block is not checked, never believed.
//
// What it does not prove: that a note is unspent. Spends are not leaves,
// and asking the chain about one note's nullifier would name it.
import { colibri } from '@kohaku-eth/provider/colibri';
import Colibri, { Strategy, set_wasm_url } from '@corpus-core/colibri-stateless';
import { COMMITMENT_LEAF_TAG, MerkleService, ViemRPCInteractor, createEvmKeystoreInteractor, createEvmPoolVaultInteractor } from '@0xbow/privacy-pools-v2-sdk';
import { decodeFunctionResult, encodeFunctionData, formatUnits } from 'viem';
import { engineFetchVia } from './net.js';

// Colibri's hosts, pinned to the ones `NetworkReach` declares for the
// engine: its prover, its consensus API and two checkpoint services each.
const CHAINS = {
  1: {
    prover: ['https://mainnet.colibri-proof.tech', 'https://mainnet1.colibri-proof.tech'],
    beacon_apis: ['https://mainnet.colibri-proof.tech/consensus'],
    checkpointz: ['https://sync-mainnet.beaconcha.in', 'https://mainnet.checkpoint.sigp.io'],
  },
  11155111: {
    prover: ['https://sepolia.colibri-proof.tech', 'https://sepolia1.colibri-proof.tech'],
    beacon_apis: ['https://sepolia.colibri-proof.tech/consensus'],
    checkpointz: ['https://checkpoint-sync.sepolia.ethpandaops.io', 'https://beaconstate-sepolia.chainsafe.io'],
  },
};

// The pool keeps its roots in a ring (`roots(currentRootIndex())` is the
// current one); the keystore answers `currentRoot()`. Read on Ethereum and
// Sepolia, 2026-12-11.
const ROOTS = [
  { type: 'function', name: 'currentRootIndex', stateMutability: 'view', inputs: [], outputs: [{ name: '', type: 'uint256' }] },
  { type: 'function', name: 'roots', stateMutability: 'view', inputs: [{ name: '', type: 'uint256' }], outputs: [{ name: '', type: 'uint256' }] },
  { type: 'function', name: 'currentRoot', stateMutability: 'view', inputs: [], outputs: [{ name: '', type: 'uint256' }] },
];

// How far behind Colibri's proven head the node's last block may be: 64
// blocks, two epochs, about 13 minutes. Further, the node is behind or
// holding back, and the tree is not checked (unknown, never a mismatch).
const MAX_LAG = 64n;

const providers = new Map();
// The two tree readers per chain, kept for the page's life: each `open`
// makes a new account, and a reader made with it would scan from the
// deployment block every pass.
const readers = new Map();
let started = null;

// The WebAssembly comes from the app, like the circuits; its checkpoint
// lives in this page and dies with it. A start that failed is tried again.
function start() {
  started ??= (async () => {
    set_wasm_url('casberi-engine://engine/colibri.wasm');
    const kept = new Map();
    await Colibri.register_storage({ get: (k) => kept.get(k) ?? null, set: (k, v) => kept.set(k, v), del: (k) => kept.delete(k) });
  })().catch((error) => { started = null; throw error; });
  return started;
}

// A proof that never comes must not hold the engine: every flow waits on it.
const PROOF_TIMEOUT_MS = 45_000;
function bounded(promise, what) {
  let timer;
  return Promise.race([promise, new Promise((_, reject) => {
    timer = setTimeout(() => reject(Object.assign(new Error(`${what}: no proof in ${PROOF_TIMEOUT_MS / 1000} s`), { name: 'CheckTimedOut' })), PROOF_TIMEOUT_MS);
  })]).finally(() => clearTimeout(timer));
}

async function provider(network, say) {
  await start();
  const id = Number(network.chainId);
  if (!providers.has(id)) {
    if (!CHAINS[id]) throw Object.assign(new Error(`no verified provider for chain ${id}`), { name: 'NotServed' });
    providers.set(id, await colibri({ chainId: id, rpcs: [network.rpcUrl], ...CHAINS[id],
      proofStrategy: Strategy.VerifiedOnly, warningHandler: async (req, message) => say(`${req.method}: ${message}`) }));
  }
  return providers.get(id);
}

// One proven read at a block: the call, and the answer decoded.
async function callAt(p, contract, functionName, args, block, what) {
  const data = await bounded(p.request({ method: 'eth_call',
    params: [{ to: contract, data: encodeFunctionData({ abi: ROOTS, functionName, args }) }, hex(block)] }), what);
  return decodeFunctionResult({ abi: ROOTS, functionName, data });
}

// The root a tree's contract held at `block`, proven.
async function rootAt(p, name, contract, block) {
  if (name === 'keystore') return callAt(p, contract, 'currentRoot', [], block, 'currentRoot');
  const index = await callAt(p, contract, 'currentRootIndex', [], block, 'currentRootIndex');
  return callAt(p, contract, 'roots', [index], block, 'roots');
}

// A reader reads its logs to the node's head, but Colibri proves a block's
// state through the NEXT block's parent root, so the newest block cannot be
// proven yet (measured 2026-12-11: "the Block after 26608781, which should
// contain the parentBeaconBlockRoot", on a second pass that synced to the
// head). The check's readers stop one block short of the head Colibri
// proved, `limit.to`, set before each pass.
function makeReader(name, n, limit) {
  const rpcInteractor = ViemRPCInteractor.create({ rpcUrl: n.rpcUrl });
  const nodeHead = rpcInteractor.getBlockNumber.bind(rpcInteractor);
  rpcInteractor.getBlockNumber = async () => {
    const head = BigInt(await nodeHead());
    return hex(limit.to != null && limit.to < head ? limit.to : head);
  };
  return name === 'state'
    ? createEvmPoolVaultInteractor({ rpcInteractor, contractAddress: n.pool, deploymentBlock: BigInt(n.fromBlock) })
    : createEvmKeystoreInteractor({ rpcInteractor, contractAddress: n.keystore, deploymentBlock: BigInt(n.fromBlock) });
}

const leafKey = (h) => BigInt(h).toString(16);
const hex = (n) => `0x${BigInt(n).toString(16)}`;

// One pass over both trees; a later pass fetches only the logs since the last.
// It needs no open account, only the network and the commitments `discover`
// returned, so the app runs it outside the engine's one-flow queue: a check
// that takes a minute never holds a Move.
//
// A tree whose root differs is read again from its first block before it is
// believed: the reader keeps its leaves and fetches only new logs, so a
// reorganised block would otherwise stay in its tree for the page's life
// (Kohaku V12 F-5).
export async function checkTrees(n, { notes, hash, say, now }) {
  const key = `${n.chainId}:${n.pool}:${n.keystore}`;
  if (!readers.has(key)) {
    const limit = { to: null };
    readers.set(key, { limit, state: makeReader('state', n, limit), keystore: makeReader('keystore', n, limit) });
  }
  const tree = readers.get(key);
  const merkle = new MerkleService({ hashService: hash });
  const p = await bounded(provider(n, say), 'light client');
  const head = BigInt(await bounded(p.request({ method: 'eth_blockNumber', params: [] }), 'eth_blockNumber'));
  tree.limit.to = head - 1n;
  const trees = {};
  let stateLeaves = [];
  for (const [name, read, contract] of [['state', 'getStateLeaves', n.pool], ['keystore', 'getKeystoreLeaves', n.keystore]]) {
    let leaves, block, known, rescanned = false, readMs = 0, verifyMs = 0;
    for (;;) {
      const t = now();
      leaves = await tree[name][read]();
      block = BigInt(tree[name].exportLeafCache()?.toBlock ?? -1);
      if (block < 0n || head - block > MAX_LAG) {
        throw Object.assign(new Error(`${name}: the node's logs end at block ${block}, ${head - block} behind the proven head`), { name: 'NodeBehind' });
      }
      const root = await merkle.computeRoot(leaves);
      const r = now();
      known = BigInt(await rootAt(p, name, contract, block)) === BigInt(root);
      readMs += Math.round(r - t);
      verifyMs += Math.round(now() - r);
      if (known || rescanned) break;
      tree[name] = makeReader(name, n, tree.limit);
      rescanned = true;
    }
    trees[name] = { leaves: leaves.length, known, atBlock: Number(block), rescanned, readMs, verifyMs };
    if (name === 'state') stateLeaves = leaves;
  }
  // A note's leaf is not its commitment: the vault inserts
  // Poseidon(COMMITMENT_LEAF_TAG, commitment, the block's timestamp), the leaf
  // the SDK proves a spend against (`computeTimestampedLeaf`; measured on
  // three mainnet deposits, 2026-11-18). Comparing bare commitments called
  // every real note missing. A note whose time is unknown is not counted.
  const inTree = new Set(stateLeaves.map(leafKey));
  const placed = notes.filter((n) => n.createdAtBlock != null);
  const missing = placed.filter((n) => !inTree.has(leafKey(hash.hash([COMMITMENT_LEAF_TAG, hex(n.commitment), hex(n.createdAtBlock)])))).length;
  return { checked: trees.state.known && trees.keystore.known && missing === 0, trees, notes: placed.length, notesMissing: missing,
    notesUnplaced: notes.length - placed.length };
}

// The Wallet's holdings, checked against Ethereum itself (prd §1825).
//
// The same verified provider in Colibri's HYBRID mode: the prover hands over
// only the block's proof, and the balance and the token's storage come from
// the node the Wallet already reads this wallet through, checked here against
// that block. Measured 2026-11-16 (Ethereum, Node): the prover was sent no
// address in hybrid mode and two of three requests named it in remote mode,
// so remote is never used here. A verified balance took about 1 s, a token's
// 0.4 to 0.8 s.
//
// The node's requests name the wallet, so they carry `isolate` and ride its
// own circuit; the prover's, the consensus API's and the checkpoints' name no
// one and go as any request does. One wallet a call: two wallets never share
// a provider, and so never a circuit.
const BALANCE_OF = [{ type: 'function', name: 'balanceOf', stateMutability: 'view',
  inputs: [{ name: 'owner', type: 'address' }], outputs: [{ name: '', type: 'uint256' }] }];
const DECIMALS = [{ type: 'function', name: 'decimals', stateMutability: 'view', inputs: [], outputs: [{ name: '', type: 'uint8' }] }];
const ADDRESS = /^0x[0-9a-fA-F]{40}$/;

export async function verifyHoldings({ chainId, rpcUrl, owner, tokens }, { say, now }) {
  const id = Number(chainId);
  if (!CHAINS[id]) throw Object.assign(new Error(`no verified provider for chain ${id}`), { name: 'NotServed' });
  if (!ADDRESS.test(owner ?? '')) throw Object.assign(new Error('owner is not an address'), { name: 'BadOwner' });
  await start();
  const node = new URL(rpcUrl).host;
  const p = await bounded(colibri({ chainId: id, rpcs: [rpcUrl], ...CHAINS[id], prover_mode: 'hybrid',
    proofStrategy: Strategy.VerifiedOnly,
    fetch: engineFetchVia((url) => ({ purpose: 'holdings', ...(new URL(url).host === node ? { isolate: owner } : {}) })),
    warningHandler: async (req, message) => say(`${req.method}: ${message}`) }), 'light client');
  const out = [];
  for (const contract of tokens ?? []) {
    const t = now();
    try {
      let raw, decimals;
      if (contract == null) {
        raw = BigInt(await bounded(p.request({ method: 'eth_getBalance', params: [owner, 'latest'] }), 'balance'));
        decimals = 18;
      } else {
        if (!ADDRESS.test(contract)) throw Object.assign(new Error('not a contract address'), { name: 'BadToken' });
        raw = decodeFunctionResult({ abi: BALANCE_OF, functionName: 'balanceOf', data: await bounded(p.request({ method: 'eth_call',
          params: [{ to: contract, data: encodeFunctionData({ abi: BALANCE_OF, functionName: 'balanceOf', args: [owner] }) }, 'latest'] }), 'balanceOf') });
        decimals = Number(decodeFunctionResult({ abi: DECIMALS, functionName: 'decimals', data: await bounded(p.request({ method: 'eth_call',
          params: [{ to: contract, data: encodeFunctionData({ abi: DECIMALS, functionName: 'decimals' }) }, 'latest'] }), 'decimals') }));
      }
      out.push({ contract: contract ?? null, amount: formatUnits(raw, decimals), ms: Math.round(now() - t) });
    } catch (error) {
      // A token that could not be proven is unknown, never a mismatch.
      out.push({ contract: contract ?? null, error: String(error?.name ?? 'Error'), ms: Math.round(now() - t) });
    }
  }
  return out;
}
