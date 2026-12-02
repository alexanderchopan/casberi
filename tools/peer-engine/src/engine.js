// The Peer engine: Peer's own SDK (@zkp2p/sdk, MIT), its SELL half only,
// for Send to a payment-app handle (prd §2034).
//
// It holds no key and signs nothing. It is given no wallet: `prepare` asks
// Peer to register the payee and hands back the two UNSIGNED transactions
// (approve, then the escrow deposit) that Your account signs on Base; the
// rest are reads of Peer's indexer and the Base chain. `peer.buy()` is never
// called (prd §1608 stands).
import './net.js';
import { createPeer, apiValidatePayeeDetails, SDK_BUILD_METADATA } from '@zkp2p/sdk';

// The apps Send offers (prd §2034 item 2), A–Z, in US dollars.
export const APPS = ['cashapp', 'paypal', 'revolut', 'venmo', 'wise', 'zelle'];
const API = 'https://api.zkp2p.xyz';

let peer = null;
let rpc = null;
function sdk(rpcUrl) {
  if (!rpcUrl) throw Object.assign(new Error('no Base RPC'), { name: 'NoRPC' });
  if (!peer || rpc !== rpcUrl) { peer = createPeer({ environment: 'production', rpcUrl }); rpc = rpcUrl; }
  return peer;
}

const units = (v) => BigInt(v);
const known = (app) => {
  if (!APPS.includes(app)) throw Object.assign(new Error(`not a Send app: ${app}`), { name: 'UnknownApp' });
  return app;
};

// The handle as Peer keeps it: Venmo and Wise without the @, Cash App
// without the $ (the SDK's own normalizeSellPayee), Zelle lowercased.
export function payeeId(app, handle) {
  const h = String(handle ?? '').trim();
  switch (app) {
    case 'venmo': case 'wise': return h.replace(/^@+/, '');
    case 'cashapp': return h.replace(/^\$+/, '');
    case 'zelle': return h.toLowerCase();
    default: return h;
  }
}

const methods = {
  info: () => ({ sdk: SDK_BUILD_METADATA.sdkPackageVersion, commit: SDK_BUILD_METADATA.source?.commitSha, apps: APPS }),

  // What each app takes: its payee hint, whether it needs Peer's identity
  // check (such an app is not offered), and its USD bounds. No network.
  apps: ({ rpcUrl }) => {
    const caps = sdk(rpcUrl).sell.capabilities();
    const by = new Map((caps.platforms ?? []).map((p) => [p.platform, p]));
    return {
      apps: APPS.filter((a) => by.get(a)?.currencies?.includes('USD')).map((a) => ({
        app: a, hint: by.get(a).payeeHint ?? '', needsIdentity: !!by.get(a).requiresIdentityAttestation,
      })),
      min: String(caps.amount?.min ?? '10000'),
      recommendedMin: String(caps.amount?.recommendedMin ?? '1000000'),
    };
  },

  // The last 30 days' median wait per app, in seconds (Peer's indexer).
  waits: async ({ rpcUrl }) => {
    const stats = await sdk(rpcUrl).sell.fillStats();
    const pairs = stats.pairs ?? stats;
    const out = {};
    for (const a of APPS) {
      const s = pairs[`${a}:USD`];
      if (s) out[a] = { seconds: Number(s.medianFillSeconds ?? 0), fills: Number(s.fills ?? 0) };
    }
    return { waits: out };
  },

  // Does this app know this handle? Peer's own maker check. A handle no app
  // knows shows no row (prd §2034 item 3). Measured 2026-12-01: Venmo and
  // Revolut answer for real accounts; Cash App answered false even for
  // `$jack`, so Cash App's row stands on the format and the registration
  // in `prepare` is its real check.
  check: async ({ app, handle }) => {
    const id = payeeId(known(app), handle);
    if (!id) return { valid: false };
    const r = await apiValidatePayeeDetails({ processorName: app, offchainId: id }, API, 15000);
    return { valid: r?.responseObject?.isValid === true };
  },

  // USDC base units → dollars at the oracle rate (1:1 for USD), and the wait.
  estimate: async ({ rpcUrl, amount, app }) => {
    const e = await sdk(rpcUrl).sell.estimate({ amount: units(amount), currency: 'USD', platform: known(app) });
    return { receive: e.receiveAmount, rate: e.rate, stale: !!e.stale, eta: e.eta?.seconds ?? null };
  },

  // Register the payee with Peer and build the two unsigned transactions.
  // Nothing is sent: Your account signs and sends them (`YourAccountChain`).
  prepare: async ({ rpcUrl, amount, app, handle }) => {
    const plan = await sdk(rpcUrl).sell.prepare({
      amount: units(amount),
      receive: { platform: known(app), currency: 'USD', payee: handle },
    });
    return {
      txs: plan.txs.map((t) => ({ to: t.to, data: t.data, value: String(t.value ?? 0n) })),
      steps: plan.steps.map((s) => s.kind),
    };
  },

  // Where a sale stands: awaiting-buyer, matched, delivering, delivered, returned.
  order: async ({ rpcUrl, depositId }) => {
    const o = await sdk(rpcUrl).sell.order(depositId);
    return {
      state: o.state, inFlight: o.isInFlight, withdrawn: !!o.withdrawn,
      total: String(o.totalAmount), filled: String(o.filledAmount), pending: String(o.pendingAmount),
      returned: String(o.returnedAmount), canWithdraw: (o.nextActions ?? []).includes('withdraw'),
      deliveredAt: o.deliveredAt ?? null, explain: o.explain?.() ?? '',
    };
  },

  // Every sale an address made, newest first: how a send just signed finds
  // its id (the deposit's receipt is the bundler's, not ours to read).
  orders: async ({ rpcUrl, owner }) => {
    const list = await sdk(rpcUrl).sell.orders(owner, { limit: 20 });
    return { orders: list.map((o) => ({ depositId: o.depositId, state: o.state, total: String(o.totalAmount), updatedAt: o.updatedAt ?? null })) };
  },

  // Cancel: the unsigned withdrawal of what no buyer holds.
  cancel: async ({ rpcUrl, depositId }) => {
    const plan = await sdk(rpcUrl).sell.prepareWithdraw(depositId);
    return { txs: plan.txs.map((t) => ({ to: t.to, data: t.data, value: String(t.value ?? 0n) })), steps: plan.steps.map((s) => s.kind) };
  },
};

const bigintSafe = (_, v) => (typeof v === 'bigint' ? v.toString() : v);
globalThis.casberiEngine = {
  async call(method, paramsJSON) {
    try {
      const fn = Object.hasOwn(methods, method) ? methods[method] : null;
      if (!fn) throw Object.assign(new Error(`no method ${method}`), { name: 'UnknownMethod' });
      const value = await fn(paramsJSON ? JSON.parse(paramsJSON) : {});
      return JSON.stringify({ ok: true, value }, bigintSafe);
    } catch (error) {
      return JSON.stringify({ ok: false, error: { name: String(error?.code ?? error?.name ?? 'Error'), message: String(error?.message ?? error).slice(0, 600) } });
    }
  },
};
try { globalThis.webkit.messageHandlers.engineLog.postMessage('ready'); } catch {}
