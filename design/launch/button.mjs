// Takes pictures of the real NomNom button's own page, with a stand-in for the
// app behind it. Run by film.sh.
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { open, serve } from './browser.mjs';

const out = new URL('../../build/launch/clips/button/', import.meta.url).pathname;
rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });

const stand = `
  const starter = { seen: null, url: 'https://slowkitchen.example/starter', host: 'slowkitchen.example',
    title: 'A Sourdough Starter in Seven Days', from: 'page', tags: [],
    description: 'Flour, water and a little patience. What to look for each day.',
    allTags: ['recipes', 'howto', 'design', 'essay', 'travel', 'history'] };
  window.chrome = {
    tabs: { query: async () => [{ id: 1, url: starter.url, title: starter.title }] },
    scripting: { executeScript: async () => [{ result: starter }] },
    runtime: { sendNativeMessage: async (_, { ask }) => ask === 'look' ? starter : { saved: 'new' } },
  };
  window.close = () => {};`;

const site = await serve();
const browser = open();
const page = await browser.page(`${site.url}/extension/popup.html`, { width: 380, height: 600, scale: 2, before: stand });
await page.run('document.fonts.ready.then(() => 1)');
await page.run('document.documentElement.style.background = "#fff"; document.activeElement.blur()');
const sizes = [];
const shot = async (name) => {
  await page.run('document.activeElement.blur()');
  const height = await page.run('Math.ceil(document.body.getBoundingClientRect().height)');
  writeFileSync(`${out}${name}.png`, await page.picture({ clip: { x: 0, y: 0, width: 380, height, scale: 1 } }));
  sizes.push([name, height]);
};
const spot = (label) => page.run(`(() => { const b = document.querySelector('${label}').getBoundingClientRect(); return [b.x, b.y, b.width, b.height]; })()`);
const spots = {};
await shot('new');
spots.recipes = await spot('[aria-label="Add recipes"]');
await page.run('document.querySelector(\'[aria-label="Add recipes"]\').click()');
await shot('recipes');
spots.howto = await spot('[aria-label="Add howto"]');
await page.run('document.querySelector(\'[aria-label="Add howto"]\').click()');
await shot('howto');
spots.save = await spot('#save');
await page.run('document.querySelector("#save").click()');
await new Promise((done) => setTimeout(done, 100));
await shot('saved');
writeFileSync(`${out}clip.json`, JSON.stringify({ width: 380, heights: Object.fromEntries(sizes), spots }));
await browser.close();
site.stop();
console.log(sizes.join(' '));
