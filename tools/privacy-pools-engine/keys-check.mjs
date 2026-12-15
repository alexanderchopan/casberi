// The keys a seed gives, against the ones it gave when this was recorded
// (SDK 1.1.0, 2026-12-14). The seed is 32 bytes of 0x5a and holds nothing.
// A difference means every account opens as another, empty one: never update
// the figures below to make this pass.
//   node keys-check.mjs
import { keysFromSeed } from './src/keys.js';

const WANT = {
  privateNullifyingKey: 0x29449aa52acd8163d77228f7c35642322d7365640b2a56c01f57c7bcc317c105n,
  privateRevocableKey: 0x2b8773b0ea455d89768351b38987ab3e3d23ffdac7e5c6fba350766df16a6b78n,
  viewingPrivateKey: 0xa8d2bb2305631c9613648a8a21c10a5949a93accba35852b2bccc0c84b51b775n,
  viewingPublicKey: 0x593263983a4426a9f98ab5cb1012c17ef2224e29148b524876de8be25eb8b677n,
};
const got = keysFromSeed(new Uint8Array(32).fill(0x5a), 0n);
const wrong = Object.keys(WANT).filter((k) => BigInt(got[k]) !== WANT[k]);
if (wrong.length) {
  console.error(`a known seed no longer gives its keys: ${wrong.join(', ')}`);
  process.exit(1);
}
console.log('a known seed gives its recorded keys');
