// The one clock for the pictures and the music. Everything is counted in beats.
export const bpm = 126;
export const beat = 60 / bpm;
export const fps = 60;
export const length = 80; // beats
export const frames = Math.round(length * beat * fps);

// The first frames of the parts, and the moments that make a sound.
export const at = {
  lost: 4, pull: 6.2, chomp: 8, chews: [9, 10, 11], name: 12, tagline: 13.5,
  phone: 16, share: 17.5, recipes: 19.5, howto: 20.5, save: 21.5,
  browser: 24, click: 24.75, recipes2: 25.5, howto2: 26.25, save2: 27,
  terminal: 28, type: 28.4, enter: 30.5,
  tags: 32, gather: 36, pick1: 38, pick2: 40, show: 42,
  summary: 44, add: 44.6, summarize: 46, ready: 48, chips: [49, 49.5, 50],
  files: 52, line: 52.8, repo: 56, no: [60, 61, 62, 63],
  devices: 64, systems: [64.5, 65, 65.5, 66, 66.5, 67],
  pull2: 68, chomp2: 70, chew2: 71, end: 72, end2: 73, address: 74, free: 75, last: 77,
};
export const bubblePop = (i) => at.tags + 0.25 + Math.floor(i / 2) * 0.25;
