// Clicks the NomNom button in a real browser, with an empty profile and an empty
// data folder of its own.
//   CHROME=chromium node tool/test-extension.mjs <nomnom command> [folder for pictures]
// On Windows this changes the registry for a moment, so only run it there on a
// computer without NomNom.
import { spawn, execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, rmSync, writeFileSync, readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import assert from 'node:assert/strict';

const command = resolve(process.argv[2]);
const pictures = process.argv[3];
const temp = mkdtempSync(join(tmpdir(), 'nomnom-button-'));
const profile = join(temp, 'config', 'chromium');
const env = {
  ...process.env,
  HOME: temp,
  XDG_CONFIG_HOME: join(temp, 'config'),
  XDG_DATA_HOME: join(temp, 'data'),
  APPDATA: join(temp, 'data'),
  DBUS_SESSION_BUS_ADDRESS: 'disabled:',
};
const nomnom = (...args) => execFileSync(command, args, { env, encoding: 'utf8' });

// What the app does at every start: tell the browser where the command is.
const manifest = JSON.parse(readFileSync('windows/runner/nomnom-browser.json', 'utf8'));
const windows = process.platform === 'win32';
const file = join(windows ? temp : join(profile, 'NativeMessagingHosts'), `${manifest.name}.json`);
const key = `HKCU\\Software\\Google\\Chrome\\NativeMessagingHosts\\${manifest.name}`;
function connect() {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify({ ...manifest, path: command }));
  if (windows) execFileSync('reg', ['add', key, '/ve', '/d', file, '/f']);
}
function disconnect() {
  rmSync(file, { force: true });
  if (windows) execFileSync('reg', ['delete', key, '/f']);
}

const pages = {
  '/one': `<title>The First Page | Site</title><meta property="og:title" content="The First Page">
    <meta name="description" content="Words <b>&amp;</b> more">`,
  '/bare': '<title></title>',
};
const site = createServer((request, response) => {
  response.setHeader('content-type', 'text/html; charset=utf-8');
  response.end(`<!doctype html>${pages[request.url] ?? '<title>Other</title>'}`);
});
await new Promise((done) => site.listen(0, '127.0.0.1', done));
const address = `http://127.0.0.1:${site.address().port}`;

const browser = spawn(
  process.env.CHROME ?? 'chromium',
  [
    `--user-data-dir=${profile}`,
    '--remote-debugging-pipe',
    '--enable-unsafe-extension-debugging',
    '--no-first-run',
    '--no-default-browser-check',
    '--password-store=basic',
    '--use-mock-keychain',
    '--window-size=1000,800',
    ...(process.env.CHROME_ARGS?.split(' ') ?? ['--headless=new']),
    'about:blank',
  ],
  { env, stdio: ['ignore', 'ignore', process.env.LOUD ? 'inherit' : 'ignore', 'pipe', 'pipe'] },
);

// The browser's own remote control: JSON messages, each with a zero byte after it.
let last = 0;
let rest = '';
const waiting = new Map();
browser.stdio[4].setEncoding('utf8').on('data', (text) => {
  const parts = (rest + text).split('\0');
  rest = parts.pop();
  for (const part of parts) {
    const { id, result, error } = JSON.parse(part);
    if (!waiting.has(id)) continue;
    const [done, failed] = waiting.get(id);
    error ? failed(new Error(error.message)) : done(result);
  }
});
const send = (method, params = {}, sessionId) =>
  new Promise((done, failed) => {
    waiting.set(++last, [done, failed]);
    browser.stdio[3].write(`${JSON.stringify({ id: last, method, params, sessionId })}\0`);
  });
const until = async (what, look) => {
  for (let i = 0; i < 100; i++) {
    const found = await look();
    if (found) return found;
    await new Promise((done) => setTimeout(done, 100));
  }
  throw new Error(`Waited too long for ${what}`);
};
const attach = async (targetId) =>
  (await send('Target.attachToTarget', { targetId, flatten: true })).sessionId;
const run = async (session, expression) => {
  const { result, exceptionDetails } = await send(
    'Runtime.evaluate',
    { expression, awaitPromise: true, returnByValue: true, userGesture: true },
    session,
  );
  assert.equal(exceptionDetails, undefined, exceptionDetails?.exception?.description);
  return result.value;
};
const tabs = async () =>
  (await send('Target.getTargets', { filter: [{ type: 'tab' }] })).targetInfos.map((t) => t.targetId);
const popups = async () =>
  (await send('Target.getTargets')).targetInfos.filter((t) => t.url.endsWith('/popup.html'));

let id;
let tab;
/** Goes to a page and clicks the button, the way a person does. */
async function click(url, before) {
  const earlier = await tabs();
  const { targetId } = await send('Target.createTarget', { url });
  tab = await attach(targetId);
  // A new tab is an empty page at first, and that one is complete too.
  await until('the page', () =>
    run(tab, `document.readyState === 'complete' && location.href.startsWith('${url}')`),
  );
  if (before) await run(tab, before);
  const opened = (await tabs()).find((one) => !earlier.includes(one));
  // Chrome can still be putting the tab in its window.
  await until('the tab to be in its window', () =>
    send('Extensions.triggerAction', { id, targetId: opened }).then(
      () => true,
      (error) => {
        if (!error.message.includes('not attached to a browser window')) throw error;
      },
    ),
  );
  const popup = await attach((await until('the popup', async () => (await popups())[0])).targetId);
  await until('an answer', () => run(popup, 'document.querySelector("#link")?.hidden === false || document.querySelector("#note")?.hidden === false'));
  return popup;
}
const form = (popup) =>
  run(popup, `({
    heading: document.querySelector('#link').hidden ? document.querySelector('#note-title').textContent : document.querySelector('#heading').textContent,
    title: document.querySelector('#title').value,
    host: document.querySelector('#host').textContent,
    description: document.querySelector('#description').value,
    from: document.querySelector('#from').textContent,
    tags: [...document.querySelectorAll('.tag:not(.offer)')].map((t) => t.childNodes[0].data),
    offers: [...document.querySelectorAll('.offer')].map((t) => t.textContent),
  })`);
const type = async (popup, text) => {
  for (const key of text) {
    const enter = key === '\n' ? { key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13, text: '\r' } : { key, text: key };
    await send('Input.dispatchKeyEvent', { type: 'keyDown', ...enter }, popup);
    await send('Input.dispatchKeyEvent', { type: 'keyUp', ...enter, text: undefined }, popup);
  }
};
const picture = async (popup, name) => {
  if (!pictures) return;
  mkdirSync(pictures, { recursive: true });
  const { data } = await send('Page.captureScreenshot', { format: 'png' }, popup);
  writeFileSync(join(pictures, `${name}.png`), Buffer.from(data, 'base64'));
};
const closed = () => until('the popup to close', async () => (await popups()).length === 0);
const close = async () => {
  for (const { targetId } of await popups()) await send('Target.closeTarget', { targetId });
  await closed();
};

try {
  const version = (await send('Browser.getVersion')).product;
  ({ id } = await send('Extensions.loadUnpacked', { path: resolve('build/extension') }));
  console.log(`${version}, add-in ${id}`);

  // The app has never been opened on this computer.
  let popup = await click(`${address}/one`);
  assert.equal((await form(popup)).heading, 'Open NomNom once');
  await picture(popup, '1-no-app');
  await close();

  connect();
  nomnom('save', 'https://example.com/', '--title', 'Before', '--tags', 'reading,recipes,tools');

  // A new page, saved with the keyboard only.
  popup = await click(`${address}/one`);
  let now = await form(popup);
  assert.deepEqual(now, {
    heading: 'New link', title: 'The First Page', host: '127.0.0.1',
    description: 'Words <b>&</b> more', from: 'From the page', tags: [],
    offers: ['reading', 'recipes', 'tools'],
  });
  assert.doesNotMatch(nomnom('list'), /First Page/, 'saved without a click');
  await type(popup, 'rec');
  assert.deepEqual((await form(popup)).offers, ['recipes']);
  await run(popup, `document.querySelector('.offer').click()`);
  await type(popup, 'New one,');
  now = await form(popup);
  assert.deepEqual(now.tags, ['recipes', 'new', 'one']);
  assert.ok(
    await run(popup, `document.querySelector('#save').getBoundingClientRect().bottom <= innerHeight`),
    'Save is out of view',
  );
  await picture(popup, '2-new');
  await type(popup, '\n');
  await until('the save', async () => (await form(popup)).heading === 'Nom nom. Link saved');
  await picture(popup, '3-saved');
  await closed();
  assert.match(nomnom('list', 'first'), /^The First Page\n  http:\S+\/one  #new  #one  #recipes\n$/);

  // The same page again is an edit.
  popup = await click(`${address}/one#part`);
  now = await form(popup);
  assert.equal(now.heading, 'Edit link');
  assert.deepEqual(now.tags, ['new', 'one', 'recipes']);
  await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'dark' }] }, popup);
  await picture(popup, '4-edit-dark');
  await run(popup, `document.querySelector('.tag').click(); document.querySelector('#title').value = 'Mine'; document.querySelector('#save').click()`);
  await until('the save', async () => (await form(popup)).heading === 'Changes saved');
  await closed();
  assert.match(nomnom('list', 'mine'), /^Mine\n  http:\S+\/one  #one  #recipes\n$/);

  // A site that shows another page without loading it. The old words do not count.
  popup = await click(`${address}/one`, `history.pushState({}, '', '/two'); document.title = 'Second'; 1`);
  now = await form(popup);
  assert.deepEqual([now.heading, now.title, now.description], ['New link', 'Second', '']);
  await close();

  // No title at all, and a page that is not on the web.
  popup = await click(`${address}/bare`);
  assert.equal((await form(popup)).heading, 'New link');
  await close();
  popup = await click('chrome://version');
  assert.equal((await form(popup)).heading, 'This page cannot be saved');
  await picture(popup, '5-not-a-page');
  await close();

  // The app went away between opening and saving. What was typed stays.
  popup = await click(`${address}/bare`);
  disconnect();
  await type(popup, 'kept ');
  await run(popup, `document.querySelector('#save').click()`);
  await until('the problem', () => run(popup, `document.querySelector('#problem').textContent !== ''`));
  assert.deepEqual((await form(popup)).tags, ['kept']);
  await picture(popup, '6-no-answer');
  console.log('The button works: new, edit, other pages, and no app.');
} finally {
  browser.kill();
  site.close();
  await new Promise((done) => (browser.exitCode ?? browser.signalCode) !== null ? done() : browser.on('exit', done));
  rmSync(temp, { recursive: true, force: true, maxRetries: 20, retryDelay: 200 });
}
