// Where Tacit's wallet keeps the Starfish blocks it has read (its own
// `scan-cache.js`): a browser's IndexedDB for Tacit's page, a file of the
// app's here, as this page keeps nothing. Without it every fresh page read the
// whole chain again, a couple of minutes over Tor before a fee showed.
// What passes is sealed by Tacit's wallet with a key made from your Starfish
// root, under a name made from it too, and each block is held to Ethereum's
// record again before it is used. `build.mjs` points the wallet here.
const h = globalThis.webkit?.messageHandlers?.engineLogs;
const ask = async (m) => { const r = await h.postMessage(JSON.stringify(m)); return r ? JSON.parse(r) : undefined; };
const text = (buffer) => {
  const b = new Uint8Array(buffer), parts = [];
  for (let i = 0; i < b.length; i += 0x8000) parts.push(String.fromCharCode(...b.subarray(i, i + 0x8000)));
  return btoa(parts.join(''));
};
const bytes = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

export const scanStore = {
  get: async (id) => { const r = await ask({ op: 'get', key: 'scan:' + id }); return r ? { iv: bytes(r.iv), data: bytes(r.data) } : undefined; },
  put: (id, { iv, data }) => ask({ op: 'put', key: 'scan:' + id, value: { iv: text(iv), data: text(data) } }),
  del: (id) => ask({ op: 'del', key: 'scan:' + id }),
};
if (h) globalThis.__casberiScanStore = scanStore;
