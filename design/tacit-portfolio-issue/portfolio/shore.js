// The Portfolio as a shore. What anyone can see is above the waterline, what only you can see is under it, and making money private is letting go of it: it
// falls, floats while it confirms, and sinks. Above the line a coin is a picture anyone can read; under it, it is cipher.
//
// The water, the starfish and the sunken coin are the site's own (starfish/glyph/), used as they are. Everything here that holds an amount is made up.
import { createStage, rnd } from "/starfish/glyph/engine.js";
import { water } from "/starfish/glyph/water.js";
import { createStarfish, starView } from "/starfish/glyph/starfish.js";
import { coinSprite } from "/starfish/glyph/coins.js";

const $ = (q, el = document) => el.querySelector(q), $$ = (q, el = document) => [...el.querySelectorAll(q)];
const mix = (a, b, v) => a + (b - a) * v, clamp = (v) => Math.max(0, Math.min(1, v)), smooth = (v) => { v = clamp(v); return v * v * (3 - 2 * v); };
const STILL = matchMedia("(prefers-reduced-motion: reduce)"), DAY = matchMedia("(prefers-color-scheme: light)");
const asked = new URLSearchParams(location.search);          // ?at=open|ended|empty opens there; ?still hides the prototype's own controls and holds the clock (README)

/* ---- what is held: made up ---- */
const PRICE = { TAC: 0.78, BTC: 0.78, ETH: 4000, DAI: 1 };
const FULL = { "pub.TAC": 35, "pub.BTC": 20, "w.ETH": 0.433, "w.TAC": 310, "s.ETH": 0.0483, "s.DAI": 39, "s.TAC": 13, "t.TAC": 123, "t.ETH": 0.0237, "f.TAC": 102.5, "f.ETH": 0.0198, claim: 3.42 };
const NONE = Object.fromEntries(Object.keys(FULL).map((k) => [k, 0]));
let S = { ...FULL }, V = { ...FULL };                         // what is held, and what the page shows of it on its way there
let ended = false, clear = 0;                                 // the farm has stopped paying; how clear the water is, 0 to 1
const worth = (k, of = S) => (k === "claim" ? 0 : of[k] * PRICE[k.slice(k.indexOf(".") + 1)]);
const sum = (head, of = S) => Object.keys(of).filter((k) => k.startsWith(head)).reduce((n, k) => n + worth(k, of), 0);
const usd = (v) => "$" + Math.round(v).toLocaleString("en-US"), amount = (k, v) => (k.endsWith("ETH") ? v.toFixed(4) : String(+v.toFixed(2)));
const under = (of) => ["w.", "s.", "t.", "f."].reduce((n, h) => n + sum(h, of), 0);

const put = (el, text) => { if (el && el.textContent !== text) el.textContent = text; };
function paint() {
  const pub = sum("pub.", V), priv = under(V), seen = smooth((clear - 0.5) / 0.5), mode = document.body.dataset.water;
  put($("#total"), usd(pub + priv * (mode === "empty" ? 1 : seen)));
  put($("#split"), mode === "empty" ? "Connected. Nothing held yet." : clear < 0.5 ? "Public only. Your private balances are locked." : pub < 0.5 ? "All of it private." : `${usd(priv)} private · ${usd(pub)} public`);
  for (const el of $$("[data-k]")) {
    const k = el.dataset.k;
    put($(".amt", el), amount(k, V[k])); put($(".usd", el), k === "claim" ? `${amount(k, V[k])} TAC` : usd(worth(k, V)));
    el.classList.toggle("gone", S[k] === 0 && V[k] < 1e-6);
  }
  for (const [id, h] of [["starfish", "s."], ["tide", "t."], ["farm", "f."]]) { put($(`#${id} .sum`), usd(sum(h, V))); $(`#${id}`).classList.toggle("bare", sum(h) === 0 && sum(h, V) < 0.5); }
  put($("#until"), ended ? "Stopped paying Jan 24" : "Pays TAC to Jan 24");
  // what is under the water comes up as it clears; what stands over it goes as it starts to
  const show = (el, v) => { el.style.opacity = v; el.style.visibility = v > 0.02 ? "visible" : "hidden"; };
  for (const el of $$('[data-when="open"]')) show(el, mode === "empty" ? 0 : el.classList.contains("earn") && S.claim === 0 && V.claim === 0 && !sum("f.") ? 0 : seen);
  for (const el of $$('[data-when="dark"]')) show(el, mode === "empty" ? 0 : clamp(1 - clear * 3));
  for (const el of $$('[data-when="empty"]')) show(el, mode === "empty" ? clamp(1 - leaving * 3) : 0);
  $(".deep").classList.toggle("off", clear === 0 || mode === "empty");
}

/* ---- the clock: every movement is a function of it, so a film of the page can be taken frame by frame ---- */
let t = 0;
const runs = new Set();
const tween = (secs, fn) => (STILL.matches ? (fn(1), Promise.resolve()) : new Promise((done) => runs.add({ from: t, secs, fn, done })));
const wait = (secs) => tween(secs, () => {});
const runTweens = () => { for (const r of [...runs]) { const v = clamp((t - r.from) / r.secs); r.fn(v); if (v === 1) { runs.delete(r); r.done(); } } };
function settle(next, secs = 0.7) { const from = { ...V }; S = { ...S, ...next }; return tween(secs, (v) => { for (const k in S) V[k] = mix(from[k], S[k], smooth(v)); if (v === 1) V = { ...S }; paint(); }); }

/* ---- the water ---- */
let stage, sea = $("#sea canvas"), W = 0, H = 0, k = 1, KX = 0, KY = 0, line = 0, page = 0, lowest = 0, inks = [], calm = 1;
const rings = [];                                             // where something went through the surface: { x, at, size }
function surface(x) {
  let y = line + calm * (7 * Math.sin(x / 118 + t * 0.9) + 4 * Math.sin(x / 47 - t * 1.3) + 3 * Math.sin(x / 260 + t * 0.5));
  for (const r of rings) { const age = t - r.at, d = Math.abs(x - r.x) - age * 150; y += r.size * Math.exp(-age * 1.5) * Math.exp(-(d * d) / 2600) * Math.cos(d / 15); }
  return y;
}
const ring = (x, size) => { rings.push({ x, at: t, size }); while (rings.length && t - rings[0].at > 4) rings.shift(); };

const stars = { stage: null, fish: null, px: 0 }, sunk = { stage: null };
function build() {
  W = document.documentElement.clientWidth; H = innerHeight;
  // the stage is 960 x 540 and no wider: the window is fitted inside it, and the glyph cell keeps one size on the page whatever that takes
  k = Math.max(W / 960, H / 540); const KW = W / k, KH = H / k; KX = (960 - KW) / 2; KY = (540 - KH) / 2;
  const fresh = sea.cloneNode(); sea.replaceWith(fresh); sea = fresh;
  sea.style.width = `${W}px`; sea.style.height = `${H}px`;
  stage = createStage(sea, { crop: [KX, KY, KW, KH], clear: true, grid: Math.max(0.62, 1.55 / k), light: DAY.matches }); stage.fit(W, devicePixelRatio);
  const [lo, hi] = DAY.matches ? [[96, 128, 112], [150, 205, 172]] : [[44, 70, 58], [122, 176, 147]];
  inks = Array.from({ length: 9 }, (_, i) => stage.inkId(lo.map((v, j) => Math.round(mix(v, hi[j], i / 8))).join())); inks.push(stage.inkId("214,232,220"));
  const f = $("#fish"), again = f.cloneNode(); f.replaceWith(again); stars.px = 0;
  stars.stage = createStage(again, { crop: [257, 70, 446, 400], clear: true, grid: 1.5, light: DAY.matches }); stars.fish = createStarfish(stars.stage, "155,208,176");
  const c = $("#coin canvas"), cc = c.cloneNode(); c.replaceWith(cc);
  sunk.stage = createStage(cc, { crop: [450, 240, 60, 60], clear: true, grid: 0.55, light: DAY.matches }); sunk.stage.fit(96, devicePixelRatio);
  measure();
}
const box = (el) => { const r = el.getBoundingClientRect(); return { x0: r.left + scrollX, x1: r.right + scrollX, y0: r.top + scrollY, y1: r.bottom + scrollY, x: r.left + scrollX + r.width / 2, y: r.top + scrollY + r.height / 2, w: r.width, h: r.height }; };
let words = [];
function measure() {
  const s = box($("#shore")); line = (s.y0 + s.y1) / 2 - 4; page = document.documentElement.scrollHeight; lowest = Math.max(lowest, page);
  // the glyphs fade out round anything there is to read
  words = [];
  for (const el of $$(".veil p, .veil button, .under h2, .under .row:not(.gone) > *, article > *, article li:not(.gone)")) {
    const holder = el.closest("[data-when]"), on = holder.style.visibility === "hidden" ? 0 : +holder.style.opacity;
    if (on < 0.02) continue;
    const r = document.createRange(); r.selectNodeContents(el); const b = el.matches("button, svg, li, h2") ? el.getBoundingClientRect() : r.getBoundingClientRect();
    if (b.width) words.push([b.left + scrollX, b.top + scrollY, b.right + scrollX, b.bottom + scrollY, on * (holder.matches(".veil") ? 1 : 0.9), holder.matches(".veil") ? 96 : 40]);
  }
}
/** How much a word hides what passes behind it, 0 to 1. */
const hush = (x, y) => { let q = 0; for (const w of words) { const d = Math.max(w[0] - x, x - w[2], w[1] - y, y - w[3], 0); if (d < 26) q = Math.max(q, on1(w[4]) * smooth(1.5 - d / 17)); } return q; };
const on1 = (v) => Math.min(1, v / 0.9);

/* Bubbles come up from whatever is earning, and only from that. */
const pays = [];
function springs() {
  pays.length = 0;
  if (clear < 0.9 || document.body.dataset.water === "empty") return;
  if (sum("s.")) { const f = box($("#fish")); pays.push([f.x + swimIn, f.y - f.h * 0.1, f.w * 0.3, 9, 1]); }
  for (const [id, n] of [["tide", 4], ["farm", ended ? 0 : 6]]) if (sum(id[0] + ".") && n) { const b = box($(`#${id} .sum`)); pays.push([b.x0 + b.w * 0.5 + 62, b.y, 46, n, id === "tide" ? 2 : 3]); }
}
const loose = [];                                             // bubbles of a claim or behind a sinking coin: { x, y, at, r, rise, to }
function bubble(F, x, y, r, light) {
  const q = light * (1 - hush(x, y)); if (q < 0.04 || y < surface(x) + 5) return;
  const gx = KX + x / k, gy = KY + (y - cam) / k; if (gy < -20 || gy > 560) return;
  F.text(r < 3 ? "°" : "o", gx, gy, (r < 3 ? 13 : 11 + r * 1.3) / k, q, "190,226,204", "center", 400);
}
function bubbles(F) {
  for (const [x, y, wide, n, seed] of pays) for (let i = 0; i < n; i++) {
    const turn = t / (6.5 + 3 * rnd(i, seed)) + rnd(i, seed + 9), u = turn - Math.floor(turn), born = Math.floor(turn), at = x + (rnd(i + born * 31, seed + 3) - 0.5) * 2 * wide;
    const top = surface(at), by = mix(y, top, Math.pow(u, 1.15));
    bubble(F, at + 7 * Math.sin(t * 1.4 + i * 2) * u, by, i % 3 ? 2 : 7 + 3 * rnd(i, seed), smooth(u * 7) * smooth((1 - u) * 9) * 0.85);
  }
  for (let i = loose.length - 1; i >= 0; i--) { const b = loose[i], age = t - b.at, y = b.y - age * b.rise; if (age < 0) continue; if (y < surface(b.x) + 4) { if (b.r > 5) ring(b.x, 5); loose.splice(i, 1); continue; } bubble(F, b.x + 6 * Math.sin(age * 4 + i), y, b.r, smooth(age * 5) * 0.95); }
}

let cam = 0;
function drawSea() {
  cam = Math.max(0, Math.min(scrollY, Math.max(0, page - H)));
  sea.style.transform = `translate3d(0, ${cam}px, 0)`;
  const thick = 1 - smooth(clear), empty = document.body.dataset.water === "empty" ? 1 - leaving : 0;
  stage.render({ T: 1e9, draw(F) {
    F.fieldLevel = 0;
    const x0 = Math.floor(KX / F.CW) * F.CW, cols = Math.ceil(W / k / F.CW) + 2, rows = Math.ceil((540 + Math.max(0, lowest - H) / k) / F.CH);
    const across = (gx) => (gx + x0 - KX) * k, place = (sp, x, y, o) => {
      const L = sp.light, shift = o.shift, CH = F.CH;
      for (let r = 0, i = 0; r < sp.ch; r++) {
        const deep = (r + 0.5) * CH * k, n = Math.round(8 * clamp(Math.exp(-deep / 26) * 0.9 + thick * (0.34 + 0.4 * Math.exp(-deep / 260)) + 0.04)), ink = r === 0 ? inks[9] : inks[n];
        for (let c = 0; c < sp.cw; c++, i++) { sp.ink[i] = ink; if (shift[c] + r * CH < KY - CH * 2) L[i] = 0; }
      }
      for (const w of words) {
        const pad = w[5] / k;
        const a = KX + w[0] / k - x0, b = KX + w[2] / k - x0, u = KY + (w[1] - cam) / k, d = KY + (w[3] - cam) / k;
        if (d + pad < KY || u - pad > 540) continue;
        for (let c = Math.max(0, Math.floor((a - pad) / F.CW)), e = Math.min(sp.cw - 1, Math.ceil((b + pad) / F.CW)); c <= e; c++) {
          const gx = (c + 0.5) * F.CW, dx = Math.max(a - gx, gx - b, 0);
          for (let r = Math.max(1, Math.floor((u - pad - shift[c]) / CH)), z = Math.min(sp.ch - 1, Math.ceil((d + pad - shift[c]) / CH)); r <= z; r++) {
            const gy = shift[c] + (r + 0.5) * CH, dy = Math.max(u - gy, gy - d, 0), far = Math.sqrt(dx * dx + dy * dy); if (far < pad) L[r * sp.cw + c] *= 1 - w[4] * smooth(1 - far / pad);
          }
        }
      }
      F.place(sp, x + x0, y, o);
    };
    water({ COLS: cols, CW: F.CW, CH: F.CH, ROWS: rows, cellSprite: F.cellSprite, place }, { surface: (gx) => KY + (surface(across(gx)) - cam) / k, time: t, period: 1e5, level: mix(0.52, 1.75, thick) - 0.06 * empty, line: 0.86, solid: 0, floor: 0.05 });
    bubbles(F);
  } }, t);
  // the body of the water, behind its glyphs
  const g = sea.getContext("2d"), dpr = sea.width / W, css = getComputedStyle(document.documentElement), fill = g.createLinearGradient(0, line - cam, 0, Math.max(line + 500, page) - cam);
  [0, 1, 2].forEach((i) => fill.addColorStop(i / 2, css.getPropertyValue(`--water-${i}`)));
  g.setTransform(dpr, 0, 0, dpr, 0, 0); g.globalCompositeOperation = "destination-over"; g.fillStyle = fill; g.beginPath(); g.moveTo(0, H + 40);
  for (let x = 0; x <= W + 6; x += 6) g.lineTo(x, surface(x) - cam); g.lineTo(W + 6, H + 40); g.fill(); g.globalCompositeOperation = "source-over";
}

/* ---- the starfish: it is there once Starfish holds something ---- */
let swimIn = 0, glad = -9, leaving = 0;
function drawFish() {
  const c = $("#fish"), has = S["s.ETH"] + S["s.DAI"] + S["s.TAC"] > 0; c.style.visibility = has ? "inherit" : "hidden";
  if (!has || clear < 0.45) return;
  const b = box(c); if (b.y1 < scrollY - 50 || b.y0 > scrollY + H + 50) return;
  if (stars.px !== b.w) { stars.px = b.w; stars.stage.fit(b.w, devicePixelRatio); }
  c.style.transform = `translateX(${swimIn}px)`;
  const joy = Math.exp(-Math.pow((t - glad - 0.35) * 3.2, 2));
  stars.stage.render({ T: 1e9, draw(F) {
    F.fieldLevel = 0; stars.fish.set({ tone: [0.85, 0.85, 0.85, 0.85, 0.85], wave: t / 3.2, swell: 1 + 0.04 * Math.sin(t * 1.3) + 0.1 * joy, curl: 1.6, grab: 0.5 * joy });
    F.solid({ ...stars.fish.body(starView(480 + 9 * Math.sin(t * 0.5), 262 + 9 * Math.sin(t * 0.8), 0.8, { spin: 0.35 + 0.14 * Math.sin(t * 0.45) + swimIn / 300, tip: -0.45 - 0.12 * Math.sin(t * 0.5), sway: 0.18 * Math.sin(t * 0.7) })), gain: 1.3 });
  } }, t);
}

/* ---- a coin on its way down ---- */
const drop = { on: false, x: 0, y: 0, size: 1, lit: 1, kind: "tac", ride: false };
function drawCoin() {
  const el = $("#coin"); el.hidden = !drop.on; if (!drop.on) return;
  if (drop.ride) drop.y = surface(drop.x) + 5;
  const y = surface(drop.x), cut = clamp((y - drop.y) / drop.size / 96 + 0.5) * 100;
  el.style.transform = `translate(${drop.x}px, ${drop.y}px) scale(${drop.size})`; el.style.opacity = drop.lit;
  // above the line, a picture; under it, cipher
  $("svg", el).style.clipPath = `inset(0 0 ${clamp(1 - (cut - 16.7) / 66.7) * 100}% 0)`; $("canvas", el).style.clipPath = `inset(${cut}% 0 0 0)`;
  sunk.stage.render({ T: 1e9, draw(F) { F.fieldLevel = 0; coinSprite(F, 480, 270, 19.5, drop.kind); } }, t);
}
/** from: where it is let go; to: the row it settles in, asked as it gets there, or none while the water is dark. */
async function sink(kind, from, to, waits) {
  if (STILL.matches) return;
  Object.assign(drop, { on: true, kind, x: from.x, y: from.y, size: 0.5, lit: 1, ride: false }); $("#coin use").setAttribute("href", `#tk-${kind}`);
  const y0 = from.y, over = y0 < surface(from.x);
  if (over) {
    await tween(0.16 + Math.sqrt(Math.max(40, line - y0)) / 34, (v) => { drop.size = mix(0.5, 1, smooth(v * 2)); drop.y = mix(y0, surface(drop.x), v * v); });
    ring(drop.x, 20); for (let i = 0; i < 7; i++) loose.push({ x: drop.x + (rnd(i, 4) - 0.5) * 60, y: surface(drop.x) + 40 + 40 * rnd(i, 5), at: t + 0.1 * rnd(i, 6), r: i % 3 ? 2 : 6, rise: 50 + 40 * rnd(i, 7) });
    if (waits) { drop.ride = true; await wait(1.5); drop.ride = false; }
  }
  const x1 = drop.x, y1 = drop.y, far = () => (to ? box(to()) : { x: x1, y: y1 + 170 }), secs = 1 + Math.abs(far().y - y1) / 420, aside = to ? -Math.min(58, $("#private").getBoundingClientRect().left / 2 + 18) : 14; let trail = 0;   // down beside the rows, not over them
  await tween(secs, (v) => {
    const e = far(), s = smooth(v); drop.x = mix(x1, e.x, s) + aside * Math.sin(v * Math.PI); drop.y = mix(y1, e.y, s); if (!over) drop.size = mix(0.5, 1, smooth(v * 4)); drop.size = Math.min(drop.size, mix(1, 0.5, smooth((v - 0.65) / 0.35)));
    if (!to) drop.lit = 1 - smooth((v - 0.3) / 0.7);
    if (v - trail > 0.13 && v < 0.85) { trail = v; loose.push({ x: drop.x + 10 * (rnd(v * 99 | 0) - 0.5), y: drop.y - 22 * drop.size, at: t, r: 2, rise: 46 }); }
  });
  drop.on = false;
}

/* ---- what the buttons do ---- */
const say = (text) => { const el = $("#say"); el.textContent = text; el.classList.add("on"); clearTimeout(say.off); say.off = setTimeout(() => el.classList.remove("on"), 2600); };
const row = (key) => $(`[data-k="${key}"]`), mark = (key) => $("svg.tk", row(key));
const land = (key) => { const el = row(key); el.classList.remove("land"); void el.offsetWidth; el.classList.add("land"); };
let busy = false;
const ACTS = {
  async show() { await tween(1.7, (v) => { clear = Math.max(v, 1e-3); document.body.dataset.water = "open"; paint(); }); },
  async hide() { await tween(1.1, (v) => { clear = 1 - v; if (v === 1) document.body.dataset.water = "dark"; paint(); }); scrollTo({ top: 0, behavior: "smooth" }); },
  async private() {
    const r = row("pub.TAC"), b = $(".btn", r), n = S["pub.TAC"]; r.classList.add("going"); b.textContent = "Confirming"; b.disabled = true;
    // the row it lands in has to be there for it to land in
    if (clear === 1 && !S["w.TAC"]) { V["w.TAC"] = 1e-5; paint(); }
    await sink("tac", box(mark("pub.TAC")), clear === 1 ? () => mark("w.TAC") : null, true);
    if (clear === 1) land("w.TAC"); await settle({ "pub.TAC": 0, "w.TAC": S["w.TAC"] + n });
    r.classList.remove("going"); b.textContent = "Make private"; b.disabled = false; $("#say").textContent = `${n} TAC is private now.`;
  },
  async starfish() {
    const r = row("w.TAC"), b = $(".btn", r), n = S["w.TAC"]; r.classList.add("going"); b.disabled = true;
    await sink("tac", box(mark("w.TAC")), () => mark("s.TAC"), false);
    glad = t; land("s.TAC"); await settle({ "w.TAC": 0, "s.TAC": S["s.TAC"] + n }); r.classList.remove("going"); b.disabled = false;
  },
  async claim() {
    const b = $('[data-do="claim"]'), n = S.claim; if (!n) return; b.disabled = true; b.textContent = "Claiming";
    const from = box($("#farm .sum")); if (!STILL.matches) for (let i = 0; i < 26; i++) loose.push({ x: from.x0 + 20 + (rnd(i, 1)) * 130, y: from.y + 40 * rnd(i, 2), at: t + 0.9 * rnd(i, 3), r: i % 2 ? 2 : 6 + 5 * rnd(i, 4), rise: 210 + 90 * rnd(i, 5) });
    await wait(1.5); if (!S["w.TAC"]) V["w.TAC"] = 1e-5; land("w.TAC"); await settle({ claim: 0, "w.TAC": S["w.TAC"] + n }, 0.9); b.textContent = "Claimed";
  },
  async first() {
    const b = $('[data-do="first"]'); b.disabled = true; b.textContent = "Confirming"; const at = box($("#public .rows"));
    await sink("eth", { x: box(b).x, y: at.y0 - 60 }, null, true);
    S = { ...S }; await tween(0.5, (v) => { leaving = v; paint(); });
    document.body.dataset.water = "open"; clear = 1; swimIn = -420; V["s.ETH"] = 1e-5; S["s.ETH"] = 0.05; paint(); measure(); glad = t + 1.4; calmTo(1);
    settle({ "s.ETH": 0.05 }, 1.2); await tween(2.2, (v) => { swimIn = -420 * Math.pow(1 - v, 3); }); leaving = 0; b.disabled = false; b.textContent = "Make your first deposit";
  },
};
const calmTo = (v) => { const from = calm; tween(1, (u) => { calm = mix(from, v, u); }); };
async function act(name) { if (busy) return; if (!ACTS[name]) return say("This one isn’t part of the prototype."); busy = true; try { await ACTS[name](); } finally { busy = false; } }
function go(at) {
  runs.clear(); loose.length = rings.length = 0; busy = drop.on = false; leaving = swimIn = 0; lowest = 0; ended = at === "ended"; clear = at === "open" || ended ? 1 : 0; calm = at === "empty" ? 0.4 : 1;
  S = { ...(at === "empty" ? NONE : FULL) }; V = { ...S }; document.body.dataset.water = at === "empty" ? "empty" : clear ? "open" : "dark";
  for (const r of $$(".going")) r.classList.remove("going");
  for (const [n, text] of [["claim", "Claim 3.42 TAC"], ["private", "Make private"], ["starfish", "Move to Starfish"], ["first", "Make your first deposit"]]) { const b = $(`[data-do="${n}"]`); b.disabled = false; b.textContent = text; b.style.minWidth = ""; }
  scrollTo(0, 0); paint(); measure();
}
addEventListener("click", (e) => {
  const b = e.target.closest("[data-do], [data-go], a"); if (!b) return;
  if (b.dataset.go) go(b.dataset.go); else if (b.dataset.do) { if (!busy) b.style.minWidth = `${b.offsetWidth}px`; act(b.dataset.do); } else { e.preventDefault(); if (!b.hasAttribute("aria-current")) say("This one isn’t part of the prototype."); }
  if (STILL.matches) requestAnimationFrame(frame);
});

/* ---- a frame ---- */
function frame() { runTweens(); measure(); springs(); drawCoin(); drawSea(); drawFish(); }
let last = 0, slow = 0, skip = false;
function loop(now) {
  t += Math.min(0.05, (now - last) / 1000); last = now;
  // where a frame takes too long for 60 a second, it is drawn 30 times a second, as the site's own pictures are
  if (!(skip = slow > 13 && !skip)) { const a = performance.now(); frame(); slow = mix(slow, performance.now() - a, 0.05); }
  requestAnimationFrame(loop);
}
await document.fonts.ready;
document.documentElement.classList.toggle("still", asked.has("still"));
build(); go(asked.get("at") || "dark"); t = 2;
let resized; addEventListener("resize", () => { clearTimeout(resized); resized = setTimeout(() => { lowest = 0; build(); frame(); }, 120); }); DAY.onchange = () => { build(); frame(); };
window.shore = { act, go, frame, cost: () => slow, step(dt) { t += dt; runTweens(); }, get t() { return t; } };
if (asked.has("still") || STILL.matches) { t = 2; frame(); addEventListener("scroll", frame); } else requestAnimationFrame((now) => { last = now; requestAnimationFrame(loop); });
document.documentElement.dataset.ready = "1";
