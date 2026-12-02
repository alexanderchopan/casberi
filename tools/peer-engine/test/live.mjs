// Runs the BUILT bundle (Resources/peer-engine.js) in Node with the app's two
// doors stubbed: engineNet answers with a real fetch, so this reaches Peer's
// API, its indexer and a Base RPC, live. Nothing is signed or sent.
//   node test/live.mjs [handle-app venmo] [handle venmo]
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const realFetch = globalThis.fetch;
const hosts = new Set();
globalThis.webkit = { messageHandlers: {
  engineLog: { postMessage: (m) => console.log('page|', m) },
  engineNet: { async postMessage({ url, method, headers, body }) {
    hosts.add(new URL(url).host);
    const r = await realFetch(url, { method, headers, body: body ?? undefined });
    const buf = Buffer.from(await r.arrayBuffer());
    return { status: r.status, headers: Object.fromEntries(r.headers), body64: buf.toString('base64') };
  } },
} };
vm.runInThisContext(readFileSync(new URL('../../../Casberi/Casberi/Resources/peer-engine.js', import.meta.url), 'utf8'));
const rpcUrl = 'https://mainnet.base.org';
const call = async (m, p) => { const r = JSON.parse(await globalThis.casberiEngine.call(m, JSON.stringify(p))); console.log(m.padEnd(9), JSON.stringify(r.ok ? r.value : r.error).slice(0, 400)); return r; };
await call('info', {});
await call('apps', { rpcUrl });
await call('waits', { rpcUrl });
await call('check', { app: 'venmo', handle: '@venmo' });
await call('check', { app: 'venmo', handle: '@zzqxqvbnmnotreal8812' });
await call('check', { app: 'revolut', handle: 'nik' });
await call('estimate', { rpcUrl, amount: '20000000', app: 'venmo' });
console.log('hosts', [...hosts].join(', '));
await call('orders', { rpcUrl, owner: '0x0000000000000000000000000000000000000001' });
