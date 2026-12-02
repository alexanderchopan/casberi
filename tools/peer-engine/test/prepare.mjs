// prepare, live: registers the payee with Peer and returns the two unsigned
// transactions. Nothing is signed or sent.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const realFetch = globalThis.fetch; const hosts = new Set();
globalThis.webkit = { messageHandlers: { engineLog: { postMessage() {} }, engineNet: { async postMessage({ url, method, headers, body }) {
  hosts.add(new URL(url).host);
  const r = await realFetch(url, { method, headers, body: body ?? undefined });
  return { status: r.status, headers: Object.fromEntries(r.headers), body64: Buffer.from(await r.arrayBuffer()).toString('base64') };
} } } };
vm.runInThisContext(readFileSync(new URL('../../../Casberi/Casberi/Resources/peer-engine.js', import.meta.url), 'utf8'));
const [app = 'venmo', handle = '@venmo'] = process.argv.slice(2);
const r = JSON.parse(await globalThis.casberiEngine.call('prepare', JSON.stringify({ rpcUrl: 'https://mainnet.base.org', amount: '1000000', app, handle })));
if (r.ok) for (const [i, t] of r.value.txs.entries()) console.log(r.value.steps[i], t.to, i === 0 ? t.data : t.data.slice(0, 10), `${(t.data.length - 2) / 2} bytes`, 'value', t.value);
else console.log('error', JSON.stringify(r.error));
console.log('hosts', [...hosts].join(', '));
