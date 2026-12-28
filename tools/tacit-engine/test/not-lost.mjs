// Money the engine must not lose sight of, with Tacit's wallets stood in for
// (no network, no keys, nothing proved):
//  · a Starfish send answers with its number and proof as soon as the leader
//    has it. It used to answer after the wait for a block, so a page that
//    stopped in those minutes lost both, and the app said nothing was sent.
//  · farm shares in no farm are read, with the farm they are of. Only bonded
//    ones were, so a deposit whose bond stopped was in no list at all.
//  · a farm with a controller of its own (SPX's) is read as the others are.
//  · the shares a release just let go are waited for: an older loose share
//    came out alone and was said to be all of it.
//  · a claim link Starfish could not be asked about is not an empty one.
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

// ── What a claim link holds, when Starfish cannot say ───────────────────────
{
  const outside = globalThis.fetch;
  let listed = true, coming = [];
  globalThis.fetch = async (url) => (listed && /\/pending-notes$/.test(String(url)) ? new Response('{}') : new Response('', { status: 503 }));
  // As Tacit's wallet: a list it could not read is an empty one.
  globalThis.fakeStarfish.forRoot = () => ({ address: async () => 'x', balances: async () => ({}), sendable: async () => ({ gross: '0', send: '0' }),
    pendingIncoming: async () => { const r = await globalThis.__tacitV2.routeFetch('https://node.invalid/pending-notes'); return r.ok ? coming : []; } });
  const state = () => sf.starfishGiftState({ root, nodes: ['https://node.invalid'], index: 0, asset: 1 }).then((x) => `${x.have} ${x.coming}`, () => 'unread');
  if (await state() !== '0x0 0x0') bad('an empty link is not read as empty');
  coming = [{ asset: 1, value: '9' }, { asset: 2, value: '4' }];
  if (await state() !== '0x0 0x9') bad('money on its way to a link is not read');
  listed = false;
  if (await state() !== 'unread') bad('a link Starfish could not be asked about reads as empty, so its number is let go');
  globalThis.fetch = outside;
}

// ── Farm shares, bonded and not ─────────────────────────────────────────────
const farms = [{ lpAsset: '0xAA', pair: 'TAC/cETH' }, { lpAsset: '0xBB', pair: 'cETH/cUSD' }];
const notes = [{ asset: '0xaa', value: '7', nullifier: '0x1' }, { asset: '0xbb', value: '5', nullifier: '0x2' }, { asset: '0xbb', value: '4', nullifier: '0x3' }, { asset: '0xcc', value: '9', nullifier: '0x4' }, { asset: '0xdd', value: '6', nullifier: '0x5' }];
let order = [];
globalThis.fakePool = {
  cfg: { farm: { pools: farms, standalone: [{ lpAsset: '0xDD', pair: 'SPX/TAC' }] } },
  farmPositions: async () => { order.push('bonded'); return [{ pair: 'TAC/cETH', lpAsset: '0xAA', shares: 10n, pendingUnits: 3n }]; },
  balance: async () => { order.push('notes'); return { notes }; },
};
globalThis.webkit = { messageHandlers: { engineLog: { postMessage() {} }, engineNet: { postMessage: async () => { throw new Error('nobody'); } }, engineStore: { postMessage: async () => undefined } } };
await bundle('engine.js');
const call = async (method, params) => { const r = JSON.parse(await globalThis.casberiEngine.call(method, JSON.stringify(params))); if (!r.ok) bad(`${method}: ${JSON.stringify(r)}`); return r.value; };
await call('open', { key: '0x' + '11'.repeat(32), networks: [] });
const { positions } = await call('farmed', {});
if (order.join() !== 'bonded,notes') bad('loose shares are read before the bonded ones, so one just bonded counts twice');
const [a, b, c] = positions;
if (positions.length !== 3) bad(`${positions.length} farms are read, not the bonded one and the two loose ones`);
if (c.lpAsset !== '0xdd' || c.pair !== 'SPX/TAC' || BigInt(c.shares) !== 6n || c.loose !== true) bad('a loose share of an SPX farm is not read');
if (BigInt(a.shares) !== 17n || a.loose || BigInt(a.pending) !== 3n) bad('loose shares are not added to the farm you are in');
if (b.lpAsset !== '0xbb' || b.pair !== 'cETH/cUSD' || BigInt(b.shares) !== 9n || b.loose !== true) bad('a share in no farm is not read');

// ── Taking a farm's shares out, the scan behind the release ─────────────────
const wait = globalThis.setTimeout;
globalThis.setTimeout = (f, ms, ...rest) => wait(f, ms === 5000 ? 0 : ms, ...rest);
let seenAt = 0, scans = 0, asked = 10n, taken = [], breaks = null;
const older = { asset: '0xbb', value: '5', nullifier: '0x21' }, freed = { asset: '0xbb', value: '40', nullifier: '0x22' };
Object.assign(globalThis.fakePool, {
  farmProgram: () => ({ aprInputs: async () => ({ pools: [{ lpAsset: '0xBB', amm: { assetA: '0x02', assetB: '0x01' } }] }) }),
  balance: async () => ({ notes: [older, ...(++scans > seenAt ? [freed] : [])].filter((n) => !taken.some((x) => x.nullifier === n.nullifier)) }),
  poolTickerOf: (id) => (id === '0x01' ? 'cETH' : 'cUSD'),
  gasAwareMinFee: async (ticker, kind) => (ticker === 'cETH' && kind === 'lpremove' ? asked : bad('the fee is read for another coin or step')),
  lpRemove: async ({ shareNote, fee }) => { if (breaks === shareNote.nullifier) throw new Error('stopped'); taken.push({ ...shareNote, fee }); return { assetA: '0x01', netA: 1n, assetB: '0x02', dB: 1n }; },
});
const out = async (params) => JSON.parse(await globalThis.casberiEngine.call('farmTakeOut', JSON.stringify({ lpAsset: '0xbb', ...params })));
const fresh = (at) => { seenAt = at; scans = 0; };
fresh(2);
let took = await out({ shares: '0x28', fee: '0xa' });
if (!took.ok || !took.value.found || taken.map((x) => x.value).join() !== '40,5') bad(`the released shares are not waited for: took ${taken.map((x) => x.value).join() || 'none'}`);
if (taken.some((x) => x.fee !== 10n)) bad('the relay is not paid the fee that was checked');
older.nullifier = '0x31'; freed.nullifier = '0x32'; taken = []; fresh(99);
took = await out({ shares: '0x28' });
if (!took.ok || took.value.found || taken.length) bad('an older share alone is said to be all that was released');
fresh(0); breaks = '0x32';
took = await out({ shares: '0x28' });
if (took.ok || taken.length) bad('the released shares stayed, and it is said to be done or an older one goes alone');
breaks = '0x31';
took = await out({ shares: '0x28' });
if (!took.ok || !took.value.found || taken.map((x) => x.value).join() !== '40') bad('an older share that will not go holds up the released ones');
older.nullifier = '0x41'; freed.nullifier = '0x42'; taken = []; breaks = null; asked = 13n;
took = await out({ shares: '0x28', fee: '0xa' });
if (took.ok || took.error.name !== 'FeeRose' || taken.length) bad('the relay takes more than the fee shown');
asked = 12n;
took = await out({ shares: '0x28', fee: '0xa' });
if (!took.ok || taken.length !== 2) bad('a fee that moved a little stops the take-out');
globalThis.setTimeout = wait;
console.log('not-lost: ok');
