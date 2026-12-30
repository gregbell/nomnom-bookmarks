// The music and the sounds of the launch video, made from nothing but sums, so
// there is no license to clear.
//   node design/launch/music.mjs <file.wav>
import { writeFileSync } from 'node:fs';
import { at, beat, bubblePop, length } from './beats.mjs';

const rate = 48000;
const size = Math.ceil(length * beat * rate);
const bus = () => [new Float64Array(size), new Float64Array(size)];
const drums = bus(), bass = bus(), keys = bus(), tune = bus(), sounds = bus(), room = bus();

let seed = 5;
const random = () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const noise = () => random() * 2 - 1;
const { PI, sin, exp, tanh } = Math;
const note = (n) => 440 * 2 ** ((n - 69) / 12); // 60 is middle C
const mix = (a, b, x) => a + (b - a) * x;

/** Adds a sound that starts at a beat. `wave` gets the seconds since then. */
function add(to, when, seconds, wave, { level = 1, side = 0, wet = 0 } = {}) {
  const start = Math.round(when * beat * rate), many = Math.round(seconds * rate);
  const left = level * Math.cos(((side + 1) * PI) / 4) * Math.SQRT2, right = level * sin(((side + 1) * PI) / 4) * Math.SQRT2;
  const fade = Math.min(200, many / 4);
  for (let i = 0; i < many; i++) {
    const n = start + i;
    if (n < 0 || n >= size) continue;
    const v = wave(i / rate, i) * Math.min(1, (many - i) / fade);
    to[0][n] += v * left;
    to[1][n] += v * right;
    room[0][n] += v * left * wet;
    room[1][n] += v * right * wet;
  }
}
/** A filter that is steered while it runs. */
function filter() {
  let low = 0, band = 0;
  return (x, freq, q = 0.8) => {
    const f = 2 * sin((PI * Math.min(freq, rate / 7)) / rate);
    let high;
    for (let i = 0; i < 2; i++) { // twice as often keeps it steady
      low += (f / 2) * band * 1;
      high = x - low - band / q;
      band += (f / 2) * high;
    }
    return { low, band, high };
  };
}

// ---- Drums

const kick = (when, level = 1) => {
  let turn = 0;
  add(drums, when, 0.34, (t) => {
    turn += (2 * PI * (46 + 130 * exp(-t * 34))) / rate;
    return tanh(sin(turn) * 1.7) * exp(-t * 9) + noise() * exp(-t * 500) * 0.25;
  }, { level: 0.62 * level });
};
const clap = (when, level = 1) => {
  const f = filter();
  add(drums, when, 0.3, (t) => {
    const hands = [0, 0.011, 0.023].reduce((sum, d) => sum + (t >= d ? exp(-(t - d) * (d === 0.023 ? 26 : 160)) : 0), 0);
    return f(noise() * hands, 1700, 1.3).band * 0.9;
  }, { level: 0.5 * level, wet: 0.22 });
};
const hat = (when, level = 1, long = 0.04) => {
  const f = filter();
  add(drums, when, long * 5, (t) => f(noise(), 6800, 0.7).high * exp(-t / long), { level: 0.3 * level, side: 0.25 });
};
const shaker = (when, level = 1) => {
  const f = filter();
  add(drums, when, 0.09, (t) => f(noise(), 5200, 1.4).band * Math.min(1, t * 90) * exp(-t * 48), { level: 0.32 * level, side: -0.35 });
};

// ---- Notes

const low = (when, n, long = 0.4, level = 1) => {
  const f = note(n), end = long * beat;
  add(bass, when, end + 0.08, (t) => {
    const body = sin(2 * PI * f * t) + 0.42 * sin(4 * PI * f * t + 0.4) * exp(-t * 5) + 0.2 * sin(6 * PI * f * t) * exp(-t * 11);
    return tanh(body * 1.25) * Math.min(1, t * 260) * exp(-t * 2.2) * (t > end ? exp(-(t - end) * 60) : 1);
  }, { level: 0.4 * level });
};
/** A soft electric piano. */
const chord = (when, notes, long = 0.3, level = 1) => notes.forEach((n, i) => {
  const f = note(n), end = long * beat;
  add(keys, when, end + 0.35, (t) => {
    const off = t > end ? exp(-(t - end) * 16) : 1;
    const wobble = 1.5 * exp(-t * 7) + 0.35;
    return (sin(2 * PI * f * t + wobble * sin(2 * PI * f * t * 1.002)) + 0.35 * sin(2 * PI * f * 2.004 * t) * exp(-t * 6)) * Math.min(1, t * 300) * exp(-t * 2.4) * off;
  }, { level: 0.085 * level, side: (i / Math.max(1, notes.length - 1) - 0.5) * 0.9, wet: 0.3 });
});
/** A marimba. */
const wood = (when, n, level = 1, side = 0.1, wet = 0.3) => {
  const f = note(n);
  add(tune, when, 0.9, (t) =>
    (sin(2 * PI * f * t) * exp(-t * 7.5) + 0.32 * sin(2 * PI * f * 3.98 * t) * exp(-t * 24) + 0.1 * sin(2 * PI * f * 9.6 * t) * exp(-t * 60)) * Math.min(1, t * 900),
  { level: 0.22 * level, side, wet });
};
const bell = (when, n, level = 1, side = 0) => {
  const f = note(n);
  add(tune, when, 1.6, (t) => (sin(2 * PI * f * t + 0.9 * exp(-t * 9) * sin(2 * PI * f * 2.76 * t)) * exp(-t * 4.2) + 0.25 * sin(4 * PI * f * t) * exp(-t * 8)) * Math.min(1, t * 700), { level: 0.13 * level, side, wet: 0.5 });
};

// ---- Sounds

/** Teeth through something crisp: a thump, and grains that come quickly. */
function bite(when, big = 1) {
  let turn = 0;
  add(sounds, when - 0.02, 0.4, (t) => {
    turn += (2 * PI * (52 + 120 * exp(-t * 26))) / rate;
    return sin(turn) * exp(-t * 13);
  }, { level: 0.62 * big });
  const grains = big > 0.8 ? 15 : 9;
  for (let i = 0; i < grains; i++) {
    const f = filter(), pitch = mix(900, 4200, random()), quick = mix(120, 320, random());
    add(sounds, when - 0.03 + (i ** 1.25 * 0.0075 * (0.7 + random() * 0.6)) / beat, 0.05, (t) => f(noise(), pitch, 3).band * exp(-t * quick), { level: (0.75 * big * (1 - i / (grains * 1.35))), side: (random() - 0.5) * 0.8, wet: 0.1 });
  }
}
const pop = (when, n, level = 1, side = 0) => {
  let turn = 0;
  const f = note(n);
  add(sounds, when, 0.12, (t) => {
    turn += (2 * PI * f * (0.55 + 0.75 * Math.min(1, t / 0.045))) / rate;
    return sin(turn) * Math.min(1, t * 500) * exp(-t * 34);
  }, { level: 0.34 * level, side, wet: 0.25 });
};
const tick = (when, level = 1, pitch = 2100) => {
  const f = filter();
  add(sounds, when, 0.05, (t) => (f(noise(), pitch, 2.4).band * 1.4 + sin(2 * PI * 210 * t) * 0.7) * exp(-t * 130), { level: 0.3 * level, wet: 0.08 });
};
function swoosh(from, to, up = true, level = 1) {
  const a = filter(), b = filter(), long = (to - from) * beat;
  add(sounds, from, long, (t) => {
    const p = t / long, shape = up ? p ** 2.2 : sin(PI * p ** 0.6) ** 2;
    const pitch = up ? 260 * 16 ** p : mix(2600, 500, p);
    return b(a(noise(), pitch, 1.4).band, pitch * 1.3, 1).band * shape;
  }, { level: 0.55 * level, wet: 0.2 });
}
/** A tongue that springs out. */
const boing = (when, level = 1) => {
  let turn = 0;
  add(sounds, when, 0.5, (t) => {
    turn += (2 * PI * (190 + 260 * (1 - exp(-t * 16)) + 60 * sin(2 * PI * 11 * t) * exp(-t * 6))) / rate;
    return (sin(turn) + 0.25 * sin(2 * turn)) * Math.min(1, t * 200) * exp(-t * 9);
  }, { level: 0.2 * level, wet: 0.15 });
};
/** Two notes, "nom nom": the sound of a saved link, and of the name. */
const nomnom = (when, level = 1) => {
  bell(when, 79, level, -0.2);
  bell(when + 0.375, 84, level * 1.1, 0.2);
  wood(when, 67, level);
  wood(when + 0.375, 72, level);
};

// ---- The piece

const chords = {
  C: [36, [60, 64, 67, 74]], Am: [45, [57, 64, 67, 72]], F: [41, [57, 60, 64, 69]], G: [43, [59, 62, 67, 69]], Dm: [38, [57, 60, 65, 69]],
};
const groove = (start, name, { drum = 1, thin = false } = {}) => {
  const [root, notes] = chords[name];
  for (let i = 0; i < 4; i++) {
    kick(start + i, drum);
    if (i % 2) clap(start + i, drum);
    hat(start + i + 0.5, 1, 0.05);
    for (const s of [0, 0.25, 0.75]) shaker(start + i + s, s ? 0.7 : 1);
    chord(start + i + 0.5, notes, 0.24, 1);
  }
  if (!thin) chord(start + 3.75, notes, 0.18, 0.7);
  for (const [when, up, long] of [[0, 0, 0.55], [0.75, 0, 0.2], [1.5, 12, 0.3], [2, 0, 0.4], [2.75, 7, 0.2], [3.5, 12, 0.3]]) {
    if (!thin || when % 2 === 0 || when === 3.5) low(start + when, root + up, long);
  }
};
const melody = (start, notes, level = 1) => notes.forEach(([when, n]) => wood(start + when, n, level, sin(n) * 0.35));
const hook = [
  [[0, 76], [0.5, 79], [1.5, 76], [2, 74], [3, 72]],
  [[0, 76], [0.5, 79], [1.5, 81], [2.5, 79], [3, 76]],
  [[0, 81], [0.5, 79], [1.5, 76], [2, 74], [3, 72]],
  [[0, 74], [0.5, 76], [1.5, 74], [2, 71], [2.75, 74], [3.25, 79]],
];

// 1. A good link. A small, happy tune on its own.
chord(0, chords.C[1], 3, 0.9);
melody(0, [[0, 72], [0.5, 76], [1, 79], [2, 84], [2.5, 83], [3, 79]], 1.1);
pop(0.62, 72);
for (let i = 0; i < 4; i++) hat(i + 0.5, 0.6);
// Then it goes under: everything slides down, and the tabs land.
for (let i = 0; i < 12; i++) wood(at.lost + i * 0.25, 79 - i, 0.9 - i * 0.03, (i % 2 ? 1 : -1) * 0.4);
chord(at.lost, [57, 60, 63, 66], 2.2, 1);
low(at.lost, 45, 2, 0.8);
for (let i = 0; i < 44; i++) {
  const p = i / 44, when = mix(at.lost - 0.05, 6.75, p ** 0.75), f = 120 + random() * 170;
  const n = filter();
  add(sounds, when, 0.09, (t) => sin(2 * PI * f * (1 + exp(-t * 90)) * t) * exp(-t * 48) + n(noise(), 1500, 1).band * exp(-t * 160) * 0.8, { level: 0.16 + random() * 0.12, side: (random() - 0.5) * 1.4, wet: 0.12 });
}
// 2. The bite.
swoosh(at.pull - 0.2, at.chomp - 0.12, true, 0.9);
boing(at.chomp - 0.85, 1.1);
bite(at.chomp, 1.15);
kick(at.chomp, 1);
at.chews.forEach((when, i) => {
  bite(when, 0.62);
  kick(when, 0.9);
  if (i < 2) wood(when, [67, 72][i], 1.4);
  if (i < 2) bell(when, [79, 84][i], 1.1);
});
for (const s of [8.5, 9.5, 10.5]) hat(s, 1.1);
for (const s of [11.25, 11.5, 11.75]) clap(s, 0.35 + (s - 11) * 0.6);
low(11.5, 43, 0.4);
boing(at.name + 0.05, 1);
groove(12, 'F');
melody(12, [[0, 81], [0.5, 84], [1.5, 81], [2, 79], [2.5, 81], [3, 84]], 1.1);
swoosh(15.4, 16.5, false, 0.7);
// 3. Saving.
['C', 'Am', 'F', 'G'].forEach((name, i) => {
  groove(16 + i * 4, name);
  melody(16 + i * 4, hook[i], 0.72);
});
for (const when of [at.share - 0.15, at.recipes, at.howto, at.save, at.click, at.recipes2, at.howto2, at.save2]) tick(when);
for (const [when, n] of [[at.recipes, 76], [at.howto, 79], [at.recipes2, 76], [at.howto2, 79]]) pop(when + 0.05, n, 0.8);
bite(at.save + 0.1, 0.5);
nomnom(at.save + 0.5, 1.05);
bite(at.save2 + 0.02, 0.45);
nomnom(at.save2 + 0.25, 0.95);
swoosh(at.browser - 0.5, at.browser + 0.7, false, 0.6);
swoosh(at.terminal - 0.5, at.terminal + 0.7, false, 0.6);
const typing = (from, to, many, level) => {
  for (let i = 0; i < many; i++) tick(mix(from, to, (i + random() * 0.6) / many), level * (0.6 + random() * 0.5), 1700 + random() * 1700);
};
typing(at.type, at.enter - 0.25, 26, 0.42);
tick(at.enter, 0.9, 1500);
nomnom(at.enter + 0.25, 0.85);
// 4. Tags: every bubble is a note, going up.
swoosh(at.tags - 0.5, at.tags + 0.7, false, 0.6);
const steps = [60, 62, 64, 67, 69];
for (let i = 0; i < 19; i++) pop(bubblePop(i) + (i % 2) * 0.125, steps[Math.floor(i / 2) % 5] + 12 * Math.floor(i / 10) + (i % 2 ? 7 : 0), 0.95, sin(i * 2.4) * 0.7);
groove(32, 'F');
groove(36, 'G');
groove(40, 'Am');
swoosh(at.gather - 0.1, at.gather + 1.3, false, 0.5);
melody(36, [[2, 74], [2.5, 76], [3, 79]], 0.8);
melody(40, [[0, 81], [0.5, 79], [1.5, 76], [2, 79], [3, 81]], 0.8);
[[at.pick1, 72], [at.pick2, 76], [at.show, 79]].forEach(([when, n]) => (tick(when), pop(when + 0.04, n, 1), pop(when + 0.16, n + 7, 0.7)));
// 5. Summaries: lighter, with room for the spinner.
swoosh(at.summary - 0.5, at.summary + 0.7, false, 0.6);
groove(44, 'Dm', { thin: true, drum: 0.85 });
groove(48, 'G', { thin: true, drum: 0.95 });
tick(at.add);
tick(at.summarize);
for (let i = 0; i < 7; i++) wood(at.summarize + 0.25 + i * 0.25, [74, 77, 81, 77][i % 4], 0.45, i % 2 ? 0.5 : -0.5);
bell(at.ready, 83, 1);
bell(at.ready + 0.25, 86, 1);
at.chips.forEach((when, i) => pop(when, [67, 71, 74][i], 1, (i - 1) * 0.4));
// 6. Files: the drums step back and someone types.
swoosh(at.files - 0.5, at.files + 0.7, false, 0.6);
for (const [start, name] of [[52, 'Am'], [56, 'F']]) {
  const [root, notes] = chords[name];
  chord(start, notes, 3.4, 1.15);
  low(start, root, 1.6);
  low(start + 2.5, root + 12, 0.3);
  low(start + 3, root + 7, 0.6);
  kick(start, 0.8);
  kick(start + 2.5, 0.6);
  clap(start + 2, 0.5);
  for (let i = 0; i < 8; i++) hat(start + i * 0.5, i % 2 ? 0.9 : 0.5, 0.025);
}
typing(at.line, at.line + 2.3, 44, 0.36);
melody(56, [[0, 72], [0.5, 76], [1, 81], [2, 79], [3, 76]], 0.75);
pop(at.repo + 0.55, 76, 1);
swoosh(58.6, 59.95, true, 0.6);
// Four short words, four hits.
at.no.forEach((when, i) => {
  const [root, notes] = chords[['F', 'G', 'Am', 'G'][i]];
  chord(when, [...notes, notes[1] + 12], 0.42, 1.7);
  low(when, root, 0.5, 1.2);
  kick(when, 1.1);
  clap(when, 0.8);
  if (i === 3) for (const s of [0.25, 0.5, 0.75]) clap(when + s, 0.3 + s * 0.5);
});
// 7. Everywhere.
groove(64, 'C');
melody(64, hook[0], 0.75);
at.systems.forEach((when, i) => pop(when, [60, 64, 67, 72, 76, 79][i], 1, (i - 2.5) * 0.25));
// The second bite, and the name.
swoosh(at.pull2 - 0.1, at.chomp2 - 0.12, true, 0.9);
{
  const [root, notes] = chords.G;
  low(68, root, 1.4);
  chord(68, notes, 1.5, 1.1);
  for (let i = 0; i < 7; i++) clap(68 + i * 0.25, 0.12 + i * 0.05);
  for (let i = 0; i < 2; i++) kick(68 + i, 0.9);
}
boing(at.chomp2 - 0.85, 1.1);
bite(at.chomp2, 1.15);
kick(at.chomp2, 1);
bite(at.chew2, 0.62);
kick(at.chew2, 0.9);
for (const s of [71.25, 71.5, 71.75]) clap(s, 0.35 + (s - 71) * 0.6);
boing(at.end + 0.05, 1);
nomnom(at.end, 1.2);
groove(72, 'F');
melody(72, [[1.5, 81], [2, 79], [2.5, 81], [3, 84]], 1);
pop(at.address, 72, 1.1);
kick(76);
low(76, 36, 2.6);
chord(76, [...chords.C[1], 76], 3.2, 1.7);
clap(76, 0.7);
bite(at.last, 0.6);
bite(at.last + 1, 0.6);
bell(at.last, 79, 1.2, -0.2);
bell(at.last + 1, 84, 1.4, 0.2);
wood(at.last, 67, 1.2);
wood(at.last + 1, 72, 1.3);

// ---- Mixing

/** The chords and the bass step back for every kick. */
const duck = new Float64Array(size).fill(1);
for (const when of kicks()) {
  const start = Math.round(when * beat * rate);
  for (let i = 0; i < 0.24 * rate && start + i < size; i++) duck[start + i] = Math.min(duck[start + i], mix(0.42, 1, (i / (0.24 * rate)) ** 0.8));
}
function kicks() {
  const all = [];
  for (let i = 12; i < 52; i++) all.push(i);
  return [...all, 64, 65, 66, 67, 68, 69, 72, 73, 74, 75, 76];
}
/** A small room: eight echoes that feed themselves. */
function reverb([inLeft, inRight]) {
  const result = bus();
  [inLeft, inRight].forEach((input, side) => {
    const wet = result[side];
    for (const [i, time] of [1557, 1617, 1491, 1422, 1277, 1356, 1188, 1116].entries()) {
      const line = new Float64Array(time + side * 23), damp = 0.32;
      let at = 0, last = 0;
      for (let n = 0; n < size; n++) {
        const old = line[at];
        last = old * (1 - damp) + last * damp;
        line[at] = input[n] + last * 0.8;
        at = (at + 1) % line.length;
        wet[n] += (i % 2 ? -1 : 1) * old * 0.13;
      }
    }
    for (const time of [556, 441, 341]) {
      const line = new Float64Array(time + side * 23);
      let at = 0;
      for (let n = 0; n < size; n++) {
        const old = line[at], x = wet[n];
        line[at] = x + old * 0.5;
        wet[n] = old - x * 0.5;
        at = (at + 1) % line.length;
      }
    }
  });
  return result;
}
const echo = reverb(room);
const wav = Buffer.alloc(44 + size * 4);
let peak = 0;
const mixed = [0, 1].map((side) => {
  let slow = 0;
  return Float64Array.from({ length: size }, (_, n) => {
    const x = drums[side][n] * 0.85 + bass[side][n] * duck[n] * 0.75 + keys[side][n] * duck[n] * 1.7 + tune[side][n] * 1.6 + sounds[side][n] * 1.35 + echo[side][n] * 1.2;
    slow += (x - slow) * 0.0035; // nothing below what a speaker can do
    const y = tanh((x - slow * 0.9) * 1.05);
    const end = Math.min(1, (size - n) / (rate * 0.5));
    peak = Math.max(peak, Math.abs(y * end));
    return y * end;
  });
});
wav.write('RIFF', 0);
wav.writeUInt32LE(36 + size * 4, 4);
wav.write('WAVEfmt ', 8);
wav.writeUInt32LE(16, 16);
wav.writeUInt16LE(1, 20);
wav.writeUInt16LE(2, 22);
wav.writeUInt32LE(rate, 24);
wav.writeUInt32LE(rate * 4, 28);
wav.writeUInt16LE(4, 32);
wav.writeUInt16LE(16, 34);
wav.write('data', 36);
wav.writeUInt32LE(size * 4, 40);
for (let n = 0; n < size; n++) for (const side of [0, 1]) wav.writeInt16LE(Math.round((mixed[side][n] / peak) * 0.89 * 32767), 44 + n * 4 + side * 2);
writeFileSync(process.argv[2], wav);
console.log(`${(size / rate).toFixed(1)} s, peak ${peak.toFixed(2)}`);
if (process.argv[3] === 'levels') {
  const loud = ([l, r]) => (10 * Math.log10(l.reduce((sum, v, i) => sum + v * v + r[i] * r[i], 0) / size / 2)).toFixed(1);
  console.log(Object.entries({ drums, bass, keys, tune, sounds, echo }).map(([name, one]) => `${name} ${loud(one)}`).join(', '));
}
