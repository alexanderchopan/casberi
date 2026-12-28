// Money the engine must not lose sight of, with Tacit's wallets stood in for
// (no network, no keys, nothing proved):
//  · a Starfish send answers with its number and proof as soon as the leader
//    has it. It used to answer after the wait for a block, so a page that
//    stopped in those minutes lost both, and the app said nothing was sent.
//  · farm shares in no farm are read, with the farm they are of. Only bonded
//    ones were, so a deposit whose bond stopped was in no list at all.
//   node test/not-lost.mjs
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const dir = mkdtempSync(join(tmpdir(), 'not-lost-'));
const bad = (why) => { console.error('not-lost: ' + why); process.exit(1); };
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));

// The real module, with a few of its exports stood in for.
const standIn = { 'starfish-v2-wallet.js': 'export const v2WalletFactory = () => globalThis.fakeStarfish; export const configureV2Wallet = () => {};',
  'starfish-v2.js': 'export const readV2Fee = async () => ({ assets: [] });',
  'confidential-pool-ux.js': 'export const makeConfidentialPoolUx = () => globalThis.fakePool;' };
const bundle = (entry) => build({
  entryPoints: [join(here, 'src', entry)], bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, entry.replace('.js', '.mjs')), logLevel: 'error',
  define: { 'import.meta.url': '"https://engine.invalid/e.js"' }, loader: { '.json': 'json' },
  plugins: [{ name: 'root', setup(b) {
    b.onResolve({ filter: /(starfish-v2-wallet|starfish-v2|confidential-pool-ux)\.js$/ }, (a) => (/src\/(starfish|engine)\.js$/.test(a.importer) && a.path.startsWith('../vendor/') ? { path: join(here, 'src', a.path), namespace: 'fake' } : undefined));
    b.onLoad({ filter: /.*/, namespace: 'fake' }, (a) => ({ contents: `export * from ${JSON.stringify(a.path)};\n${standIn[a.path.split('/').pop()]}`, loader: 'js', resolveDir: dirname(a.path) }));
    b.onResolve({ filter: /^tide:/ }, (a) => ({ path: join(here, 'vendor/dapp/starfish/wallet', a.path.slice(5)) }));
    b.onResolve({ filter: /^\/private-route\.js/ }, () => ({ path: join(here, 'src/move-route.js') }));
    b.onResolve({ filter: /^\/vendor\/tacit-deps\.min\.js$/ }, () => ({ path: join(here, 'vendor/dapp/vendor/tacit-deps.min.js') }));
    b.onResolve({ filter: /^\/(starfish\/wallet\/)?[a-z0-9-]+\.js\?cb=/ }, (a) => ({ path: join(here, 'vendor/dapp', a.path.slice(1).split('?')[0]) }));
  } }],
}).then(() => import(pathToFileURL(join(dir, entry.replace('.js', '.mjs'))).href));

globalThis.fetch = async () => { throw new Error('this test asks nobody'); };

// ── A send, its block never coming ──────────────────────────────────────────
const root = '0x' + '11'.repeat(32), to = '0x' + '22'.repeat(20);
let land = null, posts = 0;
const spend = (kind) => async (...args) => {
  const o = args.at(-1), exit = kind === 'send';
  if (!await o.confirm({ kind, exit, recipient: to, amount: '5', fee: '1', notes: 2 })) throw new Error('declined');
  posts++;
  o.onStage?.('proof', {});
  o.onStage?.('accepted', { id: '0xaa', payload: '0xabcd' });
  await new Promise((r) => { land = r; });
  return { id: '0xaa', payload: '0xabcd', pending: { id: '0xbb' } };
};
globalThis.fakeStarfish = { forRoot: () => ({ notes: async () => [], send: spend('send'), combine: spend('combine') }) };
const soon = (p) => Promise.race([p, new Promise((r) => setTimeout(() => r('late'), 500))]);
const sf = await bundle('starfish.js');
for (const start of [() => sf.starfishExitStart({ root, nodes: ['https://node.invalid'], asset: 1, units: 5, to }),
  () => sf.starfishCombineStart({ root, nodes: ['https://node.invalid'], asset: 1 })]) {
  land = null;
  await start();
  const posted = await soon(sf.starfishExitGo());
  if (posted === 'late') bad('a send the leader has is not answered until its block');
  if (posted.id !== '0xaa' || posted.payload !== '0xabcd' || posted.silent) bad('the answer is without its number or its proof');
  const seen = sf.starfishExitSeen();
  if (await soon(seen) !== 'late') bad('the wait for its block is not waited');
  land();
  if ((await seen).id !== '0xbb') bad('a number the leader changed is not said');
}
if (posts !== 2) bad('a combining was not tried');
if ((await sf.starfishExitSeen()).id !== '') bad('a wait that is over is said again');

// ── Farm shares, bonded and not ─────────────────────────────────────────────
const farms = [{ lpAsset: '0xAA', pair: 'TAC/cETH' }, { lpAsset: '0xBB', pair: 'cETH/cUSD' }];
const notes = [{ asset: '0xaa', value: '7', nullifier: '0x1' }, { asset: '0xbb', value: '5', nullifier: '0x2' }, { asset: '0xbb', value: '4', nullifier: '0x3' }, { asset: '0xcc', value: '9', nullifier: '0x4' }];
let order = [];
globalThis.fakePool = {
  cfg: { farm: { pools: farms } },
  farmPositions: async () => { order.push('bonded'); return [{ pair: 'TAC/cETH', lpAsset: '0xAA', shares: 10n, pendingUnits: 3n }]; },
  balance: async () => { order.push('notes'); return { notes }; },
};
globalThis.webkit = { messageHandlers: { engineLog: { postMessage() {} }, engineNet: { postMessage: async () => { throw new Error('nobody'); } }, engineStore: { postMessage: async () => undefined } } };
await bundle('engine.js');
const call = async (method, params) => { const r = JSON.parse(await globalThis.casberiEngine.call(method, JSON.stringify(params))); if (!r.ok) bad(`${method}: ${JSON.stringify(r)}`); return r.value; };
await call('open', { key: '0x' + '11'.repeat(32), networks: [] });
const { positions } = await call('farmed', {});
if (order.join() !== 'bonded,notes') bad('loose shares are read before the bonded ones, so one just bonded counts twice');
const [a, b] = positions;
if (positions.length !== 2) bad(`${positions.length} farms are read, not the bonded one and the loose one`);
if (BigInt(a.shares) !== 17n || a.loose || BigInt(a.pending) !== 3n) bad('loose shares are not added to the farm you are in');
if (b.lpAsset !== '0xbb' || b.pair !== 'cETH/cUSD' || BigInt(b.shares) !== 9n || b.loose !== true) bad('a share in no farm is not read');
console.log('not-lost: ok');
