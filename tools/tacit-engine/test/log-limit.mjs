// MEV Blocker's refusal of a wide log range, as it reaches Tacit's own reader:
// once it names a most, one refusal is all a whole read spends.
import { readFileSync } from 'node:fs';
import { plainLimit } from '../src/net.js';

const reader = readFileSync(new URL('../vendor/dapp/confidential-pool-ux.js', import.meta.url), 'utf8');
const body = reader.match(/function _narrower\(e, span\) \{[\s\S]*?\n  \}/);
if (!body) { console.error('\u2717 the reader no longer has _narrower'); process.exit(1); }
const narrower = new Function(`${body[0]}; return _narrower;`)();
// The node's own answer, 2027-01-01.
const said = '{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"range 44999 exceeds limit of 10000"}}';
const asked = (text) => narrower({ kind: 'rpc', message: JSON.parse(text).error.message }, 45000);
let bad = 0;
const check = (ok, what) => { if (!ok) { bad = 1; console.error('\u2717 ' + what); } };
check(asked(said).cap === undefined, 'the reader takes the limit by itself now: plainLimit can go');
check(asked(plainLimit(said)).cap === 10000, 'the limit is not kept, so every window is refused again');
const other = '{"jsonrpc":"2.0","id":1,"result":[]}';
check(plainLimit(other) === other, 'an answer was changed');
if (!bad) console.log('  ok   a log range refused once is never asked that wide again');
process.exit(bad);
