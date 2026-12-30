// Pictures of single moments, to look at while working on the video.
//   node design/launch/look.mjs <wide|tall> <folder> <beat> [beat…]
import { mkdirSync, writeFileSync } from 'node:fs';
import { open, serve } from './browser.mjs';
import { beat, fps } from './beats.mjs';

const [format, folder, ...moments] = process.argv.slice(2);
mkdirSync(folder, { recursive: true });
const site = await serve();
const browser = open();
const [width, height] = format === 'tall' ? [1080, 1920] : [1920, 1080];
const page = await browser.page(`${site.url}/design/launch/stage.html?format=${format}`, { width, height });
for (let i = 0; i < 100 && !(await page.run('window.ready === true')); i++) await new Promise((done) => setTimeout(done, 100));
for (const moment of moments) {
  await page.run(`seek(${Math.round(moment * beat * fps)})`);
  writeFileSync(`${folder}/${format}-${String(moment).padStart(5, '0')}.png`, await page.picture());
}
for (const problem of page.heard) console.error(problem.exception?.description ?? problem.text);
await browser.close();
site.stop();
