// Builds the Peer engine the app's hidden web view runs: src/engine.js plus
// Peer's SDK (@zkp2p/sdk, pinned exactly in package.json and by
// package-lock.json), into ONE script,
//   Casberi/Casberi/Resources/peer-engine.js
// esbuild is pinned exactly and its output is a function of its input, so the
// same tree builds the same bytes.
//   npm ci && node build.mjs     build, print size and SHA-256
//   node build.mjs --check       rebuild in memory; fail if the committed file differs
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const here = dirname(fileURLToPath(import.meta.url));
const check = process.argv.includes('--check');
const out = join(here, '../../Casberi/Casberi/Resources/peer-engine.js');
const sha = (b) => createHash('sha256').update(b).digest('hex');

const r = await build({
  entryPoints: [join(here, 'src/engine.js')],
  bundle: true, format: 'iife', platform: 'browser', target: 'safari17', minify: true,
  // Peer's SDK is MIT; Resources/Licenses.md names it.
  legalComments: 'eof',
  define: { 'process.env.NODE_ENV': '"production"' },
  logLevel: 'error', write: false,
});
const bytes = r.outputFiles[0].contents;

if (check) {
  const committed = sha(readFileSync(out));
  if (committed !== sha(bytes)) { console.error(`peer-engine.js differs from a fresh build:\n  committed ${committed}\n  built     ${sha(bytes)}`); process.exit(1); }
  console.log(`✓ peer-engine.js matches a fresh build (${sha(bytes)})`);
} else {
  writeFileSync(out, bytes);
  console.log(`peer-engine.js ${(bytes.length / 1024).toFixed(0)} KB  sha256 ${sha(bytes)}`);
}
