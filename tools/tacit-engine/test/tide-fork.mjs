// The Tide Pool on a private copy of Ethereum: throwaway keys, pretend money,
// the real contracts judging each call. ETH joins from an account that is a
// contract, as yours is; the deposit no block takes comes back; a withdrawal's
// box pays that account in ETH, for the relay alone before its deadline.
// Tacit's servers are only read: no proof or terms reach them.
//   anvil --fork-url <ethereum> --chain-id 1 --port 8556 --hardfork osaka
//   node test/tide-fork.mjs [http://127.0.0.1:8556] [slot,…]
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { tideCopy } from '../tide-copy.mjs';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const node = process.argv[2] || 'http://127.0.0.1:8555';
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(node)) { console.error('tide-fork: only a copy on this machine'); process.exit(1); }
const dir = mkdtempSync(join(tmpdir(), 'tide-fork-'));
const bad = (why) => { console.error('tide-fork: ' + why); process.exit(1); };
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));
await build({
  entryPoints: [join(here, 'src/tide.js')], bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, 'sf.mjs'), logLevel: 'error',
  define: { 'import.meta.url': '"https://engine.invalid/sf.js"' }, loader: { '.json': 'json' },
  plugins: [tideCopy, { name: 'root', setup(b) {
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

let finished = null, relayed = null;
const wasm = readFileSync(join(here, 'vendor/dapp/starfish/wallet/tacit_wallet_v2_bg.wasm'));
let sent = 0;
const send = async (from, to, data, value = 0n) => {
  await rpc('anvil_impersonateAccount', [from]);
  await rpc('anvil_setBalance', [from, hex(10n ** 19n)]);
  const hash = await rpc('eth_sendTransaction', [{ from, to, data, value: hex(value), gas: hex(12_000_000) }]);
  for (let i = 0; i < 400; i++) {
    const r = await rpc('eth_getTransactionReceipt', [hash]);
    if (r) return r;
    await new Promise((ok) => setTimeout(ok, 100));
  }
  throw new Error('nothing was mined');
};
// The copy stands up to an hour behind Ethereum, and the Tide Pool may have
// landed a block since: its height is cut to the last one the copy holds, or
// the wallet rightly refuses a block its Ethereum has no record of.
const CHAIN = '0x0000000042f1e6b752c846853c337fa0d767004d', LANDED = '0x6b81a6ace4698ebd504b19c51c29db008487debb3ffbbd02be075388d6289742';
const heightHere = async () => {
  let to = Number(await rpc('eth_blockNumber'));
  // A node answers about 9,500 blocks at a time; the last landing is days back at most.
  for (let i = 0; i < 12; i++, to -= 9000) {
    const ask = () => rpc('eth_getLogs', [{ address: CHAIN, topics: [LANDED], fromBlock: hex(to - 9000), toBlock: hex(to) }]);
    const again = () => new Promise((ok) => setTimeout(ok, 3000)).then(ask);
    const logs = await ask().catch(again).catch(again);   // a dropped connection is not this test's answer
    if (logs.length) return Math.max(...logs.map((l) => Number(l.topics[1])));
  }
  return null;
};
globalThis.fetch = async (url, init) => {
  const u = String(url?.url ?? url), body = typeof init?.body === 'string' ? init.body : '';
  if (u.endsWith('.wasm')) return new Response(wasm, { headers: { 'content-type': 'application/wasm' } });
  if (u.startsWith(node)) return real(url, init);
  if (/\/spend$/.test(u)) { sent++; return Response.json({ id: '0x' + sent.toString(16).padStart(64, '0'), status: 'queued' }); }
  // The relay's part, played here: its own transaction, on this copy.
  if (/\/tide-move\/complete$/.test(u)) { finished = await relayed(JSON.parse(body).data); return Response.json(finished); }
  if ((init?.method ?? 'GET') !== 'GET') throw new Error('this test posts nothing to ' + new URL(u).host);
  const r = await real(url, init);
  if (/\/tide\/state(\?|$)/.test(u) && r.ok) {
    const j = await r.json(), here = await heightHere();
    if (here != null && Number(j.height) > here) j.height = here;
    return Response.json(j);
  }
  return r;
};

const td = await import(pathToFileURL(join(dir, 'sf.mjs')).href);
const { SLOTS, configure, wallets, planOut, termsOut, UNIT } = td.__test;
const nodes = [node], bytes = crypto.getRandomValues(new Uint8Array(32)), root = '0x' + Buffer.from(bytes).toString('hex');
const num = (n, d = 18) => (Number(BigInt(n)) / 10 ** d).toPrecision(5);
const bal = async (a) => BigInt(await rpc('eth_getBalance', [a, 'latest']));
// Your account is a Safe: its proxy's code stands at a fresh address.
const me = '0x' + Buffer.from(crypto.getRandomValues(new Uint8Array(20))).toString('hex');
await rpc('anvil_setCode', [me, await rpc('eth_getCode', ['0x849D52316331967b6fF1198e5E32A0eB168D039d', 'latest'])]);
await rpc('anvil_setStorageAt', [me, '0x' + '0'.repeat(64), '0x000000000000000000000000d9db270c1b5e3bd161e8c8503c55ceabee709552']);
await rpc('anvil_setBalance', [me, hex(10n ** 19n)]);
if ((await td.tideRead({ root, nodes })).held.length) bad('a new account already holds a share');

for (const id of (process.argv[3] || '4,1').split(',').map(Number)) {
  const slot = SLOTS[id], wei = 5n * 10n ** 16n;
  const q = await td.tideJoinStart({ root, nodes, owner: me, slot: id, wei: hex(wei) });
  if (BigInt(q.worth) < wei * 85n / 100n || BigInt(q.worth) > wei * 101n / 100n) bad(`${slot.name}: 0.05 ETH is quoted as ${num(BigInt(q.worth))}`);
  const tx = await td.tideJoinGo();
  if (tx.reclaim?.refund.toLowerCase().slice(-40) !== me.slice(2)) bad(`${slot.name}: the deposit would come back to someone else`);
  const r = await send(me, tx.to, tx.data, BigInt(tx.value));
  if (r.status !== '0x1') bad(`${slot.name}: Ethereum refused the join`);
  await td.tideJoinSent({ hash: r.transactionHash });
  console.log(`${slot.name}: 0.05 ETH in as a share worth ${num(BigInt(q.worth))} ETH after its fee; gas ${Number(r.gasUsed).toLocaleString('en')}`);

  const lost = (await td.tideRead({ root, nodes, owner: me })).waiting;
  if (!lost?.some((d) => d.slot === id && d.reclaim.body.toLowerCase() === '0x' + tx.reclaim.body.replace(/^0x/, '').toLowerCase())) bad(`${slot.name}: a deposit is lost with the phone that made it: ${JSON.stringify(lost)?.slice(0, 120)}`);
  if ((await td.tideRead({ root, nodes, owner: '0x' + '79'.repeat(20) })).waiting?.length !== 0) bad(`${slot.name}: someone else's deposit is offered as yours`);

  // No block takes it here, so it comes back after its week.
  const back = await td.tideReclaimCall({ nodes, reclaim: tx.reclaim }), snap = await rpc('evm_snapshot');
  if (await send('0x' + '77'.repeat(20), back.to, back.data).then((x) => x.status === '0x1', () => false)) bad(`${slot.name}: given back before its week`);
  await rpc('evm_increaseTime', [hex(8 * 86400)]); await rpc('evm_mine', []);
  if ((await send('0x' + '77'.repeat(20), back.to, back.data)).status !== '0x1') bad(`${slot.name}: a deposit no block took does not come back`);
  if ((await td.tideReclaimCall({ nodes, reclaim: tx.reclaim })).held) bad(`${slot.name}: a deposit given back still reads as held`);
  await rpc('evm_revert', [snap]);

  // Out: the plan, its box paid as the pool pays it, the relay's settle.
  const c = configure(nodes), tip = await (await fetch('https://api.tacit.finance/tide-move/exit-quote-' + id)).json(), units = BigInt(q.units);
  const plan = await planOut(c, wallets.forRoot(bytes), Object.freeze({ ...slot, bps: td.__test.LEAVE_BPS }), { units, owner: me, relay: tip, k: 0 });
  if (!plan.relayed) bad(`${slot.name}: ${num(units, 8)} units are too small for the relay`);
  const terms = termsOut(plan.terms), ask = { nodes, slot: id, box: plan.box, terms, from: me };
  if (BigInt((await td.tideExitState(ask)).held) !== 0n) bad(`${slot.name}: an empty box is read as paid`);
  await rpc('anvil_impersonateAccount', [slot.wrapper]);
  const chain = '0x0000000042f1e6b752c846853c337fa0d767004d';
  // The pool pays its token to the box; here its own holding does.
  const paid = await send(chain, slot.wrapper, '0xa9059cbb' + plan.box.slice(2).padStart(64, '0') + plan.amount.toString(16).padStart(64, '0'));
  if (paid.status !== '0x1') bad(`${slot.name}: the box could not be paid`);
  const s = await td.tideExitState(ask);
  if (BigInt(s.held) !== plan.amount || !s.can) bad(`${slot.name}: your own account could not settle it: ${JSON.stringify(s).slice(0, 80)}`);
  if (await send('0x' + '78'.repeat(20), s.to, s.data).then((x) => x.status === '0x1', () => false)) bad(`${slot.name}: anyone can settle it before its deadline`);
  const was = await bal(me), done = await send(tip.relay, s.to, s.data), got = (await bal(me)) - was;
  if (done.status !== '0x1' || got < plan.terms.minOut) bad(`${slot.name}: settled for ${num(got)} ETH, under ${num(plan.terms.minOut)}`);
  if (BigInt((await td.tideExitState(ask)).held) !== 0n) bad(`${slot.name}: a settled box still reads as holding it`);
  console.log(`${slot.name}: ${num(got)} ETH out to the account, at least ${num(plan.terms.minOut)} promised; gas ${Number(done.gasUsed).toLocaleString('en')}`);

  // An address anyone can pay: ETH and the pair's token, into the pool by the relay.
  const fresh = await td.tideInboxState({ root, nodes, slot: id }), box = fresh.next.address;
  if (fresh.waiting.length || !fresh.tipMost) bad(`${slot.name}: an unused address is not clean: ${JSON.stringify(fresh).slice(0, 160)}`);
  const pair = slot.pool || slot.pair, some = BigInt(await rpc('eth_call', [{ to: slot.token, data: '0x70a08231' + pair.slice(2).padStart(64, '0') }, 'latest'])) / 100000n;
  await send('0x' + '76'.repeat(20), box, '0x', 2n * 10n ** 15n);
  const tiny = await td.tideInboxState({ root, nodes, slot: id });
  console.log(`${slot.name}: an address paid 0.002 ETH reads ${num(tiny.waiting[0]?.held ?? 0)}, too small ${tiny.waiting[0]?.small}; the relay asks ${num(tiny.tip)}`);
  await send('0x' + '76'.repeat(20), box, '0x', 5n * 10n ** 16n);
  const plainly = BigInt((await td.tideInboxBox({ nodes, slot: id, address: box })).held);
  // Not out of the pool itself: that would move the price it is judged by.
  await rpc('anvil_dealERC20', [box, slot.token, hex(some)]);
  const look = await td.tideInboxBox({ nodes, slot: id, address: box }), inbox = await td.tideInboxState({ root, nodes, slot: id }), w = inbox.waiting[0];
  if (!look.ready || BigInt(look.held) <= plainly) bad(`${slot.name}: the token paid in is not counted`);
  if (inbox.waiting.length !== 1 || w.address !== box || w.small || inbox.next.address === box) bad(`${slot.name}: what arrived is not offered: ${JSON.stringify(inbox).slice(0, 200)}`);
  if (BigInt(w.held) < 45n * 10n ** 15n) bad(`${slot.name}: 0.052 ETH reads as ${num(w.held)}`);
  if (await td.tideInboxStart({ root, nodes, slot: id, n: w.n, maxTip: '1' }).then(() => true, (e) => e.name !== 'RelayMore')) bad(`${slot.name}: a dearer relay is not refused`);
  const f = await td.tideInboxStart({ root, nodes, slot: id, n: w.n, maxTip: inbox.tipMost });
  const kept = await td.tideInboxGo();
  if (kept.reclaim.refund.toLowerCase().slice(-40) !== box.slice(2)) bad(`${slot.name}: a refused deposit would not come back to its address`);
  const asks = await (await fetch('https://api.tacit.finance/tide-move/' + (id === 1 ? 'quote' : 'quote-' + id))).json();
  relayed = async (data) => {
    if (await send('0x' + '75'.repeat(20), td.__test.DEP.boxes, data).then((x) => x.status === '0x1', () => false)) bad(`${slot.name}: anyone can finish it and take the tip`);
    const x = await send(asks.relay, td.__test.DEP.boxes, data);
    if (x.status !== '0x1') {
      const e = await (await real(node, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_call', params: [{ from: asks.relay, to: td.__test.DEP.boxes, data }, 'latest'] }) })).json();
      console.error('refused: ' + JSON.stringify(e.error).slice(0, 300) + ' chain ahead by ' + (Number((await rpc('eth_getBlockByNumber', ['latest', false])).timestamp) - Math.floor(Date.now() / 1000)) + 's');
    }
    return { id: 'x', state: x.status === '0x1' ? 'mined' : 'reverted', txHash: x.transactionHash, gas: Number(x.gasUsed) };
  };
  if (!(await td.tideInboxSend()).sent) bad(`${slot.name}: the finish did not land: ${JSON.stringify(finished)}`);
  const after = await td.tideInboxBox({ nodes, slot: id, address: box });
  if (after.ready || !after.created) bad(`${slot.name}: a finished address still offers ${num(after.held)}`);
  if (!(await td.tideReclaimCall({ nodes, reclaim: kept.reclaim })).held) bad(`${slot.name}: the pool holds no such deposit`);
  if ((await td.tideInboxState({ root, nodes, slot: id })).waiting.length) bad(`${slot.name}: a finished address is offered again`);
  console.log(`${slot.name}: an address holding ${num(w.held)} ETH's worth became a share worth ${num(f.worth)}, relay ${num(f.tip)}, fee ${num(f.fee)}; gas ${finished.gas.toLocaleString('en')}`);
}
console.log('tide-fork: ok');
process.exit(0);
