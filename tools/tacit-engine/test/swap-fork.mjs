// A swap inside Starfish walked on a private copy of Ethereum: throwaway keys,
// pretend money, the real router, Uniswap pools and boxes judging each call.
// All six pairs, from the quote to the bought token taken in by Starfish's
// contract; one brought in by the relay from deposits proved ahead, with no
// second hold; a price that moved, so the token comes back; and a phone that
// kept nothing finding its swap from the sealed copy alone. A copy of Ethereum has
// no private balance to spend, so the exit alone is stood in for: its proof is
// skipped and its money put where it would land. Tacit's servers are only read.
//   MONEY_FORKS_DIR=<dir> scripts/money-forks.sh up
//   node test/swap-fork.mjs [http://127.0.0.1:8545]
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const node = process.argv[2] || 'http://127.0.0.1:8555';
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(node)) { console.error('swap-fork: only a copy on this machine'); process.exit(1); }
const dir = mkdtempSync(join(tmpdir(), 'swap-fork-'));
const bad = (why) => { console.error('swap-fork: ' + why); process.exit(1); };
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));
await build({
  stdin: { contents: "export * from './src/starfish.js'; export { __test } from './vendor/dapp/starfish/wallet/starfish-v2-wallet.js';", resolveDir: here }, bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, 'sf.mjs'), logLevel: 'error',
  define: { 'import.meta.url': '"https://engine.invalid/sf.js"' }, loader: { '.json': 'json' },
  plugins: [{ name: 'root', setup(b) {
    b.onResolve({ filter: /^\/private-route\.js/ }, () => ({ path: join(here, 'src/move-route.js') }));
    b.onResolve({ filter: /^\/vendor\/tacit-deps\.min\.js$/ }, () => ({ path: join(here, 'vendor/dapp/vendor/tacit-deps.min.js') }));
    b.onResolve({ filter: /^\/(starfish\/wallet\/)?[a-z0-9-]+\.js\?cb=/ }, (a) => ({ path: join(here, 'vendor/dapp', a.path.slice(1).split('?')[0]) }));
  } }],
});

const real = globalThis.fetch;
const rpc = async (method, params = []) => {
  const r = await (await real(node, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) })).json();
  if (r.error) throw new Error(`${method}: ${r.error.message}`);
  return r.result;
};
const hex = (n) => '0x' + BigInt(n).toString(16);
const store = new Map();
Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => { store.set(k, String(v)); }, removeItem: (k) => { store.delete(k); } } });

const BOXES = '0x0000000000004a589ba6e2eda4b4f4909bba600c';
const wasm = readFileSync(join(here, 'vendor/dapp/starfish/wallet/tacit_wallet_v2_bg.wasm'));
let relay = null, landed = null, sent = 0;
let job = null, handed = 0, refuse = false, lost = false, ahead = [];
const send = async (from, to, data, value = 0n) => {
  await rpc('anvil_impersonateAccount', [from]);
  await rpc('anvil_setBalance', [from, hex(10n ** 19n)]);
  const hash = await rpc('eth_sendTransaction', [{ from, to, data, value: hex(value), gas: hex(12_000_000) }]);
  for (let i = 0; i < 100; i++) {
    const r = await rpc('eth_getTransactionReceipt', [hash]);
    if (r) return r;
    await new Promise((ok) => setTimeout(ok, 100));
  }
  throw new Error('nothing was mined');
};
// The copy stands up to an hour behind Ethereum, and Starfish may have landed a
// block since: Tacit's height is cut to the last one the copy holds, or the
// wallet rightly refuses a block its Ethereum has no record of.
const CORE = '0x000000000000001a8f86d612db457d7c0252a282';
const PUBLISHED = '0x48e8ae899223da1e5ce9475cb52ee864ebe68cc2f92e86ed0c97fe7af17be6e4';
const heightHere = async () => {
  const top = Number(await rpc('eth_blockNumber'));
  const logs = await rpc('eth_getLogs', [{ address: CORE, topics: [PUBLISHED], fromBlock: hex(top - 9000), toBlock: hex(top) }]);
  return logs.length ? Math.max(...logs.map((l) => Number(l.topics[1]))) : null;
};
globalThis.fetch = async (url, init) => {
  const u = String(url?.url ?? url), body = typeof init?.body === 'string' ? init.body : '';
  if (u.endsWith('.wasm')) return new Response(wasm, { headers: { 'content-type': 'application/wasm' } });
  if (u.startsWith(node)) return real(url, init);
  if (/\/spend$/.test(u)) { sent++; return Response.json({ id: '0x' + sent.toString(16).padStart(64, '0'), status: 'queued' }); }
  if (u.endsWith('/starfish-move/complete')) {
    landed = await send(relay, BOXES, JSON.parse(body).data);
    return Response.json({ state: landed.status === '0x1' ? 'mined' : 'reverted', txHash: landed.transactionHash });
  }
  if (u.endsWith('/starfish-move/swap') && init?.method === 'POST') {
    if (refuse) return Response.json({ error: 'the bounty does not cover the gas' }, { status: 402 });
    job = JSON.parse(body); handed++;
    return Response.json({ state: 'waiting' });
  }
  if (/\/starfish-move\/swap\/0x/.test(u)) return lost ? Response.json({}, { status: 404 }) : Response.json({ state: 'waiting' });
  // What the relay is handed ahead, kept here and sent by the test in its place.
  if (u.endsWith('/starfish-move/swap-arrive') && init?.method === 'POST') { ahead.push(JSON.parse(body)); return Response.json({ state: 'waiting' }); }
  if ((init?.method ?? 'GET') !== 'GET') throw new Error('this test posts nothing to ' + new URL(u).host);
  // A read Tacit's server drops is asked again: its hiccup is not this test's answer.
  let r = await real(url, init).catch(() => null);
  for (let i = 0; i < 4 && (!r || r.status >= 500); i++) { await new Promise((ok) => setTimeout(ok, 3000)); r = await real(url, init).catch(() => null); }
  if (!r) throw new Error(`${new URL(u).host} did not answer`);
  if (/\/v2-beta\/state(\?|$)/.test(u) && r.ok) {
    const j = await r.json(), here = await heightHere();
    if (here != null && Number(j.height) > here) j.height = here;
    return Response.json(j);
  }
  if (u.includes('/starfish-move/quote')) { const j = await r.clone().json(); if (j.relay) relay = j.relay.toLowerCase(); }
  // Whether Tacit's relay brings swaps in today is its own switch: here it does.
  if (/\/starfish-move\/swap-quote-\d-\d$/.test(u) && r.ok) return Response.json({ ...(await r.json()), arrive: true });
  return r;
};

const sf = await import(pathToFileURL(join(dir, 'sf.mjs')).href), T = sf.__test;
const nodes = [node], newRoot = () => '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('hex');
const root = newRoot();
const COINS = {
  1: { name: 'ETH', units: 50_000_000n },
  3: { name: 'DAI', units: 100_000_000_000n, token: '0x6b175474e89094c44da98b954eedeac495271d0f' },
  4: { name: 'wstETH', units: 50_000_000n, token: '0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0' },
};
const ROUTER = '0x000000000001d6c63b3b5a3013ab50215c407afb', KEEPER = '0x' + '77'.repeat(20);
// The exit's stand-in: what the wallet would hand Starfish's leader, held here.
let exit = null;
T.setScanner(async (w) => { w.balance = () => (1n << 60n); });
T.setSpender(async (w, asset, value, escrow, options) => {
  await options.beforePost();
  exit = { asset, escrow: String(escrow).toLowerCase() };
  return { id: '0x' + 'e1'.repeat(32) };
});
const fund = async (asset, at, wei) => (COINS[asset].token ? rpc('anvil_dealERC20', [at, COINS[asset].token, hex(wei)]) : rpc('anvil_setBalance', [at, hex(wei)]));
const num = (h) => Number(BigInt(h)) / 1e18;
const revived = (i) => ({ ...i, amount: BigInt(i.amount), bounty: BigInt(i.bounty), deadline: BigInt(i.deadline), nonce: BigInt(i.nonce), calls: i.calls.map((c) => ({ ...c, value: BigInt(c.value), amount: BigInt(c.amount) })) });
const run = () => send(KEEPER, ROUTER, T.intentCall('execute', revived(job.intent)));
const publish = () => send(KEEPER, ROUTER, T.intentCall('announce', T.sealCarrier(job.seal)));
const ask = async (from, to, next) => {
  const units = hex(COINS[from].units), q = await sf.starfishSwapQuote({ nodes, from, to, units });
  if (q.small || q.thin || BigInt(q.floor) <= 0n) bad(`${COINS[from].name} to ${COINS[to].name}: no usable quote`);
  return { q, args: { root, nodes, from, to, units, least: hex(BigInt(q.gets) * 99n / 100n), maxFee: hex(COINS[from].units / 10n), maxBounty: hex(BigInt(q.bounty) * 3n / 2n), next } };
};
const finish = async (asset, n, address, what) => {
  const s = await sf.starfishReceiveState({ root, nodes, asset, also: [n] });
  if (!s.waiting.some((b) => b.n === n && b.address === address && !b.rewards)) bad(`${what}: it is not offered to finish`);
  await sf.starfishReceiveFinish({ root, nodes, asset, n, maxTip: String(BigInt(s.tip) * 3n / 2n), maxFee: String(COINS[asset].units / 10n) });
  const { sent: ok } = await sf.starfishReceiveSend();
  if (!ok || landed?.status !== '0x1') bad(`${what}: Ethereum refused finishing it`);
};
const stage = async (t, want, what) => { const s = await sf.starfishSwapState({ nodes, record: t.record }); if (s.stage !== want) bad(`${what}: ${s.stage}, not ${want}`); return s; };

// What stops it before anything leaves.
{
  const { args } = await ask(1, 3), name = async (p) => p.then(() => 'nothing', (e) => e.name);
  if (await name(sf.starfishSwapStart({ ...args, least: hex(10n ** 30n) })) !== 'PriceMoved') bad('a price that moved is taken');
  if (await name(sf.starfishSwapStart({ ...args, maxBounty: '0x1' })) !== 'RelayMore') bad('a dearer relay is taken');
  if (await name(sf.starfishSwapQuote({ nodes, from: 1, to: 2, units: args.units })) !== 'BadAsset') bad('TAC is swapped');
  if (!(await sf.starfishSwapQuote({ nodes, from: 1, to: 3, units: hex(1000n) })).small) bad('an amount too small is quoted');
  await sf.starfishSwapStart(args);
  refuse = true;
  if (await name(sf.starfishSwapGo()) !== 'RelayMore') bad('a relay that refused is taken as a yes');
  refuse = false;
  if (exit || handed) bad('a swap stopped early still left');
  console.log('a moved price, a dearer relay, a refusal: nothing leaves');
}

let next, used = new Set();
for (const [from, to] of [[1, 3], [3, 1], [4, 1], [1, 4], [3, 4], [4, 3]]) {
  const what = `${COINS[from].name} to ${COINS[to].name}`;
  exit = null; handed = 0;
  const { q, args } = await ask(from, to, next);
  const t = await sf.starfishSwapStart(args);
  if (exit || handed) bad(`${what}: something left before the terms were kept`);
  if (used.has(t.n)) bad(`${what}: an address is used twice`);
  used.add(t.n); next = t.n + 1;
  const posted = await sf.starfishSwapGo();
  if (!posted.id || posted.silent || handed !== 1 || exit?.escrow !== t.escrow || !job.seal) bad(`${what}: it was not handed over whole`);
  // Everything after this is from what Casberi kept.
  store.clear();
  await stage(t, 'waiting', what);
  if (from === 1) { lost = true; await stage(t, 'waiting', what); lost = false; if (handed !== 2 || !job.seal) bad(`${what}: a relay that lost it is not handed it again`); }
  await fund(from, t.escrow, BigInt(t.amount) + 4n * 10n ** 10n);
  await stage(t, 'ready', what);
  if ((await run()).status !== '0x1') bad(`${what}: the router refused it`);
  const s = await stage(t, 'arrived', what);
  if (BigInt(s.got) < BigInt(q.floor)) bad(`${what}: less than the floor arrived`);
  await finish(to, t.n, t.toBox, what);
  await stage(t, 'done', what);
  console.log(`${what}: ${Number(COINS[from].units) / 1e8} gave ${num(s.got).toFixed(4)} (shown ${num(q.gets).toFixed(4)}), taken in by Starfish`);
}

// Brought in by the relay: right after the swap is handed over, while the
// keys are open, deposits of its own address are proved ahead and handed to
// the relay, which sends one that fits once the trade has run. Nobody holds
// twice, and each is good for the swap's own address alone.
{
  const what = 'DAI to ETH, brought in';
  exit = null; handed = 0; ahead = [];
  const { q, args } = await ask(3, 1, next);
  if (!q.brings) bad(`${what}: the quote does not say the relay brings it in`);
  const t = await sf.starfishSwapStart(args); await sf.starfishSwapGo();
  if ((await sf.starfishSwapAhead({ root, nodes, record: t.record, maxTip: '0x1', maxTipBack: '0x1' })).to !== 0 || ahead.length) bad(`${what}: a dearer relay is handed deposits`);
  const made = await sf.starfishSwapAhead({ root, nodes, record: t.record, maxTip: hex(BigInt(q.tip) * 3n / 2n), maxTipBack: hex(BigInt(q.tipBack) * 3n / 2n) });
  if (made.to < 2 || made.back !== 1 || ahead.length !== made.to + made.back) bad(`${what}: ${made.to} and ${made.back} were handed over, not the quote, its least and the way back`);
  if (ahead.some((d) => d.escrow !== t.escrow || !/^0x[0-9a-f]+$/.test(d.data) || !d.payload)) bad(`${what}: a deposit was handed over for another swap`);
  if (sent !== 0 && exit?.escrow !== t.escrow) bad(`${what}: something else left`);
  // Everything after this is the relay's, with nothing of the phone's.
  store.clear();
  // Before the trade there is nothing at the address: none of them can land.
  if ((await send(relay, BOXES, ahead[0].data).then((r) => r.status, () => '0x0')) === '0x1') bad(`${what}: a deposit landed before the swap paid its address`);
  await fund(3, t.escrow, BigInt(t.amount) + 4n * 10n ** 10n);
  if ((await run()).status !== '0x1') bad(`${what}: the router refused it`);
  const s = await stage(t, 'arrived', what);
  let landedOne = false;
  for (const d of ahead) { if ((await send(relay, BOXES, d.data).then((r) => r.status, () => '0x0')) === '0x1') { landedOne = true; break; } }
  if (!landedOne) bad(`${what}: none of the deposits proved ahead fits what arrived`);
  const end = await stage(t, 'done', what);
  if (end.came !== 'to') bad(`${what}: it is not read as brought in (${end.came})`);
  console.log(`${what}: ${made.to + made.back} deposits proved ahead, one taken in by Starfish with no second hold (${num(s.got).toFixed(4)} arrived)`);
  next = t.n + 1;
}

// A phone that kept nothing, and another's keys.
{
  const { args } = await ask(1, 3, next);
  const t = await sf.starfishSwapStart(args); await sf.starfishSwapGo(); await publish();
  store.clear();
  await fund(1, t.escrow, BigInt(t.amount));
  const r = await sf.starfishSwapRecover({ root, nodes }), mine = r.swaps.find((x) => x.escrow === t.escrow);
  if (r.swaps.length !== 1 || !mine || mine.n !== t.n || mine.from !== 1 || mine.to !== 3) bad('a lost phone does not find its swap');
  if ((await sf.starfishSwapRecover({ root: newRoot(), nodes })).swaps.length) bad("another account's swap is found");
  await stage(mine, 'ready', 'found again');
  if ((await run()).status !== '0x1') bad('the found swap does not run');
  store.clear();
  const b = (await sf.starfishSwapRecover({ root, nodes })).boxes.find((x) => x.n === t.n);
  if (!b || b.asset !== 3 || b.address !== t.toBox) bad('a lost phone does not find what a swap bought');
  await finish(3, b.n, b.address, 'found again');
  console.log('a phone with no record finds its swap, and what it bought');
  next = t.n + 1;
}

// Past its floor until time ran out: the router refuses the run, and what
// left comes back with the kept terms alone, sent by anyone.
{
  const { args } = await ask(4, 1, next);
  const t = await sf.starfishSwapStart(args); await sf.starfishSwapGo();
  await fund(4, t.escrow, BigInt(t.amount));
  const c = sf.starfishSwapBack({ record: t.record });
  const early = await send('0x' + '88'.repeat(20), c.to, c.data).then((r) => r.status, () => '0x0');
  if (early === '0x1') bad('anyone can send a swap back before its time ran out');
  await rpc('evm_increaseTime', [hex(3 * 3600)]); await rpc('evm_mine', []);
  const now = Date.now; Date.now = () => now() + 3 * 3600e3;
  if ((await run().then((r) => r.status, () => '0x0')) === '0x1') bad('a swap runs after its time');
  await stage(t, 'late', 'out of time');
  if ((await send('0x' + '88'.repeat(20), c.to, c.data)).status !== '0x1') bad('the kept terms do not bring it back');
  const s = await stage(t, 'returned', 'out of time');
  if (BigInt(s.back) !== BigInt(t.amount)) bad('less came back than left');
  await finish(4, t.n, t.fromBox, 'sent back');
  await stage(t, 'done', 'sent back');
  console.log('out of time: all of it back, taken in by Starfish');
}

console.log('swap-fork: ok');
process.exit(0);
