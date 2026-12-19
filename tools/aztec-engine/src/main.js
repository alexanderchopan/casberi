// CASBERI'S AZTEC ENGINE (prd §1700): your Aztec account's wallet, in a hidden
// web view no app page can load. Aztec's own `EmbeddedWallet` (a PXE on this
// device) on Aztec mainnet; every proof on Aztec's native iOS prover
// (native-backend.js); every request through the app (net-shim.js). Built from
// the spike that proved it (tools/aztec-dapp-spike).
//
// Two callers:
//   - Casberi itself (`casberiEngine.call`): the account, its balances.
//   - Aztec apps in Casberi's browser, through Aztec's wallet-sdk background
//     handler: the shell relays their messages and names their origin; every
//     connect and every transaction asks the person natively first.
import './net-shim.js';
import './console-bridge.js';
import { BackgroundConnectionHandler } from '@aztec-labs/wallet-sdk/extension/handlers';
import { hashToEmoji } from '@aztec-labs/wallet-sdk/crypto';
import { connectGate } from './connect-gate.js';
import { BrowserEmbeddedWallet } from '@aztec-labs/wallets/embedded';
import { openEncryptedStore, listStores, deleteStore, storePoolDirectory } from '@aztec-labs/kv-store/sqlite-opfs';
import { createAztecNodeClient } from '@aztec-labs/aztec.js/node';
import { Fr, GrumpkinScalar } from '@aztec-labs/aztec.js/fields';
import { WalletSchema } from '@aztec-labs/aztec.js/wallet';
import { Contract, BatchCall, NO_WAIT } from '@aztec-labs/aztec.js/contracts';
import { AztecAddress } from '@aztec-labs/aztec.js/addresses';
import { getCanonicalFeeJuice } from '@aztec-labs/protocol-contracts/fee-juice/lazy';
import { computeSecretHash } from '@aztec-labs/aztec.js/crypto';
import { FeeJuicePaymentMethodWithClaim } from '@aztec-labs/aztec.js/fee';
import { isL1ToL2MessageReady } from '@aztec-labs/aztec.js/messaging';
import { loadContractArtifact } from '@aztec-labs/aztec.js/abi';
import shieldTokenJSON from '../shield/token.json';
import shieldBridgeJSON from '../shield/bridge.json';
import shieldProxyJSON from '../shield/proxy.json';
import { EthAddress } from '@aztec-labs/aztec.js/addresses';
import { TxHash } from '@aztec-labs/aztec.js/tx';
import { waitForTx } from '@aztec-labs/aztec.js/node';
import { computeL2ToL1MessageHash } from '@aztec-labs/stdlib/hash';
import { sha256ToField } from '@aztec-labs/foundation/crypto/sha256';
import { jsonStringify } from '@aztec-labs/foundation/json-rpc';
import { getSchemaParameters, parseWithOptionals, schemaHasMethod } from '@aztec-labs/foundation/schemas';
import { poseidon2HashWithSeparator } from '@aztec-labs/foundation/crypto/poseidon';
import { Gas, GasFees } from '@aztec-labs/stdlib/gas';
import { siloNullifier } from '@aztec-labs/stdlib/hash';
import { MerkleTreeId } from '@aztec-labs/stdlib/trees';
import { DomainSeparator, MAX_TX_LIFETIME } from '@aztec-labs/constants';
import { paddingHook } from './padding.js';
import { ProtocolContractAddress } from '@aztec-labs/protocol-contracts';
import { PrivateFPCContract } from '@alejoamiras/private-fee-juice/artifacts/private';
import { FPCFeePaymentMethod, PrivateMintAndPayFeePaymentMethod } from '@alejoamiras/private-fee-juice/fee-payment-methods';
import { estimateGasSettings, maxFeesPerGasFromBaseFees, maxGasCostFor } from '@alejoamiras/private-fee-juice/utils';
import { WALLET_ICON } from './icon.js';
import { watched, sendsReached } from './steps.js';
import { PRIVATE_FEES, limitsFor, choose, sendPaying, inTurn, appFee, payingOptions } from './private-fees.js';
import { pinAccounts } from './account-contract.js';
import accountJSON from './account-contract.json';
import { mergeExecutionPayloads } from '@aztec-labs/stdlib/tx';
import { SetPublicAuthwitContractInteraction, getMessageHashFromIntent } from '@aztec-labs/aztec.js/authorization';
import { ContractFunctionInteraction } from '@aztec-labs/aztec.js/contracts';
import { FunctionType } from '@aztec-labs/aztec.js/abi';
import { STANDARD_AUTH_REGISTRY_ADDRESS } from '@aztec-labs/standard-contracts/auth-registry/constants';
import { callWords } from './call-words.js';
import { grantRequest, grantWords } from './app-grant.js';

const params = new URLSearchParams(location.search);
// Aztec mainnet through dRPC's public node unless the person set their own.
const NODE_URL = params.get('node') ?? 'https://aztec-mainnet.drpc.org';
const WALLET = { walletId: 'casberi', walletName: 'Casberi', walletVersion: '1.0' };
// What an app may call without asking: reads. Anything else is a transaction.
const READS = new Set([
  'getChainInfo', 'getAccounts', 'getAddressBook', 'getContractMetadata', 'getContractClassMetadata',
  'registerSender', 'registerContract', 'getPrivateEvents', 'executeUtility', 'simulateTx', 'requestCapabilities',
]);

// Casberi's own calls that are sends: Move draws their steps (prd §1700w).
const WATCHED_OWN = new Set(['sendPrivately', 'sendPrivatelyMany', 'shieldExit']);
const native = (name, value) => window.webkit?.messageHandlers?.[name]?.postMessage(JSON.stringify(value));
const t0 = performance.now();
const ms = () => Math.round(performance.now() - t0);
function log(event, detail) {
  native('engineLog', { event, detail, ms: ms() });
}

// --- the account ---------------------------------------------------------------
// Its two keys come from ONE root the app keeps in iCloud Keychain (prd §1562's
// model): SHA-512 of the root and a label, reduced into each field. The root
// reaches this page only; nothing here stores it.
let rootResolve;
let rootBytes = null;
const rootPromise = new Promise(r => (rootResolve = r));
async function accountKeys() {
  native('engineNeedsRoot', {});
  const hex = await rootPromise;
  const root = Uint8Array.from(hex.match(/../g).map(h => parseInt(h, 16)));
  rootBytes = root;
  const derive = async label => {
    const input = new Uint8Array([...root, ...new TextEncoder().encode(label)]);
    return Buffer.from(await crypto.subtle.digest('SHA-512', input));
  };
  return {
    secret: Fr.fromBufferReduce(await derive('casberi/aztec/v1/secret')),
    signingKey: GrumpkinScalar.fromBufferReduce(await derive('casberi/aztec/v1/signing')),
    // A fresh 32-byte buffer per call: opening a store transfers it.
    storeKey: async () => new Uint8Array((await derive('casberi/aztec/v1/wallet-store')).subarray(0, 32)),
    pxeKey: async () => new Uint8Array((await derive('casberi/aztec/v1/pxe-store')).subarray(0, 32)),
  };
}

// --- the wallet store ----------------------------------------------------------
// The SDK's wallet store keeps the account's secret and signing key. On disk it
// is ENCRYPTED with a key from the root (security review 2026-12-18): a backup or
// a copy of the page's storage holds no spend key. The name carries the SDK
// version, so a bump that changes the store's shape starts a fresh one; the
// account is written again on every start, so nothing is lost. The plaintext
// store earlier builds made is deleted.
const WALLET_STORE = 'casberi_wallet_enc_6.1.0';
async function openWalletStore(storeKey) {
  for (const name of await listStores().catch(() => [])) {
    if (name.startsWith('wallet_data')) {
      await deleteStore(name).then(() => log('walletStore', { wiped: name }), () => {});
    }
  }
  try {
    return await openEncryptedStore(await storeKey(), WALLET_STORE, storePoolDirectory(WALLET_STORE));
  } catch (err) {
    // Another root's store (or a corrupt one) holds nothing this account
    // needs: it is written again below.
    log('walletStore', { reopened: String(err?.code ?? err?.name ?? err) });
    await deleteStore(WALLET_STORE).catch(() => {});
    return openEncryptedStore(await storeKey(), WALLET_STORE, storePoolDirectory(WALLET_STORE));
  }
}

// --- the PXE store ---------------------------------------------------------------
// The PXE keeps the account's viewing and nullifier keys and every note it has
// found. ENCRYPTED too (security review 2026-12-18), with its own key from
// the root, and named as the SDK names its own: per network, rollup and
// schema, so a rollup upgrade starts a fresh one. The plaintext `pxe_data`
// stores earlier builds made are deleted: the first start after rescans the
// chain for the account's notes.
const PXE_SCHEMA = 16; // @aztec-labs/pxe storage/metadata.js PXE_DATA_SCHEMA_VERSION at 6.1.0
async function openPxeStore(pxeKey) {
  const info = await createAztecNodeClient(NODE_URL).getNodeInfo();
  const rollup = info.l1ContractAddresses.rollupAddress.toString().toLowerCase();
  const name = `casberi_pxe_enc_${info.l1ChainId}_${rollup}_v${PXE_SCHEMA}`;
  for (const old of await listStores().catch(() => [])) {
    if (old.startsWith('pxe_data') || (old.startsWith('casberi_pxe_enc_') && old !== name)) {
      await deleteStore(old).then(() => log('pxeStore', { wiped: old }), () => {});
    }
  }
  try {
    return await openEncryptedStore(await pxeKey(), name, storePoolDirectory(name));
  } catch (err) {
    log('pxeStore', { reopened: String(err?.code ?? err?.name ?? err) });
    await deleteStore(name).catch(() => {});
    return openEncryptedStore(await pxeKey(), name, storePoolDirectory(name));
  }
}

let walletPromise = null;
let openedStore = null; // the wallet store this start opened, closed if it fails
let accountAddress = null;
function getWallet() {
  walletPromise ??= (async () => {
    log('walletStarting', { node: new URL(NODE_URL).host });
    const { secret, signingKey, storeKey, pxeKey } = await accountKeys();
    const walletStore = await openWalletStore(storeKey);
    let pxeStore;
    try {
      pxeStore = await openPxeStore(pxeKey);
    } catch (err) {
      await walletStore.close().catch(() => {});
      throw err;
    }
    // A start that fails lets go of the store, so the next try can open it.
    let wallet;
    try {
      wallet = await BrowserEmbeddedWallet.create(NODE_URL, {
        walletDb: { store: walletStore },
        // Every transaction padded to shared counts, with the PXE's own
        // default expiry (src/padding.js, aztec-skill §4.8).
        pxe: { store: pxeStore, proverEnabled: true, hooks: { resolveExpirationAndPadding: paddingHook(MAX_TX_LIFETIME) } },
        nodeClientOptions: { maxBatchSize: 3 }, // dRPC's free plan refuses larger batches
      });
    } catch (err) {
      await walletStore.close().catch(() => {});
      await pxeStore.close().catch(() => {});
      throw err;
    }
    // Any later failure lets go of the stores too (see the catch on walletPromise).
    openedStore = { close: () => Promise.all([walletStore.close(), pxeStore.close()]) };
    const chain = await wallet.getChainInfo();
    log('pxeReady', { chainId: chain.chainId.toBigInt().toString(), version: chain.version.toBigInt().toString() });
    pinAccounts(wallet, accountJSON); // the same address on every engine (prd §2045)
    const manager = await wallet.createSchnorrInitializerlessAccount(secret, Fr.ZERO, signingKey, 'Casberi');
    accountAddress = manager.address.toString();
    // A phone that ran 6.1.0's engine still knows the other address: no app is
    // ever offered it (prd §2045).
    const every = wallet.getAccounts.bind(wallet);
    wallet.getAccounts = async () => (await every()).filter(a => a.item.toString() === accountAddress);
    log('accountReady', { address: accountAddress });
    // The fee contract registers while the first balances are read, not in
    // front of them (prd §1700aa: it took ten seconds on a cold engine).
    privateFpc(wallet).catch(() => {});
    return wallet;
  })();
  // A failed start can be tried again, with the store let go of first, so
  // the next start can open it.
  walletPromise.catch(async () => {
    const store = openedStore;
    openedStore = null;
    await store?.close().catch(() => {});
    walletPromise = null;
  });
  return walletPromise;
}

// A compressed string a token returns (a field, or `{ value }`), as text.
function fieldText(raw) {
  if (raw == null) return null;
  try {
    let n = BigInt((raw.value ?? raw).toString());
    const bytes = [];
    while (n > 0n) { bytes.unshift(Number(n & 0xffn)); n >>= 8n; }
    const text = new TextDecoder().decode(new Uint8Array(bytes.filter(b => b !== 0))).trim();
    return /^[\x20-\x7e]{1,16}$/.test(text) ? text : null;
  } catch {
    return null;
  }
}

// SHIELD (prd §1700d): the bridge Move uses. Its interfaces come from its own
// web app (fetch-shield.mjs, pinned to mainnet's classes); here each contract
// is registered only when the node runs the pinned class at that address.
const SHIELD = {
  tokenClass: '0x2ff0939914ff64bd3f7979926dbe8cf3332bc2fee55928bf3cc9ca802568ea9f',
  bridgeClass: '0x28fe903cd306bbc46fd908cc03989601c32368c4694b508499f18516062fefd3',
  // The minter proxy the bridge burns through on the way out (exit_to_l1_private).
  proxyClass: '0x18fa95a66c31125278bf4d07166e30fff3ad7e12b232710bf7e376f36f2d4b8a',
  assets: [
    { symbol: 'USDC', decimals: 6, token: '0x30112e52178143b74cf6037d047bbba924f4b0db8aab587a340aacfc6ecb4f38',
      bridge: '0x023aafff7595c5698625486a010e385144a4a960d268df8ccb205f9134afd775',
      proxy: '0x05fcce110ae9d190e0808596af79ffb21031a3eaf854cf5c74bac3437e86a5fd', portal: '0x6c34d66633ffc36be2dfddc7b0c652fbb305e74c' },
    { symbol: 'WETH', decimals: 18, token: '0x2a36cedc4f7fa6bd9fbb77ab799737f30d12cd86ffa9d9d63737d51a6e7247fe',
      bridge: '0x267a10e5463760e88f487a719bd38f09c46ec87260c51b0affc88fd9ff1d9ef4',
      proxy: '0x1a90eeb03bbfff70d97e1290376c550fa911c4b0ecbb0a8483516f66f7d05bf3', portal: '0x477a911f76c44a5d3e5e692c59945263f61426c4' },
  ],
};
const shieldToken = loadContractArtifact(shieldTokenJSON);
const shieldBridge = loadContractArtifact(shieldBridgeJSON);
const shieldProxy = loadContractArtifact(shieldProxyJSON);
let shieldRegistered = null;
async function registerShield(wallet) {
  shieldRegistered ??= (async () => {
    for (const asset of SHIELD.assets) {
      for (const [address, artifact, pin] of [[asset.token, shieldToken, SHIELD.tokenClass], [asset.bridge, shieldBridge, SHIELD.bridgeClass], [asset.proxy, shieldProxy, SHIELD.proxyClass]]) {
        const at = AztecAddress.fromStringUnsafe(address);
        if ((await wallet.getContractMetadata(at)).instance) continue;
        const instance = await wallet.aztecNode.getContract(at);
        const cls = (instance?.currentContractClassId ?? instance?.originalContractClassId)?.toString();
        if (cls !== pin) { log('shieldRefused', { address, cls }); continue; } // a different contract: never called
        await wallet.registerContract(instance, artifact);
      }
    }
  })();
  shieldRegistered.catch(() => (shieldRegistered = null));
  return shieldRegistered;
}

// A deposit's claim secret: the root, a label and the deposit's nonce.
async function depositSecret(nonce) {
  return derivedSecret(`feejuice/${nonce}`);
}
async function derivedSecret(label) {
  if (!rootBytes) await getWallet();
  const input = new Uint8Array([...rootBytes, ...new TextEncoder().encode(`casberi/aztec/v1/${label}`)]);
  return Fr.fromBufferReduce(Buffer.from(await crypto.subtle.digest('SHA-512', input)));
}

// --- private gas (prd §1700aa; private-fees.js says why) ---------------------------
// The shared PrivateFPC, registered with this wallet — never deployed, it has
// no public half — only on the rollup it was compiled for and only when the
// address its bytecode derives is the pinned one. Null anywhere else, and the
// account pays from its own Fee Juice as before.
let privateFpcPromise = null;
function privateFpc(wallet) {
  privateFpcPromise ??= (async () => {
    const chain = await wallet.getChainInfo();
    const version = chain.version.toBigInt();
    if (version !== PRIVATE_FEES.rollupVersion) {
      log('privateFeesOff', { why: 'rollup', version: version.toString() });
      return null;
    }
    const deploy = PrivateFPCContract.deploy(wallet, { salt: new Fr(PRIVATE_FEES.salt), universalDeploy: true });
    const derived = (await deploy.getInstance()).address;
    if (!derived.equals(AztecAddress.fromStringUnsafe(PRIVATE_FEES.address))) {
      log('privateFeesOff', { why: 'address', derived: derived.toString() });
      return null;
    }
    const fpc = await deploy.register();
    log('privateFeesReady', { address: fpc.address.toString() });
    return fpc;
  })();
  privateFpcPromise.catch(() => (privateFpcPromise = null));
  return privateFpcPromise;
}

// A private gas deposit's two values: its salt, from the root and the
// deposit's nonce (a new phone can still mint it), and the claim secret the
// contract derives from that salt and THIS account, so only this account can
// mint it. Shield's own client derives it the same way (read 2026-11-10).
async function gasSecret(nonce) {
  const salt = await derivedSecret(`fpc/${nonce}`);
  const secret = await poseidon2HashWithSeparator([salt, Fr.fromString(accountAddress)], PRIVATE_FEES.bridgeSeparator);
  return { salt, secret };
}

// Whether `consumer` already consumed a message from Ethereum: its nullifier
// is on Aztec.
async function messageSpent(wallet, consumer, messageHash, secret) {
  const inner = await poseidon2HashWithSeparator([Fr.fromString(messageHash), secret], DomainSeparator.MESSAGE_NULLIFIER);
  const siloed = await siloNullifier(consumer, inner);
  const [found] = await wallet.aztecNode.findLeavesIndexes('latest', MerkleTreeId.NULLIFIER_TREE, [siloed]);
  return found !== undefined;
}

// Whether a private gas deposit was already claimed (and so minted: the two
// happen in one transaction's setup). Read from the chain, never the app's
// memory, which loses a send that finished while the app was away. The claim's
// nullifier is Aztec's own: the message hash and the secret under
// MESSAGE_NULLIFIER, siloed by the Fee Juice contract. A wrong answer can only
// be "not yet" — then the mint is measured, fails, and the next way is tried.
async function gasMinted(wallet, item) {
  try {
    const { secret } = await gasSecret(item.nonce);
    return await messageSpent(wallet, ProtocolContractAddress.FeeJuice, item.messageHash, secret);
  } catch (e) {
    log('gasMintedUnread', { error: String(e?.message ?? e).slice(0, 160) });
    return false;
  }
}

// What the account holds inside the contract, base units; zero when unread.
async function privateGasBalance(fpc, me) {
  try {
    const { result } = await fpc.methods.balance_of(me).simulate({ from: me });
    return BigInt(result.toString());
  } catch (e) {
    log('privateGasUnread', { error: String(e?.message ?? e).slice(0, 160) });
    return 0n;
  }
}

// How `interaction` pays (private-fees.js `choose`), with the options its
// send takes. `gasJSON` is the app's list of private gas deposits nobody has
// minted yet: [{ nonce, amount, leafIndex, messageHash }].
async function feeFor(wallet, interaction, gasJSON, payments = 1) {
  const fpc = await privateFpc(wallet);
  if (!fpc) return { how: 'own' };
  const me = AztecAddress.fromStringUnsafe(accountAddress);
  const maxFeesPerGas = maxFeesPerGasFromBaseFees(await wallet.aztecNode.getCurrentMinFees());
  const limits = Gas.from(limitsFor(payments));
  const pending = [];
  for (const g of JSON.parse(gasJSON || '[]')) {
    const item = { nonce: String(g.nonce), amount: BigInt(g.amount), leafIndex: BigInt(g.leafIndex), messageHash: g.messageHash };
    if (await gasMinted(wallet, item)) continue; // spent by an earlier send
    item.ready = await isL1ToL2MessageReady(wallet.aztecNode, Fr.fromString(g.messageHash)).catch(() => false);
    pending.push(item);
  }
  const method = async (how, item) => {
    if (how === 'private') return new FPCFeePaymentMethod(fpc.address);
    const { salt, secret } = await gasSecret(item.nonce);
    return new PrivateMintAndPayFeePaymentMethod(fpc.address, item.amount, secret, salt, new Fr(item.leafIndex));
  };
  const picked = await choose({
    balance: await privateGasBalance(fpc, me),
    ceiling: maxGasCostFor(maxFeesPerGas, limits),
    pending,
    log,
    // Measured first, and never above what is there: the contract keeps the
    // whole declared limit, so a node that overstates the fee is refused.
    estimate: async (how, cap, item) => estimateGasSettings(interaction, {
      aztecNode: wallet.aztecNode, from: me, paymentMethod: await method(how, item),
      additionalScopes: [fpc.address], maxAcceptableGasCost: cap,
    }),
  });
  if (picked.how === 'own') return picked;
  const gasSettings = picked.settings ?? {
    gasLimits: limits, teardownGasLimits: Gas.from({ l2Gas: 0, daGas: 0 }),
    maxFeesPerGas, maxPriorityFeesPerGas: GasFees.empty(),
  };
  log('privateFee', { how: picked.how, measured: picked.settings != null });
  return { ...picked, options: { additionalScopes: [fpc.address], fee: { paymentMethod: await method(picked.how, picked.item), gasSettings } } };
}

// One of Casberi's own sends, paid privately when it can be, in its turn:
// it chooses how to pay only once the send before it has landed.
const ownTurn = inTurn();
// Payments one Aztec transaction carries (prd §1952): Aztec's APP_MAX_CALLS.
const MAX_PAYS = 5;

// FASTER SENDS (2026-11-28): Send measures how it will pay while the person
// is still choosing, so the send after Face ID goes straight to its proof.
// A warm pick is used once, for the same payments and gas list only, while
// no other transaction has reached Aztec since it was measured and for
// WARM_FOR ms at most (the fee per gas it read can move).
const WARM_FOR = 30_000;
let warmFee = null;
const warmKey = (symbol, pays, gasJSON) =>
  JSON.stringify([symbol, pays.map(p => [String(p.to).toLowerCase(), String(p.units)]), gasJSON || '[]']);
// One warm-up at a time, outside the sends' turn (measured 2026-11-28: each
// change of the amount queued its own ~6 s measure in that turn, and the send
// waited 29 s behind five of them). A change while one runs keeps only the
// newest; a send drops what is waiting and, for the same payments, waits for
// the one running instead of measuring again.
let warmRun = null;
let warmNext = null;
let sendingOwn = 0;
async function warmJoin(key) {
  if (warmRun?.key === key) await warmRun.promise.catch(() => {});
}
function takeWarm(key) {
  const w = warmFee;
  warmFee = null;
  if (!w || w.key !== key || w.reached !== sendsReached() || Date.now() - w.at > WARM_FOR) return null;
  log('sendWarmUsed', { age: Date.now() - w.at, how: w.picked.how });
  return w.picked;
}

// `onSent`, when given, is told the transaction the moment Aztec's node has
// taken it, before its block is awaited: what can only be claimed with it is
// kept then (2026-12-15), since iOS may end this page during the wait.
function sendOwn(wallet, interaction, gasJSON, ownHolds, payments = 1, key = null, onSent = null) {
  const me = AztecAddress.fromStringUnsafe(accountAddress);
  const wait = { waitForStatus: 'proposed', timeout: 1800 };
  sendingOwn++;
  warmNext = null;
  const run = ownTurn(() => sendPaying({
    pay: async () => {
      if (key) await warmJoin(key);
      return (key && takeWarm(key)) || feeFor(wallet, interaction, gasJSON, payments);
    },
    send: async options => {
      if (!onSent) return (await interaction.send({ from: me, ...(options ?? {}), wait })).receipt;
      const { txHash } = await interaction.send({ from: me, ...(options ?? {}), wait: NO_WAIT });
      onSent(txHash.toString());
      return waitForTx(wallet.aztecNode, txHash, { ...wait, initialDelay: 1 });
    },
    reached: sendsReached,
    ownHolds,
    log,
  }));
  return run.finally(() => { sendingOwn--; });
}

// Asked before a send pays from the account's own gas: holding none, it is
// told so and nothing is proved (a top-up Aztec has not carried pays nothing).
const holdsGas = wallet => async () => (await ownFeeJuice(wallet)) > 0n;

// What the account holds of its own Fee Juice; nothing when it cannot be read.
async function ownFeeJuice(wallet) {
  try {
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const feeJuice = await getCanonicalFeeJuice();
    if (!(await wallet.getContractMetadata(feeJuice.address)).instance) {
      await wallet.registerContract(feeJuice.instance, feeJuice.artifact);
    }
    const fj = await Contract.at(feeJuice.address, feeJuice.artifact, wallet);
    const { result } = await fj.methods.balance_of_public(me).simulate({ from: me });
    return BigInt(result.toString());
  } catch (e) {
    log('ownGasUnread', { error: String(e?.message ?? e).slice(0, 160) });
    return 0n;
  }
}

// AN APP'S TRANSACTION, PAID AS CASBERI'S OWN ARE (prd §1759). The app's
// payload names no payer, so Casberi's payment goes in front of the app's
// calls, as Aztec's own `send` puts a payment method's; measured first the
// same way, never above what is there, and in the same turn as Casberi's
// sends so two never choose the same gas. The app's calls are not changed.
function appInteraction(wallet, payload, opts) {
  const { wait: _wait, ...rest } = opts ?? {};
  return {
    async simulate({ from, additionalScopes, fee }) {
      const paying = mergeExecutionPayloads([await fee.paymentMethod.getExecutionPayload(), payload]);
      const result = await wallet.simulateTx(paying, {
        ...rest,
        from: rest.from ?? from,
        additionalScopes: [...(rest.additionalScopes ?? []), ...(additionalScopes ?? [])],
        fee: { gasSettings: fee.gasSettings },
      });
      return { gasUsed: result.gasUsed };
    },
  };
}
function sendForApp(wallet, payload, opts, gasJSON) {
  return ownTurn(() => sendPaying({
    pay: () => feeFor(wallet, appInteraction(wallet, payload, opts), gasJSON),
    send: async paid => (paid
      ? wallet.sendTx(mergeExecutionPayloads([await paid.fee.paymentMethod.getExecutionPayload(), payload]), payingOptions(opts, paid))
      : wallet.sendTx(payload, opts)),
    reached: sendsReached,
    // An account with no gas of its own is told so before anything is proved (prd §1761).
    ownHolds: async () => (await ownFeeJuice(wallet)) > 0n,
    log,
  }));
}

// How an app's transaction will be paid, for the sheet, before it is asked.
// A balance that cannot be read counts as nothing there.
async function appFeeKind(wallet, args) {
  const me = AztecAddress.fromStringUnsafe(accountAddress);
  const payer = args?.[0]?.feePayer;
  let privateBalance = 0n, ownBalance = 0n;
  if (!payer) {
    const fpc = await privateFpc(wallet).catch(() => null);
    if (fpc) privateBalance = await privateGasBalance(fpc, me);
    if (privateBalance === 0n) ownBalance = await ownFeeJuice(wallet);
  }
  return appFee({ payer, me: accountAddress, privateBalance, ownBalance });
}

// --- Casberi's own calls -----------------------------------------------------------
const own = {
  async account() {
    await getWallet();
    return { address: accountAddress };
  },
  // What the account holds (prd §1700, step 2): Fee Juice, the gas every
  // transaction pays, read from Aztec's own protocol contract; and every token
  // an app taught the wallet (an app registers its contracts, interface and
  // all, when it connects — Shield's USDC and WETH, measured 2026-11-04), read
  // privately and publicly. Nothing is hard-coded but Fee Juice.
  async holdings() {
    const wallet = await getWallet();
    await registerShield(wallet).catch(e => log('shieldSkipped', { error: String(e?.message ?? e).slice(0, 160) }));
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const out = [];
    const read = async (contract, fn) => {
      try {
        const { result } = await contract.methods[fn](me).simulate({ from: me });
        return BigInt(result.toString()).toString();
      } catch (e) {
        log('holdingSkipped', { fn, error: String(e?.message ?? e).slice(0, 160) });
        return null;
      }
    };
    const feeJuice = await getCanonicalFeeJuice();
    if (!(await wallet.getContractMetadata(feeJuice.address)).instance) {
      await wallet.registerContract(feeJuice.instance, feeJuice.artifact);
    }
    const fj = await Contract.at(feeJuice.address, feeJuice.artifact, wallet);
    // Gas is the account's own Fee Juice (public) and what it keeps inside
    // the private fee contract (prd §1700aa); the app adds the two.
    const fpc = await privateFpc(wallet).catch(() => null);
    out.push({ kind: 'feeJuice', address: feeJuice.address.toString(), symbol: 'Fee Juice', decimals: 18,
               public: await read(fj, 'balance_of_public'),
               private: fpc ? (await privateGasBalance(fpc, me)).toString() : null });
    for (const address of await wallet.pxe.getContracts()) {
      if (address.equals(feeJuice.address) || address.equals(me)) continue;
      try {
        const instance = await wallet.pxe.getContractInstance(address);
        const classId = instance?.currentContractClassId ?? instance?.originalContractClassId;
        const artifact = classId && (await wallet.pxe.getContractArtifact(classId));
        const names = new Set(allFunctions(artifact).map(f => f.name));
        if (!names.has('balance_of_private') && !names.has('get_private_nfts')) continue;
        const token = await Contract.at(address, artifact, wallet);
        // Its decimals and symbol from its own functions, whichever spelling it
        // uses; unknown stays null (the app then shows no amount, never a guess).
        const view = async candidates => {
          for (const fn of candidates.filter(n => names.has(n))) {
            try {
              const { result } = await token.methods[fn]().simulate({ from: me });
              return result;
            } catch {}
          }
          return null;
        };
        // NFTS YOU HOLD PRIVATELY (prd §1766): a collection that answers
        // `get_private_nfts(owner, page)`, the standard's own read (a page of
        // token ids, zero for an empty slot, and whether there is more).
        // Four pages at most; a collection held in the open is not read.
        if (names.has('get_private_nfts')) {
          const ids = [];
          let more = false;
          for (let page = 0; page < 4; page++) {
            const { result } = await token.methods.get_private_nfts(me, page).simulate({ from: me });
            const [list, next] = Array.isArray(result) ? result : [result?.[0] ?? [], result?.[1] ?? false];
            for (const id of list ?? []) {
              const n = BigInt((id?.value ?? id).toString());
              if (n !== 0n) ids.push(n.toString());
            }
            more = Boolean(next);
            if (!more) break;
          }
          if (ids.length) {
            out.push({ kind: 'nft', address: address.toString(), name: artifact.name,
                       symbol: fieldText(await view(['public_get_name', 'name', 'public_get_symbol', 'symbol'])),
                       ids: ids.slice(0, 50), more });
          }
          continue;
        }
        const known = SHIELD.assets.find(a => AztecAddress.fromStringUnsafe(a.token).equals(address));
        const decimalsRaw = known ? known.decimals : await view(['decimals', 'public_get_decimals', 'private_get_decimals']);
        const symbolRaw = known ? null : await view(['symbol', 'public_get_symbol', 'private_get_symbol']);
        out.push({
          kind: 'token', address: address.toString(), name: artifact.name,
          symbol: known ? known.symbol : fieldText(symbolRaw),
          decimals: decimalsRaw == null ? null : Number(BigInt((decimalsRaw.value ?? decimalsRaw).toString())),
          private: await read(token, 'balance_of_private'),
          public: names.has('balance_of_public') ? await read(token, 'balance_of_public') : null,
        });
      } catch (e) {
        log('holdingSkipped', { address: address.toString(), error: String(e?.message ?? e).slice(0, 160) });
      }
    }
    return out;
  },
  // GAS (prd §1700e item 2): your Safe deposits AZTEC into Aztec's own Fee
  // Juice portal for this account; the claim's secret is derived from the
  // root and the deposit's nonce, so a new phone can still claim it.
  // Since prd §1700aa the deposit goes to the private fee contract, claimable
  // by this account alone (`kind: 'private'`), so Ethereum never names the
  // account; where that contract is not this rollup's, to the account itself
  // as before (`kind: 'own'`).
  async feeJuicePlan(nonce) {
    const wallet = await getWallet();
    if (await privateFpc(wallet).catch(() => null)) {
      const { secret } = await gasSecret(nonce);
      return { to: PRIVATE_FEES.address, secretHash: (await computeSecretHash(secret)).toString(), kind: 'private' };
    }
    const secret = await depositSecret(nonce);
    return { to: accountAddress, secretHash: (await computeSecretHash(secret)).toString(), kind: 'own' };
  },
  // Whether Aztec has the deposit's message yet (minutes after it lands).
  async feeJuiceReady(messageHash) {
    const wallet = await getWallet();
    return { ready: await isL1ToL2MessageReady(wallet.aztecNode, Fr.fromString(messageHash)) };
  },
  // Claims it: a transaction whose own fee is paid from what it claims.
  async feeJuiceClaim(nonce, amount, leafIndex) {
    const wallet = await getWallet();
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const feeJuice = await getCanonicalFeeJuice();
    if (!(await wallet.getContractMetadata(feeJuice.address)).instance) {
      await wallet.registerContract(feeJuice.instance, feeJuice.artifact);
    }
    const paymentMethod = new FeeJuicePaymentMethodWithClaim(me, {
      claimAmount: BigInt(amount), claimSecret: await depositSecret(nonce), messageLeafIndex: BigInt(leafIndex),
    });
    const fj = await Contract.at(feeJuice.address, feeJuice.artifact, wallet);
    const { receipt } = await fj.methods.check_balance(0n).send({ from: me, fee: { paymentMethod }, wait: { waitForStatus: 'proposed', timeout: 1800 } });
    log('feeJuiceClaimed', { tx: receipt.txHash.toString(), status: receipt.status });
    return { tx: receipt.txHash.toString(), status: String(receipt.status) };
  },
  // SHIELD INTO AZTEC (prd §1700e): the deposit's claim secret, derived from
  // the root and a nonce like gas's, and the claim on Aztec once the bridge's
  // message is there; its fee is the account's own Fee Juice.
  async shieldPlan(nonce) {
    await getWallet();
    const secret = await derivedSecret(`shield/${nonce}`);
    return { to: accountAddress, secretHash: (await computeSecretHash(secret)).toString() };
  },
  async messageReady(messageHash) {
    const wallet = await getWallet();
    return { ready: await isL1ToL2MessageReady(wallet.aztecNode, Fr.fromString(messageHash)) };
  },
  // Whether a Shield deposit was already claimed (prd §2043): a claim that
  // landed while the app was put away never answered, and claiming it again
  // fails for good. Shield's bridge consumes its message as Fee Juice does
  // (read from its own interface's source), siloed by the bridge.
  async shieldClaimed(symbol, nonce, messageHash) {
    const wallet = await getWallet();
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    if (!asset) throw new Error(`no ${symbol} on Aztec`);
    const secret = await derivedSecret(`shield/${nonce}`);
    return { claimed: await messageSpent(wallet, AztecAddress.fromStringUnsafe(asset.bridge), messageHash, secret) };
  },
  // Each of the three sends below takes `gasJSON`, the private gas deposits
  // nobody has minted yet, and answers how it paid (`paid`) and the deposit it
  // minted (`gasNonce`), if any (prd §1700aa).
  async shieldClaim(symbol, amount, nonce, leafIndex, gasJSON) {
    const wallet = await getWallet();
    await registerShield(wallet);
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    if (!asset) throw new Error(`no ${symbol} on Aztec`);
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const bridge = await Contract.at(AztecAddress.fromStringUnsafe(asset.bridge), shieldBridge, wallet);
    const claim = bridge.methods.claim_private(me, BigInt(amount), await derivedSecret(`shield/${nonce}`), BigInt(leafIndex));
    const { receipt, paid, gasNonce } = await sendOwn(wallet, claim, gasJSON);
    log('shieldClaimed', { tx: receipt.txHash.toString(), status: receipt.status, paid });
    return { tx: receipt.txHash.toString(), status: String(receipt.status), paid, gasNonce };
  },
  // Why a claim will not go through (prd §2043): the same call, run and not
  // sent, with no payment in front of it to hide the reason. Reads only.
  async shieldClaimProbe(symbol, amount, nonce, leafIndex, gasJSON) {
    const wallet = await getWallet();
    await registerShield(wallet);
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const bridge = await Contract.at(AztecAddress.fromStringUnsafe(asset.bridge), shieldBridge, wallet);
    try {
      const claim = bridge.methods.claim_private(me, BigInt(amount), await derivedSecret(`shield/${nonce}`), BigInt(leafIndex));
      await claim.simulate({ from: me });
      // How it would pay, and what stands in the way of each payment.
      const gas = [];
      for (const g of JSON.parse(gasJSON || '[]')) {
        const mine = (await computeSecretHash((await gasSecret(g.nonce)).secret)).toString();
        const asOwn = (await computeSecretHash(await depositSecret(g.nonce))).toString();
        gas.push(`key ${g.messageHash.slice(0, 12)} idx ${g.leafIndex} secretHash ${mine.slice(2, 14)} ownHash ${asOwn.slice(2, 14)} ${BigInt(g.amount) / 10n ** 16n} cAZTEC ready ${await isL1ToL2MessageReady(wallet.aztecNode, Fr.fromString(g.messageHash))} minted ${await gasMinted(wallet, g)}`);
      }
      const own = await ownFeeJuice(wallet);
      const picked = await feeFor(wallet, claim, gasJSON);
      let ownRun = null;
      if (picked.how === 'own') {
        try {
          const { estimatedGas, gasUsed } = await claim.simulate({ from: me, fee: { estimateGas: true }, includeMetadata: true });
          ownRun = JSON.stringify(estimatedGas ?? gasUsed ?? 'ran', (_, v) => (typeof v === 'bigint' ? String(v) : v));
        } catch (e) { ownRun = String(e?.message ?? e).slice(0, 400); }
      }
      return { ok: true, pays: picked.how, own: String(own / 10n ** 16n), gas: gas.join('; '), ownRun };
    } catch (e) {
      return { ok: false, error: String(e?.message ?? e).slice(0, 600) };
    }
  },
  // A private send inside Aztec (prd §1700e): Shield's token, account to
  // account, no one's permission; the app has asked Face ID before calling.
  async sendPrivately(symbol, to, units, gasJSON) {
    const wallet = await getWallet();
    await registerShield(wallet);
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    if (!asset) throw new Error(`no ${symbol} on Aztec`);
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const token = await Contract.at(AztecAddress.fromStringUnsafe(asset.token), shieldToken, wallet);
    const send = token.methods.transfer_private_to_private(me, AztecAddress.fromStringUnsafe(to), BigInt(units), 0n);
    const { receipt, paid, gasNonce } = await sendOwn(wallet, send, gasJSON, holdsGas(wallet), 1, warmKey(symbol, [{ to, units }], gasJSON));
    log('sentPrivately', { tx: receipt.txHash.toString(), status: receipt.status, paid });
    return { tx: receipt.txHash.toString(), status: String(receipt.status), paid, gasNonce };
  },
  // Send's warm-up (2026-11-28): everything a send does before its proof,
  // done while the person is still on the page: the contracts, and how it
  // will pay, measured once. Only on an engine that already holds the
  // account: it never asks for Face ID.
  async warmSend(symbol, paysJSON, gasJSON) {
    if (!walletPromise) return { warm: false };
    const started = ms();
    const pays = JSON.parse(paysJSON);
    if (!Array.isArray(pays) || pays.length < 1 || pays.length > MAX_PAYS) return { warm: false };
    const wallet = await getWallet();
    await registerShield(wallet);
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    if (!asset) return { warm: false };
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const token = await Contract.at(AztecAddress.fromStringUnsafe(asset.token), shieldToken, wallet);
    const sends = pays.map(p => token.methods.transfer_private_to_private(me, AztecAddress.fromStringUnsafe(p.to), BigInt(p.units), 0n));
    const interaction = sends.length === 1 ? sends[0] : new BatchCall(wallet, sends);
    const key = warmKey(symbol, pays, gasJSON);
    // Never beside a send, never two at once: the newest change waits, the rest are dropped.
    if (sendingOwn) return { warm: false };
    if (warmRun) {
      warmNext = [symbol, paysJSON, gasJSON];
      return { warm: 'later' };
    }
    const reached = sendsReached();
    const promise = feeFor(wallet, interaction, gasJSON, pays.length);
    warmRun = { key, promise };
    try {
      const picked = await promise;
      warmFee = { key, picked, reached, at: Date.now() };
      log('sendWarmed', { took: ms() - started, how: picked.how, pays: pays.length });
      return { warm: true };
    } finally {
      warmRun = null;
      const next = warmNext;
      warmNext = null;
      if (next && !sendingOwn) own.warmSend(...next).catch(() => {});
    }
  },
  // PAY MANY (prd §1952): every payment one private transfer, all in ONE
  // transaction, so one proof, one fee and one Face ID. Aztec's entrypoint
  // carries five app calls at most (APP_MAX_CALLS, 5 in v6.0.0): more is
  // refused here, never split behind the person's back.
  async sendPrivatelyMany(symbol, paysJSON, gasJSON) {
    const pays = JSON.parse(paysJSON);
    if (!Array.isArray(pays) || pays.length < 1 || pays.length > MAX_PAYS) throw new Error(`one to ${MAX_PAYS} payments`);
    const wallet = await getWallet();
    await registerShield(wallet);
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    if (!asset) throw new Error(`no ${symbol} on Aztec`);
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const token = await Contract.at(AztecAddress.fromStringUnsafe(asset.token), shieldToken, wallet);
    const sends = pays.map(p => token.methods.transfer_private_to_private(me, AztecAddress.fromStringUnsafe(p.to), BigInt(p.units), 0n));
    const interaction = sends.length === 1 ? sends[0] : new BatchCall(wallet, sends);
    const key = warmKey(symbol, pays, gasJSON);
    const { receipt, paid, gasNonce } = await sendOwn(wallet, interaction, gasJSON, holdsGas(wallet), pays.length, key);
    log('sentPrivatelyMany', { tx: receipt.txHash.toString(), status: receipt.status, paid, pays: pays.length });
    return { tx: receipt.txHash.toString(), status: String(receipt.status), paid, gasNonce };
  },
  // SHIELD OUT OF AZTEC (prd §1700b, §1700d): read from Shield's own client.
  // The bridge checks Shield's signed Passport limit (an Aztec signature over
  // this account), sends a message to the portal on Ethereum and burns the
  // tokens through its minter proxy, which this account authorises for
  // exactly this burn. Anyone may finish it on Ethereum (caller_on_l1 zero);
  // the money goes to `recipient` only.
  async shieldExit(symbol, units, recipient, passportJSON, gasJSON) {
    const wallet = await getWallet();
    await registerShield(wallet);
    const asset = SHIELD.assets.find(a => a.symbol === symbol);
    if (!asset) throw new Error(`no ${symbol} on Aztec`);
    const p = JSON.parse(passportJSON);
    if (!Array.isArray(p.signature) || p.signature.length !== 64) throw new Error('Shield gave no Aztec signature');
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const amount = BigInt(units);
    const token = await Contract.at(AztecAddress.fromStringUnsafe(asset.token), shieldToken, wallet);
    const bridge = await Contract.at(AztecAddress.fromStringUnsafe(asset.bridge), shieldBridge, wallet);
    const nonce = Fr.random();
    const burn = await token.methods.burn_private(me, amount, nonce).getFunctionCall();
    const witness = await wallet.createAuthWit(me, { caller: AztecAddress.fromStringUnsafe(asset.proxy), call: burn });
    const to = EthAddress.fromString(recipient);
    const exit = bridge.methods.exit_to_l1_private(
      to, amount, EthAddress.ZERO, nonce,
      { nonce: 0n, signature: Array(64).fill(0) },
      { max_amount: BigInt(p.maxAmount), nonce: BigInt(p.nonce), deadline: BigInt(p.deadline), signature: p.signature },
    ).with({ authWitnesses: [witness] });
    const info = await wallet.aztecNode.getNodeInfo();
    // The message the portal will consume: sha256 of withdraw(address,uint256,address)'s
    // selector, the recipient, the amount and caller_on_l1 (zero).
    const content = sha256ToField([Buffer.from('69328dec', 'hex'), to.toBuffer32(), new Fr(amount).toBuffer(), EthAddress.ZERO.toBuffer32()]);
    const message = computeL2ToL1MessageHash({
      l2Sender: AztecAddress.fromStringUnsafe(asset.bridge), l1Recipient: EthAddress.fromString(asset.portal), content,
      rollupVersion: new Fr(BigInt(info.rollupVersion)), chainId: new Fr(BigInt(info.l1ChainId)),
    });
    const outbox = info.l1ContractAddresses?.outboxAddress?.toString() ?? null;
    const { receipt, paid, gasNonce } = await sendOwn(wallet, exit, gasJSON, holdsGas(wallet), 1, null,
      tx => native('engineExitSent', { tx, message: message.toString(), outbox, symbol, units, recipient }));
    log('shieldExited', { tx: receipt.txHash.toString(), status: receipt.status, paid });
    return { tx: receipt.txHash.toString(), block: String(receipt.blockNumber ?? ''), message: message.toString(),
             outbox, paid, gasNonce };
  },
  // Whether Aztec dropped a transaction it took, or undid it: nothing in it stands.
  async txGone(txHash) {
    const receipt = await (await getWallet()).aztecNode.getTxReceipt(TxHash.fromString(txHash));
    return { gone: receipt.isDropped() || (receipt.isMined() && receipt.hasExecutionReverted()) };
  },
  // Once the epoch holding the exit is proven on Ethereum: where its message
  // sits in the outbox, for the portal's withdraw. Null until then.
  async exitWitness(txHash, message) {
    const wallet = await getWallet();
    const w = await wallet.aztecNode.getL2ToL1MembershipWitness(TxHash.fromString(txHash), Fr.fromString(message)).catch(() => undefined);
    if (!w) return null;
    return { epoch: String(w.epochNumber), checkpoints: String(w.numCheckpointsInEpoch), leaf: String(w.leafIndex),
             path: w.siblingPath.toBufferArray().map(b => '0x' + b.toString('hex')) };
  },
  // REVEAL KEY (prd §1700f item 6): what another Aztec wallet needs to open
  // this same account — its secret key, its Schnorr signing key, the salt and
  // the account's kind. Casberi's own call only (never an app's); the app has
  // asked Face ID and the co-signer before calling.
  async exportKeys() {
    await getWallet();
    const { secret, signingKey } = await accountKeys();
    return { address: accountAddress, secretKey: secret.toString(), signingKey: signingKey.toString(),
             salt: Fr.ZERO.toString(), kind: 'schnorr-initializerless' };
  },
  // What a send costs right now (prd §1700y): the node's minimum fee per
  // unit of gas, Fee Juice in its smallest unit. Move multiplies it by a
  // send's measured gas for "Costs about $0.02".
  async minFees() {
    const f = await (await getWallet()).aztecNode.getCurrentMinFees();
    return { l2: f.feePerL2Gas.toString(), da: f.feePerDaGas.toString() };
  },
  // Which of the app's unminted private gas deposits a send has in fact
  // spent (prd §1700aa): the app forgets them, however that send ended.
  async gasSpent(gasJSON) {
    const wallet = await getWallet();
    const spent = [];
    for (const g of JSON.parse(gasJSON || '[]')) {
      if (await gasMinted(wallet, { nonce: String(g.nonce), messageHash: g.messageHash })) spent.push(String(g.nonce));
    }
    return { spent };
  },
  // Whether private gas is on for this rollup, and what the account keeps in
  // the contract (prd §1700aa): the probe's line, and nothing sent.
  async privateFees() {
    const wallet = await getWallet();
    const fpc = await privateFpc(wallet).catch(() => null);
    if (!fpc) return { on: false };
    const balance = await privateGasBalance(fpc, AztecAddress.fromStringUnsafe(accountAddress));
    return { on: true, address: fpc.address.toString(), balance: balance.toString() };
  },
  // `-aztecEngineProbe appgas` (prd §1759): one harmless call, handed over
  // as an app's arrives (through the wire's own schema, naming no payer),
  // measured with the private payment in front of it. Nothing is sent. An
  // account with gas answers its measure; one without answers the contract's
  // own refusal, which still proves the payment reached the contract.
  async appGasProbe() {
    const wallet = await getWallet();
    const fpc = await privateFpc(wallet).catch(() => null);
    if (!fpc) return { on: false };
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const feeJuice = await getCanonicalFeeJuice();
    if (!(await wallet.getContractMetadata(feeJuice.address)).instance) {
      await wallet.registerContract(feeJuice.instance, feeJuice.artifact);
    }
    const fj = await Contract.at(feeJuice.address, feeJuice.artifact, wallet);
    const wire = JSON.parse(jsonStringify([await fj.methods.check_balance(0n).request(), { from: me }]));
    const kind = await appFeeKind(wallet, wire);
    const [payload, opts] = await parseWithOptionals(wire, getSchemaParameters(WalletSchema.sendTx));
    const balance = await privateGasBalance(fpc, me);
    try {
      const settings = await estimateGasSettings(appInteraction(wallet, payload, opts), {
        aztecNode: wallet.aztecNode, from: me, paymentMethod: new FPCFeePaymentMethod(fpc.address),
        additionalScopes: [fpc.address], maxAcceptableGasCost: balance > 0n ? balance : 1n,
      });
      return { on: true, kind, payer: String(payload.feePayer ?? ''), measured: true,
               l2: String(settings.gasLimits.l2Gas), da: String(settings.gasLimits.daGas) };
    } catch (e) {
      return { on: true, kind, payer: String(payload.feePayer ?? ''), measured: false, error: String(e?.message ?? e).slice(0, 200) };
    }
  },
  // AUTHORIZATIONS YOU HAVE GIVEN (prd §1762). Which of these hashes Aztec's
  // public registry still holds for this account: one the app has used, or
  // one taken back, no longer stands. A read; nothing sent.
  async grantsStanding(hashesJSON) {
    const wallet = await getWallet();
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const address = { kind: 'struct', path: 'authwit::aztec::protocol_types::address::aztec_address::AztecAddress',
                      fields: [{ name: 'inner', type: { kind: 'field' } }] };
    const abi = {
      name: 'utility_is_consumable', isInitializer: false, functionType: FunctionType.UTILITY, isOnlySelf: false, isStatic: false,
      parameters: [{ name: 'address', type: address, visibility: 'private' },
                   { name: 'message_hash', type: { kind: 'field' }, visibility: 'private' }],
      returnType: { kind: 'boolean' }, errorTypes: {},
    };
    const standing = [], unread = [];
    for (const hash of JSON.parse(hashesJSON || '[]')) {
      try {
        const { result } = await new ContractFunctionInteraction(wallet, STANDARD_AUTH_REGISTRY_ADDRESS, abi, [me, Fr.fromString(String(hash))])
          .simulate({ from: me });
        if (result) standing.push(String(hash));
      } catch (e) {
        unread.push(String(hash));
        log('grantUnread', { error: String(e?.message ?? e).slice(0, 160) });
      }
    }
    return { standing, unread };
  },
  // Take one back: the same registry write with `false`, the account's own
  // transaction, paid as its sends are. The app asks Face ID and the
  // co-signer before calling.
  async revokeGrant(hash, gasJSON) {
    const wallet = await getWallet();
    const me = AztecAddress.fromStringUnsafe(accountAddress);
    const revoke = new SetPublicAuthwitContractInteraction(wallet, me, Fr.fromString(String(hash)), false);
    const { receipt, paid, gasNonce } = await sendOwn(wallet, revoke, gasJSON);
    log('grantRevoked', { tx: receipt.txHash.toString(), status: receipt.status, paid });
    return { tx: receipt.txHash.toString(), status: String(receipt.status), paid, gasNonce };
  },
  // `-aztecEngineProbe contracts`: every contract the wallet knows, by its
  // interface's name and its functions' names. What an app registered.
  async contractsProbe() {
    const wallet = await getWallet();
    const out = [];
    for (const address of await wallet.pxe.getContracts()) {
      const artifact = await artifactOf(wallet, address);
      out.push({ address: tail(address.toString()), name: artifact?.name ?? '?',
                 functions: allFunctions(artifact).map(f => f.name).slice(0, 80) });
    }
    return { contracts: out };
  },
  async chain() {
    const c = await (await getWallet()).getChainInfo();
    return { chainId: c.chainId.toBigInt().toString(), version: c.version.toBigInt().toString() };
  },
};

// --- apps' calls --------------------------------------------------------------------
let asks = 0;
const waiting = new Map();

// What the sheet says about a transaction, read from the request itself: each
// call's function and contract, private or public, and how its gas is paid
// (`appFee`'s word; empty for a request that sends nothing). (A private call
// can start public steps of its own; they are not read yet, so the sheet
// does not claim to know them.)
const tail = a => '...' + String(a ?? '').slice(-4);

// A registered contract's interface, or null: the app registers its
// contracts with the wallet when it connects (prd §1763 reads them).
async function artifactOf(wallet, address) {
  try {
    const instance = await wallet.pxe.getContractInstance(AztecAddress.fromStringUnsafe(String(address)));
    const classId = instance?.currentContractClassId ?? instance?.originalContractClassId;
    return (classId && (await wallet.pxe.getContractArtifact(classId))) || null;
  } catch {
    return null;
  }
}
// Every function an interface declares: its public ones are kept apart
// from the private and utility ones (measured 2026-11-12: `functions` alone
// names no public function but `public_dispatch`).
const allFunctions = artifact => (artifact?.functions ?? []).concat(artifact?.nonDispatchPublicFunctions ?? []);
// A token whose symbol and decimals Casberi knows: Shield's.
const knownToken = address => {
  try {
    const a = SHIELD.assets.find(x => BigInt(x.token) === BigInt(String(address)));
    return a ? { symbol: a.symbol, decimals: a.decimals } : null;
  } catch {
    return null;
  }
};
// One call's arguments in words, by its contract's own interface; none when
// the contract is not known or the call does not fit it (`call-words.js`).
async function wordsOf(wallet, to, name, flat) {
  const fn = allFunctions(await artifactOf(wallet, to)).find(f => f.name === name);
  return (fn && callWords(fn, (flat ?? []).map(String), knownToken(to))) ?? [];
}
async function describe(wallet, args, fee) {
  const calls = [];
  for (const c of args?.[0]?.calls ?? []) {
    calls.push({ name: c.name, to: tail(c.to), type: c.type, args: await wordsOf(wallet, c.to, c.name, c.args) });
  }
  return { calls, fee };
}

// A PUBLIC AUTHORIZATION (prd §1760, `app-grant.js`): the Nulo wallet's
// `grantPublicAuthwit`, answered as Nulo answers it. The contract must be one
// the app has registered with the wallet (its interface names the function
// and encodes the arguments); the registry write is the account's own
// transaction, asked, approved and paid as Casberi's own sends are, and its
// hash is the answer.
async function grantForApp(wallet, args, origin) {
  const asked = grantRequest(args, accountAddress);
  const me = AztecAddress.fromStringUnsafe(accountAddress);
  const contract = AztecAddress.fromStringUnsafe(asked.contract);
  const instance = await wallet.pxe.getContractInstance(contract);
  const classId = instance?.currentContractClassId ?? instance?.originalContractClassId;
  const artifact = classId && (await wallet.pxe.getContractArtifact(classId));
  if (!artifact) throw new Error('Casberi does not know that contract: the app has not registered it');
  const target = await Contract.at(contract, artifact, wallet);
  if (typeof target.methods[asked.method] !== 'function') throw new Error(`That contract has no function ${asked.method}`);
  const call = await target.methods[asked.method](...asked.args).getFunctionCall();
  const intent = { caller: AztecAddress.fromStringUnsafe(asked.caller), call };
  const hash = (await getMessageHashFromIntent(intent, await wallet.getChainInfo())).toString();
  const grant = new SetPublicAuthwitContractInteraction(wallet, me, Fr.fromString(hash), true);
  // The call's arguments by name where its interface fits, else as sent.
  const fn = allFunctions(artifact).find(f => f.name === asked.method);
  const words = (fn && callWords(fn, call.args.map(String), knownToken(asked.contract))) ?? grantWords(asked.args);
  const id = ++asks;
  native('engineApprove', {
    id, method: 'grantPublicAuthwit', origin, fee: await appFeeKind(wallet, [{}]),
    calls: [{ name: asked.method, to: tail(asked.contract), type: 'public', args: words }],
    grant: { caller: tail(asked.caller), args: words },
  });
  const answer = await new Promise(resolve => waiting.set(id, resolve));
  log('approval', { method: 'grantPublicAuthwit', yes: answer.yes });
  if (!answer.yes) throw new Error('The person declined grantPublicAuthwit');
  const sent = await watched('app', () => sendOwn(wallet, grant, answer.gas, async () => (await ownFeeJuice(wallet)) > 0n));
  log('appGranted', { tx: sent.receipt.txHash.toString(), status: sent.receipt.status, paid: sent.paid });
  native('engineAppPaid', { paid: sent.paid, gasNonce: sent.gasNonce });
  // Kept by the phone: what was authorized, for whom, and the hash that
  // takes it back (prd §1762).
  native('engineAppGranted', {
    origin, hash, caller: asked.caller, contract: asked.contract, method: asked.method, args: words,
    tx: sent.receipt.txHash.toString(),
  });
  return sent.receipt.txHash.toString();
}

// The answer is `{ yes, gas }`: `gas` is the app's list of private gas
// deposits nobody has minted yet, as Casberi's own sends are handed it.
async function askPerson(method, args, origin, wallet) {
  const id = ++asks;
  const fee = method === 'sendTx' ? await appFeeKind(wallet, args) : '';
  native('engineApprove', { id, method, origin, ...(await describe(wallet, args, fee)) });
  return new Promise(resolve => waiting.set(id, resolve));
}

async function callForApp(method, args, origin) {
  const wallet = await getWallet();
  if (method === 'requestCapabilities') {
    const manifest = args?.[0] ?? {};
    const accounts = (await wallet.getAccounts()).map(a => ({ alias: a.alias, item: a.item.toString() }));
    return {
      version: '1.0',
      granted: (manifest.capabilities ?? []).map(c => (c.type === 'accounts' ? { ...c, accounts } : c)),
      wallet: { name: WALLET.walletName, version: WALLET.walletVersion },
    };
  }
  // Two of the Nulo wallet's methods (prd §1760). Its features list names
  // what a build can route; Casberi claims none of them.
  if (method === 'grantPublicAuthwit') return grantForApp(wallet, args, origin);
  if (method === 'getWalletFeatures') return [];
  if (typeof wallet[method] !== 'function') throw new Error(`Unknown wallet method: ${method}`);
  let gas = '[]';
  if (!READS.has(method)) {
    const answer = await askPerson(method, args, origin, wallet);
    log('approval', { method, yes: answer.yes });
    if (!answer.yes) throw new Error(`The person declined ${method}`);
    gas = answer.gas;
  }
  const parsed = schemaHasMethod(WalletSchema, method)
    ? await parseWithOptionals(args ?? [], getSchemaParameters(WalletSchema[method]))
    : args ?? [];
  // An approved transaction reports its steps to the browser (prd §1700w).
  // One that names no payer is paid as Casberi's own sends are (prd §1759);
  // one that names its own is sent as the app wrote it.
  let run = () => wallet[method](...parsed);
  if (method === 'sendTx' && !parsed[0]?.feePayer) {
    run = async () => {
      const sent = await sendForApp(wallet, parsed[0], parsed[1] ?? {}, gas);
      log('appPaid', { how: sent.paid });
      native('engineAppPaid', { paid: sent.paid, gasNonce: sent.gasNonce });
      // For the Wallet's Activity (prd §1764): the site, its calls, the hash.
      const hash = sent.receipt?.receipt?.txHash ?? sent.receipt?.txHash;
      native('engineAppSent', {
        origin, tx: hash ? hash.toString() : '',
        calls: (args?.[0]?.calls ?? []).map(c => String(c.name ?? '')).slice(0, 6),
      });
      return sent.receipt;
    };
  }
  const result = await (READS.has(method) ? run() : watched('app', run));
  return result === undefined ? undefined : JSON.parse(jsonStringify(result));
}

let contentListener = null;
// Discovery is answered at once; Connect and the emoji check are asked when
// the person picks Casberi in the app, and hold its calls (connect-gate.js).
let gate = null;
const background = new BackgroundConnectionHandler(
  { ...WALLET, walletIcon: WALLET_ICON },
  {
    sendToTab: (tabId, message) => native('engineToTab', { tabId, message }),
    addContentListener: handler => {
      contentListener = handler;
    },
  },
  {
    onPendingDiscovery: discovery => {
      log('discovered', { origin: discovery.origin, appId: discovery.appId });
      gate.discovered(discovery.requestId);
    },
    onSessionEstablished: session => {
      const id = session.sessionId ?? session.requestId;
      gate.established(id, session.origin, hashToEmoji(session.verificationHash));
    },
    onSessionTerminated: requestId => {
      gate.terminated(requestId);
      log('terminated', { requestId });
      // Its Connect or emoji check, if still on screen, asks about nothing now.
      native('engineAskGone', { id: requestId });
    },
    onWalletMessage: async (session, message) => {
      const id = session.sessionId ?? session.requestId;
      if (!gate.message(id, () => answerApp(session, message))) {
        await background.sendResponse(id, {
          messageId: message.messageId, error: { message: 'Not connected to Casberi' }, walletId: WALLET.walletId,
        });
      }
    },
  },
);
gate = connectGate({
  approveDiscovery: requestId => background.approveDiscovery(requestId),
  terminateSession: sessionId => background.terminateSession(sessionId),
  askConnect: (requestId, origin) => native('engineConnect', { requestId, origin }),
  askEmoji: (sessionId, origin, emoji) => native('engineEmoji', { sessionId, emoji, origin }),
  log,
});
background.initialize();

// THE STORE CAN GO DEAD UNDER A RUNNING PAGE (seen on a phone, 2026-11-12:
// RavenHouse drew {"message":"SQLITE_IOERR: sqlite3 result code 10: disk I/O
// error"} on the first call after Connect). The wallet keeps its notes in
// SQLite over the browser's private files, and a page whose files stopped
// answering never heals by itself: every later call fails the same way. So
// the page says so, and the shell starts a new one (`AztecEngine.recycle`).
const storeBroken = e => /SQLITE_(IOERR|CANTOPEN|CORRUPT|NOTADB)|disk I\/O error/i.test(String(e?.message ?? e));
const STORE_WORDS = "Casberi's Aztec wallet is restarting. Connect again.";

// Why it died is unmeasured (aztec-experience-spec item 7): each failure says
// which call it was and how much the page's storage holds, and the shell
// keeps the line on the phone (`AztecStoreLog`).
function noteBroken(call, e) {
  const est = navigator.storage?.estimate?.() ?? Promise.resolve({});
  est.then(
    ({ usage, quota }) => log('storeBroken', { call, usage, quota, error: String(e?.message ?? e).slice(0, 160) }),
    () => log('storeBroken', { call, error: String(e?.message ?? e).slice(0, 160) }),
  );
}

async function answerApp(session, message) {
      const { messageId, type, args } = message;
      const started = ms();
      let result;
      let error;
      let broken = null;
      try {
        result = await callForApp(type, args, session.origin);
      } catch (e) {
        if (storeBroken(e)) { broken = String(e?.message ?? e).slice(0, 200); noteBroken(type, e); }
        error = { message: broken ? STORE_WORDS : String(e?.message ?? e).slice(0, 400) };
      }
      log(error ? 'refused' : 'answered', { type, origin: session.origin, took: ms() - started });
      await background.sendResponse(session.sessionId ?? session.requestId, { messageId, result, error, walletId: WALLET.walletId });
      // After the app has its answer: the restart ends this page.
      if (broken) native('engineBroken', { error: broken });
}

// --- the shell's door ------------------------------------------------------------
window.casberiEngine = {
  setRoot(hex) {
    rootResolve(hex);
  },
  // Casberi's own call: the answer comes back as `engineReply`.
  call(id, method, argsJSON) {
    const fn = own[method];
    const go = () => fn(...JSON.parse(argsJSON ?? '[]'));
    // Move's sends report their steps (prd §1700w); claims and reads do not.
    const run = !fn ? Promise.reject(new Error(`unknown call ${method}`))
      : WATCHED_OWN.has(method) ? watched('move', go) : go();
    run.then(
      result => native('engineReply', { id, result }),
      e => {
        if (storeBroken(e)) noteBroken(method, e);
        native('engineReply', { id, error: String(e?.message ?? e).slice(0, 400) });
      },
    );
  },
  fromContent(json, tabId, url) {
    contentListener?.(JSON.parse(json), { tab: { id: tabId, url } });
  },
  // The person's answer to Connect (the session's id is the discovery's).
  answerConnect(requestId, yes) {
    gate.answerConnect(requestId, yes);
  },
  // The person compared the two grids: they match, or the session ends and
  // its waiting calls with it.
  confirmEmoji(sessionId, match) {
    gate.confirmEmoji(sessionId, match);
  },
  answerApproval(id, yes, gas) {
    waiting.get(id)?.({ yes: yes === true, gas: typeof gas === 'string' ? gas : '[]' });
    waiting.delete(id);
  },
};

log('engineReady', { isolated: self.crossOriginIsolated, secure: self.isSecureContext });
native('engineReady', {});
