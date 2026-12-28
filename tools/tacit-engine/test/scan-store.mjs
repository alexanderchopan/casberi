// The Starfish blocks kept between pages come back whole, sealed to one
// account, and a read asks Ethereum only for the range it names. No network:
// the app's file store and the node are stood in for.
//   node test/scan-store.mjs
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';
import { scanKept, tideCopy } from '../tide-copy.mjs';

const here = join(dirname(fileURLToPath(import.meta.url)), '..');
const dir = mkdtempSync(join(tmpdir(), 'scan-store-'));
process.on('exit', () => rmSync(dir, { recursive: true, force: true }));
let failures = 0;
const check = (ok, what) => { if (!ok) { console.error('  ✗ ' + what); failures++; } };

// The app's side: one text file a key, as `TacitEngineLogs` keeps them.
const files = new Map();
globalThis.webkit = { messageHandlers: { engineLogs: { postMessage: async (m) => {
  const { op, key, value } = JSON.parse(m);
  if (op === 'get') return files.get(key) ?? null;
  if (op === 'put') files.set(key, JSON.stringify(value)); else files.delete(key);
  return null;
} } } };

await build({
  stdin: { contents: `import './src/scan-store.js';
    export { makeScanCache } from './vendor/dapp/starfish/wallet/scan-cache.js';
    export { makeScanCache as tideCache } from 'tide:scan-cache.js';
    export { reader } from './src/starfish.js';`, resolveDir: here },
  bundle: true, format: 'esm', platform: 'browser', outfile: join(dir, 's.mjs'), logLevel: 'error',
  define: { 'import.meta.url': '"https://engine.invalid/s.js"' }, loader: { '.json': 'json' },
  plugins: [tideCopy, { name: 'root', setup(b) {
    b.onLoad({ filter: /starfish\/wallet\/scan-cache\.js$/ }, (a) => ({ contents: scanKept(readFileSync(a.path, 'utf8')), loader: 'js' }));
    b.onResolve({ filter: /^\/private-route\.js/ }, () => ({ path: join(here, 'src/move-route.js') }));
    b.onResolve({ filter: /^\/vendor\/tacit-deps\.min\.js$/ }, () => ({ path: join(here, 'vendor/dapp/vendor/tacit-deps.min.js') }));
    b.onResolve({ filter: /^\/(starfish\/wallet\/)?[a-z0-9-]+\.js\?cb=/ }, (a) => ({ path: join(here, 'vendor/dapp', a.path.slice(1).split('?')[0]) }));
  } }],
});
const m = await import(pathToFileURL(join(dir, 's.mjs')).href);

const mine = new Uint8Array(32).fill(7), theirs = new Uint8Array(32).fill(8);
const at = { chainId: 1, core: '0xAB', short: 'me' };
// Past one chunk of the base64, so its seams are walked too.
const blocks = [1, 2, 3].map((height) => ({ height, noteRoot: '0x' + height, leaves: ['0x' + 'ab'.repeat(40_000)], memos: [], nullifiers: [], deposits: [], pv: '0x01', l1: 9 }));
for (const [name, make] of [['Starfish', m.makeScanCache], ['the Tide Pool', m.tideCache]]) {
  files.clear();
  await (await make({ root: mine, ...at })).save(blocks);
  check(files.size === 1, `${name}: the blocks are not kept in the app's file`);
  check(![...files].flat().some((t) => t.includes('noteRoot') || t.includes('07'.repeat(32))), `${name}: what is kept can be read without the key`);
  check(JSON.stringify(await (await make({ root: mine, ...at })).load()) === JSON.stringify(blocks), `${name}: a fresh page does not get its blocks back`);
  check((await (await make({ root: theirs, ...at })).load()).length === 0, `${name}: another account opens them`);
  const [key, text] = [...files][0], v = JSON.parse(text);
  files.set(key, JSON.stringify({ ...v, data: (v.data[0] === 'A' ? 'B' : 'A') + v.data.slice(1) }));
  check((await (await make({ root: mine, ...at })).load()).length === 0 && files.size === 0, `${name}: a changed file is used, or left to fail again`);
}

const asked = [], HEAD = 26_726_000;
globalThis.fetch = async (url, init) => {
  const { method, params } = JSON.parse(init.body);
  if (method === 'eth_getLogs') asked.push([Number(params[0].fromBlock), params[0].toBlock]);
  return Response.json({ result: method === 'eth_blockNumber' ? '0x' + HEAD.toString(16) : [] });
};
const { getLogs } = m.reader(['https://node.invalid']);
await getLogs({ fromBlock: '0x' + (HEAD - 100).toString(16), toBlock: 'latest' });
check(asked.length === 1 && asked[0][0] === HEAD - 100 && asked[0][1] === 'latest', `a return visit reads more than it asks for (${asked.length} searches)`);
asked.length = 0;
await getLogs({ fromBlock: '0x0', toBlock: 'latest' });
check(asked.length === Math.floor((HEAD - 26_645_808) / 9500) + 1 && asked[0][0] === 26_645_808, 'a first visit does not read from the first block');
asked.length = 0;
await getLogs({ topics: [] });
check(asked[0]?.[0] === 26_645_808 && asked.at(-1)[1] === 'latest', 'a read that names no range does not read it all');
asked.length = 0;
await getLogs({ fromBlock: '0x' + (HEAD - 300).toString(16), toBlock: '0x' + (HEAD - 200).toString(16) });
check(asked.length === 1 && Number(asked[0][1]) === HEAD - 200, 'a range that ends is read past its end');

if (failures) process.exit(1);
console.log('scan-store: ok');
