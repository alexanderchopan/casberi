// Starfish's addresses for any wallet (starfish.js, `starfishReceive…`): the
// same keys make the same ones, an address for Tacit's rewards is never one
// given without them, money at an old address is found, dust is not money,
// and nothing outside the two ranges is ever finished.
//   node test/receive.mjs          no network
//   node test/receive.mjs --live   throwaway keys against Ethereum and Tacit's
//                                  relay, reads only: every send is refused
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const live = process.argv.includes('--live');
const dir = mkdtempSync(join(tmpdir(), 'receive-'));
const bad = (why) => { console.error('receive: ' + why); process.exit(1); };
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));
await build({
  entryPoints: [join(here, 'src/starfish.js')], bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, 'sf.mjs'), logLevel: 'error',
  define: { 'import.meta.url': '"https://engine.invalid/sf.js"' }, loader: { '.json': 'json' },
  plugins: [{ name: 'root', setup(b) {
    b.onResolve({ filter: /^\/private-route\.js/ }, () => ({ path: join(here, 'src/move-route.js') }));
    b.onResolve({ filter: /^\/vendor\/tacit-deps\.min\.js$/ }, () => ({ path: join(here, 'vendor/dapp/vendor/tacit-deps.min.js') }));
    b.onResolve({ filter: /^\/(starfish\/wallet\/)?[a-z0-9-]+\.js\?cb=/ }, (a) => ({ path: join(here, 'vendor/dapp', a.path.slice(1).split('?')[0]) }));
  } }],
});

const real = globalThis.fetch;
const store = new Map();
Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => { store.set(k, String(v)); }, removeItem: (k) => { store.delete(k); } } });
let pretend = null;       // a live run's one paid address: nothing it proves leaves
const wasm = readFileSync(join(here, 'vendor/dapp/starfish/wallet/tacit_wallet_v2_bg.wasm'));
const word = (n) => '0x' + BigInt(n).toString(16).padStart(64, '0');
const held = new Map();   // address → wei, for the offline runs
let sends = 0;
globalThis.fetch = async (url, init) => {
  const u = String(url?.url ?? url), body = typeof init?.body === 'string' ? init.body : '';
  if (u.endsWith('.wasm')) return new Response(wasm, { headers: { 'content-type': 'application/wasm' } });
  if (pretend) {
    if (/\/spend$/.test(u)) { pretend.spends++; return Response.json({ id: '0x' + 'ab'.repeat(32), status: 'queued' }); }
    if (u.endsWith('/starfish-move/complete')) { pretend.asked++; return pretend.relay(); }
    if (u.includes('/starfish-move/status/')) return pretend.relay();
    if (body.includes('eth_getBalance') && body.toLowerCase().includes(pretend.address)) return Response.json({ jsonrpc: '2.0', id: 1, result: '0x' + (10n ** 16n).toString(16) });
  }
  if (/\/spend\b|\/forced\b|\/complete\b|sendRawTransaction|eth_sendTransaction/.test(u + body)) { sends++; throw new Error('this test sends nothing'); }
  if (live) return real(url, init);
  if (u.includes('/starfish-move/quote')) return Response.json({ ready: true, tip: '132000000000000', relay: '0x' + '22'.repeat(20) });
  const q = JSON.parse(body), one = (c) => {
    const [p] = c.params ?? [];
    const result = c.method === 'eth_getCode' ? '0x' : c.method === 'eth_getBalance' ? '0x' + (held.get(String(p).toLowerCase()) ?? 0n).toString(16)
      : c.method === 'eth_call' ? (String(p.data).startsWith('0x70a08231') ? word(held.get('0x' + String(p.data).slice(-40).toLowerCase()) ?? 0n) : word({ '0x6cc6a48c': 500n, '0x72245946': 100n, '0x8e9f8087': 100n }[String(p.data).slice(0, 10)] ?? 0n)) : null;
    return { jsonrpc: '2.0', id: c.id, result };
  };
  return Response.json(Array.isArray(q) ? q.map(one) : one(q));
};

const sf = await import(pathToFileURL(join(dir, 'sf.mjs')).href);
const nodes = live ? ['https://ethereum-rpc.publicnode.com', 'https://eth.drpc.org'] : ['https://node.invalid'];
if (live) {
  const root = '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('hex');
  for (const asset of [1, 2, 3, 4]) {
    const s = await sf.starfishReceiveState({ root, nodes, asset });
    const b = await sf.starfishReceiveBox({ nodes, asset, address: s.next.address });
    console.log(asset, 'room', Number(BigInt(s.room)) / 1e8, 'tip', s.tip && Number(BigInt(s.tip)) / 1e18, 'waiting', s.waiting.length, 'ready', b.ready);
    if (s.tip == null || s.waiting.length || b.ready) bad('a fresh address does not read as one');
  }
  if (sends) bad('a read tried to send');
  // A payment pretended, proved for real, and stopped at this file's door.
  const s = await sf.starfishReceiveState({ root, nodes, asset: 1 });
  const go = async (relay) => {
    pretend = { address: s.next.address, spends: 0, asked: 0, relay };
    const made = await sf.starfishReceiveFinish({ root, nodes, asset: 1, n: s.next.n, maxTip: String(BigInt(s.tip) * 2n), maxFee: '900000' });
    if (!made.id || made.reclaim.refund.toLowerCase() !== s.next.address || !/^0x[0-9a-f]+$/.test(made.reclaim.body)) bad('no record comes back before the relay is asked');
    if (pretend.asked) bad('the relay was asked before the record was kept');
    // A look in the background, mid-way: it must not disturb this.
    await sf.starfishReceiveBox({ nodes, asset: 1, address: s.next.address });
    return (await sf.starfishReceiveSend()).sent;
  };
  if (await go(() => Response.json({ state: 'mined', txHash: '0x' + 'cd'.repeat(32) })) !== true) bad('a mined completion is called not sent');
  if (await go(() => Response.json({ error: 'busy' }, { status: 429 })) !== false) bad('a refusal is called sent');
  if (sends) bad('a real send was tried');
  console.log('receive: live ok');
  process.exit(0);
}

const root = '0x' + '11'.repeat(32), state = (asset, rewards) => sf.starfishReceiveState({ root, nodes, asset, rewards });
const seen = new Set();
for (const asset of [1, 2, 3, 4]) for (const rewards of [false, true]) {
  const a = await state(asset, rewards), b = await state(asset, rewards);
  if (a.next.address !== b.next.address) bad('the same keys make another address');
  if (seen.has(a.next.address)) bad('two kinds of address are one');
  seen.add(a.next.address);
}
// Pinned: an address already given out must be found again by later code.
const want = '0x51b06950d7fbfbe62b75ca10efd160635e383781';
const eth = await state(1, false);
if (process.argv.includes('--print')) console.log(eth.next.address);
else if (eth.next.address !== want) bad(`the first ETH address moved: ${eth.next.address}`);
if (BigInt(eth.room) !== 300n) bad('the room is not the cap less what is in and waiting');
// Paid: it waits, and the next one given is another.
held.set(eth.next.address, 10n ** 16n);
const paid = await state(1, true);
if (paid.waiting.length !== 1 || paid.waiting[0].address !== eth.next.address) bad('a paid address is not found');
if ((await state(1, false)).next.address === eth.next.address) bad('a paid address is given again');
held.set(eth.next.address, 10n ** 14n);
if ((await state(1, false)).waiting.length) bad('what a deposit paid back is taken for a payment');
for (const n of [0, 0x4d560000, 0x43520000 + 256]) {
  const r = await sf.starfishReceiveFinish({ root, nodes, asset: 1, n, maxTip: '1', maxFee: '1' }).then(() => null, (e) => e);
  if (r?.name !== 'BadAsset') bad(`number ${n.toString(16)} is finished`);
}
held.set(eth.next.address, 10n ** 16n);
const more = await sf.starfishReceiveFinish({ root, nodes, asset: 1, n: eth.next.n, maxTip: '1', maxFee: '1' }).then(() => null, (e) => e);
if (more?.name !== 'RelayMore') bad('a relay asking more than was shown is paid');
if (sends) bad('something was sent');
console.log('receive: ok');
