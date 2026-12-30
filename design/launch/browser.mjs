// A hidden Chromium that takes pictures, and a server for the files it shows.
// Only on this computer, with an empty profile that is thrown away.
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { extname, join, normalize } from 'node:path';

const root = new URL('../..', import.meta.url).pathname;
const kinds = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.json': 'application/json', '.ttf': 'font/ttf' };

export async function serve() {
  const server = createServer((request, response) => {
    let path = normalize(new URL(request.url, 'http://x').pathname);
    // The button gets its fonts when it is packed.
    path = path.replace('/extension/fonts/', '/assets/fonts/');
    try {
      const file = readFileSync(join(root, path));
      response.setHeader('content-type', kinds[extname(path)] ?? 'application/octet-stream');
      response.end(file);
    } catch {
      response.writeHead(404).end();
    }
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  return { url: `http://127.0.0.1:${server.address().port}`, stop: () => server.close() };
}

export function open() {
  const profile = mkdtempSync(join(tmpdir(), 'nomnom-video-'));
  const browser = spawn(
    process.env.CHROME ?? 'chromium',
    [
      `--user-data-dir=${profile}`,
      '--headless=new',
      '--remote-debugging-pipe',
      '--no-first-run',
      '--password-store=basic',
      '--hide-scrollbars',
      '--force-color-profile=srgb',
      '--font-render-hinting=none',
      '--disable-lcd-text',
      'about:blank',
    ],
    { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'], env: { ...process.env, HOME: profile, DBUS_SESSION_BUS_ADDRESS: 'disabled:' } },
  );
  let last = 0;
  const waiting = new Map();
  const heard = [];
  let parts = [];
  browser.stdio[4].on('data', (bytes) => {
    let from = 0;
    for (let at; (at = bytes.indexOf(0, from)) >= 0; from = at + 1) {
      parts.push(bytes.subarray(from, at));
      const message = JSON.parse(Buffer.concat(parts).toString());
      parts = [];
      if (message.method === 'Runtime.exceptionThrown') heard.push(message.params.exceptionDetails);
      const [done, failed] = waiting.get(message.id) ?? [];
      waiting.delete(message.id);
      message.error ? failed?.(new Error(message.error.message)) : done?.(message.result);
    }
    parts.push(bytes.subarray(from));
  });
  const send = (method, params = {}, sessionId) =>
    new Promise((done, failed) => {
      waiting.set(++last, [done, failed]);
      browser.stdio[3].write(`${JSON.stringify({ id: last, method, params, sessionId })}\0`);
    });

  /** A page of this size. `before` runs in it before anything of its own. */
  async function page(url, { width, height, scale = 1, before }) {
    const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
    const tell = (method, params) => send(method, params, sessionId);
    const run = async (expression) => {
      const { result, exceptionDetails } = await tell('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
      if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
      return result.value;
    };
    await tell('Runtime.enable');
    await tell('Page.enable');
    await tell('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: scale, mobile: false });
    if (before) await tell('Page.addScriptToEvaluateOnNewDocument', { source: before });
    await tell('Page.navigate', { url });
    for (let i = 0; i < 200; i++) {
      if (await run('document.readyState === "complete" && location.href !== "about:blank"')) break;
      await new Promise((done) => setTimeout(done, 50));
    }
    const picture = async (more = {}) =>
      Buffer.from((await tell('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true, ...more })).data, 'base64');
    return { run, tell, picture, heard };
  }
  const close = async () => {
    const gone = new Promise((done) => browser.once('exit', done));
    send('Browser.close').catch(() => {});
    await gone;
    rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
  };
  return { page, close };
}
