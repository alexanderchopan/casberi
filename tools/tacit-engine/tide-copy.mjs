import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));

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
    b.onLoad({ filter: /./, namespace: 'tide' }, (a) => ({
      contents: readFileSync(a.path, 'utf8').replaceAll('__tacitV2', '__tacitTideV2'), loader: 'js', resolveDir: dirname(a.path),
    }));
  },
};
