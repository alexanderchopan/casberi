// A seed into the account's keys: the one place that decides which notes are
// yours. Checked against recorded keys by `node keys-check.mjs`, which
// `build.mjs` runs before it writes anything.
import { CryptoService } from '@0xbow/privacy-pools-v2-sdk';

// **WRITTEN HERE, NEVER READ FROM THE SDK.** These bytes are in every account
// Casberi has made, and this is the SDK's own placeholder spelling
// (`APP_IDENTIFIER`, 1.1.0). An SDK that changed it would open a different,
// empty account over money still in the pool. If 0xBow settles on another
// value, the new one is added beside this one, never put in its place.
export const APP_ID = 'TODO-privacy-pools-v2';

export function keysFromSeed(seed, revocableKeyIndex) {
  if (seed.length !== 32) throw new Error('seed must be 32 bytes');
  const crypto = new CryptoService();
  // The SDK's own two-stage tree, entered at its root secret: a random
  // 32-byte seed made on the phone stands where the EIP-712 signature's
  // HKDF output stands for a wallet (a Safe cannot make that signature).
  const appSecret = crypto.deriveAppSecret(seed, new TextEncoder().encode(APP_ID));
  try {
    return crypto.deriveKeys(appSecret, BigInt(revocableKeyIndex));
  } finally {
    appSecret.fill(0);
    seed.fill(0);
  }
}
