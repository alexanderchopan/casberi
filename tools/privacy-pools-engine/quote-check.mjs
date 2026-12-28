// The relayer's quote for a private send, held to what it signed. Runs the
// engine's own `prepareWithdraw` (src/engine.js) in Node, through the SDK's own
// relayer client and yield withdrawal, against a made-up relayer: no network,
// no key, no proof. An honest quote must go through as it came, and a quote
// that names one fee and signs another, or releases anything but the shares
// asked for and that fee, must be refused.
//   node quote-check.mjs [engine file]     the file is for the mutations in
//                                          scripts/privacy-engine-selftest.sh
import { pathToFileURL } from 'node:url';
import { NoteManager, NoteStatus, PAYOUT_ROUTING_ABI, PoolSessionBuilder, PoolSessionYieldWithdraw } from '@0xbow/privacy-pools-v2-sdk';
import { decodeAbiParameters, encodeAbiParameters, zeroAddress } from 'viem';

const at = (n) => `0x${n.toString(16).padStart(40, '0')}`;
const RECIPIENT = at(0x1111n), RELAYER = at(0x2222n);
const pool = (symbol, k, underlyingDecimals, native) => ({ symbol, native, share: at(k), shareDecimals: 18, underlying: at(k + 1n), underlyingDecimals, router: at(k + 2n), zap: at(k + 3n) });
const ETH = pool('WETH', 0x100n, 18, true), USDC = pool('USDC', 0x200n, 6, false);
const network = { chainId: 1, rpcUrl: 'https://rpc.invalid', aspUrl: 'https://asp.invalid', relayerUrl: 'https://relayer.invalid', relayerAddress: RELAYER,
  transferProcessor: RELAYER, withdrawProcessor: at(0x3333n), entrypoint: at(0x4444n), pool: at(0x5555n), keystore: at(0x6666n), aspRegistry: at(0x7777n), fromBlock: 1, yield: [ETH, USDC] };

// A share is worth a little over its token and both ways round down, as the
// pools' `previewDeposit` and the router's `quoteWithdraw` do.
const scale = (y) => 10n ** BigInt(18 - y.underlyingDecimals);
const toShares = (y, units) => (units * scale(y) * 1000000n) / 1003271n;
const toUnits = (y, shares) => (shares * 1003271n) / (1000000n * scale(y));

// The notes the account holds, and the session the engine asks: its proof is
// skipped, everything around it is the SDK's.
let notes = [];
NoteManager.prototype.getNotes = () => notes;
PoolSessionBuilder.prototype.create = async function create() {
  return { yieldFor: (share) => {
    const y = network.yield.find((p) => p.share === share);
    return {
      deposit: { sharesForUnderlying: async (units) => toShares(y, units) },
      withdraw: new PoolSessionYieldWithdraw({ deployment: { router: y.router, shareToken: y.share },
        orchestrator: { prepareTransact: async (p) => ({ proof: {}, notesData: [], changePendingNotes: [], spentNotes: p.inputCommitments }) },
        router: { quoteWithdraw: async (shares) => toUnits(y, shares) },
        payoutRoutingCodec: { decode: (data) => decodeAbiParameters(PAYOUT_ROUTING_ABI, data)[0] },
        addressEqualityComparator: { equals: (a, b) => a.toLowerCase() === b.toLowerCase() }, emptyAddress: zeroAddress }),
    };
  } };
};

// The relayer: `signs` turns what an honest one would answer into its answer.
let asked = [], signs = (q) => q;
globalThis.webkit = { messageHandlers: {
  engineLog: { postMessage() {} },
  engineNet: { async postMessage({ url, body }) {
    if (!url.startsWith('https://relayer.invalid/v1/quote/')) throw new Error(`asked for ${url}`);
    const want = JSON.parse(body);
    asked.push(want);
    const shares = BigInt(want.amount);
    // Gas by the notes it spends, and a price that moves between the first two asks.
    const fee = 353005976494001n + 88251494123457n * BigInt(want.inputs - 1) + 1000003n * BigInt(Math.min(asked.length, 2));
    const q = signs({ fee, signedFee: fee, sent: shares + fee, signedSent: shares + fee, shares }, asked.length);
    const quote = { txCost: '1420000', gasPrice: '250770066', feeAmount: String(q.fee), amountSent: String(q.sent), amountReceived: String(q.shares),
      feeCommitment: { feeAmount: String(q.signedFee), amountSent: String(q.signedSent), amountReceived: String(q.signedSent - q.signedFee), asset: want.asset, recipient: want.recipient,
        expiration: Date.now() + 60000, extraGas: false, signedRelayerCommitment: '0x00',
        data: encodeAbiParameters(PAYOUT_ROUTING_ABI, [{ recipient: want.recipient, feeRecipient: RELAYER, feeAmount: q.signedFee, nativeGas: 0n }]) } };
    return { status: 201, headers: { 'content-type': 'application/json' }, body64: Buffer.from(JSON.stringify(quote)).toString('base64') };
  } },
} };

await import(process.argv[2] ? pathToFileURL(process.argv[2]).href : './src/engine.js');
const call = async (method, params) => JSON.parse(await globalThis.casberiEngine.call(method, JSON.stringify(params)));
const opened = await call('open', { seed: `0x${'5a'.repeat(32)}`, owner: at(0x8888n), network });
if (!opened.ok) { console.error(`the engine did not open: ${opened.error.message}`); process.exit(1); }

let bad = 0;
const check = (ok, what) => { if (!ok) { console.error(`  ✗ ${what}`); bad += 1; } };
async function send(y, amount, held, answer = (q) => q, more = {}) {
  notes = held.map((value, i) => ({ commitment: `0x${(i + 1).toString(16)}`, tokenId: y.share, value: String(value), label: BigInt(i + 1), status: NoteStatus.ACTIVE }));
  asked = []; signs = answer;
  return call('prepareWithdraw', { tokenId: y.native ? '0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE' : y.underlying, amount: `0x${amount.toString(16)}`, recipient: RECIPIENT, ...more });
}

// Honest quotes, each let through: the fee handed back is the signed one, and
// what is paid out is what was asked for.
const e18 = 10n ** 18n;
const honest = [
  ['ETH', ETH, 12345678901234567n, [e18]], ['a move\'s gas, a few cents of ETH', ETH, 56800000000001n, [e18]], ['one wei', ETH, 1n, [e18]],
  ['USDC', USDC, 100000001n, [500n * e18]], ['odd USDC', USDC, 1234567n, [500n * e18]], ['one unit of USDC', USDC, 1n, [500n * e18]],
  // The fee takes the release over the first note: quoted again on two.
  ['ETH across two notes', ETH, e18, [997n * e18 / 1000n, e18 / 10n]],
];
for (const [what, y, amount, held] of honest) {
  const r = await send(y, amount, held);
  check(r.ok, `an honest quote is refused (${what}): ${r.error?.name} ${r.error?.message}`);
  if (!r.ok) continue;
  const fee = BigInt(r.value.fee.feeAmount), sent = BigInt(r.value.fee.amountSent);
  check(sent - fee === BigInt(asked.at(-1).amount), `the release is not the shares asked for and the fee (${what})`);
  check(BigInt(r.value.fee.quotedUnderlyingOut) >= amount, `less is paid out than was asked for (${what})`);
}
check(asked.length === 2 && asked[1].inputs === 2, 'a send that spills over a note is no longer quoted on both');
for (const [what, held, more] of [['every note', [e18 / 100n, e18 / 200n, e18 / 300n], {}], ['one note', [e18 / 100n, e18 / 200n], { oneNote: true }]]) {
  const spend = more.oneNote ? held[0] : held.reduce((a, b) => a + b, 0n);
  const r = await send(ETH, toUnits(ETH, held.reduce((a, b) => a + b, 0n)), held, undefined, { upTo: true, ...more });
  check(r.ok && asked.length > 1, `an honest Max is refused (${what}): ${r.error?.name} ${r.error?.message}`);
  check(r.ok && BigInt(r.value.fee.amountSent) <= spend, `Max releases more than its notes hold (${what})`);
}

// Quotes that are not what they say, each refused before anything is proved.
const big = 2n * e18 / 1000n;
const hostile = [
  ['the signed fee is above the one named, out of the amount', (q) => ({ ...q, signedFee: q.fee + big })],
  ['the signed fee is above the one named, out of the change', (q) => ({ ...q, signedFee: q.fee + big, sent: q.sent + big, signedSent: q.signedSent + big })],
  ['the release is short', (q) => ({ ...q, sent: q.sent - big, signedSent: q.signedSent - big })],
  ['the release is one share short', (q) => ({ ...q, sent: q.sent - 1n, signedSent: q.signedSent - 1n })],
  ['the release is over', (q) => ({ ...q, sent: q.sent + big, signedSent: q.signedSent + big })],
  ['the fee named is above the signed one', (q) => ({ ...q, fee: q.fee + big })],
];
for (const [what, answer] of hostile) {
  for (const [y, amount, held] of [[ETH, e18 / 100n, [e18]], [USDC, 100000001n, [500n * e18]]]) {
    const r = await send(y, amount, held, answer);
    check(!r.ok && r.error.name === 'FeeNotAsQuoted', `let through on ${y.symbol}: ${what} (${r.ok ? `fee ${BigInt(r.value.fee.feeAmount)}, pays ${BigInt(r.value.fee.quotedUnderlyingOut)} of ${amount}` : r.error.name})`);
  }
}
// The first quote honest, the renewed one not: Max asks twice.
const late = await send(ETH, toUnits(ETH, e18 / 50n), [e18 / 100n, e18 / 100n], (q, n) => (n > 1 ? { ...q, signedFee: q.fee + big } : q), { upTo: true });
check(!late.ok && late.error.name === 'FeeNotAsQuoted', `let through: a renewed quote that signs another fee (${late.ok ? 'prepared' : late.error.name})`);

if (bad) { console.error(`${bad} wrong`); process.exit(1); }
console.log(`a private send is made at the fee the relayer signed: ${honest.length + 2} honest quotes pass, ${hostile.length * 2 + 1} others are refused`);
