// The Tacit chain's leader takes no more than the fee on the page
// (src/fee-held.js). Tacit's client asks it again for every merge and proof;
// a leader that answers each one higher took a deposit, or a send's change.
// Tacit's client is stood in for: it asks `/fee` where the real one does, and
// what it is let do is counted. No network, no keys, nothing proved.
//   node test/fee-held.mjs
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const dir = mkdtempSync(join(tmpdir(), 'fee-held-'));
const bad = (why) => { console.error('fee-held: ' + why); process.exit(1); };
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));

await build({
  entryPoints: [join(here, 'src/engine.js')], bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, 'engine.mjs'), logLevel: 'error',
  define: { 'import.meta.url': '"https://engine.invalid/e.js"' }, loader: { '.json': 'json' },
  plugins: [{ name: 'root', setup(b) {
    b.onResolve({ filter: /(tacit-chain-client|confidential-pool-ux)\.js$/ }, (a) => (/src\/engine\.js$/.test(a.importer) ? { path: join(here, 'src', a.path), namespace: 'fake' } : undefined));
    b.onLoad({ filter: /.*/, namespace: 'fake' }, (a) => ({ contents: `export * from ${JSON.stringify(a.path)};\n${/client/.test(a.path) ? 'export const makeChainClient = (o) => globalThis.fakeChain(o);' : 'export const makeConfidentialPoolUx = () => globalThis.fakePool;'}`, loader: 'js', resolveDir: dirname(a.path) }));
    b.onResolve({ filter: /^tide:/ }, (a) => ({ path: join(here, 'vendor/dapp/starfish/wallet', a.path.slice(5)) }));
    b.onResolve({ filter: /^\/private-route\.js/ }, () => ({ path: join(here, 'src/move-route.js') }));
    b.onResolve({ filter: /^\/vendor\/tacit-deps\.min\.js$/ }, () => ({ path: join(here, 'vendor/dapp/vendor/tacit-deps.min.js') }));
    b.onResolve({ filter: /^\/(starfish\/wallet\/)?[a-z0-9-]+\.js\?cb=/ }, (a) => ({ path: join(here, 'vendor/dapp', a.path.slice(1).split('?')[0]) }));
  } }],
});

const leader = 'https://leader.invalid';
let asks = [], did = [];
globalThis.webkit = { messageHandlers: { engineLog: { postMessage() {} }, engineStore: { postMessage: async () => undefined },
  // The fees the leader names, one a time; the last stands.
  engineNet: { postMessage: async ({ url }) => {
    if (url !== leader + '/fee') throw new Error('nobody');
    const fee = asks.length > 1 ? asks.shift() : asks[0];
    return fee == null ? { status: 503, body64: '' } : { status: 200, body64: btoa(JSON.stringify({ fee: String(fee), address: 'tc1x' })) };
  } } } };
// The real client's shape: a read that fails is taken for no fee at all.
globalThis.fakeChain = ({ cfg, fetchImpl }) => {
  const feeNow = async () => { const r = await fetchImpl(cfg.leader + '/fee', {}).catch(() => null); return r?.ok ? BigInt((await r.json()).fee) : 0n; };
  const prove = async (what, o) => { const fee = await feeNow(); o.onProgress('loading'); did.push(`${what} ${fee}`); return { fee, spent: {} }; };
  return {
    fee: async () => { const r = await fetchImpl(cfg.leader + '/fee', {}); if (!r.ok) throw new Error('the leader did not answer'); return {}; },
    combine: async (_kind, _units, o) => { for (let step = 1; step <= 2; step++) { const fee = await feeNow(); o.onCombine({ step, steps: 2 }); o.onProgress('loading'); did.push(`merge ${fee}`); } return 2; },
    prepareWithdraw: (_to, _amount, o) => prove('out', o),
    preparePay: (_to, _amount, o) => prove('pay', o),
    shield: async (amount, o) => { const { fee } = await prove('shield', o); return { fee, sweepFee: 1n, deposit: { shares: 1n, amount, cx: '0x1', cy: '0x1', body: '0x1' }, inbox: async () => '0x' + '33'.repeat(20), permitValue: () => 1n }; },
    send: (_p, o) => { did.push('handed'); o.onStatus({ status: 'queued', id: 'x' }); return Promise.resolve(); },
  };
};
globalThis.fakePool = { nextWrapIndex: async () => 0, buildWrap: () => ({ commit: '0x' + '44'.repeat(32) }) };
await import(pathToFileURL(join(dir, 'engine.mjs')).href);
const call = async (method, params) => JSON.parse(await globalThis.casberiEngine.call(method, JSON.stringify(params)));
if (!(await call('open', { key: '0x' + '11'.repeat(32), networks: [] })).ok) bad('the engine does not open');

const at = { rpcUrl: 'https://node.invalid', blocks: '0x' + '55'.repeat(20), leader, units: '0x5f5e100', to: '0x' + '22'.repeat(20) };
const shown = 1_000_000n, hex = (n) => '0x' + n.toString(16);
const run = async (method, fees, fee = hex(shown)) => { asks = [...fees]; did = []; const r = await call(method, { ...at, fee }); return r.ok ? 'ok' : r.error.name; };
const is = (what, got, want, done) => { if (got !== want) bad(`${what}: ${got}, not ${want}`); if (did.join() !== done) bad(`${what}: did ${did.join() || 'nothing'}, not ${done || 'nothing'}`); };
const high = 1_200_001n, near = 1_200_000n;

is('a fee that stands', await run('outProve', [shown]), 'ok', 'merge 1000000,merge 1000000,out 1000000');
is('a fee that moved a little', await run('outProve', [near]), 'ok', 'merge 1200000,merge 1200000,out 1200000');
is('a fee that fell', await run('shieldProve', [1n]), 'ok', 'shield 1');
is('a higher fee, before anything', await run('outProve', [high]), 'FeeRose', '');
is('a higher fee for the first merge', await run('outProve', [shown, high]), 'FeeRose', '');
is('a higher fee for the second merge', await run('outProve', [shown, shown, high]), 'FeeRose', 'merge 1000000');
is('a higher fee for the proof', await run('outProve', [shown, shown, shown, high, shown]), 'FeeRose', 'merge 1000000,merge 1000000');
if ((await call('outHand', {})).ok || did.includes('handed')) bad('a spend whose fee rose is handed over');
is('a higher fee for a deposit', await run('shieldProve', [shown, high]), 'FeeRose', '');
if ((await call('shieldOffer', {})).ok) bad('a deposit whose fee rose is handed over');
is('past two TAC, however much was shown', await run('shieldProve', [200_000_001n], hex(200_000_001n)), 'FeeRose', '');
is('no fee shown', await run('outProve', [shown], null), 'NothingQuoted', '');
is('a leader that does not answer', await run('outProve', [null]), 'Error', '');
is('a hold that is over', await run('outProve', [high], hex(high)), 'ok', 'merge 1200001,merge 1200001,out 1200001');
console.log('fee-held: ok');
