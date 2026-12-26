// TAC held on Bitcoin, read only.
//
// Tacit's first home is Bitcoin: a TAC note rides on a small output at the
// key's own Bitcoin address, its amount hidden in a commitment. This reads
// what that address holds and adds it up. It signs nothing and builds no
// transaction: nothing here can move a note or a satoshi.
//
// What counts. A note is added to the balance only when all three hold:
//   1. the output is unspent at the address (a public Bitcoin explorer);
//   2. the key opens it: the amount and blinding it derives rebuild a
//      commitment;
//   3. that commitment, at that outpoint, as TAC, is in Tacit's set of live
//      notes, and the set is the one the pool on Ethereum has attested
//      (`loadTrackedNotes`, Tacit's own check).
// So neither the explorer nor Tacit's server can add to the figure: a note
// either hashes to an entry the Ethereum contract stands behind or is left
// out. A note the key opens that is not in the set is reported apart, as
// `unverified`, and never added. Either source can still hide a note, which
// makes the figure too small, never too large.
//
// The primitives below are Tacit's, from its page script (dapp/tacit.js),
// which is one file for the browser and cannot be imported; the test
// (test/btc-tac.mjs) runs each against Tacit's own source.
import { secp, sha256, ripemd160, keccak_256, hmac, hexToBytes, bytesToHex, concatBytes, bech32 } from '../vendor/dapp/vendor/tacit-deps.min.js';
import { makeNoteOpener } from '../vendor/dapp/note-opening.js';
import { loadTrackedNotes } from '../vendor/dapp/tracked-notes.js';
import { makeConfidentialPool } from '../vendor/dapp/confidential-pool.js';

export const TAC_ASSET = 'f0bbe868af10c6c67652a99709bf32048d1aa7194efe3e9a1ef1bde43f94762b';
// More outputs than this at one address is not a person's TAC: the read stops
// and says so, and counts nothing.
export const MOST_OUTPUTS = 300;

const N = 0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141n;
const text = (s) => new TextEncoder().encode(s);
const u32le = (n) => { const b = new Uint8Array(4); new DataView(b.buffer).setUint32(0, n >>> 0, true); return b; };
const reverseBytes = (b) => Uint8Array.from(b).reverse();
const toBig = (b) => BigInt('0x' + bytesToHex(b));
const modN = (x) => ((x % N) + N) % N;

// The second generator: the first x on the curve from a fixed seed.
const H = (() => {
  const seed = sha256(text('tacit-generator-H-v1'));
  for (let i = 0; i < 256; i++) {
    try {
      const p = secp.ProjectivePoint.fromHex(bytesToHex(concatBytes(new Uint8Array([2]), sha256(concatBytes(seed, new Uint8Array([i]))))));
      if (!p.equals(secp.ProjectivePoint.ZERO)) return p;
    } catch {}
  }
  throw new Error('no generator');
})();

export function pedersenCommit(amount, blinding) {
  const a = modN(BigInt(amount)), r = modN(BigInt(blinding)), Z = secp.ProjectivePoint.ZERO;
  return (a === 0n ? Z : H.multiply(a)).add(r === 0n ? Z : secp.ProjectivePoint.BASE.multiply(r));
}
export function bytesToPoint(b) {
  if (!b || b.length !== 33 || (b[0] !== 2 && b[0] !== 3)) throw new Error('not a compressed point');
  return secp.ProjectivePoint.fromHex(bytesToHex(b));
}
const sharedSeed = (priv, pub) => { bytesToPoint(pub); return sha256(secp.getSharedSecret(priv, pub).slice(1)); };
export const deriveBlinding = (priv, pub, anchor, vout) => toBig(hmac(sha256, sharedSeed(priv, pub), concatBytes(text('tacit-blind-v1'), anchor, u32le(vout)))) % N;
export const deriveChangeBlinding = (priv, anchor, vout) => toBig(hmac(sha256, priv, concatBytes(text('tacit-change-v1'), anchor, u32le(vout)))) % N;
export const deriveAmountKeystreamECDH = (priv, pub, anchor, vout) => hmac(sha256, sharedSeed(priv, pub), concatBytes(text('tacit-amount-v1'), anchor, u32le(vout))).slice(0, 8);
export const deriveAmountKeystreamSelf = (priv, anchor, vout) => hmac(sha256, priv, concatBytes(text('tacit-amount-self-v1'), anchor, u32le(vout))).slice(0, 8);
export const deriveMintBlinding = (priv, anchor) => toBig(hmac(sha256, priv, concatBytes(text('tacit-mint-blind-v1'), anchor))) % N;
export const deriveMintAmountKeystream = (priv, anchor) => hmac(sha256, priv, concatBytes(text('tacit-mint-amount-v1'), anchor)).slice(0, 8);
export function decryptAmount(ct, ks) {
  let n = 0n;
  for (let i = 7; i >= 0; i--) n = (n << 8n) | BigInt(ct[i] ^ ks[i]);
  return n;
}

// A Tacit envelope in a witness script:
//   <32-byte key> CHECKSIG FALSE IF "TACIT" <version 1> <payload…> ENDIF
export function decodeEnvelopeScript(s) {
  if (!s || s.length < 36 || s[0] !== 32 || s[33] !== 0xac || s[34] !== 0x00 || s[35] !== 0x63) return null;
  let p = 36, ended = false;
  const pushes = [];
  while (p < s.length) {
    const op = s[p++];
    if (op === 0x68) { ended = true; break; }
    let len;
    if (op >= 1 && op <= 75) len = op;
    else if (op === 0x4c) { if (p + 1 > s.length) return null; len = s[p]; p += 1; }
    else if (op === 0x4d) { if (p + 2 > s.length) return null; len = s[p] | (s[p + 1] << 8); p += 2; }
    else return null;
    if (p + len > s.length) return null;
    pushes.push(s.slice(p, p + len)); p += len;
  }
  if (!ended || p !== s.length || pushes.length < 3) return null;
  if (bytesToHex(pushes[0]) !== bytesToHex(text('TACIT')) || pushes[1].length !== 1 || pushes[1][0] !== 1) return null;
  const payload = concatBytes(...pushes.slice(2));
  return payload.length ? { signingPubXonly: s.slice(1, 33), opcode: payload[0], payload } : null;
}

export const T_CXFER_BPP = 0x22, T_CXFER = 0x23, T_MINT = 0x24, T_PMINT = 0x28, T_CXFER_BOUND = 0x39;

// A transfer: [opcode][bound: 32-byte chain binding][asset 32][kernel sig 64]
// [n][n × (commitment 33, encrypted amount 8)][proof length 2][proof].
export function decodeTransfer(payload) {
  if (!payload || ![T_CXFER, T_CXFER_BPP, T_CXFER_BOUND].includes(payload[0])) return null;
  let p = payload[0] === T_CXFER_BOUND ? 33 : 1;
  if (payload.length < p + 32 + 64 + 1 + 41 + 2) return null;
  const assetId = payload.slice(p, p + 32); p += 32 + 64;
  const n = payload[p++];
  if (![1, 2, 4, 8].includes(n)) return null;
  const outputs = [];
  for (let i = 0; i < n; i++) {
    if (p + 41 > payload.length) return null;
    outputs.push({ commitment: payload.slice(p, p + 33), encryptedAmount: payload.slice(p + 33, p + 41) }); p += 41;
  }
  if (p + 2 > payload.length || p + 2 + (payload[p] | (payload[p + 1] << 8)) !== payload.length) return null;
  return { assetId, outputs };
}
// A public mint says its amount and blinding in the open.
export function decodePublicMint(payload) {
  if (!payload || payload.length !== 138 || payload[0] !== T_PMINT) return null;
  const amount = toBig(reverseBytes(payload.slice(98, 106))), blinding = payload.slice(106, 138);
  if (amount <= 0n || amount >= (1n << 64n) || blinding.every((b) => b === 0)) return null;
  return { assetId: payload.slice(1, 33), commitment: payload.slice(65, 98), amount, blinding: toBig(blinding) };
}
export function decodeMint(payload) {
  if (!payload || payload.length < 172 || payload[0] !== T_MINT) return null;
  const proof = payload[106] | (payload[107] << 8);
  if (108 + proof + 64 !== payload.length) return null;
  return { assetId: payload.slice(1, 33), commitment: payload.slice(65, 98), encryptedAmount: payload.slice(98, 106) };
}

// Who sent to this key: a P2WPKH input shows its key; a Taproot key spend's
// is the output it spends.
export function firstInputSenderKey(vin) {
  const w = (vin && vin.witness) || [];
  if (w.length === 2 && w[1].length === 66) return w[1];
  if (!(w.length === 1 && (w[0].length === 128 || w[0].length === 130))) return null;
  const spk = String((vin.prevout && vin.prevout.scriptpubkey) || '').toLowerCase();
  return /^5120[0-9a-f]{64}$/.test(spk) ? '02' + spk.slice(4) : null;
}

const openTransfer = makeNoteOpener({
  hexToBytes, concatBytes, reverseBytes, decodeEnvelopeScript,
  decodePayload: (opcode, payload) => decodeTransfer(payload),
  deriveAmountKeystreamECDH, deriveAmountKeystreamSelf, decryptAmount, deriveBlinding, deriveChangeBlinding, pedersenCommit, bytesToPoint,
  firstInputSenderKey,
});

export function envelopeOf(tx) {
  const w = tx?.vin?.[0]?.witness;
  if (!Array.isArray(w) || w.length < 3) return null;
  try { return decodeEnvelopeScript(hexToBytes(w[1])); } catch { return null; }
}

// The amount and blinding of output `vout` of `tx`, for this key; null when
// the key does not open it or the kind is one this does not read. `fetchTx`
// is asked only for a mint, whose anchor is its commit transaction's input.
export async function openNote({ tx, vout, priv, fetchTx }) {
  const env = envelopeOf(tx);
  if (!env) return null;
  const fits = (amount, blinding, commitment) => { try { return pedersenCommit(amount, blinding).equals(bytesToPoint(commitment)); } catch { return false; } };
  if (env.opcode === T_CXFER || env.opcode === T_CXFER_BPP || env.opcode === T_CXFER_BOUND) {
    const o = openTransfer({ tx, vout, walletPriv: priv });
    return o ? { amount: o.amount, blinding: o.blinding, asset: bytesToHex(o.assetId), opcode: env.opcode } : null;
  }
  if (env.opcode === T_PMINT && vout === 0) {
    const d = decodePublicMint(env.payload);
    return d && fits(d.amount, d.blinding, d.commitment) ? { amount: d.amount, blinding: d.blinding, asset: bytesToHex(d.assetId), opcode: env.opcode } : null;
  }
  if (env.opcode === T_MINT && vout === 0) {
    const d = decodeMint(env.payload);
    const commit = d && await fetchTx(tx.vin[0].txid).catch(() => null);
    const ci = commit?.vin?.[0];
    if (!ci) return null;
    const anchor = concatBytes(reverseBytes(hexToBytes(ci.txid)), u32le(ci.vout));
    const amount = decryptAmount(d.encryptedAmount, deriveMintAmountKeystream(priv, anchor));
    const blinding = deriveMintBlinding(priv, anchor);
    return fits(amount, blinding, d.commitment) ? { amount, blinding, asset: bytesToHex(d.assetId), opcode: env.opcode } : null;
  }
  return null;
}

export const bitcoinAddress = (priv) => bech32.encode('bc', [0, ...bech32.toWords(ripemd160(sha256(secp.getPublicKey(priv, true))))]);

// keccak(x ‖ y) of a commitment: how the attested set names a note's value.
export function commitmentHash(amount, blinding) {
  const a = pedersenCommit(amount, blinding).toAffine(), be = (n) => n.toString(16).padStart(64, '0');
  return bytesToHex(keccak_256(hexToBytes(be(a.x) + be(a.y))));
}

// → { address, units, notes, unverified, unverifiedNotes, unread, attested, height, sats, others }
//   units        TAC (8 decimals) in notes that pass all three checks
//   unverified   TAC the key opens that the attested set does not hold (yet):
//                just arrived, or not a valid note. Never part of `units`.
//   unread       outputs the set holds as TAC that this key's reading could
//                not open (a kind of note not read here)
//   attested     false when the set could not be checked against Ethereum:
//                then no token is counted
//   sats         bitcoin in confirmed outputs that carry no Tacit note: an
//                output the set holds, or one the key opens, is a note's own
//                and is never counted as bitcoin
//   others       every other Tacit token held, by the same three checks:
//                [{ asset, units, notes }]
// `explorer(path)` answers a public Bitcoin explorer's JSON; `live()` Tacit's
// live set; `attested()` the digest the pool on Ethereum holds.
export async function bitcoinTac({ priv, explorer, live, attested }) {
  const address = bitcoinAddress(priv);
  const utxos = await explorer(`/address/${address}/utxo`);
  if (!Array.isArray(utxos)) throw Object.assign(new Error('the explorer did not list the address'), { name: 'Explorer' });
  const none = { address, units: 0n, notes: 0, unverified: 0n, unverifiedNotes: 0, unread: 0, attested: true, height: 0, sats: 0n, others: [] };
  if (!utxos.length) return none;
  if (utxos.length > MOST_OUTPUTS) throw Object.assign(new Error(`the address holds ${utxos.length} outputs`), { name: 'TooMany' });
  let tracked = null;
  try { tracked = await loadTrackedNotes({ pool: makeConfidentialPool({ secp, keccak256: keccak_256, sha256 }), keccak256: keccak_256, fetchLive: live, attestedDigest: attested }); } catch { tracked = null; }
  const txs = new Map();
  const fetchTx = (id) => { if (!txs.has(id)) txs.set(id, explorer(`/tx/${id}`)); return txs.get(id); };
  const out = { ...none, attested: !!tracked, height: tracked?.height ?? 0 };
  const others = new Map();
  const one = async (u) => {
    const t = tracked?.get(u.txid, u.vout) ?? null;
    const tx = await fetchTx(u.txid);
    const note = await openNote({ tx, vout: u.vout, priv, fetchTx });
    if (!note) {
      if (t) { if (t.asset === TAC_ASSET) out.unread += 1; return; }
      // No note here. With no checked set to say so, only a transaction that
      // is not Tacit's at all is plain bitcoin.
      if (u.status?.confirmed && (tracked || !envelopeOf(tx))) out.sats += BigInt(u.value ?? 0);
      return;
    }
    // A note bound to another chain is credited only as Tacit's own wallet
    // does: bound by a bound transfer, with no auth key, at an address with
    // no Taproot key (this one is P2WPKH).
    const boundOk = !!t && t.bound && note.opcode === T_CXFER_BOUND && /^0{64}$/.test(t.authKey || '');
    const bound = !!t && (t.bound || note.opcode === T_CXFER_BOUND) && !boundOk;
    const held = t && !bound && t.asset === note.asset && t.commitmentHash === commitmentHash(note.amount, note.blinding);
    if (note.asset !== TAC_ASSET) {
      if (!held) return;
      const o = others.get(note.asset) ?? { asset: note.asset, units: 0n, notes: 0 };
      o.units += note.amount; o.notes += 1; others.set(note.asset, o);
      return;
    }
    if (held) { out.units += note.amount; out.notes += 1; }
    else { out.unverified += note.amount; out.unverifiedNotes += 1; }
  };
  for (let i = 0; i < utxos.length; i += 6) await Promise.all(utxos.slice(i, i + 6).map(one));
  out.others = [...others.values()].sort((a, b) => (a.asset < b.asset ? -1 : 1));
  return out;
}

// A token's id is the hash of the output that made it.
export function assetIdFor(etchTxid, etchVout) {
  return bytesToHex(sha256(concatBytes(reverseBytes(hexToBytes(etchTxid)), u32le(etchVout))));
}

export const T_CETCH = 0x21, T_PETCH = 0x27;
// The name and decimals a token was made with, read from the transaction
// that made it: [opcode][ticker length 1][ticker 1–16][decimals 1]…
export function decodeEtch(payload) {
  if (!payload || payload.length < 4 || (payload[0] !== T_CETCH && payload[0] !== T_PETCH)) return null;
  const n = payload[1];
  if (n < 1 || n > 16 || payload.length < 3 + n) return null;
  let ticker;
  try { ticker = new TextDecoder('utf-8', { fatal: true }).decode(payload.slice(2, 2 + n)); } catch { return null; }
  const decimals = payload[2 + n];
  return decimals > 8 ? null : { ticker, decimals };
}

// The name of each token, taken from Bitcoin and not from anyone's word:
// `etch` is where Tacit says the token was made, believed only when it
// hashes to the token's id; the name is then read off that transaction.
// → [{ asset, ticker, decimals }], a token that does not check out left out.
export async function tokenNames({ tokens, explorer }) {
  const out = [];
  for (const k of tokens) {
    try {
      if (assetIdFor(k.etchTxid, k.etchVout) !== k.asset) continue;
      const tx = await explorer(`/tx/${k.etchTxid}`);
      if (tx?.txid !== k.etchTxid || !tx?.status?.confirmed) continue;
      const made = decodeEtch(envelopeOf(tx)?.payload);
      if (made) out.push({ asset: k.asset, ...made });
    } catch { /* left out */ }
  }
  return out;
}
