// Money put into Starfish straight from an account, on a private copy of
// Ethereum: ETH as it is, TAC, DAI and wstETH bought with ETH in the same
// call, and DAI and TAC the account already holds. Throwaway keys, pretend money, the
// real contracts judging each call. Tacit's servers are only read; whether its
// leader then credits a deposit is theirs, and only real money asks them.
//   anvil --fork-url <ethereum> --chain-id 1 --port 8555 --hardfork osaka
//   node test/deposit-fork.mjs [http://127.0.0.1:8555]
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const node = process.argv[2] || 'http://127.0.0.1:8555';
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(node)) { console.error('deposit-fork: only a copy on this machine'); process.exit(1); }
const dir = mkdtempSync(join(tmpdir(), 'deposit-fork-'));
const bad = (why) => { console.error('deposit-fork: ' + why); process.exit(1); };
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

const real = globalThis.fetch, QUOTER = '0x000000bd2db80567c23e353ca95a251c573cbf9b';
// What scripts/money-forks.sh makes its copies from.
const ETHEREUM = ['https://ethereum.reth.rs/rpc', 'https://rpc.mevblocker.io'];
const rpc = async (method, params = []) => {
  const r = await (await real(node, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) })).json();
  if (r.error) throw new Error(`${method}: ${r.error.message}`);
  return r.result;
};
const hex = (n) => '0x' + BigInt(n).toString(16);
const store = new Map();
Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => { store.set(k, String(v)); }, removeItem: (k) => { store.delete(k); } } });

const wasm = readFileSync(join(here, 'vendor/dapp/starfish/wallet/tacit_wallet_v2_bg.wasm'));
let sent = 0;
const send = async (from, to, data, value = 0n) => {
  await rpc('anvil_impersonateAccount', [from]);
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
  if (u.startsWith(node)) {
    const ask = JSON.parse(body);
    if (ask.method !== 'eth_call' || String(ask.params[0]?.to).toLowerCase() !== QUOTER) return real(url, init);
    // The price of DAI and wstETH reads every exchange. A copy fetches those
    // piece by piece and can lock up for good, so Ethereum itself is asked, at
    // the block the copy was made from. The move is still the copy's to judge.
    const at = hex((await rpc('anvil_nodeInfo')).forkConfig.forkBlockNumber);
    const post = { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ ...ask, params: [ask.params[0], at] }) };
    for (const from of ETHEREUM) {
      const r = await real(from, post).then((x) => x.json()).catch(() => null);
      if (r?.result) return Response.json(r);
    }
    throw new Error('no Ethereum node gave the price at the block the copy was made from');
  }
  if (/\/spend$/.test(u)) { sent++; return Response.json({ id: '0x' + sent.toString(16).padStart(64, '0'), status: 'queued' }); }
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
  return r;
};

const sf = await import(pathToFileURL(join(dir, 'sf.mjs')).href);
const nodes = [node], DAI = '0x6b175474e89094c44da98b954eedeac495271d0f', TAC = '0xa1313eb9f3a445606d9583bcac3ebeb56a858279';
const fresh = (n) => '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(n))).toString('hex');
const word = (a) => a.replace(/^0x/, '').toLowerCase().padStart(64, '0');
const eth = async (a) => BigInt(await rpc('eth_getBalance', [a, 'latest']));
const holds = async (t, a) => BigInt(await rpc('eth_call', [{ to: t, data: '0x70a08231' + word(a) }, 'latest']));
// Anyone at all, with gas: never the account whose money is counted.
const stranger = async () => { const a = fresh(20); await rpc('anvil_setBalance', [a, hex(10n ** 18n)]); return a; };
// Multicall3's aggregate3, no call allowed to fail.
const MULTICALL = '0xca11bde05977b3631167028862be2a173976ca11';
const batch = (calls) => {
  const n = (v) => word(hex(v)), each = calls.map(([to, data]) => {
    const d = data.slice(2);
    return word(to) + n(0) + n(96) + n(d.length / 2) + d.padEnd(Math.ceil(d.length / 64) * 64, '0');
  });
  let at = 32 * calls.length;
  const heads = each.map((e) => { const h = n(at); at += e.length / 2; return h; });
  return '0x82ad56cb' + n(32) + n(calls.length) + heads.join('') + each.join('');
};
// Starfish counts eight places: 0.01 ETH, 20 TAC, 5 DAI, 0.005 wstETH, 50 DAI, 20 TAC.
// Your own DAI pays Tacit's fee out of the deposit, and that follows gas: it passed 5 DAI.
const WAYS = [
  { name: 'ETH', asset: 1, units: 1_000_000n },
  { name: 'TAC bought with ETH', asset: 2, units: 2_000_000_000n },
  { name: 'DAI bought with ETH', asset: 3, units: 500_000_000n },
  { name: 'wstETH bought with ETH', asset: 4, units: 500_000n },
  { name: 'DAI of your own', asset: 3, units: 5_000_000_000n, own: true, token: DAI },
  { name: 'TAC of your own', asset: 2, units: 2_000_000_000n, own: true, token: TAC },
];
for (const w of WAYS) {
  // Each its own account and keys: what is found after is this deposit alone.
  const root = fresh(32), me = fresh(20);
  store.clear();
  await rpc('anvil_setBalance', [me, hex(10n ** 18n)]);
  if (w.own) {
    // Tacit's wallet looks at what is held before it quotes; more than the
    // deposit, so taking all of it would show.
    await rpc('anvil_dealERC20', [me, w.token, hex(w.units * 2n * 10n ** 10n)]).catch(() => bad(`no pretend ${w.name} could be made`));
  }
  const q = await sf.starfishDepositStart({ root, nodes, owner: me, units: hex(w.units), asset: w.asset, own: !!w.own });
  // Bought with ETH, at least what was asked for lands (Tacit adds under 1%, for
  // a price that moves meanwhile) and the fee is bought on top;
  // from your own ETH or DAI the fee comes out of it.
  const lands = BigInt(q.amount) - (q.payMax ? BigInt(q.fee) : 0n);
  if (lands < w.units || lands > w.units * (q.payMax ? 101n : 100n) / 100n) bad(`${w.name}: ${lands} lands, not the ${w.units} asked`);
  if ((w.asset !== 1 && !w.own) !== !!q.payMax) bad(`${w.name}: the most it may cost is ${q.payMax ? 'said for nothing' : 'missing'}`);
  const tx = await sf.starfishDepositGo();
  let was = await eth(me);
  const before = w.token && await holds(w.token, me);
  let r;
  if (w.own) {
    if (tx.to !== CORE || BigInt(tx.value) !== 0n) bad(`${w.name}: not Starfish's own contract, or it carries ETH`);
    if ((await send(me, tx.to, tx.data)).status === '0x1') bad(`${w.name}: it went in with nothing approved`);
    was = await eth(me);   // that try cost gas
    // Your account is a contract that approves and deposits in one operation:
    // here this one wears Multicall3's code, so both calls are its own.
    await rpc('anvil_setCode', [me, await rpc('eth_getCode', [MULTICALL, 'latest'])]);
    r = await send(await stranger(), me, batch([[w.token, '0x095ea7b3' + word(tx.to) + word(hex(BigInt(q.amount) * 10n ** 10n))], [tx.to, tx.data]]));
  } else r = await send(me, tx.to, tx.data, BigInt(tx.value));
  if (r.status !== '0x1') bad(`${w.name}: Ethereum refused it`);
  await sf.starfishDepositSent({ hash: r.transactionHash });
  const paid = was - await eth(me) - (w.own ? 0n : BigInt(r.gasUsed) * BigInt(r.effectiveGasPrice));
  if (paid > BigInt(tx.value)) bad(`${w.name}: more ETH left the account than the call carries`);
  if (q.payMax && paid > BigInt(q.payMax)) bad(`${w.name}: it cost more than the most it said`);
  if (w.own) {
    if (before - await holds(w.token, me) !== BigInt(q.amount) * 10n ** 10n) bad(`${w.name}: not exactly what was quoted left the account`);
    if (BigInt(await rpc('eth_call', [{ to: w.token, data: '0xdd62ed3e' + word(me) + word(CORE) }, 'latest'])) !== 0n) bad(`${w.name}: an approval is left standing`);
  }
  store.clear();
  const { held } = await sf.starfishHeldDeposits({ root, nodes, owner: me });
  if (held.length !== 1 || held[0].asset !== w.asset || held[0].reclaim.body.slice(-64).toLowerCase() !== tx.reclaim.body.slice(-64).toLowerCase()) {
    bad(`${w.name}: Starfish's contract holds no such deposit`);
  }
  if (w.own) {
    // One no block takes in comes back whole, once the contract's wait is over.
    const snap = await rpc('evm_snapshot'), call = await sf.starfishReclaimCall({ reclaim: held[0].reclaim });
    if ((await send(await stranger(), call.to, call.data)).status === '0x1') bad(`${w.name}: given back before its time`);
    await rpc('evm_increaseTime', [8 * 86400]); await rpc('evm_mine');
    if ((await send(await stranger(), call.to, call.data)).status !== '0x1' || await holds(w.token, me) !== before) bad(`${w.name}: a deposit nobody took in did not come back whole`);
    await rpc('evm_revert', [snap]);
  }
  console.log(`${w.name}: in Starfish's contract, gas ${Number(r.gasUsed).toLocaleString('en')}`);
}
console.log('deposit-fork: ok');
process.exit(0);
