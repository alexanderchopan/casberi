// A take-out of Starfish as another token walked on a private copy of
// Ethereum: throwaway keys, pretend money, Tacit's real router and live-route
// contract judging each call. From the quote to the token at the address
// named; what stops it before anything leaves; a relay that never runs it, so
// the token that left goes to that address by the kept terms alone. A copy of
// Ethereum has no private balance to spend, so the exit alone is stood in for:
// its proof is skipped and its money put where it would land. The relay's run
// is stood in for by a Uniswap route sent from the relay's address. Tacit's
// servers are only read.
// Every pair arrives as USDC: the wallet prices each of Uniswap's fee tiers,
// and a near-empty tier (WETH to DAI or WBTC at 0.01%) makes a copy fetch
// thousands of ticks from the node behind it, one read each, for minutes.
// TAC has no Uniswap market, so its two ways (ETH as TAC, TAC as USDC) are
// priced from Tacit's own TAC pool on the copy, and the relay's run is stood
// in for by a payment of the token asked for: under the least Tacit's
// contract refuses it, at the least it pays the address named.
//   MONEY_FORKS_DIR=<dir> scripts/money-forks.sh up
//   node test/out-fork.mjs [http://127.0.0.1:8545]
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const node = process.argv[2] || 'http://127.0.0.1:8555';
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(node)) { console.error('out-fork: only a copy on this machine'); process.exit(1); }
const dir = mkdtempSync(join(tmpdir(), 'out-fork-'));
const bad = (why) => { console.error('out-fork: ' + why); process.exit(1); };
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));
await build({
  stdin: { contents: "export * from './src/starfish.js'; export { __test } from './vendor/dapp/starfish/wallet/starfish-v2-wallet.js';", resolveDir: here }, bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, 'sf.mjs'), logLevel: 'silent',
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
const word = (n) => BigInt(n).toString(16).padStart(64, '0'), addr = (a) => a.toLowerCase().replace(/^0x/, '').padStart(64, '0');
const store = new Map();
Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => { store.set(k, String(v)); }, removeItem: (k) => { store.delete(k); } } });

const wasm = readFileSync(join(here, 'vendor/dapp/starfish/wallet/tacit_wallet_v2_bg.wasm'));
const LIVE = '0xfd102df505c2fb0c2a4f3232dd434d5976ec0c58', UNI = '0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45';
const WETH = '0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2', KEEPER = '0x' + '77'.repeat(20);
// The relay's terms where Tacit's is not taking these now: about a dollar.
const STAND_IN = { 1: 3n * 10n ** 14n, 2: 10n ** 18n, 3: 10n ** 18n, 4: 25n * 10n ** 13n };
let relay = null, sent = 0, job = null, handed = 0, refuse = false, stoodIn = false;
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
  if (u.endsWith('/starfish-move/swap') && init?.method === 'POST') {
    if (refuse) return Response.json({ error: 'the bounty does not cover the gas' }, { status: 402 });
    job = JSON.parse(body); handed++;
    return Response.json({ state: 'waiting' });
  }
  if (/\/starfish-move\/swap\/0x/.test(u)) return Response.json({ state: 'waiting' });
  if ((init?.method ?? 'GET') !== 'GET') throw new Error('this test posts nothing to ' + new URL(u).host);
  let r = await real(url, init).catch(() => null);
  for (let i = 0; i < 4 && (!r || r.status >= 500); i++) { await new Promise((ok) => setTimeout(ok, 3000)); r = await real(url, init).catch(() => null); }
  const any = u.match(/\/starfish-move\/swap-quote-any-(\d)$/);
  if (any) {
    const j = r?.ok ? await r.clone().json().catch(() => null) : null;
    if (j?.ready && /^0x[0-9a-f]{40}$/i.test(String(j.relay))) { relay = j.relay.toLowerCase(); return r; }
    stoodIn = true; relay = KEEPER;
    return Response.json({ ready: true, relay: KEEPER, bounty: String(STAND_IN[any[1]]), helper: LIVE });
  }
  if (!r) throw new Error(`${new URL(u).host} did not answer`);
  if (/\/v2-beta\/state(\?|$)/.test(u) && r.ok) {
    const j = await r.json(), here = await heightHere();
    if (here != null && Number(j.height) > here) j.height = here;
    return Response.json(j);
  }
  return r;
};

const sf = await import(pathToFileURL(join(dir, 'sf.mjs')).href), T = sf.__test;
const nodes = [node], root = '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('hex');
const COINS = {
  1: { name: 'ETH', units: 50_000_000n },
  2: { name: 'TAC', units: 200n * 100_000_000n, token: '0xa1313eb9f3a445606d9583bcac3ebeb56a858279' },
  3: { name: 'DAI', units: 100_000_000_000n, token: '0x6b175474e89094c44da98b954eedeac495271d0f' },
  4: { name: 'wstETH', units: 50_000_000n, token: '0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0' },
};
const OUT = { USDC: { token: '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48', symbol: 'USDC', decimals: 6 }, TAC: { token: '0xa1313eb9f3a445606d9583bcac3ebeb56a858279', symbol: 'TAC', decimals: 18 } };
// Someone else's address: the payee. A new one each time, so what it holds is what this paid.
const payee = () => '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(20))).toString('hex');
let exit = null;
T.setScanner(async (w) => { w.balance = () => (1n << 60n); });
T.setSpender(async (w, asset, value, escrow, options) => {
  await options.beforePost();
  exit = { asset, escrow: String(escrow).toLowerCase() };
  return { id: '0x' + 'e1'.repeat(32) };
});
const fund = async (asset, at, wei) => (COINS[asset].token ? deal(COINS[asset].token, at, wei) : rpc('anvil_setBalance', [at, hex(wei)]));
const deal = (token, at, wei) => rpc('anvil_dealERC20', [at, token, hex(wei)]);
const holds = async (token, at) => BigInt(await rpc('eth_call', [{ to: token, data: '0x70a08231' + addr(at) }, 'latest']));
const revived = (i) => ({ ...i, amount: BigInt(i.amount), bounty: BigInt(i.bounty), deadline: BigInt(i.deadline), nonce: BigInt(i.nonce), calls: i.calls.map((c) => ({ ...c, value: BigInt(c.value), amount: BigInt(c.amount) })) });
// The relay's part: the live-route contract's `execute(intent, target, spender, data)`
// with a Uniswap route paid to that run's own executor.
const executorOf = async (escrow) => '0x' + (await rpc('eth_call', [{ to: LIVE, data: '0x848676a2' + addr(escrow) }, 'latest'])).slice(-40);
const execute = async (intent, target, spender, call) => {
  const tuple = T.intentCall('execute', revived(intent)).slice(10 + 64);
  const data = `0x6491d559${word(128)}${addr(target)}${addr(spender)}${word(128 + tuple.length / 2)}${tuple}${word(call.length / 2)}${call.padEnd(Math.ceil(call.length / 64) * 64, '0')}`;
  // OUT_FORK_SAY=1: why a run was refused, in the contract's own words.
  if (process.env.OUT_FORK_SAY) await rpc('eth_call', [{ from: relay, to: LIVE, data }, 'latest']).catch((e) => console.error(String(e?.message).slice(0, 300)));
  return send(relay, LIVE, data).then((r) => r.status, () => '0x0');
};
// The stand-in for a trade Uniswap has no pool for: someone who holds the
// token asked for pays `wei` of it to that run's executor. The run hands its
// ETH to whatever it calls, so the call goes through Multicall3, which puts
// that ETH away as WETH and then makes the payment.
const FUNDER = '0x' + '66'.repeat(20), MULTI = '0xca11bde05977b3631167028862be2a173976ca11';
const paidAs = async (intent, escrow, token, wei) => {
  const executor = await executorOf(escrow), i = revived(intent);
  const eth = BigInt(i.calls[0].value);
  await deal(token, FUNDER, wei);
  await send(FUNDER, token, `0x095ea7b3${addr(MULTI)}${word(wei)}`);
  const pay = `23b872dd${addr(FUNDER)}${addr(executor)}${word(wei)}`;
  const one = (target, value, data) => `${addr(target)}${word(0)}${word(value)}${word(128)}${word(data.length / 2)}${data.padEnd(Math.ceil(data.length / 64) * 64, '0')}`;
  const calls = [...(eth > 0n ? [one(WETH, eth, '')] : []), one(token, 0n, pay)];
  let at = 32 * calls.length, heads = '';
  for (const c of calls) { heads += word(at); at += c.length / 2; }
  return execute(intent, MULTI, UNI, `174dea71${word(32)}${word(calls.length)}${heads}${calls.join('')}`);
};
const runAs = async (intent, escrow, hops) => {
  const i = revived(intent), amountIn = i.amount - i.bounty, tuple = T.intentCall('execute', i).slice(10 + 64);
  const executor = await executorOf(escrow);
  const path = hops.map((h) => (typeof h === 'bigint' ? h.toString(16).padStart(6, '0') : h.replace(/^0x/, '').toLowerCase())).join('');
  const route = `b858183f${word(32)}${word(128)}${addr(executor)}${word(amountIn)}${word(0)}${word(path.length / 2)}${path.padEnd(Math.ceil(path.length / 64) * 64, '0')}`;
  const data = `0x6491d559${word(128)}${addr(UNI)}${addr(UNI)}${word(128 + tuple.length / 2)}${tuple}${word(route.length / 2)}${route.padEnd(Math.ceil(route.length / 64) * 64, '0')}`;
  return send(relay, LIVE, data).then((r) => r.status, () => '0x0');
};
// A cold copy reads each pool's ticks from the node behind it, slower than
// the engine waits for a read: a quote that timed out is asked again, the
// copy warmer each time. Anything else it says is this test's answer.
const COLD = /did not answer in time|no price for|could not be read|not answering/;
process.on('unhandledRejection', (e) => { if (!COLD.test(String(e?.message))) { console.error(e); process.exit(1); } });
const patient = async (make) => {
  for (let i = 0; ; i++) {
    try { return await make(); } catch (e) {
      if (i >= 12 || !COLD.test(String(e?.message))) throw e;
      await new Promise((ok) => setTimeout(ok, 20000));
    }
  }
};
const start = (asset, out, to, more = {}) => patient(() => sf.starfishExitStart({ root, nodes, asset, units: hex(COINS[asset].units), to, out: OUT[out], maxFee: hex(COINS[asset].units / 10n), ...more }));
const name = async (p) => p.then(() => 'nothing', (e) => e.name);

// What stops it before anything leaves.
{
  const to = payee();
  if (await name(start(1, 'USDC', to, { maxBounty: '0x1' })) !== 'RelayMore') bad('a dearer relay is taken');
  if (await name(sf.starfishExitStart({ root, nodes, asset: 2, units: hex(COINS[2].units), to, out: OUT.TAC })) === 'nothing') bad('TAC is taken out as TAC');
  if (await name(sf.starfishExitStart({ root, nodes, asset: 5, units: hex(10n ** 10n), to, out: OUT.USDC })) !== 'BadAsset') bad('a token Starfish does not hold is taken out');
  if (await name(start(1, 'USDC', 'tacit2:' + 'ab'.repeat(32))) !== 'BadAsset') bad('a private send is traded');
  if (await name(sf.starfishExitStart({ root, nodes, asset: 1, units: hex(COINS[1].units), to, out: { token: 'USDC', symbol: 'USDC', decimals: 6 } })) !== 'BadAsset') bad('a token with no contract is taken');
  if (await name(sf.starfishExitStart({ root, nodes, asset: 1, units: hex(1000n), to, out: OUT.USDC })) !== 'Small') bad('an amount the relay would eat is taken');
  await start(1, 'USDC', to);
  const g = await sf.starfishExitGo();
  if (!g.record || g.id || exit || handed || sent) bad('it left before its terms were kept');
  refuse = true;
  if (await name(sf.starfishExitPost()) !== 'RelayMore') bad('a relay that refused is taken as a yes');
  refuse = false;
  if (exit || handed || sent) bad('a take-out stopped early still left');
  console.log('a dearer relay, TAC as TAC, a private address, a refusal: nothing leaves');
}

const ROUTES = {
  '1>USDC': [[WETH, 500n, OUT.USDC.token], [WETH, 3000n, OUT.USDC.token]],
  '3>USDC': [[COINS[3].token, 100n, OUT.USDC.token]],
  '4>USDC': [[COINS[4].token, 100n, WETH, 500n, OUT.USDC.token], [COINS[4].token, 100n, WETH, 3000n, OUT.USDC.token]],
};
for (const [asset, out] of [[1, 'USDC'], [3, 'USDC'], [4, 'USDC']]) {
  const what = `${COINS[asset].name} as ${out}`, to = payee();
  exit = null; handed = 0; sent = 0;
  const q = await start(asset, out, to);
  if (!/^0x[0-9a-f]{40}$/.test(q.escrow) || BigInt(q.floor) <= 0n || BigInt(q.gets) < BigInt(q.floor)) bad(`${what}: no usable quote`);
  const g = await sf.starfishExitGo();
  if (!g.record || g.id || exit || handed) bad(`${what}: something left before the terms were kept`);
  const p = await sf.starfishExitPost();
  if (!p.id || p.silent || handed !== 1 || exit?.escrow !== q.escrow) bad(`${what}: it was not handed over whole`);
  const i = job.intent;
  if (i.to.toLowerCase() !== to || i.refund.toLowerCase() !== to || i.outTokens.length !== 1 || i.outTokens[0].toLowerCase() !== OUT[out].token || BigInt(i.minOuts[0]) !== BigInt(q.floor)) bad(`${what}: the relay was handed other terms`);
  // Everything after this is from what Casberi kept.
  store.clear();
  let s = await sf.starfishOutState({ nodes, record: g.record });
  if (BigInt(s.have) !== 0n || s.late || s.relay !== 'waiting') bad(`${what}: it reads as there before it left`);
  await fund(asset, q.escrow, BigInt(i.amount));
  s = await sf.starfishOutState({ nodes, record: g.record });
  if (BigInt(s.have) < BigInt(i.amount)) bad(`${what}: what left is not seen at its address`);
  const stranger = await (async () => { const was = relay; relay = '0x' + '99'.repeat(20); const r = await runAs(i, q.escrow, ROUTES[`${asset}>${out}`][0]); relay = was; return r; })();
  if (stranger === '0x1') bad(`${what}: someone else ran it`);
  let ran = false;
  for (const hops of ROUTES[`${asset}>${out}`]) { if (await runAs(i, q.escrow, hops) === '0x1') { ran = true; break; } }
  if (!ran) bad(`${what}: Tacit's contracts refused the run`);
  const got = await holds(OUT[out].token, to);
  if (got < BigInt(q.floor)) bad(`${what}: less than the least reached the address`);
  s = await sf.starfishOutState({ nodes, record: g.record });
  if (BigInt(s.have) !== 0n) bad(`${what}: it still reads as waiting`);
  console.log(`${what}: ${Number(COINS[asset].units) / 1e8} gave ${(Number(got) / 10 ** OUT[out].decimals).toFixed(4)} (shown ${(Number(BigInt(q.gets)) / 10 ** OUT[out].decimals).toFixed(4)}), at the address named`);
}

// TAC, which Uniswap has no pool for: bought with ETH, and sold for USDC.
for (const [asset, out] of [[1, 'TAC'], [2, 'USDC']]) {
  const what = `${COINS[asset].name} as ${out}`, to = payee();
  exit = null; handed = 0; sent = 0;
  const q = await start(asset, out, to);
  if (!/^0x[0-9a-f]{40}$/.test(q.escrow) || BigInt(q.floor) <= 0n || BigInt(q.gets) < BigInt(q.floor)) bad(`${what}: no usable quote`);
  const g = await sf.starfishExitGo();
  if (!g.record || g.id || exit || handed) bad(`${what}: something left before the terms were kept`);
  const p = await sf.starfishExitPost();
  if (!p.id || p.silent || handed !== 1 || exit?.escrow !== q.escrow) bad(`${what}: it was not handed over whole`);
  const i = job.intent;
  if (i.to.toLowerCase() !== to || i.refund.toLowerCase() !== to || i.outTokens.length !== 1 || i.outTokens[0].toLowerCase() !== OUT[out].token || BigInt(i.minOuts[0]) !== BigInt(q.floor)) bad(`${what}: the relay was handed other terms`);
  store.clear();
  await fund(asset, q.escrow, BigInt(i.amount));
  let s = await sf.starfishOutState({ nodes, record: g.record });
  if (BigInt(s.have) < BigInt(i.amount)) bad(`${what}: what left is not seen at its address`);
  if (await paidAs(i, q.escrow, OUT[out].token, BigInt(q.floor) - 1n) === '0x1') bad(`${what}: a run that pays under the least is taken`);
  if (await paidAs(i, q.escrow, OUT[out].token, BigInt(q.floor)) !== '0x1') bad(`${what}: Tacit's contracts refused a run at the least`);
  const got = await holds(OUT[out].token, to);
  if (got < BigInt(q.floor)) bad(`${what}: less than the least reached the address`);
  s = await sf.starfishOutState({ nodes, record: g.record });
  if (BigInt(s.have) !== 0n) bad(`${what}: it still reads as waiting`);
  console.log(`${what}: ${Number(COINS[asset].units) / 1e8} is held to at least ${(Number(BigInt(q.floor)) / 10 ** OUT[out].decimals).toFixed(4)} (shown ${(Number(BigInt(q.gets)) / 10 ** OUT[out].decimals).toFixed(4)}), paid to the address named`);
}

// Never run until its time is out: the kept terms alone send the token that
// left to the address named, by anyone, and nowhere else.
{
  const to = payee();
  exit = null; handed = 0;
  const q = await start(3, 'USDC', to), g = await sf.starfishExitGo(); await sf.starfishExitPost();
  const i = job.intent;
  await fund(3, q.escrow, BigInt(i.amount));
  const c = sf.starfishOutBack({ record: g.record });
  const early = await send('0x' + '88'.repeat(20), c.to, c.data).then((r) => r.status, () => '0x0');
  if (early === '0x1') bad('anyone can send a take-out on before its time ran out');
  await rpc('evm_increaseTime', [hex(3 * 3600)]); await rpc('evm_mine', []);
  const now = Date.now; Date.now = () => now() + 3 * 3600e3;
  if (await runAs(i, q.escrow, ROUTES['3>USDC'][0]) === '0x1') bad('a take-out is traded after its time');
  const s = await sf.starfishOutState({ nodes, record: g.record });
  if (!s.late || BigInt(s.have) < BigInt(i.amount)) bad('out of time, and not read as late');
  if ((await send('0x' + '88'.repeat(20), c.to, c.data)).status !== '0x1') bad('the kept terms do not send it on');
  if (await holds(COINS[3].token, to) !== BigInt(i.amount)) bad('less reached the address than left');
  if (BigInt((await sf.starfishOutState({ nodes, record: g.record })).have) !== 0n) bad('sent on, and still read as waiting');
  console.log('out of time: all of it at the address named, as the token that left');
}

// TAC that nobody traded goes on as TAC.
{
  const to = payee();
  exit = null; handed = 0;
  const q = await start(2, 'USDC', to), g = await sf.starfishExitGo(); await sf.starfishExitPost();
  const i = job.intent;
  await fund(2, q.escrow, BigInt(i.amount));
  const c = sf.starfishOutBack({ record: g.record });
  await rpc('evm_increaseTime', [hex(3 * 3600)]); await rpc('evm_mine', []);
  if ((await send('0x' + '88'.repeat(20), c.to, c.data)).status !== '0x1') bad('the kept terms do not send TAC on');
  if (await holds(COINS[2].token, to) !== BigInt(i.amount)) bad('less TAC reached the address than left');
  console.log('TAC out of time: all of it at the address named, as TAC');
}

console.log(`out-fork: ok${stoodIn ? " (the relay's terms stood in for: Tacit's is not taking these now)" : ''}`);
process.exit(0);
