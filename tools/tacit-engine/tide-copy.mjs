import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));

// Tacit's wallet keeps the blocks it has read in a browser's IndexedDB. Its
// store is a parameter with that default, and only the default is changed: the
// app's own file first (`src/scan-store.js`).
export const scanKept = (src) => {
  const out = src.replace('store = idbStore()', 'store = globalThis.__casberiScanStore ?? idbStore()');
  if (out === src) throw new Error('scan-cache.js no longer takes its store as expected');
  return out;
};

// The Tide Pool runs on Starfish's own wallet code with its own settings, and
// that code keeps them in its module and on one global: two pools in one page
// would overwrite each other. `src/tide.js` asks for the wallet as `tide:…`,
// a second copy with its own module state, its global renamed and nothing
// else changed; the vendored files on disk stay Tacit's.
export const tideCopy = {
  name: 'tacit-tide-copy',
  setup(b) {
    const file = (path) => join(here, 'vendor/dapp/starfish/wallet', path);
    b.onResolve({ filter: /^tide:[a-z0-9-]+\.js$/ }, (a) => ({ path: file(a.path.slice(5)), namespace: 'tide' }));
    b.onResolve({ filter: /^(\/starfish\/wallet|\.)\/[a-z0-9_-]+\.js(\?cb=[0-9a-f]+)?$/, namespace: 'tide' }, (a) => ({ path: file(a.path.split('/').pop().split('?')[0]), namespace: 'tide' }));
    b.onLoad({ filter: /./, namespace: 'tide' }, (a) => {
      const src = readFileSync(a.path, 'utf8').replaceAll('__tacitV2', '__tacitTideV2');
      return { contents: /\/scan-cache\.js$/.test(a.path) ? scanKept(src) : src, loader: 'js', resolveDir: dirname(a.path) };
    });
  },
};
