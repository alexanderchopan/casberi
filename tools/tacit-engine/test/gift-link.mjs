// A claim link is made again from the keys and its number, byte for byte, or
// the money on it is lost to its sender (starfish.js, `starfishGiftLink`).
// The vectors are Tacit's own derivation at the pinned commit, recorded
// 2026-12-21: a bump that moves them strands every link already given.
import { giftIndexOf, giftRoot, giftSecretAt, giftUrl, parseGiftHash } from '../vendor/dapp/starfish/wallet/gift.js';

const hex = (b) => Buffer.from(b).toString('hex');
const root = '0x' + '11'.repeat(32);
const same = (what, got, want) => { if (got !== want) { console.error(`gift-link: ${what}\n  want ${want}\n  got  ${got}`); process.exit(1); } };
const s0 = await giftSecretAt(root, 0), s1 = await giftSecretAt(root, 1);
same('link 0 has another secret', hex(s0), '63e50e10555040a8af89005e3f67f2080d8811366c703f3ef55c275d164d81e8');
same('link 1 has another secret', hex(s1), 'dbadf3837192e1d1fbf01676f804147220af58c4c8b410286f156f0eff7c5623');
same('link 0 opens another account', hex(await giftRoot(s0)), 'fbc6ac538e32301fbaf60e372ddd95b454cf21654e8d064580e5be67fc7db064');
const url = giftUrl('https://tacit.finance', { secret: s0, pinned: false });
const back = parseGiftHash(new URL(url).hash);
same('a link does not open as it was given', back && hex(back.secret), hex(s0));
same('a link asks for a PIN it was not given', String(back.pinned), 'false');
if (!url.startsWith('https://tacit.finance/starfish/#gift=g1.')) { console.error('gift-link: the secret is not behind the #'); process.exit(1); }
// Every spend moves the number on: held 2, one spent, is link 3.
same('a spend does not move the number on', String(giftIndexOf([{ spent: null }, { spent: 5 }])), '3');
console.log('gift-link: ok');
