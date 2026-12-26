// Makes test/btc-tac-vectors.json from TACIT'S OWN code, so src/btc-tac.js is
// checked against what Tacit's page does and not against itself.
//   node test/btc-tac-vectors.mjs <path to Tacit's dapp/tacit.js>
// Tacit's page script cannot be imported (it is the whole page), so the
// declarations named below are lifted out of it, unchanged, into a module;
// that module builds notes as Tacit's wallet would and says what they open to.
// The keys are fixed test keys, made here; none holds anything.
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const src = process.argv[2];
if (!src) { console.error('usage: node test/btc-tac-vectors.mjs <dapp/tacit.js>'); process.exit(2); }
const page = readFileSync(src);
const lines = page.toString('utf8').split('\n');
const NAMES = ['SECP_N', 'N_BITS', 'BLIND_DOMAIN', 'deriveH', 'H', 'G', 'ZERO', 'modN', 'pedersenCommit', 'pointToBytes', 'bytesToPoint',
  'bytes32ToBigint', 'deriveBlinding', 'CHANGE_DOMAIN', 'deriveChangeBlinding', 'MINT_BLIND_DOMAIN', 'MINT_AMOUNT_DOMAIN', 'deriveMintBlinding',
  'deriveMintAmountKeystream', 'AMOUNT_DOMAIN', 'AMOUNT_SELF_DOMAIN', 'deriveAmountKeystreamECDH', 'deriveAmountKeystreamSelf', 'encryptAmount',
  'decryptAmount', 'ENVELOPE_MAGIC', 'ENVELOPE_VERSION', 'MAX_SCRIPT_PUSH', 'OP_FALSE', 'OP_IF', '_encodePush', 'encodeEnvelopeScript',
  'decodeEnvelopeScript', 'T_CXFER_BPP', 'T_CXFER', 'T_MINT', 'T_PMINT', 'T_CXFER_BOUND', 'encodeCXferPayload', 'decodeCXferPayload',
  'decodeCXferBoundPayload', 'encodeCXferBppPayload', 'decodeCXferBppPayload', 'encodeCMintPayload', 'decodeCMintPayload', 'encodeCPmintPayload',
  'decodeCPmintPayload', 'reverseBytes', 'hash160'];
let code = "import { secp, sha256, ripemd160, keccak_256, hmac, hexToBytes, bytesToHex, concatBytes, bech32 } from '" +
  pathToFileURL(join(here, '../vendor/dapp/vendor/tacit-deps.min.js')).href + "';\n";
for (const name of NAMES) {
  const at = lines.findIndex((l) => l.startsWith(`function ${name}(`) || l.startsWith(`const ${name} =`) || l.startsWith(`const ${name},`) || l.startsWith(`const ${name} `));
  if (at < 0) throw new Error(`Tacit's page no longer declares ${name}`);
  let end = at;
  if (!/;\s*(\/\/.*)?$/.test(lines[at]) || lines[at].startsWith('function ')) while (!/^\};?$/.test(lines[end])) end += 1;
  code += lines.slice(at, end + 1).join('\n') + '\n';
}
code += 'export { ' + NAMES.filter((n) => !['OP_FALSE', 'OP_IF'].includes(n)).join(', ') + ', secp, sha256, keccak_256, hexToBytes, bytesToHex, concatBytes, bech32 };\n';
const dir = mkdtempSync(join(tmpdir(), 'tacit-oracle-'));
writeFileSync(join(dir, 'oracle.mjs'), code);
const T = await import(pathToFileURL(join(dir, 'oracle.mjs')).href);

const hex = T.bytesToHex, bytes = T.hexToBytes;
const key = (label) => T.sha256(new TextEncoder().encode('casberi-test-key:' + label));       // a fixed test key
const pub = (k) => T.secp.getPublicKey(k, true);
const u32 = (n) => { const b = new Uint8Array(4); new DataView(b.buffer).setUint32(0, n, true); return b; };
const id = (label) => hex(T.sha256(new TextEncoder().encode('txid:' + label)));
const anchorOf = (txid, vout) => T.concatBytes(T.reverseBytes(bytes(txid)), u32(vout));
const TAC = 'f0bbe868af10c6c67652a99709bf32048d1aa7194efe3e9a1ef1bde43f94762b';
const OTHER = hex(T.sha256(new TextEncoder().encode('another asset')));
const chash = (amount, blinding) => { const a = T.pedersenCommit(amount, blinding).toAffine(), be = (n) => n.toString(16).padStart(64, '0'); return hex(T.keccak_256(bytes(be(a.x) + be(a.y)))); };
const witness0 = (payload) => ['00'.repeat(64), hex(T.encodeEnvelopeScript(pub(key('envelope')).slice(1), payload)), 'c0' + '11'.repeat(32)];
const big = (n) => '0x' + n.toString(16);
const vectors = [];

// A transfer: `to` receives `amount` at output 0, the sender keeps `change` at output 1.
function transfer({ name, kind, asset = TAC, senderKind = 'p2wpkh', amount, change }) {
  const sender = key(name + ':sender'), to = key(name + ':to');
  const input = { txid: id(name + ':in'), vout: 1 };
  const anchor = anchorOf(input.txid, input.vout);
  const r0 = T.deriveBlinding(sender, pub(to), anchor, 0), r1 = T.deriveChangeBlinding(sender, anchor, 1);
  const outputs = [
    { commitment: T.pointToBytes(T.pedersenCommit(amount, r0)), encryptedAmount: T.encryptAmount(amount, T.deriveAmountKeystreamECDH(sender, pub(to), anchor, 0)) },
    { commitment: T.pointToBytes(T.pedersenCommit(change, r1)), encryptedAmount: T.encryptAmount(change, T.deriveAmountKeystreamSelf(sender, anchor, 1)) },
  ];
  const body = { assetId: bytes(asset), kernelSig: new Uint8Array(64).fill(7), outputs, rangeproof: new Uint8Array(40).fill(9) };
  let payload = kind === 'bpp' ? T.encodeCXferBppPayload(body) : T.encodeCXferPayload(body);
  // Tacit's page has no encoder for a bound transfer apart from its send path: it is a transfer with the chain binding after the opcode.
  if (kind === 'bound') payload = T.concatBytes(new Uint8Array([T.T_CXFER_BOUND]), new Uint8Array(32).fill(5), payload.slice(1));
  const decoded = (kind === 'bpp' ? T.decodeCXferBppPayload : kind === 'bound' ? T.decodeCXferBoundPayload : T.decodeCXferPayload)(payload);
  if (!decoded || hex(decoded.outputs[1].commitment) !== hex(outputs[1].commitment)) throw new Error(`Tacit does not decode the ${kind} transfer made here`);
  const vin1 = senderKind === 'taproot'
    ? { ...input, witness: ['22'.repeat(64)], prevout: { scriptpubkey: '5120' + hex(pub(sender).slice(1)) } }
    : { ...input, witness: ['30'.repeat(71), hex(pub(sender))] };
  const tx = { txid: id(name), vin: [{ txid: id(name + ':commit'), vout: 0, witness: witness0(payload) }, vin1], vout: [{}, {}] };
  vectors.push({ name: name + ' · received', priv: hex(to), tx, vout: 0, expect: { amount: big(amount), blinding: big(r0), asset, commitmentHash: chash(amount, r0) } });
  vectors.push({ name: name + ' · change', priv: hex(sender), tx, vout: 1, expect: { amount: big(change), blinding: big(r1), asset, commitmentHash: chash(change, r1) } });
  vectors.push({ name: name + ' · another key', priv: hex(key(name + ':stranger')), tx, vout: 0, expect: null });
}
transfer({ name: 'transfer', kind: 'plain', amount: 1234567890n, change: 55n });
transfer({ name: 'transfer, proof of the newer kind', kind: 'bpp', amount: 99_00000000n, change: 0n });
transfer({ name: 'bound transfer', kind: 'bound', amount: 7n, change: 18446744073709551615n });
transfer({ name: 'transfer from a Taproot key', kind: 'plain', senderKind: 'taproot', amount: 4200000000n, change: 1n });
transfer({ name: 'transfer of another asset', kind: 'plain', asset: OTHER, amount: 5n, change: 6n });

{ // a public mint: amount and blinding in the open
  const amount = 100_00000000n, blinding = T.bytes32ToBigint(T.sha256(new TextEncoder().encode('pmint blinding'))) % T.SECP_N;
  const payload = T.encodeCPmintPayload({ assetId: bytes(TAC), etchTxid: T.reverseBytes(bytes(id('etch'))), commitment: T.pointToBytes(T.pedersenCommit(amount, blinding)),
    amount, blinding: bytes(blinding.toString(16).padStart(64, '0')) });
  if (!T.decodeCPmintPayload(payload)) throw new Error('Tacit does not decode the public mint made here');
  const tx = { txid: id('pmint'), vin: [{ txid: id('pmint:commit'), vout: 0, witness: witness0(payload) }], vout: [{}] };
  vectors.push({ name: 'public mint', priv: hex(key('anyone')), tx, vout: 0, expect: { amount: big(amount), blinding: big(blinding), asset: TAC, commitmentHash: chash(amount, blinding) } });
  vectors.push({ name: 'public mint · not its first output', priv: hex(key('anyone')), tx, vout: 1, expect: null });
}
{ // an issuer's mint: opened by the key that made it, anchored on its commit transaction's input
  const minter = key('minter'), amount = 31337n;
  const commitTx = { txid: id('mint:commit'), vin: [{ txid: id('mint:funding'), vout: 3, witness: [] }], vout: [{}] };
  const anchor = anchorOf(commitTx.vin[0].txid, 3), blinding = T.deriveMintBlinding(minter, anchor);
  const payload = T.encodeCMintPayload({ assetId: bytes(TAC), etchTxid: T.reverseBytes(bytes(id('etch'))), commitment: T.pointToBytes(T.pedersenCommit(amount, blinding)),
    encryptedAmount: T.encryptAmount(amount, T.deriveMintAmountKeystream(minter, anchor)), rangeproof: new Uint8Array(33).fill(4), issuerSig: new Uint8Array(64).fill(3) });
  if (!T.decodeCMintPayload(payload)) throw new Error('Tacit does not decode the mint made here');
  const tx = { txid: id('mint'), vin: [{ txid: commitTx.txid, vout: 0, witness: witness0(payload) }], vout: [{}] };
  vectors.push({ name: 'mint', priv: hex(minter), tx, others: [commitTx], vout: 0, expect: { amount: big(amount), blinding: big(blinding), asset: TAC, commitmentHash: chash(amount, blinding) } });
  vectors.push({ name: 'mint · another key', priv: hex(key('not the minter')), tx, others: [commitTx], vout: 0, expect: null });
}
const addresses = ['a', 'b'].map((l) => ({ priv: hex(key('address:' + l)), address: T.bech32.encode('bc', [0, ...T.bech32.toWords(T.hash160(pub(key('address:' + l))))]) }));
writeFileSync(join(here, 'btc-tac-vectors.json'), JSON.stringify({ from: 'dapp/tacit.js', sha256: createHash('sha256').update(page).digest('hex'), vectors, addresses }, null, 1) + '\n');
console.log(`${vectors.length} notes and ${addresses.length} addresses, from Tacit's page ${createHash('sha256').update(page).digest('hex').slice(0, 12)}…`);
