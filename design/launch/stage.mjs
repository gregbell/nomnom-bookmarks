// The launch video, as a page that can show any of its frames: `seek(frame)`.
// A frame depends on nothing but its number, so they can be drawn in any order.
//   stage.html?format=wide | tall [&at=<beat>]
import { at, beat, bubblePop, fps, frames } from './beats.mjs';

const asked = new URLSearchParams(location.search);
const tall = asked.get('format') === 'tall';
const W = tall ? 1080 : 1920, H = tall ? 1920 : 1080;
const pick = (wide, high) => (tall ? high : wide);

const ink = '#24122E', mango = '#FFB627', tongue = '#FF6F7D';
const colors = ['#FFBE3D', '#8FCBFF', '#B9A5FF', '#FF9088', '#7EDDB8', '#FFB3DC', '#C3E261'];
const [, blue, purple, coral, green, pink, lime] = colors;
const colorOf = (tag) => colors[[...tag].reduce((sum, c) => sum + c.charCodeAt(0), 0) % 7];

// ---- Movement

const clamp = (x, low = 0, high = 1) => Math.min(high, Math.max(low, x));
const mix = (a, b, x) => a + (b - a) * x;
const out = (x) => 1 - (1 - x) ** 4;
const into = (x) => x ** 3;
const both = (x) => (x < 0.5 ? 4 * x ** 3 : 1 - (-2 * x + 2) ** 3 / 2);
let b = 0; // now, in beats
/** How far from one beat to another, 0 to 1. */
const go = (from, to, ease = out) => ease(clamp((b - from) / (to - from)));
/** From 0 to 1 and a little too far, starting at a beat. */
function spring(from, speed = 2.6, calm = 0.5) {
  const s = (b - from) * beat;
  if (s <= 0) return 0;
  const w = 2 * Math.PI * speed, d = w * Math.sqrt(1 - calm * calm);
  return 1 - Math.exp(-calm * w * s) * (Math.cos(d * s) + ((calm * w) / d) * Math.sin(d * s));
}
/** A short push that dies out: 0, up to about 1, and back. */
function kick(from, long = 0.6) {
  const x = (b - from) / long;
  return x < 0 || x > 1 ? 0 : Math.sin(Math.PI * Math.sqrt(x)) * (1 - x);
}
function random(seed) {
  let s = seed;
  return () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ---- Making things

const stage = document.getElementById('stage');
stage.style.cssText = `width:${W}px;height:${H}px`;
function el(parent, style = '', { cls = '', html = '', tag = 'div' } = {}) {
  const made = document.createElement(tag);
  made.className = cls;
  made.style.cssText = style;
  made.innerHTML = html;
  parent.append(made);
  return made;
}
const show = (what, on) => {
  what.shown ??= what.style.display;
  what.style.display = on ? what.shown : 'none';
};
/** Moves something by its own middle. */
function put(what, { x = 0, y = 0, s = 1, sx = s, sy = s, r = 0, o = 1 } = {}) {
  what.style.transform = `translate(${x}px,${y}px) rotate(${r}deg) scale(${sx},${sy})`;
  what.style.opacity = o;
}
const scene = (color, z) => el(stage, `background:${color};z-index:${z}`, { cls: 'scene' });
/** Shows a scene through a circle that grows from a point. */
function wipe(what, from, x, y, long = 1) {
  const p = go(from - 0.15, from - 0.15 + long, both);
  show(what, p > 0);
  what.style.clipPath = p >= 1 ? '' : `circle(${p * Math.hypot(Math.max(x, W - x), Math.max(y, H - y))}px at ${x}px ${y}px)`;
}
/** Big words that arrive one after the other. */
function line(parent, text, { x, y, size, color = ink, center = false, cls = 'big', weight = '', z = 0 }) {
  const box = el(parent, `left:${x}px;top:${y}px;font-size:${size}px;color:${color};${z ? `z-index:${z};` : ''}${weight ? `font-weight:${weight};` : ''}${center ? 'transform:translateX(-50%)' : ''}`, { cls });
  box.words = text.split(' ').map((word, i, all) => {
    const span = document.createElement('span');
    span.textContent = word + (i < all.length - 1 ? ' ' : '');
    box.append(span);
    return span;
  });
  return box;
}
function arrive(words, from, step = 0.25, rise = 0.5) {
  words.words.forEach((word, i) => {
    const p = spring(from + i * step, 2.4, 0.62);
    word.style.opacity = clamp((b - from - i * step) * 5);
    word.style.transform = `translateY(${(1 - p) * rise}em)`;
  });
}

const waiting = [];
/** Shows a picture, and makes the frame wait until it is really there. */
function picture(img, src) {
  if (img.src.endsWith(src)) return;
  img.src = src;
  waiting.push(img.decode());
}
const clips = {};
for (const name of ['share', 'phone', 'computer', 'dark', 'dark-computer', 'button']) {
  clips[name] = await (await fetch(`/build/launch/clips/${name}/clip.json`)).json();
}
const still = (name, frame) =>
  `/build/launch/clips/${name}/${clips[name].frames[Math.round(clamp(frame, 0, clips[name].frames.length - 1))]}.png`;
/**
 * The frame of a clip that belongs to now. Each cue is a beat and a frame. A clip
 * runs at its own speed from there, and waits for the next cue.
 */
function cued(cues) {
  let i = cues.findLastIndex(([when]) => b >= when);
  if (i < 0) return cues[0][1];
  const [when, frame] = cues[i], end = cues[i + 1]?.[1] ?? Infinity;
  return Math.min(frame + (b - when) * beat * fps, Math.max(frame, end - 1));
}

/** A phone of no particular make. Its screen is 390 by 844. */
function phone(parent, dark = false) {
  const body = el(parent, 'width:414px;height:868px;border-radius:66px;transform-origin:0 0', { cls: 'device' });
  const screen = el(body, `left:12px;top:12px;width:390px;height:844px;border-radius:54px;background:${dark ? '#17101C' : '#fff'}`, { cls: 'screen' });
  const under = el(screen, 'inset:0');
  const color = dark ? '#F8F3FB' : ink;
  const bar = el(screen, 'left:0;top:0;width:390px;height:50px', {
    html: `<div style="left:34px;top:15px;font:600 16px/1.2 Onest;color:${color}">9:41</div>
      <div style="left:184px;top:14px;width:22px;height:22px;border-radius:11px;background:#0d0611"></div>
      <svg style="right:30px;top:17px" width="48" height="16" viewBox="0 0 48 16" fill="${color}"><rect x="0" y="9" width="3.500" height="6" rx="1"/><rect x="5" y="6" width="3.500" height="9" rx="1"/><rect x="10" y="3" width="3.500" height="12" rx="1"/><rect x="22" y="2.500" width="23" height="12" rx="4" fill="none" stroke="${color}" stroke-width="1.500"/><rect x="24.500" y="5" width="15" height="7" rx="2"/><rect x="46" y="6" width="2" height="5" rx="1"/></svg>`,
  });
  const img = el(screen, 'width:390px;height:844px', { tag: 'img' });
  const dot = finger(screen);
  return {
    body, under, img, dot, bar,
    /** By the middle of the phone's edge at the bottom. */
    place: (x, bottom, s, r = 0) => (body.style.transform = `translate(${x}px,${bottom}px) rotate(${r}deg) scale(${s}) translate(-207px,-868px)`),
  };
}
/** Where a finger taps. */
function finger(parent) {
  const dot = el(parent, 'width:64px;height:64px;margin:-32px 0 0 -32px;border-radius:50%;background:rgba(36,18,46,.28);border:3px solid rgba(255,255,255,.75);z-index:9');
  return (taps) => {
    const now = taps.find(([when]) => b > when - 0.35 && b < when + 0.45);
    show(dot, !!now);
    if (!now) return;
    const [when, x, y] = now, before = go(when - 0.35, when), after = go(when, when + 0.45);
    put(dot, { x, y, s: b < when ? mix(1.7, 0.8, before) : mix(0.8, 1.6, after), o: b < when ? before : 1 - after });
  };
}
const middle = ([x, y, w, h]) => [x + w / 2, y + h / 2];
/** A mouse pointer that glides between places: [arrives, x, y, clicks]. */
function pointer(parent, size = 1) {
  const box = el(parent, `z-index:9;transform-origin:0 0`, {
    html: `<svg width="${46 * size}" height="${58 * size}" viewBox="0 0 46 58" style="left:${-5 * size}px;top:${-4 * size}px"><path d="M6 5v39l9.500-8.500 6.500 15 7.500-3.300-6.500-14.700H36Z" fill="${ink}" stroke="#fff" stroke-width="4" stroke-linejoin="round"/></svg>`,
  });
  return (path) => {
    let [, x, y] = path[0], press = 0;
    path.forEach(([when, nx, ny, click], i) => {
      if (i) {
        const p = go(Math.max(path[i - 1][0] + 0.1, when - 0.8), when - 0.08, both);
        x = mix(x, nx, p);
        y = mix(y, ny, p);
      }
      if (click) press += kick(when - 0.12, 0.45);
    });
    put(box, { x, y, s: 1 - press * 0.22, o: go(path[0][0], path[0][0] + 0.2) });
  };
}

// ---- 1. A good link, lost

const s1 = scene(ink, 1);
const world = el(s1, `width:${W}px;height:${H}px;transform-origin:0 0`);
const find = tall
  ? [line(world, 'You find', { x: 540, y: 250, size: 180, color: '#fff', center: true, z: 5 }), line(world, 'a good link.', { x: 540, y: 430, size: 180, color: '#fff', center: true, z: 5 })]
  : [line(world, 'You find a good link.', { x: 960, y: 130, size: 184, color: '#fff', center: true, z: 5 })];
const lose = tall
  ? [line(world, 'Then you', { x: 540, y: 250, size: 180, color: '#fff', center: true, z: 5 }), line(world, 'lose it.', { x: 540, y: 430, size: 180, color: '#fff', center: true, z: 5 })]
  : [line(world, 'Then you lose it.', { x: 960, y: 130, size: 184, color: '#fff', center: true, z: 5 })];
function card(parent, { width, tile, size, title, host, letter, color, tags }) {
  return el(parent, `width:${width}px;border-radius:${tile * 0.5}px;background:#fff;padding:${tile * 0.3}px;display:flex;gap:${tile * 0.26}px;align-items:center`, {
    html: `<div style="position:static;flex:none;width:${tile}px;height:${tile}px;border-radius:${tile / 3}px;background:${color};display:grid;place-items:center;font:700 ${tile * 0.5}px/1 Gabarito">${letter}</div>
      <div style="position:static;font:600 ${size}px/1.2 Onest;letter-spacing:-.01em">${title}
      <div style="position:static;display:flex;gap:${size * 0.5}px;align-items:center;margin-top:${size * 0.2}px;font:400 ${size * 0.62}px/1.3 Onest;letter-spacing:0;color:#6A5D75">${host}${tags.map((t) => `<span style="display:flex;align-items:center;gap:${size * 0.18}px"><i style="width:${size * 0.24}px;height:${size * 0.24}px;border-radius:50%;background:${colorOf(t)}"></i>${t}</span>`).join('')}</div></div>`,
  });
}
const good = card(world, {
  width: pick(1110, 900), tile: pick(170, 190), size: pick(56, 62), letter: 'F', color: lime,
  title: 'A Field Guide to Night Trains', host: 'nighttrains.example', tags: tall ? ['travel'] : ['trains', 'travel'],
});
good.style.left = `${(W - pick(1110, 900)) / 2}px`;
good.style.top = `${pick(560, 900)}px`;

const junk = ['New tab', 'New tab', 'READ LATER', 'Untitled', 'Search results', 'Inbox (2,481)', 'interesting.pdf', 'interesting (1).pdf', 'that one article', 'Note to self', 'where was that', 'Saved messages', 'Home', 'Log in', 'tab 47', 'New tab', 'Re: Re: Fwd: link', 'Screenshot 114', 'Page not found', 'for the weekend', 'New tab', 'read this!!', 'Untitled (2)', 'Bookmarks bar', 'Other bookmarks', 'New folder', 'New folder (3)'];
const pile = [];
{
  const next = random(7);
  const high = pick(106, 116), top = pick(395, 690);
  const shades = ['#3D2D49', '#493756', '#574364', '#655072'];
  // More than the screen shows, because the camera moves back.
  const under = 5, rows = Math.ceil((H - top) / high);
  for (let row = -under; row < rows; row++) {
    let x = -W * 0.45 - next() * 200;
    while (x < W * 1.45) {
      const text = junk[Math.floor(next() * junk.length)];
      const width = 150 + text.length * 19 + next() * 40;
      const tab = el(world, `width:${width}px;height:${high - 10}px;border-radius:30px;background:${shades[Math.floor(next() * 4)]};color:#D9CFE1;font:500 34px/1 Onest;display:flex;align-items:center;gap:18px;padding:0 28px;white-space:nowrap`, {
        html: `<i style="flex:none;width:30px;height:30px;border-radius:50%;background:rgba(255,255,255,.2)"></i>${text}<span style="margin-left:auto;opacity:.5;font-size:30px">✕</span>`,
      });
      pile.push({
        tab, x, y: H - (row + 1) * high + 14 + next() * 18, r: (next() - 0.5) * 9,
        when: mix(at.lost - 0.4, 6.4, (Math.max(row, 0) + next() * 1.3) / (rows + 0.6)), spin: (next() - 0.5) * 60,
      });
      x += width + 8;
    }
  }
}

// ---- 2. The mouth

const s2 = el(stage, 'z-index:3', { cls: 'scene' });
const inside = el(stage, `z-index:2;background:${ink}`, { cls: 'scene' });
s2.innerHTML = `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><path id="skin" fill="${mango}" fill-rule="evenodd"/><path id="tongue" fill="${tongue}"/><g id="crumbs"></g></svg>`;
const [skin, lick, crumbs] = ['skin', 'tongue', 'crumbs'].map((id) => document.getElementById(id));
/** The icon's mouth. `k` is its size, `open` the jaw (34 in the icon), `out` the tongue. */
function mouth({ x, y, k, open, tongueOut, sx = 1, sy = 1 }) {
  const X = (u) => (x + (u - 50) * k * sx).toFixed(2), Y = (v) => (y + (v - 48) * k * sy).toFixed(2);
  const lip = 31 + Math.max(0, 34 - open) * 0.36; // the upper lip comes down a little
  const r = 4 * k;
  // Closed, it is a smile. From 20 on it is the icon's shape.
  const shut = 1 - clamp(open / 20), sag = 11 * shut, low = sag + Math.max(open, 5.5 * shut);
  skin.setAttribute('d', `M0 0H${W}V${H}H0Z M${X(20)} ${Y(lip)}Q${X(50)} ${Y(lip + sag * 2)} ${X(80)} ${Y(lip)}A${r * sx} ${r * sy} 0 0 1 ${X(84)} ${Y(lip + 4.3)}A${34 * k * sx} ${low * k * sy} 0 0 1 ${X(16)} ${Y(lip + 4.3)}A${r * sx} ${r * sy} 0 0 1 ${X(20)} ${Y(lip)}Z`);
  // The tongue grows out of the throat. Past 1 it only gets longer.
  const h = Math.max(tongueOut, 0), broad = Math.min(h, 1);
  const T = (v) => Y(lip + 14 + (v - 45) * h), U = (u) => X(50 + (u - 50) * broad);
  lick.setAttribute('d', h < 0.03 ? '' : `M${U(37)} ${T(58)}A${13 * k * sx * broad} ${13 * k * sy * h} 0 0 1 ${U(63)} ${T(58)}V${T(87.5)}A${2 * k * sx * broad} ${2 * k * sy * h} 0 0 1 ${U(59.8)} ${T(89.1)}L${U(50)} ${T(81.5)}L${U(40.2)} ${T(89.1)}A${2 * k * sx * broad} ${2 * k * sy * h} 0 0 1 ${U(37)} ${T(87.5)}Z`);
}
/** Crumbs fly off at every bite, in the colors of the tags. */
const bites = [[at.chomp, 34, 1], [at.chews[0], 14, 0.7], [at.chews[1], 14, 0.7], [at.chomp2, 34, 1], [at.chew2, 14, 0.7]];
const crumbed = [];
{
  const next = random(21);
  for (const [when, many, force] of bites) {
    for (let i = 0; i < many; i++) {
      const dot = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
      dot.setAttribute('fill', [ink, ...colors.slice(1), '#fff'][Math.floor(next() * 8)]);
      crumbs.append(dot);
      const side = next() < 0.5 ? -1 : 1, up = next();
      crumbed.push({ dot, when, side, vx: side * mix(250, 1500, next()) * force, vy: -mix(200, 1500, up) * force, r: mix(9, 34, next() ** 2) * pick(1, 1.1), from: next() });
    }
  }
}
function fly(x, y, k) {
  for (const c of crumbed) {
    const s = (b - c.when) * beat;
    const on = s > 0 && s < 1;
    show(c.dot, on);
    if (!on) continue;
    c.dot.setAttribute('cx', x + c.side * 34 * k * c.from + c.vx * s * (1 - s * 0.25));
    c.dot.setAttribute('cy', y - 5 * k + c.vy * s + 2600 * s * s);
    c.dot.setAttribute('r', c.r * clamp(1.6 - s * 1.7));
  }
}
const words = el(stage, 'z-index:4', { cls: 'scene' });
const name = pick(196, 232);
const nom1 = el(words, `font-size:${name}px`, { cls: 'big', html: 'Nom' });
const nom2 = el(words, `font-size:${name}px`, { cls: 'big', html: 'Nom' });
const rest = el(words, `font-size:${pick(name, 190)}px`, { cls: 'big', html: 'Bookmarks' });
const tag1 = line(words, 'Save the good links.', { x: W / 2, y: pick(800, 1330), size: pick(88, 92), center: true, cls: 'text', weight: 500 });
const address = el(words, `width:${pick(1130, 940)}px;height:${pick(118, 112)}px;left:${W / 2 - pick(565, 470)}px;top:${pick(812, 1330)}px;border-radius:60px;background:${ink};color:#fff;font:600 ${pick(52, 44)}px/1 Onest`, { cls: 'pill', html: 'github.com/gregbell/nomnom-bookmarks' });
const free = line(words, 'Free and open source', { x: W / 2, y: pick(962, 1486), size: pick(46, 48), center: true, cls: 'text', weight: 500 });
const tag2 = line(words, 'Save the good links.', { x: W / 2, y: pick(676, 1190), size: pick(76, 84), center: true, cls: 'text', weight: 500 });

/** Zooms out until the scene turns out to be inside a mouth, which then closes. */
function eat(world, { pull, chomp, chews, open, k1, k2, y1, y2 }) {
  const reach = pick(Math.hypot(960, 1100), Math.hypot(540, 1950));
  const k0 = (reach * 1.06) / 34, y0 = 17 * k0 - 40;
  const p = go(pull, chomp - 0.55, both);
  const settle = spring(open, 2.2, 0.62);
  const k = b < open - 0.05 ? k0 * (k1 / k0) ** p : mix(k1, k2, settle);
  const y = b < open - 0.05 ? mix(y0, y1, (k0 - k) / (k0 - k1)) : mix(y1, y2, settle);
  if (world) world.style.transform = `translate(${W / 2}px,${y}px) scale(${k / k0}) translate(${-W / 2}px,${-y0}px)`;
  let jaw = 34, tip = 0, sx = 1, sy = 1, x = W / 2;
  tip = go(chomp - 0.85, chomp - 0.5) - go(chomp - 0.32, chomp - 0.1);
  jaw += 7 * go(chomp - 0.6, chomp - 0.25, both);
  jaw = mix(jaw, 0.8, go(chomp - 0.2, chomp, into));
  for (const bite of chews) jaw += 15 * Math.sin(Math.PI * go(bite - 0.8, bite, (x) => x));
  for (const [i, bite] of [chomp, ...chews].entries()) {
    const push = kick(bite, 0.7) * (i ? 0.6 : 1);
    sx += push * 0.1;
    sy -= push * 0.5;
    x += (i % 2 ? 1 : -1) * push * k * 1.6;
  }
  if (b >= open) {
    jaw = mix(0.8, 34, spring(open, 3, 0.42));
    tip = spring(open + 0.12, 2.8, 0.38);
  }
  return { x, y, k, open: Math.max(jaw, 0.8), tongueOut: tip, sx, sy };
}

// ---- 3. Save from your phone, browser, terminal

const s3 = scene(blue, 5);
const grounds = [lime, purple].map((c) => el(s3, `background:${c}`, { cls: 'scene' }));
const from = tall
  ? [line(s3, 'Save from your', { x: 540, y: 130, size: 132, center: true })]
  : [line(s3, 'Save from', { x: 130, y: 270, size: 178 }), line(s3, 'your', { x: 130, y: 448, size: 178 })];
const roll = el(s3, tall ? `left:0;top:262px;width:1080px;height:170px;overflow:hidden` : 'left:120px;top:626px;width:900px;height:230px;padding-left:10px;overflow:hidden');
const places = ['phone.', 'browser.', 'terminal.'].map((word) => el(roll, `font-size:${pick(178, 132)}px;${tall ? 'width:1080px;text-align:center' : ''}`, { cls: 'big', html: word }));

const jars = (w, h, gap) => [0.35, 0.62, 0.92].map((full, i) => `<div style="left:${i * (w + gap)}px;top:0;width:${w}px;height:${h}px;border-radius:${w * 0.12}px;background:#F0E3CB;overflow:hidden"><div style="left:0;right:0;bottom:0;height:${full * 100}%;background:#DDB987"></div></div>`).join('');
const site = (s) => `
  <div style="left:0;top:0;width:100%;height:${64 * s}px;background:#E9D8BD;font:500 ${19 * s}px/${64 * s}px 'Noto Serif';padding-left:${24 * s}px">The Slow Kitchen</div>
  <div style="left:${24 * s}px;top:${92 * s}px;width:${330 * s}px;font:700 ${38 * s}px/1.18 'Noto Serif';color:#2A2019;letter-spacing:-.01em">A Sourdough Starter in Seven Days</div>
  <div style="left:${24 * s}px;top:${244 * s}px;width:${330 * s}px;font:italic 400 ${17 * s}px/1.45 'Noto Serif';color:#2A2019">Flour, water and a little patience.</div>
  <div style="left:${24 * s}px;top:${290 * s}px">${jars(106 * s, 130 * s, 12 * s)}</div>
  <div style="left:${24 * s}px;top:${446 * s}px;width:${342 * s}px;font:400 ${17 * s}px/1.6 'Noto Serif';color:#2A2019">Mix flour and water in a jar. Leave it on the counter. Tomorrow, throw half away and feed the rest. After a week it smells like yogurt and doubles in a few hours.</div>`;
const ph3 = phone(s3);
el(ph3.under, 'inset:0;background:#FDF8EE', { html: `
  <div style="left:0;top:0;width:390px;height:112px;background:#fff"></div>
  <div style="left:16px;top:58px;width:306px;height:42px;border-radius:21px;background:#F4F2F8;font:500 15px/42px Onest;padding-left:20px">slowkitchen.example</div>
  <svg style="left:336px;top:64px" width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="${ink}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="12" r="2.600"/><circle cx="17.500" cy="5.500" r="2.600"/><circle cx="17.500" cy="18.500" r="2.600"/><path d="m8.400 10.700 6.800-3.900M8.400 13.300l6.800 3.900"/></svg>
  <div style="left:0;top:112px;width:390px;height:732px">${site(1)}</div>` });

const BW = pick(880, 980), BH = pick(900, 1190);
const win = el(s3, `width:${BW}px;height:${BH}px;border-radius:40px;background:#FDF8EE;border:10px solid ${ink};overflow:hidden`, { html: `
  <div style="left:0;top:0;width:100%;height:64px;background:${ink}"></div>
  <div style="left:20px;top:12px;width:${pick(430, 460)}px;height:60px;border-radius:20px 20px 0 0;background:#fff;font:500 24px/50px Onest;padding-left:26px;white-space:nowrap">A Sourdough Starter in …</div>
  <div style="left:0;top:64px;width:100%;height:80px;background:#fff"></div>
  <div style="left:20px;top:76px;width:${BW - 150}px;height:56px;border-radius:28px;background:#F4F2F8;font:500 25px/56px Onest;padding-left:28px">slowkitchen.example/starter</div>
  <div style="left:0;top:144px;width:100%;height:${BH}px">${site(pick(1.6, 1.9))}</div>` });
const knob = el(win, `left:${BW - 104}px;top:72px;width:64px;height:64px;border-radius:32px;display:grid;place-items:center`, { html: '<img src="/assets/icon/icon-rounded.svg" width="44" height="44" style="position:static">' });
const PS = pick(1.31, 1.72);
const pop = el(win, `width:380px;border-radius:14px;overflow:hidden;background:#fff;right:16px;top:150px;transform-origin:92% 0;box-shadow:0 14px 50px rgba(36,18,46,.35)`);
const popImg = el(pop, 'position:static;display:block;width:380px', { tag: 'img' });
const popDot = pointer(win, pick(1.1, 1.3));

const TW = pick(880, 960), TH = pick(640, 720), ts = pick(37, 40);
const term = el(s3, `width:${TW}px;height:${TH}px;border-radius:40px;background:${ink};overflow:hidden`, {
  html: ['#FF6F7D', '#FFB627', '#7EDDB8'].map((c, i) => `<div style="left:${34 + i * 34}px;top:32px;width:20px;height:20px;border-radius:50%;background:${c}"></div>`).join(''),
});
const typed = el(term, `left:40px;top:92px;font-size:${ts}px;line-height:1.55;color:#F8F3FB`, { cls: 'mono' });
const command = [['$ ', '#B9ADC3'], ['nomnom save', mango], [' \\\n    slowkitchen.example/starter \\\n', '#F8F3FB'], ['    --title', blue], [' "A Sourdough Starter" \\\n', '#F8F3FB'], ['    --tags', blue], [' recipes,howto', '#F8F3FB']];
function type(parts, count) {
  let left = count, html = '';
  for (const [text, color] of parts) {
    if (left <= 0) break;
    html += `<span style="color:${color}">${text.slice(0, left).replaceAll('<', '&lt;')}</span>`;
    left -= text.length;
  }
  return html;
}
const lengthOf = (parts) => parts.reduce((n, [text]) => n + text.length, 0);

// ---- 4. Tags

const s4 = scene('#fff', 6);
const ph4 = phone(s4);
const bubbles = Object.entries(clips.phone.bubbles).map(([tag, [x, y, r, count]]) => ({ tag, x, y, r, count }));
const cloud = el(s4, 'left:0;top:0;transform-origin:0 0');
{
  // Around the words first: push the bubbles apart until nothing touches.
  const next = random(3), grow = pick(2.45, 2.3);
  const room = pick([560, 175], [500, 200]);
  bubbles.forEach((one, i) => {
    const turn = i * 2.39996 + 0.6;
    one.R = one.r * grow;
    one.X = Math.cos(turn) * W * 0.42;
    one.Y = Math.sin(turn) * H * 0.42;
    one.tilt = next();
  });
  for (let round = 0; round < 1800; round++) {
    const pull = round < 1400;
    for (const one of bubbles) {
      if (pull) one.X *= pick(0.9985, 0.997);
      if (pull) one.Y *= pick(0.997, 0.9985);
      // Out of the words' way, which are a box in the middle.
      const nx = clamp(one.X, -room[0], room[0]), ny = clamp(one.Y, -room[1], room[1]);
      const dx = one.X - nx, dy = one.Y - ny, far = Math.hypot(dx, dy);
      if (far < one.R + 14) {
        if (far > 0.01) {
          one.X += (dx / far) * (one.R + 14 - far) * 0.6;
          one.Y += (dy / far) * (one.R + 14 - far) * 0.6;
        } else one.Y += Math.sign(one.Y || 1) * 12;
      }
      for (const other of bubbles) {
        if (other === one) continue;
        const ox = one.X - other.X, oy = one.Y - other.Y, d = Math.hypot(ox, oy) || 1, want = one.R + other.R + 14;
        if (d < want) {
          one.X += (ox / d) * (want - d) * 0.5;
          one.Y += (oy / d) * (want - d) * 0.5;
        }
      }
      // At most a fifth of one is cut off by the edge.
      const ex = W / 2 - one.R * 0.6, ey = H / 2 - one.R * pick(0.6, 1.6);
      one.X = clamp(one.X, -ex, ex);
      one.Y = clamp(one.Y, -ey, ey);
    }
  }
}
for (const one of bubbles) {
  const drawn = one.r > 60 ? 22 : one.r > 50 ? 17 : one.r > 40 ? 16 : 14;
  const size = clamp((one.r * 2 - 12) / (one.tag.length * 0.52), 11, drawn);
  one.el = el(cloud, `width:${one.r * 2}px;height:${one.r * 2}px;margin:${-one.r}px 0 0 ${-one.r}px;border-radius:50%;background:${colorOf(one.tag)};display:flex;flex-direction:column;align-items:center;justify-content:center;font:600 ${size}px/1.1 Gabarito;letter-spacing:-.15px`, {
    html: `${one.tag}<div style="position:static;font:500 13px/1.1 Onest;letter-spacing:0">${one.count}</div>`,
  });
}
const notFolders = el(s4, 'left:0;top:0;transform-origin:0 0');
const nf1 = line(notFolders, 'Tags,', { x: 0, y: 0, size: 190 });
const nf2 = line(notFolders, 'not folders.', { x: 0, y: 186, size: 190 });
const steps = ['Tap one.', 'Tap another.', 'There it is.'].map((text, i) =>
  line(s4, text, { x: pick(134, 540), y: pick(650 + i * 88, 390), size: pick(66, 68), cls: 'text', weight: 500, color: '#6A5D75', center: tall }),
);

// ---- 5. Summaries

const s5 = scene(pink, 7);
const sum = tall
  ? [line(s5, 'Summaries,', { x: 540, y: 130, size: 136, center: true }), line(s5, 'only when you ask.', { x: 540, y: 272, size: 116, center: true })]
  : [line(s5, 'Summaries,', { x: 130, y: 222, size: 152 }), line(s5, 'only when', { x: 130, y: 376, size: 152 }), line(s5, 'you ask.', { x: 130, y: 530, size: 152 })];
const VW = pick(880, 980), VH = pick(900, 1010);
const view = el(s5, `width:${VW}px;height:${VH}px;border-radius:44px;background:${ink};border:10px solid ${ink};overflow:hidden`);
const desk = el(view, 'width:1280px;height:800px;transform-origin:0 0');
const deskFrame = (parent) => {
  const frame = el(parent, `left:-9px;top:-9px;width:1298px;height:818px;border-radius:33px;background:${ink}`);
  const glass = el(parent, 'width:1280px;height:800px;border-radius:24px', { cls: 'screen' });
  return { frame, glass, img: el(glass, 'width:1280px;height:800px', { tag: 'img' }) };
};
const d5 = { img: el(desk, 'width:1280px;height:800px', { tag: 'img' }) };
const deskDot = pointer(desk, 0.9);
const chips = ['Claude Code', 'Ollama', 'Your own command'].map((text) =>
  el(s5, `height:${pick(100, 104)}px;padding:0 ${pick(48, 44)}px;border-radius:52px;background:${ink};color:#fff;font:600 ${pick(46, 46)}px/1 Onest`, { cls: 'pill', html: text }),
);

// ---- 6. Plain files that you own

const s6 = scene(ink, 8);
const plain = tall
  ? [line(s6, 'Your links are', { x: 540, y: 230, size: 140, color: '#fff', center: true }), line(s6, 'plain files.', { x: 540, y: 376, size: 140, color: mango, center: true })]
  : [line(s6, 'Your links are plain files.', { x: 960, y: 110, size: 138, color: '#fff', center: true })];
const own = tall
  ? [line(s6, 'In a GitHub repo', { x: 540, y: 230, size: 132, color: '#fff', center: true }), line(s6, 'you own.', { x: 540, y: 376, size: 140, color: mango, center: true })]
  : [line(s6, 'In a GitHub repo you own.', { x: 960, y: 110, size: 138, color: '#fff', center: true })];
if (!tall) {
  for (const w of plain[0].words.slice(-2)) w.style.color = mango;
  for (const w of own[0].words.slice(-2)) w.style.color = mango;
}
const CW = pick(1580, 980), cs = pick(42, 35), per = pick(59, 42);
const record = { id: '01mb4ab605k0cwptc4056vtp1r', url: 'https://slowkitchen.example/starter', title: 'A Sourdough Starter in Seven Days', description: 'Flour, water and a little patience. What to look for each day.', description_from: 'page', tags: ['howto', 'recipes'], added: '2026-12-30T20:30:25Z', updated: '2026-12-30T20:30:25Z' };
const code = [];
{
  const quiet = '#8E7F9A';
  code.push(['{', quiet]);
  Object.entries(record).forEach(([key, value], i) => {
    code.push([`${i ? ',' : ''}"${key}":`, quiet]);
    if (key === 'tags') {
      code.push(['[', quiet], ['"howto"', blue], [',', quiet], ['"recipes"', pink], [']', quiet]);
    } else code.push([JSON.stringify(value), { url: lime, title: mango, description: '#fff' }[key] ?? '#B9ADC3']);
  });
  code.push(['}', quiet]);
}
/** One line of the file, folded where the card ends. */
const folded = [];
{
  let col = 0;
  for (const [text, color] of code) {
    let rest = text;
    while (rest) {
      const part = rest.slice(0, per - col);
      folded.push([part, color]);
      rest = rest.slice(part.length);
      col += part.length;
      if (col >= per) {
        folded.push(['\n', color]);
        col = 0;
      }
    }
  }
}
const file = el(s6, `width:${CW}px;left:${(W - CW) / 2}px;top:${pick(340, 620)}px;height:${pick(640, 720)}px;border-radius:44px;background:#38283F;overflow:hidden`, {
  html: `<div style="left:44px;top:34px;font:600 ${pick(38, 38)}px/1.2 Onest;color:#fff">bookmarks/2026.jsonl</div><div style="left:0;right:0;top:${pick(104, 104)}px;height:3px;background:rgba(255,255,255,.1)"></div>`,
});
const body = el(file, `left:44px;top:${pick(134, 134)}px;font-size:${cs}px;line-height:1.55`, { cls: 'mono' });
const rowH = pick(98, 116);
const repo = el(s6, `width:${CW}px;left:${(W - CW) / 2}px;top:${pick(340, 620)}px;height:${rowH * 5 + 30}px;border-radius:44px;background:#38283F;overflow:hidden`, {
  html: `<div style="left:44px;top:0;height:${rowH}px;line-height:${rowH}px;font:700 ${pick(46, 48)}px/${rowH}px Gabarito;color:#fff;white-space:nowrap">you/bookmarks</div>
    <div style="right:40px;top:${rowH / 2 - 29}px;height:58px;padding:0 28px;border-radius:29px;border:3px solid rgba(255,255,255,.28);color:#fff;font:500 30px/52px Onest">Private</div>`,
});
const rows = [
  ['AGENTS.md', 'How an AI agent can read it'],
  ['bookmarks/2025.jsonl', 'Last year'],
  ['bookmarks/2026.jsonl', 'Save A Sourdough Starter in Seven Days'],
  ['nomnom.json', 'Settings that go along'],
].map(([path, note], i) => {
  const hot = i === 2;
  return el(repo, `left:20px;right:20px;top:${rowH * (i + 1)}px;height:${rowH - 8}px;border-radius:28px;background:${hot ? mango : 'transparent'};color:${hot ? ink : '#fff'}`, {
    html: `<div style="left:24px;top:0;font:600 ${pick(36, 36)}px/${tall ? 62 : rowH - 8}px Onest;white-space:nowrap">${path}</div>
      <div style="${tall ? 'left:24px;top:54px;' : `right:24px;top:0;line-height:${rowH - 8}px;`}font:400 ${pick(32, 28)}px/${tall ? 40 : rowH - 8}px Onest;white-space:nowrap;opacity:${hot ? 0.85 : 0.6}">${note}</div>`,
  });
});
const no = scene(coral, 9);
const nos = ['No server.', 'No NomNom account.', 'No ads.', 'No tracking.'].map((text, i) => {
  const box = line(no, text, { x: pick(130, 90), y: pick(124 + i * 212, 430 + (i + (i > 1)) * 186), size: pick(176, 164) });
  if (tall && i === 1) box.words[2].before(document.createElement('br'));
  return box;
});

// ---- 7. Everywhere

const s7 = scene(ink, 1);
const world7 = el(s7, `width:${W}px;height:${H}px;transform-origin:0 0`);
const every = el(world7, 'width:1280px;height:800px;transform-origin:0 0');
const d7 = deskFrame(every);
const left7 = phone(world7), right7 = phone(world7, true);
const systems = ['Linux', 'Mac', 'Windows', 'Android', 'iPhone', 'Chrome'].map((text, i) =>
  el(world7, `height:${pick(104, 128)}px;border-radius:64px;background:${[mango, blue, lime, green, pink, purple][i]};font:700 ${pick(58, 72)}px/1 Gabarito;padding:0 ${pick(46, 52)}px`, { cls: 'pill', html: text }),
);

// ---- Every frame

await document.fonts.ready;
await Promise.all([...document.images].map((i) => i.src && i.decode().catch(() => {})));
// The Noto fonts belong to the system. Everything else must be there by now.
for (const font of ['800 20px Gabarito', '500 20px Onest']) await document.fonts.load(font);
const widthOf = (what) => what.offsetWidth;
const nomWidth = widthOf(nom1), restWidth = widthOf(rest), gap = name * 0.24;
const chipWidths = chips.map(widthOf), systemWidths = systems.map(widthOf);

function draw() {
  // 1
  const lost = b < at.chomp;
  show(s1, lost);
  if (lost) {
    world.style.transform = '';
    find.forEach((l) => show(l, b < at.lost));
    lose.forEach((l) => show(l, b >= at.lost));
    lose.forEach((l, i) => arrive(l, at.lost + i * 0.5, 0.25, 0.35));
    const p = spring(0.6, 2.2, 0.5);
    const shake = b > at.lost - 0.2 ? Math.sin(b * 31) * 3 * go(at.lost, at.lost + 1) : 0;
    put(good, { y: mix(H * 0.6, 0, p), s: 1 + kick(2, 0.8) * 0.05, r: mix(-9, 0, p) + shake * 0.12, x: shake });
    for (const one of pile) {
      const s = (b - one.when) * beat, fall = 0.36;
      show(one.tab, s > 0);
      if (s <= 0) continue;
      const p = clamp(s / fall), hop = s > fall ? Math.abs(Math.sin((s - fall) * 17)) * 16 * Math.exp(-(s - fall) * 11) : 0;
      put(one.tab, { x: one.x, y: mix(-240, one.y, p * p) - hop, r: mix(one.spin, one.r, p) });
    }
  }

  // 2 and the end
  const first = b >= at.pull && b < at.phone + 1, second = b >= at.pull2;
  show(s2, first || second);
  show(inside, (first && b >= at.chomp - 0.02) || (second && b >= at.chomp2 - 0.02));
  show(words, (b >= at.chews[0] && first) || b >= at.end);
  if (first || second) {
    const m = first
      ? eat(world, { pull: at.pull, chomp: at.chomp, chews: at.chews, open: at.name, k1: pick(14, 12.2), k2: pick(7.4, 9.4), y1: pick(520, 860), y2: pick(262, 480) })
      : eat(world7, { pull: at.pull2, chomp: at.chomp2, chews: [at.chew2], open: at.end, k1: pick(14, 12.2), k2: pick(6, 8.4), y1: pick(520, 860), y2: pick(200, 440) });
    if (second) {
      const bite = kick(at.last, 0.9) + kick(at.last + 1, 0.9);
      m.open -= 20 * bite;
      m.tongueOut -= 0.55 * bite;
      m.sy -= 0.08 * bite;
    }
    mouth(m);
    fly(m.x, m.y, first ? pick(14, 12.2) : pick(14, 12.2));
  }
  show(tag1, first);
  [tag2, address, free].forEach((one) => show(one, second));
  if (first && b >= at.chews[0]) {
    const total = nomWidth * 2 + (tall ? 0 : gap + restWidth);
    const x0 = (W - total) / 2, y0 = pick(560, 925);
    const p = spring(at.name, 2.3, 0.66);
    const a = spring(at.chews[0], 3, 0.42), c = spring(at.chews[1], 3, 0.42);
    const A = pick([230, 130], [120, 330]), C = pick([1290, 760], [500, 1250]);
    put(nom1, { x: mix(A[0], x0, p), y: mix(A[1], y0, p), r: mix(-10, 0, p), s: a * mix(1.15, 1, p) });
    put(nom2, { x: mix(C[0], x0 + nomWidth, p), y: mix(C[1], y0, p), r: mix(9, 0, p), s: c * mix(1.15, 1, p), o: b >= at.chews[1] ? 1 : 0 });
    const n = spring(at.name + 0.6, 2.4, 0.6);
    put(rest, { x: tall ? (W - restWidth) / 2 : x0 + nomWidth * 2 + gap, y: pick(y0, 1128) + (1 - n) * 90, o: clamp((b - at.name - 0.6) * 5) });
    arrive(tag1, at.tagline, 0.25);
    show(tag1, b >= at.tagline);
  }
  if (second && b >= at.end) {
    const s = pick(0.86, 0.96), total = (nomWidth * 2 + (tall ? 0 : gap + restWidth)) * s;
    const x0 = (W - total) / 2, y0 = pick(462, 810);
    const p = [0, 0.12, 0.3].map((d) => spring(at.end + d, 2.6, 0.5));
    for (const one of [nom1, nom2, rest]) one.style.transformOrigin = '0 50%';
    put(nom1, { x: x0, y: y0 + (1 - p[0]) * 120, s, o: clamp((b - at.end) * 5) });
    put(nom2, { x: x0 + nomWidth * s, y: y0 + (1 - p[1]) * 120, s, o: clamp((b - at.end - 0.12) * 5) });
    put(rest, { x: tall ? (W - restWidth * s) / 2 : x0 + (nomWidth * 2 + gap) * s, y: pick(y0, 1000) + (1 - p[2]) * 120, s, o: clamp((b - at.end - 0.3) * 5) });
    arrive(tag2, at.end2, 0.25);
    const q = spring(at.address, 2.6, 0.74);
    put(address, { s: q, o: clamp((b - at.address) * 6) });
    arrive(free, at.free, 0.12);
  } else for (const one of [nom1, nom2, rest]) one.style.transformOrigin = '50% 50%';

  // 3
  const saving = b < at.tags + 1.2;
  wipe(s3, at.phone, W / 2, pick(285, 560));
  if (!saving) show(s3, false);
  if (b >= at.phone - 0.2 && saving) {
    from.forEach((l, i) => arrive(l, at.phone + 0.3 + i * 0.5));
    const turns = [at.phone + 0.9, at.browser, at.terminal];
    places.forEach((word, i) => {
      const come = spring(turns[i], 2.4, 0.66), go2 = i < 2 ? go(turns[i + 1] - 0.1, turns[i + 1] + 0.35, both) : 0;
      put(word, { y: mix(pick(230, 170), 0, come) - go2 * pick(230, 170) });
      show(word, b >= turns[i] && go2 < 1);
    });
    grounds.forEach((ground, i) => wipe(ground, turns[i + 1], pick(1420, 540), pick(540, 1000)));

    // The phone
    const up = spring(at.phone + 0.4, 1.9, 0.78), gone = go(at.browser - 0.15, at.browser + 0.45, into);
    show(ph3.body, b < at.browser + 0.5);
    const near = go(at.share + 0.2, at.share + 1.6, both);
    ph3.place(pick(1420, 540), mix(H + 1300, pick(mix(1062, 1066, near), 1690), up) - gone * 2100, pick(mix(1.19, 1.4, near), mix(1.4, 1.46, near)));
    const clip = clips.share;
    show(ph3.img, b >= at.share);
    picture(ph3.img, still('share', cued([[at.share, 0], [at.recipes, clip.marks.recipes], [at.howto, clip.marks.howto], [at.save, clip.marks.save]])));
    ph3.dot([[at.share - 0.15, 351, 79], [at.recipes, ...middle(clip.spots.recipes)], [at.howto, ...middle(clip.spots.howto)], [at.save, 195, 760]]);

    // The browser
    const come = spring(at.browser + 0.05, 1.9, 0.78), leave = go(at.terminal - 0.15, at.terminal + 0.45, into);
    show(win, b >= at.browser && b < at.terminal + 0.5);
    put(win, { x: pick(985, 50), y: mix(H + 80, pick(90, 480), come) - leave * 2000 });
    const { heights, spots } = clips.button;
    const state = b >= at.save2 ? 'saved' : b >= at.howto2 ? 'howto' : b >= at.recipes2 ? 'recipes' : 'new';
    const seen = spring(at.click + 0.06, 3, 0.55);
    show(pop, b >= at.click + 0.06);
    pop.style.transform = `scale(${PS * mix(0.4, 1, seen)})`;
    pop.style.opacity = clamp((b - at.click - 0.06) * 8);
    pop.style.height = `${mix(b >= at.save2 ? heights.howto : heights.recipes, heights[state], go(b >= at.save2 ? at.save2 : at.howto2, (b >= at.save2 ? at.save2 : at.howto2) + 0.35))}px`;
    picture(popImg, `/build/launch/clips/button/${state}.png`);
    knob.style.background = b >= at.click ? '#E9E5EF' : 'transparent';
    const px = (x) => BW - 20 - 16 - 380 * 0.08 - (380 * 0.92 - x) * PS, py = (y) => 150 + y * PS;
    const [r, h, k] = ['recipes', 'howto', 'save'].map((n) => { const [x, y] = middle(spots[n]); return [px(x), py(y)]; });
    popDot([[at.browser + 0.1, BW * 0.4, BH * 0.8], [at.click, BW - 72, 106, 1], [at.recipes2, ...r, 1], [at.howto2, ...h, 1], [at.save2, k[0], k[1], 1]]);

    // The terminal
    const t = spring(at.terminal + 0.05, 1.9, 0.78);
    show(term, b >= at.terminal);
    put(term, { x: pick(985, 60), y: mix(H + 80, pick(220, 560), t) });
    const keys = go(at.type, at.enter - 0.25, (x) => x) * lengthOf(command);
    const caret = `<span style="color:${mango}">▌</span>`;
    typed.innerHTML = type(command, Math.floor(keys)) + (b < at.enter ? caret : `\n\n<span style="color:${green}">Saved:</span> <span style="color:#F8F3FB">A Sourdough Starter</span>\n\n<span style="color:#B9ADC3">$ </span>${Math.floor(b * 2) % 2 ? '' : caret}`);
  }

  // 4
  const tagging = b >= at.tags - 0.2 && b < at.summary + 1.2;
  wipe(s4, at.tags, pick(1400, 540), pick(560, 900));
  if (!tagging) show(s4, false);
  if (tagging) {
    const S = pick(1.2, 1.38), px = pick(1420, 540), bottom = pick(1062, 1690);
    const p = go(at.gather, at.gather + 1.3, both);
    const up = mix(H + 1300, bottom, go(at.gather + 0.1, at.gather + 1.3, both));
    ph4.place(px, up, S);
    const real = b >= at.gather + 1.32;
    const clip = clips.phone;
    show(ph4.img, true);
    picture(ph4.img, still('phone', cued([[0, clip.marks.bubbles], [at.pick1, clip.marks.pick1], [at.pick2, clip.marks.pick2], [at.show, clip.marks.show]])));
    ph4.dot([[at.pick1, ...middle(clip.spots.pick1)], [at.pick2, ...middle(clip.spots.pick2)], [at.show, 330, 692]]);
    show(cloud, !real);
    if (!real) {
      bubbles.forEach((one, i) => {
        const s = spring(bubblePop(i), 2.8, 0.42);
        const own = go(at.gather + (i % 7) * 0.04, at.gather + 1.02 + (i % 7) * 0.045, both);
        const float = Math.sin(b * 0.9 + one.tilt * 9) * 7 * (1 - own);
        const x1 = px + (one.x - 195) * S, y1 = up - 868 * S + (one.y + 12) * S;
        put(one.el, { x: mix(W / 2 + one.X, x1, own), y: mix(H / 2 + one.Y, y1, own) + float, s: s * mix(one.R / one.r, S, own) });
      });
    }
    ph4.bar.style.zIndex = 2;
    ph4.img.style.opacity = go(at.gather + 1.2, at.gather + 1.32, (x) => x);
    const w1 = widthOf(nf1), w2 = widthOf(nf2);
    const Z = pick(1, 0.9), z2 = pick(0.92, 0.74);
    const c1 = W / 2 - (w1 * Z) / 2, c2 = W / 2 - (w2 * Z) / 2, top = H / 2 - 186 * Z;
    const z = mix(Z, z2, p);
    nf1.style.transform = `translate(${mix(c1, pick(130, tall ? (W - (w1 + 34 + w2) * z2) / 2 : 0), p) / z}px,0)`;
    nf2.style.transform = tall
      ? `translate(${mix(c2, W / 2 - (w2 * z2) / 2, p) / z}px,0)`
      : `translate(${mix(c2, 130, p) / z}px,0)`;
    if (tall) nf1.style.transform = `translate(${mix(c1, W / 2 - (w1 * z2) / 2, p) / z}px,0)`;
    notFolders.style.transform = `translateY(${mix(top, pick(250, 108), p)}px) scale(${z})`;
    arrive(nf1, at.tags + 0.4, 0.2);
    arrive(nf2, at.tags + 0.9, 0.3);
    const beats = [at.pick1, at.pick2, at.show];
    steps.forEach((l, i) => {
      show(l, b >= beats[i] && (!tall || i === 2 || b < beats[i + 1]));
      arrive(l, beats[i], 0.15);
      l.style.color = b < (beats[i + 1] ?? 99) ? ink : '#9A8FA4';
    });
  }

  // 5
  const summing = b >= at.summary - 0.2 && b < at.files + 1.2;
  wipe(s5, at.summary, pick(1420, 540), pick(420, 700));
  if (!summing) show(s5, false);
  if (summing) {
    sum.forEach((l, i) => arrive(l, at.summary + 0.3 + i * 0.4, 0.2));
    const up = spring(at.summary + 0.15, 1.9, 0.8), near = go(at.add + 0.3, at.add + 1.4, both);
    put(view, { x: pick(985, 50), y: mix(H + 80, pick(90, 450), up) });
    // The camera starts at the button and goes to the sheet that it opens.
    const S = mix(pick(1.25, 1.4), pick(1.5, 1.7), near), [fx, fy] = [mix(880, 640, near), mix(300, 400, near)];
    desk.style.transform = `translate(${VW / 2 - 10 - fx * S}px,${Math.min(0, VH / 2 - 10 - fy * S)}px) scale(${S})`;
    const clip = clips.computer, done = clip.marks.ready;
    picture(d5.img, still('computer', cued([[0, clip.marks.add - 1], [at.add, clip.marks.add], [at.summarize, clip.marks.summarize], [at.ready, done]])));
    deskDot([[at.summary + 0.2, 1000, 300], [at.add, 850, 48, 1], [at.summarize, ...middle(clip.spots.summarize), 1], [at.ready + 0.4, 880, 640]]);
    const space = 22;
    chips.forEach((chip, i) => {
      const s = spring(at.chips[i], 3, 0.45);
      show(chip, b >= at.chips[i]);
      const second = i === 1 ? chipWidths[0] + space : 0;
      const start = tall ? (W - (i < 2 ? chipWidths[0] + chipWidths[1] + space : chipWidths[2])) / 2 : 130;
      put(chip, { x: start + second, y: pick(752, 1500) + (i === 2 ? pick(122, 126) : 0), s });
    });
  }

  // 6
  const files = b >= at.files - 0.2 && b < at.no[0];
  wipe(s6, at.files, W / 2, pick(460, 700));
  if (!files) show(s6, false);
  if (files) {
    const swap = b >= at.repo - 0.1;
    plain.forEach((l, i) => (show(l, !swap), arrive(l, at.files + 0.3 + i * 0.4, 0.18)));
    own.forEach((l, i) => (show(l, swap), arrive(l, at.repo - 0.1 + i * 0.4, 0.18)));
    const up = spring(at.files + 0.4, 2, 0.64);
    const fold = go(at.repo - 0.25, at.repo + 0.55, both);
    // The file shrinks into its own row of the repo.
    const full = pick(640, 720), small = rowH - 8, topRow = rowH * 3;
    show(file, fold < 1);
    file.style.height = `${mix(full, small, fold)}px`;
    file.style.background = `color-mix(in srgb, ${mango} ${clamp(fold * 2.2 - 0.3) * 100}%, #38283F)`;
    file.style.zIndex = 2;
    file.style.borderRadius = `${mix(44, 28, fold)}px`;
    file.style.width = `${mix(CW, CW - 40, fold)}px`;
    file.style.transform = `translate(${20 * fold}px,${mix(900, 0, up) + topRow * fold}px)`;
    body.style.opacity = 1 - clamp(fold * 3);
    file.firstElementChild.style.opacity = 1 - clamp(fold * 3);
    const total = lengthOf(folded), keys = go(at.line, at.line + 2.3, (x) => x) * total;
    body.innerHTML = type(folded, Math.floor(keys)) + (keys < total ? `<span style="color:${mango}">▌</span>` : '');
    show(repo, fold > 0.25);
    repo.style.opacity = clamp((fold - 0.25) * 3);
    rows.forEach((row, i) => {
      const s = spring(at.repo + 0.35 + i * 0.12, 2.6, 0.6);
      if (i === 2) show(row, fold >= 1);
      else put(row, { y: (1 - s) * 60, o: clamp((b - at.repo - 0.35 - i * 0.12) * 5) });
      if (i === 2) put(row, { s: 1 + kick(at.repo + 1, 0.7) * 0.03 });
    });
  }
  const noing = b >= at.no[0] && b < at.devices;
  show(no, noing);
  if (noing) {
    const now = at.no.findLastIndex((when) => b >= when);
    no.style.background = [coral, lime, blue, purple][now];
    nos.forEach((l, i) => {
      show(l, b >= at.no[i]);
      const s = spring(at.no[i], 3.4, 0.5);
      l.style.transformOrigin = '0 60%';
      l.style.transform = `scale(${mix(1.35, 1, s)})`;
      l.style.opacity = i === now ? 1 : 0.42;
    });
  }

  // 7
  const where = b >= at.devices && b < at.chomp2;
  show(s7, where);
  if (where) {
    if (b < at.pull2) world7.style.transform = '';
    const S = pick(0.92, 0.78), up = spring(at.devices, 1.9, 0.76);
    every.style.transform = `translate(${W / 2 - 640 * S}px,${mix(H + 60, pick(268, 640), up)}px) scale(${S})`;
    const c = clips.computer;
    const step = Math.floor((b - at.devices - 0.5) * 2);
    picture(d7.img, still('computer', step < 0 ? 0 : Math.min(c.marks.down + step * 14 + ((b - at.devices - 0.5) * 2 - step) * 14, c.marks.add - 1)));
    const a = spring(at.devices + 0.3, 1.8, 0.74), z = spring(at.devices + 0.5, 1.8, 0.74);
    left7.place(pick(250, 270), mix(H + 1200, pick(1080, 1880), a), pick(0.88, 0.98), pick(-4, -5));
    right7.place(pick(1670, 810), mix(H + 1200, pick(1080, 1880), z), pick(0.88, 0.98), pick(4, 5));
    picture(left7.img, still('phone', 0));
    picture(right7.img, still('dark', 0));
    left7.dot([]);
    right7.dot([]);
    left7.bar.style.zIndex = right7.bar.style.zIndex = 2;
    const space = pick(20, 22), wide = systemWidths.reduce((x, y) => x + y, 0) + space * 5;
    let x = (W - wide) / 2;
    systems.forEach((chip, i) => {
      const s = spring(at.systems[i], 3, 0.45);
      show(chip, b >= at.systems[i]);
      if (tall) {
        const row = Math.floor(i / 2), pair = systemWidths[row * 2] + systemWidths[row * 2 + 1] + space;
        put(chip, { x: (W - pair) / 2 + (i % 2) * (systemWidths[row * 2] + space), y: 150 + row * 150, s });
      } else put(chip, { x, y: 92, s });
      x += systemWidths[i] + space;
    });
  }
}

window.frames60 = frames;
window.seek = async (frame) => {
  b = frame / fps / beat;
  waiting.length = 0;
  draw();
  await Promise.all(waiting);
  // Twice, so that the picture that was just read is also on screen.
  await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
};
window.ready = true;
await window.seek(Math.round(Number(asked.get('at') ?? 0) * beat * fps));
if (asked.has('play')) {
  const start = performance.now();
  const loop = async () => {
    await window.seek(Math.floor(((performance.now() - start) / 1000) * fps) % frames);
    requestAnimationFrame(loop);
  };
  loop();
}
