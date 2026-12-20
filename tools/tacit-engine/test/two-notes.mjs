import assert from 'node:assert/strict';
import { twoNoteMax } from '../src/two-notes.js';
const n = (value, spent = null, asset = 1) => ({ asset, value: String(value), spent });
const fee = { pool: '2000', shares: '1000', fee: '10' };
assert.equal(twoNoteMax([n(500), n(300), n(200)], 1, fee), (790n * 2n * 999n) / 1000n);
assert.equal(twoNoteMax([n(500), n(300)], 1, fee), null); // two notes: everything goes
assert.equal(twoNoteMax([n(500), n(300), n(900, 5), n(200, null, 2)], 1, fee), null); // spent and other tokens don't count
console.log('two-notes: ok');
