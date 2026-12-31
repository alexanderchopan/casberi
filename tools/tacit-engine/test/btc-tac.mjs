// TAC on Bitcoin, read only (src/btc-tac.js), checked three ways.
//   node test/btc-tac.mjs           the first two, no network
//   node test/btc-tac.mjs --live    and the third, on public data
// 1. Notes made by TACIT'S OWN code (btc-tac-vectors.json, from
//    test/btc-tac-vectors.mjs) open to the amount and blinding Tacit's code
//    gave them, and to nothing with another key.
// 2. The whole read against a set made here: a note counts only when the set
//    Ethereum attests holds it at that commitment; one changed, missing,
//    bound or unattested is never added.
// 3. Live: Tacit's real set rebuilds to the digest the pool on Ethereum
//    holds, and real TAC transfers on Bitcoin decode to commitments that set
//    holds at their outpoints. No key and no address of anyone's is used.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { secp, keccak_256, sha256, hexToBytes, bytesToHex } from '../vendor/dapp/vendor/tacit-deps.min.js';
import { makeConfidentialPool } from '../vendor/dapp/confidential-pool.js';
import { loadTrackedNotes } from '../vendor/dapp/tracked-notes.js';
import { CONFIDENTIAL_DEPLOYMENTS } from '../vendor/dapp/confidential-deployments.js';
import { openNote, bitcoinTac, bitcoinAddress, commitmentHash, envelopeOf, decodeTransfer, bytesToPoint, TAC_ASSET, MOST_OUTPUTS, tokenNames, assetIdFor } from '../src/btc-tac.js';

const here = dirname(fileURLToPath(import.meta.url));
const { vectors, addresses } = JSON.parse(readFileSync(join(here, 'btc-tac-vectors.json'), 'utf8'));
let failed = 0;
const check = (ok, what) => { if (!ok) { failed += 1; console.error('✗ ' + what); } else console.log('✓ ' + what); };
const priv = (v) => hexToBytes(v.priv);
const txOf = (v) => (id) => { const t = [v.tx, ...(v.others ?? [])].find((x) => x.txid === id); return t ? Promise.resolve(t) : Promise.reject(new Error('no such transaction')); };

// 1. Tacit's notes
for (const v of vectors) {
  const got = await openNote({ tx: v.tx, vout: v.vout, priv: priv(v), fetchTx: txOf(v) });
  if (!v.expect) { check(got === null, `${v.name}: not opened`); continue; }
  check(!!got && got.amount === BigInt(v.expect.amount) && got.blinding === BigInt(v.expect.blinding) && got.asset === v.expect.asset
    && commitmentHash(got.amount, got.blinding) === v.expect.commitmentHash, `${v.name}: Tacit's amount, blinding and commitment`);
}
for (const a of addresses) check(bitcoinAddress(hexToBytes(a.priv)) === a.address, `address ${a.address.slice(0, 12)}… as Tacit's page makes it`);
// The known key and address of the Bitcoin address standard's own example.
check(bitcoinAddress(hexToBytes('0000000000000000000000000000000000000000000000000000000000000001')) === 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4', 'address of key 1 is the standard\'s example');

// 2. The whole read, against a set made here
const pool = makeConfidentialPool({ secp, keccak256: keccak_256, sha256 });
const rev = (h) => h.match(/../g).reverse().join('');
const word = (n) => '0x' + BigInt(n).toString(16).padStart(64, '0');
function setOf(entries) {           // [{ txid, vout, hash, asset, bound }] → what Tacit's server answers, and the digest Ethereum would hold
  const liveTriples = entries.map((e) => [pool.outpointKey('0x' + rev(e.txid), e.vout), '0x' + e.hash, '0x' + e.asset, word(0), e.bound ? 1 : 0]);
  const set = pool.makeLiveUtxoSet(); set.load(liveTriples);
  const parts = Array.from({ length: 13 }, (_, i) => word(i + 100));
  parts[4] = set.root(); parts[5] = word(set.len());
  const bytes = new Uint8Array(parts.length * 32);
  parts.forEach((w, i) => bytes.set(hexToBytes(w.slice(2).padStart(64, '0')), i * 32));
  return { live: { height: 900000, parts, liveTriples }, digest: '0x' + bytesToHex(keccak_256(bytes)) };
}
const mine = vectors.find((v) => v.name === 'transfer · received'), key = priv(mine);
const address = bitcoinAddress(key);
const other = vectors.find((v) => v.name === 'transfer of another asset · received');
const run = async ({ entries, utxos = [{ txid: mine.tx.txid, vout: 0 }], digest = null, txs = [mine.tx], k = key }) => {
  const s = setOf(entries);
  return bitcoinTac({ priv: k,
    explorer: async (path) => { if (path.startsWith('/address/')) return utxos; const t = txs.find((x) => path === '/tx/' + x.txid); if (!t) throw new Error('404'); return t; },
    live: async () => s.live, attested: async () => digest ?? s.digest });
};
const entry = { txid: mine.tx.txid, vout: 0, hash: mine.expect.commitmentHash, asset: TAC_ASSET, bound: false };
let r = await run({ entries: [entry] });
check(r.address === address && r.units === BigInt(mine.expect.amount) && r.notes === 1 && r.unverified === 0n && r.attested, 'a note the attested set holds is counted');
r = await run({ entries: [{ ...entry, hash: 'ab'.repeat(32) }] });
check(r.units === 0n && r.unverified === BigInt(mine.expect.amount) && r.unverifiedNotes === 1, 'the same note at another commitment in the set is not counted');
r = await run({ entries: [{ ...entry, vout: 1 }] });
check(r.units === 0n && r.unverifiedNotes === 1, 'a note the set does not hold is not counted');
r = await run({ entries: [{ ...entry, asset: other.expect.asset }] });
check(r.units === 0n && r.unverifiedNotes === 1, 'a note the set holds as another asset is not counted');
r = await run({ entries: [{ ...entry, bound: true }] });
check(r.units === 0n && r.unverifiedNotes === 1, 'a note the set holds bound to another chain is not counted');
r = await run({ entries: [entry], digest: '0x' + 'cd'.repeat(32) });
check(r.units === 0n && !r.attested && r.unverifiedNotes === 1, 'a set Ethereum does not attest counts nothing');
r = await run({ entries: [{ txid: other.tx.txid, vout: 0, hash: other.expect.commitmentHash, asset: other.expect.asset, bound: false }], utxos: [{ txid: other.tx.txid, vout: 0 }], txs: [other.tx], k: priv(other) });
check(r.units === 0n && r.unverified === 0n && r.unread === 0, 'another asset is not TAC');
r = await run({ entries: [entry], k: hexToBytes(vectors.find((v) => v.name === 'transfer · another key').priv) });
check(r.units === 0n && r.unverified === 0n && r.unread === 1, 'a TAC note in the set this key cannot open is said, not counted');
r = await run({ entries: [entry], utxos: [] });
check(r.units === 0n && r.notes === 0 && r.attested, 'an address with nothing holds nothing');
// Every other Tacit token, by the same checks
const otherEntry = { txid: other.tx.txid, vout: 0, hash: other.expect.commitmentHash, asset: other.expect.asset, bound: false };
const otherRun = (entries) => run({ entries, utxos: [{ txid: other.tx.txid, vout: 0, value: 546, status: { confirmed: true } }], txs: [other.tx], k: priv(other) });
r = await otherRun([otherEntry]);
check(r.units === 0n && r.others.length === 1 && r.others[0].asset === other.expect.asset && r.others[0].units === BigInt(other.expect.amount) && r.sats === 0n, 'another token the set holds is counted as itself, and its output is not bitcoin');
r = await otherRun([{ ...otherEntry, hash: 'ab'.repeat(32) }]);
check(r.others.length === 0, 'another token at another commitment is not counted');
r = await otherRun([{ ...otherEntry, asset: TAC_ASSET }]);
check(r.others.length === 0 && r.units === 0n, 'another token the set holds as TAC is not counted as either');
// The bitcoin at the address
const plain = { txid: '11'.repeat(32), status: { confirmed: true }, vin: [{ witness: ['aa', 'bb'] }], vout: [] };
r = await run({ entries: [entry], utxos: [{ txid: mine.tx.txid, vout: 0, value: 546, status: { confirmed: true } }, { txid: plain.txid, vout: 0, value: 5000, status: { confirmed: true } }, { txid: plain.txid, vout: 1, value: 700, status: { confirmed: false } }], txs: [mine.tx, plain] });
check(r.sats === 5000n && r.units === BigInt(mine.expect.amount), 'bitcoin is what confirmed outputs with no note hold; a note\'s own output and an unconfirmed one are left out');
r = await run({ entries: [], utxos: [{ txid: mine.tx.txid, vout: 0, value: 546, status: { confirmed: true } }, { txid: mine.tx.txid, vout: 3, value: 900, status: { confirmed: true } }], txs: [mine.tx] });
check(r.sats === 900n, 'an output of a Tacit transaction that carries no note is bitcoin when the set is checked');
r = await run({ entries: [], digest: '0x' + 'cd'.repeat(32), utxos: [{ txid: mine.tx.txid, vout: 3, value: 900, status: { confirmed: true } }, { txid: plain.txid, vout: 0, value: 5000, status: { confirmed: true } }], txs: [mine.tx, plain] });
check(r.sats === 5000n, 'with no checked set, only a transaction that is not Tacit\'s counts as bitcoin');
// A token's name, read from Bitcoin
const etches = JSON.parse(readFileSync(new URL('./btc-etch.json', import.meta.url), 'utf8'));
const TETH = '3cba71e1114af183cdeacc6b8457a474d17529fd28704480ca799d0d03126f34';
const etchOf = async (path) => etches.find((x) => path === '/tx/' + x.txid);
check(assetIdFor(etches[1].txid, 0) === TAC_ASSET && assetIdFor(etches[0].txid, 0) === TETH, 'a token\'s id is the hash of the output that made it');
let names = await tokenNames({ tokens: [{ asset: TETH, etchTxid: etches[0].txid, etchVout: 0 }, { asset: TAC_ASSET, etchTxid: etches[1].txid, etchVout: 0 }], explorer: etchOf });
check(names.length === 2 && names[0].ticker === 'tETH' && names[0].decimals === 8 && names[1].ticker === 'TAC' && names[1].decimals === 8, 'the name and decimals are read from the transaction that made the token');
names = await tokenNames({ tokens: [{ asset: TETH, etchTxid: etches[1].txid, etchVout: 0 }, { asset: TETH, etchTxid: etches[0].txid, etchVout: 1 }], explorer: etchOf });
check(names.length === 0, 'a token pointed at a transaction that did not make it has no name');
names = await tokenNames({ tokens: [{ asset: TETH, etchTxid: etches[0].txid, etchVout: 0 }], explorer: async () => ({ ...etches[0], status: { confirmed: false } }) });
check(names.length === 0, 'a name from an unconfirmed transaction is not taken');
let threw = null;
try { await run({ entries: [entry], utxos: Array.from({ length: MOST_OUTPUTS + 1 }, (_, i) => ({ txid: mine.tx.txid, vout: i })) }); } catch (e) { threw = e.name; }
check(threw === 'TooMany', 'an address with too many outputs is refused, nothing counted');
threw = null;
try { await run({ entries: [entry], txs: [] }); } catch (e) { threw = String(e.message); }
check(threw === '404', 'a transaction the explorer will not give stops the read, so nothing is left out unsaid');

// 3. Live
if (process.argv.includes('--live')) {
  const json = async (url, init) => { const res = await fetch(url, init); if (!res.ok) throw new Error(`${new URL(url).host} answered ${res.status}`); return res.json(); };
  const deployed = CONFIDENTIAL_DEPLOYMENTS.mainnet.pool;
  const selector = '0x' + bytesToHex(keccak_256(new TextEncoder().encode('attestedReflectionDigest()'))).slice(0, 8);
  const tracked = await loadTrackedNotes({ pool, keccak256: keccak_256,
    fetchLive: () => json('https://api.tacit.finance/reflection/live?network=mainnet'),
    attestedDigest: async () => (await json('https://ethereum-rpc.publicnode.com', { method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_call', params: [{ to: deployed, data: selector }, 'latest'] }) })).result });
  check(tracked.size > 0, `Tacit's live set (${tracked.size} notes, Bitcoin block ${tracked.height}) is the one the pool on Ethereum attests`);
  const recent = (await json('https://api.tacit.finance/recent-cxfer-txids?network=mainnet')).entries.filter((e) => e.aid === TAC_ASSET);
  let held = 0, matched = 0, decoded = 0;
  // Oldest first: the newest are not in the set yet. Enough is a dozen held outputs.
  // The cap covers all the feed answers (200): on a quiet week the oldest 80 are mostly spent.
  let asked = 0;
  for (const e of recent.reverse()) {
    if (held >= 12 || asked >= 200) break;
    asked += 1;
    let tx;
    try { tx = await json('https://mempool.space/api/tx/' + e.txid); } catch { continue; }
    const env = envelopeOf(tx), d = env && decodeTransfer(env.payload);
    if (!d || bytesToHex(d.assetId) !== TAC_ASSET) continue;
    decoded += 1;
    d.outputs.forEach((o, vout) => {
      const t = tracked.get(e.txid, vout);
      if (!t) return;                // spent since, or newer than the set
      held += 1;
      const a = bytesToPoint(o.commitment).toAffine(), be = (n) => n.toString(16).padStart(64, '0');
      if (t.asset === TAC_ASSET && t.commitmentHash === bytesToHex(keccak_256(hexToBytes(be(a.x) + be(a.y))))) matched += 1;
    });
  }
  check(decoded >= 5, `${decoded} of ${asked} recent TAC transfers on Bitcoin decode`);
  check(held >= 3 && matched === held, `${matched} of the ${held} of their outputs the attested set holds are there at the commitment read from Bitcoin`);
}
console.log(failed ? `${failed} FAILED` : 'ok');
process.exit(failed ? 1 : 0);
