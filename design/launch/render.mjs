// Draws every frame of the video and puts the music under it.
//   node design/launch/render.mjs <wide|tall> <music.wav> <video.mp4> [pages at once]
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { open, serve } from './browser.mjs';
import { fps, frames } from './beats.mjs';

const [format, music, target, many = '6'] = process.argv.slice(2);
const video = resolve(target);
const [width, height] = format === 'tall' ? [1080, 1920] : [1920, 1080];
const work = mkdtempSync(join(dirname(video), 'render-'));
const ffmpeg = (args, stdin = 'ignore') => {
  const run = spawn('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...args], { stdio: [stdin, 'inherit', 'inherit'] });
  run.finished = new Promise((done, failed) => run.once('exit', (code) => (code ? failed(new Error(`ffmpeg stopped with ${code}`)) : done())));
  return run;
};

const site = await serve();
const parts = [];
let drawn = 0;
const started = Date.now();
/** Frames do not depend on each other, so each browser draws a stretch of its own. */
async function stretch(part) {
  const from = Math.floor((part * frames) / many), to = Math.floor(((part + 1) * frames) / many);
  const browser = open();
  const page = await browser.page(`${site.url}/design/launch/stage.html?format=${format}`, { width, height });
  while (!(await page.run('window.ready === true'))) await new Promise((done) => setTimeout(done, 100));
  parts[part] = join(work, `${part}.mkv`);
  const encoder = ffmpeg(['-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'png', '-i', '-', '-c:v', 'libx264rgb', '-qp', '0', '-preset', 'ultrafast', parts[part]], 'pipe');
  for (let frame = from; frame < to; frame++) {
    await page.run(`seek(${frame})`);
    if (!encoder.stdin.write(await page.picture())) await new Promise((done) => encoder.stdin.once('drain', done));
    if (++drawn % 200 === 0) console.log(`${format}: ${drawn} of ${frames} frames, ${Math.round((Date.now() - started) / 1000)} s`);
  }
  encoder.stdin.end();
  await encoder.finished;
  if (page.heard.length) throw new Error(page.heard[0].exception?.description);
  await browser.close();
}
await Promise.all(Array.from({ length: Number(many) }, (_, part) => stretch(part)));
site.stop();

const list = join(work, 'parts.txt');
writeFileSync(list, parts.map((part) => `file '${part}'\n`).join(''));
await ffmpeg([
  '-f', 'concat', '-safe', '0', '-i', list, '-i', music,
  '-vf', 'scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p',
  '-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-profile:v', 'high', '-r', String(fps),
  '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv',
  '-af', 'loudnorm=I=-14:TP=-1.2:LRA=11', '-ar', '48000', '-c:a', 'aac', '-b:a', '256k',
  '-movflags', '+faststart', '-shortest', video,
]).finished;
rmSync(work, { recursive: true });
console.log(`${video} took ${Math.round((Date.now() - started) / 1000)} s`);
