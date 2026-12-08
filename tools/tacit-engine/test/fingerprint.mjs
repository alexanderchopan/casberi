// What Tacit's code derives from fixed keys: the addresses and commitments an
// account is found by. A bump of the pinned code must leave every line the
// same, or accounts made before it would not be found after it (Aztec 6.1.0
// moved every address; this is the check that would have said so).
//   node test/fingerprint.mjs            print the lines
//   node test/fingerprint.mjs --check    fail unless they match test/fingerprint.txt
import { readFileSync } from 'node:fs';
import { makeChainWallet } from '../vendor/dapp/tacit-chain-wallet.js';
import { chainSeed, chainLane } from '../vendor/dapp/tacit-chain-lane.js';
import { unifiedAddress } from '../vendor/dapp/tacit-unified.js';
import { makeConfidentialPoolUx } from '../vendor/dapp/confidential-pool-ux.js';
import { setActiveNetwork } from '../vendor/dapp/confidential-deployments.js';
import { secp, keccak_256, sha256, bytesToHex } from '../vendor/dapp/vendor/tacit-deps.min.js';
import { poseidon2, poseidon3, poseidon4, poseidon5 } from '../vendor/dapp/vendor/tacit-poseidon.min.js';

const POSEIDON = { 2: poseidon2, 3: poseidon3, 4: poseidon4, 5: poseidon5 };
const poseidon = (xs) => POSEIDON[xs.length](xs);
// Nothing here may reach a network: a derivation that asks one is a change.
globalThis.fetch = async () => { throw new Error('the fingerprint reaches no network'); };

const lines = [];
const chain = makeChainWallet({ poseidon, prover: null, chain: '0x' + '11'.repeat(32), asset: 7n });
setActiveNetwork('mainnet');
const ux = makeConfidentialPoolUx({ secp, keccak256: keccak_256, sha256, network: 'mainnet', logStore: null });
for (const byte of [1, 2, 0x5a]) {
  const key = new Uint8Array(32).fill(byte);
  const k = chain.keys(chainSeed(Uint8Array.from(key)));
  lines.push(`key ${byte} chain ${chain.encodeAddress(chain.address(k))}`);
  const wrap = ux.buildWrap({ walletPriv: Uint8Array.from(key), amountWei: (10n ** 18n).toString(), ticker: 'TAC', index: 3 });
  lines.push(`key ${byte} wrap ${String(wrap.commit).toLowerCase()}`);
  lines.push(`key ${byte} tacit ${unifiedAddress(Uint8Array.from(key), chainLane(Uint8Array.from(key))).address}`);
  lines.push(`key ${byte} public ${bytesToHex(secp.getPublicKey(key, true))}`);
}
const out = lines.join('\n') + '\n';
if (process.argv.includes('--check')) {
  const want = readFileSync(new URL('./fingerprint.txt', import.meta.url), 'utf8');
  if (want !== out) { console.log('✗ Tacit derives different addresses from the same keys:\n' + out); process.exit(1); }
  console.log('✓ the same keys make the same addresses');
} else process.stdout.write(out);
