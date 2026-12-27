// A paid address finished for real on a private copy of Ethereum: throwaway
// keys, pretend money, the real contracts judging the call. Each token is paid
// to its address, proved, and handed to a stand-in relay that sends it on the
// copy; then a deposit no block took is taken back with the record we keep.
// Tacit's servers are only read: no proof, payment or link reaches them.
//   anvil --fork-url <ethereum> --chain-id 1 --port 8555 --hardfork osaka
//   node test/receive-fork.mjs [http://127.0.0.1:8555]
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const node = process.argv[2] || 'http://127.0.0.1:8555';
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(node)) { console.error('receive-fork: only a copy on this machine'); process.exit(1); }
const dir = mkdtempSync(join(tmpdir(), 'receive-fork-'));
const bad = (why) => { console.error('receive-fork: ' + why); process.exit(1); };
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
  return r;
};

const sf = await import(pathToFileURL(join(dir, 'sf.mjs')).href);
const nodes = [node], root = '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('hex');
const TOKENS = [
  { asset: 1, name: 'ETH', pay: 10n ** 16n },
  { asset: 2, name: 'TAC', pay: 50n * 10n ** 18n, token: '0xa1313eb9f3a445606d9583bcac3ebeb56a858279' },
  { asset: 3, name: 'DAI', pay: 20n * 10n ** 18n, token: '0x6b175474e89094c44da98b954eedeac495271d0f' },
  { asset: 4, name: 'wstETH', pay: 10n ** 16n, token: '0x7f39c581f595b53c5cb19bd0b3f8da6c935e2ca0' },
];
const only = process.argv[3]?.split(',');
const balance = async (t, a) => (t.token ? BigInt(await rpc('eth_call', [{ to: t.token, data: '0x70a08231' + a.slice(2).padStart(64, '0') }, 'latest'])) : BigInt(await rpc('eth_getBalance', [a, 'latest'])));
const terms = await sf.starfishTerms();
let back = null;
for (const t of TOKENS) {
  if (only && !only.includes(t.name)) continue;
  const s = await sf.starfishReceiveState({ root, nodes, asset: t.asset, rewards: t.asset === 3 });
  if (s.waiting.length) bad(`${t.name}: a new account already holds something`);
  const { address, n } = s.next;
  if (t.token) await rpc('anvil_dealERC20', [address, t.token, hex(t.pay)]).catch(() => bad(`${t.name}: no pretend money could be made`)); else await rpc('anvil_setBalance', [address, hex(t.pay)]);
  if (!(await sf.starfishReceiveBox({ nodes, asset: t.asset, address })).ready) bad(`${t.name}: the payment is not seen`);
  const paid = (await sf.starfishReceiveState({ root, nodes, asset: t.asset })).waiting;
  if (paid.length !== 1 || paid[0].n !== n || paid[0].rewards !== (t.asset === 3)) bad(`${t.name}: the payment is not offered to finish`);
  const fee = BigInt(terms.assets.find((a) => a.asset === t.asset).fee), was = await balance(t, address);
  const made = await sf.starfishReceiveFinish({ root, nodes, asset: t.asset, n, maxTip: String(BigInt(s.tip) * 3n / 2n), maxFee: String(fee * 5n / 4n) });
  if ((await balance(t, address)) !== was) bad(`${t.name}: money moved before the relay was asked`);
  const { sent: ok } = await sf.starfishReceiveSend();
  if (!ok || landed?.status !== '0x1') bad(`${t.name}: Ethereum refused it`);
  const left = await sf.starfishReceiveBox({ nodes, asset: t.asset, address });
  if (left.ready || !left.created) bad(`${t.name}: the address still offers the money`);
  if ((await sf.starfishReceiveState({ root, nodes, asset: t.asset, rewards: t.asset === 3 })).next.address === address) bad(`${t.name}: a finished address is given again`);
  console.log(`${t.name}: paid, proved, taken by Starfish's contract; ${Number(BigInt(made.reclaim.amount)) / 1e8} in, gas ${Number(landed.gasUsed).toLocaleString('en')}`);
  back = { t, made, address };
}

// A phone that lost every record finds each one from Ethereum alone, and one
// paid straight from an account too; another's keys find nothing.
{
  store.clear();
  const me = '0x' + '5a'.repeat(20), s = await sf.starfishHeldDeposits({ root, nodes, owner: me });
  const tokens = TOKENS.filter((t) => !only || only.includes(t.name));
  if (s.held.length !== tokens.length) bad(`a lost phone finds ${s.held.length} of ${tokens.length} deposits`);
  const bare = (x) => String(x).toLowerCase().replace(/^0x/, '');   // the kept record may leave out the 0x
  const mine = s.held.find((x) => x.asset === back.t.asset);
  for (const k of ['asset', 'shares', 'amount', 'body', 'refund']) {
    if (bare(mine.reclaim[k]) !== bare(back.made.reclaim[k])) bad(`a found deposit's ${k} is not the one we kept`);
  }
  if (Math.abs(mine.madeAt - Date.now() / 1000) > 3600) bad('a found deposit is dated wrong, so its week is');
  const stranger = '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString('hex');
  if ((await sf.starfishHeldDeposits({ root: stranger, nodes, owner: me })).held.length) bad("another account's deposits are found");
  // From an account: this one names `me` for its refund.
  const start = sf.starfishDepositStart({ root, nodes, owner: me, units: '0x' + (2_000_000n).toString(16) });
  await rpc('anvil_setBalance', [me, hex(10n ** 19n)]);
  await start;
  const tx = await sf.starfishDepositGo();
  const r = await send(me, tx.to, tx.data, BigInt(tx.value));
  if (r.status !== '0x1') bad('the account\'s own deposit was refused');
  await sf.starfishDepositSent({ hash: r.transactionHash });
  store.clear();
  const own = (await sf.starfishHeldDeposits({ root: stranger, nodes, owner: me })).held;
  if (own.length !== 1 || own[0].asset !== 1 || own[0].reclaim.body.slice(-64) !== tx.reclaim.body.toLowerCase().slice(-64)) bad('the account\'s own deposit is not found');
  console.log(`a phone with no record finds ${s.held.length} paid addresses' deposits and the account's own`);
}

// No block takes it here: the record alone brings the last one back.
const call = sf.starfishReclaimCall({ reclaim: back.made.reclaim });
const anyone = '0x' + '77'.repeat(20);
const early = await send(anyone, call.to, call.data).then((r) => r.status, () => '0x0');
if (early === '0x1') bad('a deposit is given back before its week');
await rpc('evm_increaseTime', [hex(8 * 86400)]); await rpc('evm_mine', []);
const before = await balance(back.t, back.address), r = await send(anyone, call.to, call.data);
if (r.status !== '0x1' || (await balance(back.t, back.address)) <= before) bad('the record does not bring the deposit back');
if (!(await sf.starfishReceiveBox({ nodes, asset: back.t.asset, address: back.address })).ready) bad('what came back is not offered again');
console.log(`${back.t.name}: not taken by a block, back at its address after a week with the kept record`);

{
  const left = (await sf.starfishHeldDeposits({ root, nodes, owner: '0x' + '5a'.repeat(20) })).held;
  if (left.some((x) => x.reclaim.body.slice(-64) === back.made.reclaim.body.toLowerCase().slice(-64) && x.asset === back.t.asset)) bad('one taken back is still offered');
  if (!left.length) bad('a week on, a found deposit is gone');
  const mine = left.find((x) => x.reclaim.refund === '0x' + '5a'.repeat(20)), c = sf.starfishReclaimCall({ reclaim: mine.reclaim });
  const was = BigInt(await rpc('eth_getBalance', [mine.reclaim.refund, 'latest']));
  if ((await send(anyone, c.to, c.data)).status !== '0x1' || BigInt(await rpc('eth_getBalance', [mine.reclaim.refund, 'latest'])) <= was) bad('a found deposit does not come back');
  console.log('a found deposit comes back to its account after a week');
}

console.log('receive-fork: ok');
process.exit(0);
