// Prototypes for the design pass. Each one draws a 402 x 874 screen from real pixels
// (crops of simulator recordings) and plays one proposed motion in a loop.
const PITCH = 58.67, TOP = 285;
const INK_DARK = '#121214';
const ALL = [
  { n: 'Linked', f: '$32,892', c: '#2c2c2e', m: 'linked' },
  { n: 'ETH', f: '$3,266', c: '#5b4fd0', m: 'eth' },
  { n: 'USDC', f: '$895', c: '#2063b0', m: 'usdc' },
  { n: '8 more', f: '$1,124', c: '#1c1c1e', m: 'more', quiet: true },
];
const PRIVATE = [
  { n: 'Tacit', f: '$2,133', c: '#f7931a', m: 'tacit', dark: true },
  { n: 'Privacy Pools', f: '$1,367', c: '#f6f5f2', m: 'pools', dark: true },
  { n: 'Railgun', f: '$408', c: '#61616b', m: 'railgun' },
  { n: 'Aztec', f: '$120', c: '#c6f700', m: 'aztec', dark: true },
];
let K = 1; // 1 is real speed, 4 is four times slower
let SOUND = false, actx = null;

function el(parent, cls, css, html) {
  const d = document.createElement('div');
  if (cls) d.className = cls;
  if (css) Object.assign(d.style, css);
  if (html != null) d.innerHTML = html;
  parent.appendChild(d);
  return d;
}
function pic(parent, name, x, y, w, css) {
  const i = document.createElement('img');
  i.src = 'img/' + name + '.png'; i.alt = '';
  Object.assign(i.style, { position: 'absolute', left: x + 'px', top: y + 'px', width: w + 'px' }, css || {});
  parent.appendChild(i);
  return i;
}
// Part of a full 402pt frame, kept where it stands on screen.
function part(parent, name, x, y, w, h, css) {
  return el(parent, '', Object.assign({
    position: 'absolute', left: x + 'px', top: y + 'px', width: w + 'px', height: h + 'px',
    backgroundImage: `url(img/${name}.png)`, backgroundSize: '402px auto', backgroundPosition: `${-x}px ${-y}px`,
  }, css || {}));
}
function A(node, frames, dur, delay, easing) {
  return node.animate(frames, { duration: dur * K, delay: (delay || 0) * K, easing: easing || 'linear', fill: 'forwards' });
}
const SPRING = 'cubic-bezier(.2,.9,.25,1)', OUT = 'cubic-bezier(.2,.7,.3,1)', IN = 'cubic-bezier(.5,0,.9,.45)';
function at(ms, fn) { timers.push(setTimeout(fn, ms * K)); }
let timers = [];

function card(parent, it, i, last, extra) {
  const c = el(parent, 'card' + (last ? ' last' : '') + (it.dark ? ' dark' : ''), { top: (TOP + i * PITCH) + 'px', background: it.c, zIndex: 10 + i });
  const m = document.createElement('img'); m.src = `img/m_${it.m}.png`; m.className = 'mark'; m.alt = ''; c.appendChild(m);
  el(c, 'name' + (it.quiet ? ' quiet' : ''), null, it.n);
  const f = el(c, 'fig' + (it.quiet ? ' quiet' : ''), null, it.f);
  if (extra) extra(c, f);
  c.fig = f;
  return c;
}
function stack(parent, items, extra) { return items.map((it, i) => card(parent, it, i, i === items.length - 1, extra)); }
function balance(parent, text) { return el(parent, 'balance', null, text); }
// Only the characters that change roll.
function roll(node, to, dur, delay) {
  const from = node.textContent;
  node.textContent = '';
  if (from.length !== to.length) {
    const a = el(node, 'ch', null, from), b = el(a, 'in', { whiteSpace: 'nowrap', opacity: 0, color: '#fff' }, to);
    a.style.color = 'transparent'; const ghost = el(a, 'in', { whiteSpace: 'nowrap', color: '#fff' }, from);
    A(ghost, [{ opacity: 1, filter: 'blur(0px)' }, { opacity: 0, filter: 'blur(6px)' }], dur * 0.6, delay, OUT);
    A(b, [{ opacity: 0, filter: 'blur(6px)', color: '#fff' }, { opacity: 1, filter: 'blur(0px)', color: '#fff' }], dur * 0.6, delay + dur * 0.4, OUT);
    return;
  }
  [...from].forEach((ch, i) => {
    const s = el(node, 'ch', null, '');
    const a = el(s, '', null, ch === ' ' ? '&nbsp;' : ch);
    if (to[i] !== ch) {
      const b = el(s, 'in', { opacity: 0 }, to[i]);
      A(a, [{ transform: 'translateY(0)', opacity: 1 }, { transform: 'translateY(-60%)', opacity: 0 }], dur, delay + i * 25, OUT);
      A(b, [{ transform: 'translateY(60%)', opacity: 0 }, { transform: 'translateY(0)', opacity: 1 }], dur, delay + i * 25, OUT);
    }
  });
}
function homeChrome(s, lens, opts) {
  const o = opts || {};
  const l = pic(s, lens, 0, 80, 402);
  const k = pic(s, 'home_keys', 0, 525, 402);
  const low = o.noLower ? null : pic(s, 'home_lower', 0, 596.67, 402);
  return { l, k, low };
}
function foot(s, word) {
  const back = el(s, 'disc', { left: '32px', top: '781px' }, '&#8249;');
  const pill = el(s, 'pill', { left: '118px', top: '783px', width: '252px' });
  const fill = el(pill, 'fill');
  const label = el(pill, 'label', null, word);
  return { back, pill, fill, label };
}

// ---------- sound: three short sounds, one for each material
function ctx() { if (!actx) actx = new (window.AudioContext || window.webkitAudioContext)(); return actx; }
function noise(dur) {
  const c = ctx(), b = c.createBuffer(1, c.sampleRate * dur, c.sampleRate), d = b.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  const n = c.createBufferSource(); n.buffer = b; return n;
}
function tone(f0, f1, dur, vol) {
  const c = ctx(), o = c.createOscillator(), g = c.createGain(), t = c.currentTime;
  o.type = 'sine'; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + dur);
  g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  o.connect(g).connect(c.destination); o.start(t); o.stop(t + dur);
}
function hiss(dur, f0, f1, vol, type) {
  const c = ctx(), n = noise(dur), f = c.createBiquadFilter(), g = c.createGain(), t = c.currentTime;
  f.type = type || 'bandpass'; f.frequency.setValueAtTime(f0, t); f.frequency.exponentialRampToValueAtTime(f1, t + dur);
  g.gain.setValueAtTime(0.0001, t); g.gain.linearRampToValueAtTime(vol, t + dur * 0.25); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  n.connect(f).connect(g).connect(c.destination); n.start(t);
}
const SOUNDS = {
  key() { hiss(0.03, 2600, 1800, 0.18, 'highpass'); },
  card() { tone(120, 58, 0.13, 0.5); },
  slide() { hiss(0.34, 900, 2600, 0.1); },
  stamp() { tone(170, 62, 0.1, 0.8); hiss(0.04, 700, 300, 0.3, 'lowpass'); },
};
function play(name, ms) { at(ms, () => { if (SOUND) try { SOUNDS[name](); } catch (e) {} }); }

// ---------- the prototypes. Each returns its length in ms.
const P = {};

// Make private: the colour pours into the card, the paper is drawn in step by step,
// stamped, tucked, and the card is already where it lives on Home.
P.mp = (s) => {
  const home = el(s, '', { position: 'absolute', inset: 0, opacity: 0 });
  homeChrome(home, 'lens_private');
  const bal = balance(home, '$5,395');
  const cards = stack(home, PRIVATE.map((p, i) => i === 3 ? Object.assign({}, p, { f: '$1,487' }) : p));
  cards.forEach(c => { c.style.opacity = 0; });

  const paper = el(s, '', { position: 'absolute', left: '32px', top: '68px', width: '338px', height: '385px' });
  pic(paper, 'paper_grey', 0, 0, 338);
  const lime = pic(paper, 'paper_lime', 0, 0, 338, { clipPath: 'circle(0px at 64% 100%)' });
  const well = el(s, '', { position: 'absolute', left: '32px', top: '262px', width: '338px', height: '186px', overflow: 'hidden', opacity: 0 });
  const slip = el(well, '', { position: 'absolute', left: 0, top: 0, width: '338px', height: '174px' });
  pic(slip, 'paper_sent', 0, 0, 338);
  const patch = el(slip, '', { position: 'absolute', left: '244px', top: '24px', width: '90px', height: '58px', background: '#1c1c1e' });
  const stamp = el(slip, '', { position: 'absolute', left: '244px', top: '24px', width: '90px', height: '58px', opacity: 0,
    backgroundImage: 'url(img/paper_sent.png)', backgroundSize: '338px auto', backgroundPosition: '-244px -24px' });
  const pocket = el(s, '', { position: 'absolute', left: '22px', top: '448px', width: '358px', height: '112px', transform: 'translateY(440px)' });
  pic(pocket, 'card_wait', 0, 0, 358);
  const done = pic(pocket, 'card_done', 0, 0, 358, { opacity: 0 });
  const f = foot(s, 'Hold to make private');
  const word = el(s, 'footword', { opacity: 0 }, 'Sending…');
  const fin = el(s, 'footword pink', { opacity: 0 }, 'Done');

  // hold: today's circle, kept
  at(600, () => { f.label.textContent = 'Keep holding'; });
  A(lime, [{ clipPath: 'circle(0px at 64% 100%)' }, { clipPath: 'circle(520px at 64% 100%)' }], 1300, 600);
  A(f.fill, [{ width: '0%' }, { width: '100%' }], 1300, 600);
  // commit: the pocket comes up, the paper goes down to meet it, the colour pours into the card
  A(paper, [{ transform: 'translateY(0)' }, { transform: 'translateY(180px)' }], 520, 1900, SPRING);
  A(pocket, [{ transform: 'translateY(440px)' }, { transform: 'translateY(0)' }], 520, 1900, SPRING);
  A(paper, [{ clipPath: 'inset(0 0 0 0)' }, { clipPath: 'inset(0 0 0 0)', offset: 0.42 }, { clipPath: 'inset(0 0 185px 0)' }], 520, 1900, SPRING);
  at(1900, () => { lime.getAnimations().forEach(a => a.cancel()); lime.style.clipPath = 'inset(0 0 0 0)';
    A(lime, [{ clipPath: 'inset(0 0 0 0)' }, { clipPath: 'inset(200px 0 0 0)' }], 520, 0, SPRING); });
  A(f.pill, [{ opacity: 1 }, { opacity: 0 }], 150, 1900); A(word, [{ opacity: 0 }, { opacity: 1 }], 150, 2000);
  at(2430, () => { well.style.opacity = 1; paper.style.opacity = 0; });
  // the wait: each real step draws the paper a notch into the pocket
  [3000, 3700, 4400].forEach((t, i) => {
    A(slip, [{ transform: `translateY(${i * 22}px)` }, { transform: `translateY(${(i + 1) * 22}px)` }], 240, t, OUT);
    play('key', t);
  });
  // sent: the stamp comes down on what still shows
  A(stamp, [{ opacity: 0, transform: 'scale(1.8)' }, { opacity: 1, transform: 'scale(1)' }], 140, 5000, 'ease-in');
  at(5140, () => { patch.style.opacity = 0; }); play('stamp', 5130);
  A(word, [{ opacity: 1 }, { opacity: 0 }], 120, 5000); A(fin, [{ opacity: 0 }, { opacity: 1 }], 150, 5100);
  // tucked, and the card takes the weight
  A(slip, [{ transform: 'translateY(66px)' }, { transform: 'translateY(200px)' }], 380, 5750, IN); play('slide', 5750);
  A(pocket, [{ transform: 'translateY(0)' }, { transform: 'translateY(7px)', offset: 0.6 }, { transform: 'translateY(0)' }], 400, 6130, OUT); play('card', 6150);
  A(done, [{ opacity: 0 }, { opacity: 1 }], 220, 6200);
  // Done: Home comes in round the card, which is already in its seat
  A(home, [{ opacity: 0 }, { opacity: 1 }], 260, 7100);
  cards.slice(0, 3).forEach((c, i) => A(c, [{ opacity: 0, transform: 'translateY(-34px)' }, { opacity: 1, transform: 'translateY(0)' }], 320, 7100 + i * 50, SPRING));
  A(cards[3], [{ opacity: 0 }, { opacity: 1 }], 200, 7180);
  A(pocket, [{ transform: 'translateY(0)', opacity: 1 }, { transform: 'translateY(13px)', opacity: 0 }], 240, 7100, OUT);
  A(fin, [{ opacity: 1 }, { opacity: 0 }], 150, 7100); A(f.back, [{ opacity: 1 }, { opacity: 0 }], 150, 7100);
  play('card', 7250);
  return 9000;
};
P.mp.marks = [[600, 1900, 'a tick for each digit'], [1900, 0, 'paper'], [3000, 0, 'tick'], [3700, 0, 'tick'], [4400, 0, 'tick'],
  [5130, 0, 'paper, stamp sound'], [5750, 0, 'paper slides'], [6150, 0, 'card, soft thud'], [7250, 0, 'card']];

// Ready: the paper comes up from the foot behind your three answers.
P.ready = (s) => {
  const pad = part(s, 'send_amount', 0, 190, 402, 580);
  const footA = part(s, 'send_amount', 0, 770, 402, 104);
  const footB = part(s, 'send_ready', 0, 770, 402, 104, { opacity: 0 });
  const paper = part(s, 'send_ready', 0, 40, 402, 730, { transform: 'translateY(760px)' });
  const answers = part(s, 'send_amount', 0, 40, 402, 150);
  A(pad, [{ opacity: 1, transform: 'translateY(0)' }, { opacity: 0, transform: 'translateY(14px)' }], 200, 700, OUT);
  A(paper, [{ transform: 'translateY(760px)' }, { transform: 'translateY(0)' }], 420, 720, SPRING);
  A(answers, [{ opacity: 1 }, { opacity: 0 }], 140, 1000);
  A(footA, [{ opacity: 1 }, { opacity: 0 }], 160, 800); A(footB, [{ opacity: 0 }, { opacity: 1 }], 160, 900);
  [760, 880, 1000].forEach(t => play('key', t));
  return 2600;
};
P.ready.marks = [[760, 0, 'tick'], [880, 0, 'tick'], [1000, 0, 'tick']];

// Receive: each card turns about its own middle, so the stack is never empty.
P.receive = (s) => {
  const ch = homeChrome(s, 'lens_all');
  const lensB = pic(s, 'lens_private', 0, 80, 402, { opacity: 0 });
  const bal = balance(s, '$38,176');
  const hold = el(s, '', { position: 'absolute', inset: 0, perspective: '900px' });
  ALL.forEach((it, i) => {
    const seat = el(hold, 'seat', { top: (TOP + i * PITCH) + 'px', zIndex: 10 + i });
    const a = card(seat, it, 0, i === 3); a.style.top = 0; a.classList.add('face');
    const b = card(seat, PRIVATE[i], 0, i === 3, (c, f) => { el(c, 'copy', null, 'Copy'); f.remove(); });
    b.style.top = 0; b.classList.add('face', 'backface');
    A(seat, [{ transform: 'rotateX(0deg)' }, { transform: 'rotateX(-180deg)' }], 420, 900 + i * 40, 'cubic-bezier(.45,0,.3,1)');
  });
  A(lensB, [{ opacity: 0 }, { opacity: 1 }], 160, 900);
  roll(bal, '$4,028', 300, 960);
  A(ch.low, [{ opacity: 1 }, { opacity: 0 }], 200, 900);
  const mk = el(s, '', { position: 'absolute', left: 0, top: '600px', width: '402px', height: '56px', background: 'url(img/receive_on.png) 0 -600px / 402px auto', opacity: 0 });
  A(mk, [{ opacity: 0 }, { opacity: 1 }], 220, 1180);
  play('key', 900); play('card', 1250);
  return 3200;
};
P.receive.marks = [[900, 0, 'key'], [1250, 0, 'card']];

// A payment lands on the card it went to.
P.arrival = (s) => {
  homeChrome(s, 'lens_all');
  const bal = balance(s, '$38,056');
  const cards = stack(s, ALL.map((c, i) => i === 2 ? Object.assign({}, c, { f: '$775' }) : c));
  const plus = el(s, 'plus', { opacity: 0 }, '+$120');
  A(cards[2], [{ transform: 'translateY(0)' }, { transform: 'translateY(7px)', offset: 0.55 }, { transform: 'translateY(0)' }], 420, 800, OUT);
  A(cards[3], [{ transform: 'translateY(0)' }, { transform: 'translateY(3px)', offset: 0.55 }, { transform: 'translateY(0)' }], 420, 830, OUT);
  roll(cards[2].fig, '$895', 320, 900);
  roll(bal, '$38,176', 360, 980);
  A(plus, [{ opacity: 0 }, { opacity: 1 }], 200, 1100); A(plus, [{ opacity: 1 }, { opacity: 0 }], 400, 3100);
  play('card', 830);
  return 4200;
};
P.arrival.marks = [[830, 0, 'card, soft thud'], [980, 0, 'tick']];

// A page grows out of the row you tapped, and goes back onto it.
P.page = (s) => {
  const home = part(s, 'home_all', 0, 0, 402, 874);
  const page = part(s, 'month', 0, 0, 402, 874, { clipPath: 'inset(808px 22px 0px 22px round 22px)', opacity: 0 });
  const open = [{ clipPath: 'inset(808px 22px 0px 22px round 22px)', opacity: 1 }, { clipPath: 'inset(0px 0px 0px 0px round 40px)', opacity: 1 }];
  at(700, () => { page.style.opacity = 1; });
  A(page, open, 320, 700, SPRING);
  A(home, [{ opacity: 1 }, { opacity: 0 }], 190, 700);
  A(page, [open[1], open[0]], 300, 2600, SPRING);
  A(home, [{ opacity: 0 }, { opacity: 1 }], 200, 2640);
  A(page, [{ opacity: 1 }, { opacity: 0 }], 80, 2880);
  play('key', 700); play('key', 2600);
  return 4000;
};
P.page.marks = [[700, 0, 'tick'], [2600, 0, 'tick']];

// Home opens with the money first, then what is said.
P.open = (s) => {
  const top = el(s, '', { position: 'absolute', inset: 0, opacity: 0 });
  pic(top, 'lens_all', 0, 80, 402); pic(top, 'home_keys', 0, 525, 402);
  balance(top, '$38,176'); stack(top, ALL);
  A(top, [{ opacity: 0 }, { opacity: 1 }], 160, 500);
  [[604, 66], [676, 70], [752, 30], [800, 74]].forEach(([y, h], i) => {
    const b = part(s, 'home_all', 0, y, 402, h, { opacity: 0, transformOrigin: i === 0 ? '80% 50%' : '30% 50%' });
    A(b, [{ opacity: 0, transform: 'scale(.72)' }, { opacity: 1, transform: 'scale(1)' }], 380, 700 + i * 120, 'cubic-bezier(.3,1.35,.5,1)');
  });
  return 3200;
};

// A move finishing while you are on Home: one place says it, and it lands in the month.
P.away = (s) => {
  part(s, 'home_all', 0, 0, 402, 874);
  el(s, '', { position: 'absolute', left: '250px', top: '822px', width: '120px', height: '34px', background: '#121214' });
  const fig = el(s, 'rowfig', { left: '250px', top: '825px', width: '108px' }, '$1,770');
  const bar = el(s, 'glassbar', { transform: 'translateY(90px)' }, '<b>Sending on Base</b><span>120 USDC to ana.eth</span>');
  A(bar, [{ transform: 'translateY(90px)' }, { transform: 'translateY(0)' }], 300, 500, SPRING);
  at(1900, () => { bar.innerHTML = '<b>Sent</b><span>120 USDC to ana.eth</span>'; });
  A(bar, [{ transform: 'translateY(0) scale(1)', opacity: 1 }, { transform: 'translateY(92px) scale(.5)', opacity: 0 }], 320, 2900, IN);
  roll(fig, '$1,890', 320, 3150);
  const ring = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  ring.setAttribute('viewBox', '0 0 120 44'); ring.setAttribute('class', 'ring');
  ring.innerHTML = '<path d="M14 24 C 10 8, 58 2, 96 8 C 122 13, 118 36, 80 40 C 44 43, 8 40, 12 20" fill="none" stroke="#8e8e93" stroke-width="2" stroke-linecap="round" pathLength="1" stroke-dasharray="1" stroke-dashoffset="1"/>';
  s.appendChild(ring);
  A(ring.firstChild, [{ strokeDashoffset: 1 }, { strokeDashoffset: 0 }], 700, 3400, OUT);
  A(ring, [{ opacity: 1 }, { opacity: 0 }], 500, 6000);
  play('stamp', 1900); play('key', 3200);
  return 7000;
};
P.away.marks = [[1900, 0, 'paper'], [3200, 0, 'tick']];

// A pick between All and Private: the words change at the middle, so two sets never show at once.
P.lens = (s) => {
  const ch = homeChrome(s, 'lens_all');
  const lensB = pic(s, 'lens_private', 0, 80, 402, { opacity: 0 });
  const bal = balance(s, '$38,176');
  const cards = stack(s, ALL);
  at(800, () => {});
  A(lensB, [{ opacity: 0 }, { opacity: 1 }], 120, 800);
  cards.forEach((c, i) => {
    const p = PRIVATE[i];
    A(c, [{ background: ALL[i].c }, { background: p.c }], 180, 800 + i * 18);
    const inner = [...c.children];
    inner.forEach(n => A(n, [{ opacity: 1 }, { opacity: 0 }], 70, 800 + i * 18));
    at(880 + i * 18, () => {
      c.querySelector('.mark').src = `img/m_${p.m}.png`; c.querySelector('.name').textContent = p.n; c.fig.textContent = p.f;
      c.classList.toggle('dark', !!p.dark); c.querySelector('.name').classList.remove('quiet'); c.fig.classList.remove('quiet');
      inner.forEach(n => A(n, [{ opacity: 0 }, { opacity: 1 }], 90, 0));
    });
  });
  roll(bal, '$4,028', 300, 820);
  play('key', 800);
  return 2800;
};
P.lens.marks = [[800, 0, 'key']];

// Hold to send: the paper is handed over. It lifts as you let go and is stamped when the money has gone.
P.send = (s) => {
  part(s, 'send_ready', 0, 0, 402, 874);
  el(s, '', { position: 'absolute', left: '20px', top: '60px', width: '362px', height: '540px', background: '#000' });
  const paper = part(s, 'send_ready', 20, 60, 362, 540, { transformOrigin: '30% 0%' });
  const stamp = el(paper, 'stampbox', { opacity: 0 }, 'Sent');
  const pill = el(s, 'pill', { left: '184px', top: '783px', width: '186px' });
  const fill = el(pill, 'fill pinkfill'); const label = el(pill, 'label', null, 'Hold to send');
  at(600, () => { label.textContent = 'Keep holding'; });
  A(fill, [{ width: '0%' }, { width: '100%' }], 500, 600);
  A(paper, [{ transform: 'translateY(0) rotate(0deg)' }, { transform: 'translateY(-7px) rotate(-1.1deg)' }], 260, 1100, 'cubic-bezier(.3,1.3,.5,1)');
  at(1100, () => { label.textContent = 'Sending…'; fill.style.opacity = 0; });
  A(stamp, [{ opacity: 0, transform: 'rotate(-7deg) scale(1.8)' }, { opacity: 1, transform: 'rotate(-7deg) scale(1)' }], 140, 2300, 'ease-in');
  A(paper, [{ transform: 'translateY(-7px) rotate(-1.1deg)' }, { transform: 'translateY(-4px) rotate(-1.1deg)', offset: 0.4 }, { transform: 'translateY(-7px) rotate(-1.1deg)' }], 200, 2440, OUT);
  at(2440, () => { label.textContent = 'Done'; label.style.color = '#ff375f'; });
  play('slide', 1100); play('stamp', 2430);
  return 4600;
};
P.send.marks = [[600, 0, 'tick'], [1100, 0, 'paper, paper slides'], [2430, 0, 'paper, stamp sound']];

// The stack has depth: the cards behind shift a point or two as the phone leans.
P.lean = (s) => {
  homeChrome(s, 'lens_private');
  balance(s, '$4,028');
  const cards = stack(s, PRIVATE);
  cards.forEach((c, i) => {
    const d = (3 - i) * 1.4;
    c.animate([{ transform: `translateY(${-d}px)` }, { transform: `translateY(${d}px)` }], { duration: 2200 * K, direction: 'alternate', iterations: 4, easing: 'ease-in-out' });
    const g = el(c, 'glint');
    g.animate([{ transform: 'translateX(-40%)' }, { transform: 'translateX(40%)' }], { duration: 2200 * K, direction: 'alternate', iterations: 4, easing: 'ease-in-out' });
  });
  return 8800;
};

// ---------- running them
function mount(box) {
  const name = box.dataset.proto, stage = box.querySelector('.stage'), track = box.parentElement.querySelector('.track');
  let on = false, loop = null;
  function cycle() {
    timers.forEach(clearTimeout); // timers are per page: prototypes are few and short
    stage.innerHTML = '';
    const len = P[name](stage);
    if (track) drawTrack(track, P[name].marks || [], len);
    loop = setTimeout(cycle, len * K + 300);
  }
  box.start = () => { if (!on) { on = true; cycle(); } };
  box.stop = () => { on = false; clearTimeout(loop); stage.getAnimations({ subtree: true }).forEach(a => a.cancel()); };
  box.addEventListener('click', () => { box.stop(); box.start(); });
}
function drawTrack(track, marks, len) {
  track.innerHTML = '';
  marks.forEach(([t, t1, label]) => {
    const m = el(track, t1 ? 'span' : 'tick', { left: (t / len * 100) + '%', width: t1 ? ((t1 - t) / len * 100) + '%' : null });
    m.title = label;
  });
  const head = el(track, 'head');
  head.animate([{ left: '0%' }, { left: '100%' }], { duration: len * K, easing: 'linear' });
  const list = track.nextElementSibling;
  if (list && !list.dataset.done) { list.dataset.done = 1; list.textContent = 'Felt and heard, in order: ' + marks.map(m => m[2]).join(' · '); }
}
// One prototype plays at a time: the one nearest the middle of the window.
let current = null;
function pickCurrent() {
  const boxes = [...document.querySelectorAll('.phone[data-proto]')];
  const mid = innerHeight / 2;
  let best = null, bd = 1e9;
  boxes.forEach(b => { const r = b.getBoundingClientRect(); const d = Math.abs((r.top + r.bottom) / 2 - mid); if (r.bottom > 0 && r.top < innerHeight && d < bd) { bd = d; best = b; } });
  if (best !== current) { if (current) current.stop(); current = best; if (current && !reduced()) current.start(); }
  document.querySelectorAll('video').forEach(v => { const r = v.getBoundingClientRect(); (r.bottom > 0 && r.top < innerHeight && !reduced()) ? v.play().catch(() => {}) : v.pause(); });
}
function reduced() { return matchMedia('(prefers-reduced-motion: reduce)').matches && !window.forcePlay; }
function setSpeed(k) {
  K = k;
  document.querySelectorAll('video').forEach(v => { v.playbackRate = (+v.dataset.slow || 4) / k; });
  document.querySelectorAll('[data-speed]').forEach(b => b.setAttribute('aria-pressed', String(+b.dataset.speed === k)));
  if (current) { current.stop(); current.start(); }
}
addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('.phone[data-proto]').forEach(mount);
  document.querySelectorAll('[data-speed]').forEach(b => b.addEventListener('click', () => setSpeed(+b.dataset.speed)));
  const snd = document.getElementById('sound');
  snd.addEventListener('click', () => { SOUND = !SOUND; if (SOUND) ctx().resume(); snd.setAttribute('aria-pressed', String(SOUND)); snd.textContent = SOUND ? 'Sound on' : 'Sound off'; });
  document.querySelectorAll('[data-sound]').forEach(b => b.addEventListener('click', () => { try { ctx().resume(); SOUNDS[b.dataset.sound](); } catch (e) {} }));
  const pm = document.getElementById('playmotion');
  if (pm) pm.addEventListener('click', () => { window.forcePlay = true; pm.hidden = true; pickCurrent(); if (current) current.start(); });
  if (pm && !reduced()) pm.hidden = true;
  setSpeed(1);
  addEventListener('scroll', pickCurrent, { passive: true }); addEventListener('resize', pickCurrent);
  pickCurrent();
});
