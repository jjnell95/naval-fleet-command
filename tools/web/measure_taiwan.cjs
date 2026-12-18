// Run the shipped game in Chromium, with the same late save for every sample.
// From the project root, first create the save with
// godot --headless --script tools/sim_bench.gd -- --from=2400 --seed=31 --span=1
// Then run node tools/web/measure_taiwan.cjs [--renderer=auto] [--headless] [--no-draw] [--seconds=25]
// CHROMIUM can name a system browser. The default is a window with normal GPU selection.
const { chromium } = require('playwright');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { parseArgs } = require('node:util');

const { values } = parseArgs({ options: {
  renderer: { type: 'string', default: 'auto' }, headless: { type: 'boolean' },
  'no-draw': { type: 'boolean' }, seconds: { type: 'string', default: '25' },
} });
const renderers = {
  auto: [],
  swiftshader: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  gl: ['--use-angle=gl', '--ignore-gpu-blocklist'],
};
if (!Object.hasOwn(renderers, values.renderer)) throw Error('Expected --renderer=auto, swiftshader or gl');
const seconds = Number(values.seconds);
if (!Number.isFinite(seconds) || seconds < 1) throw Error('Expected --seconds of at least 1');
const mission = 'pacific_02_taiwan_strait';
const save = fs.readFileSync(`work/bench/${mission}-s31-t2400.nfcsave`);
const loader = fs.readFileSync('docs/play/index.html', 'utf8');
const gamePack = createHash('sha256').update(fs.readFileSync('docs/play/index.pck')).digest('hex').slice(0, 16);
if (!loader.includes('index.pck?v=' + gamePack)) throw Error('Rebuild docs/play before measuring');
const saveHash = createHash('sha256').update(save).digest('hex').slice(0, 16);
const viewport = { width: 1600, height: 900 };
const types = { '.woff2': 'font/woff2', '.js': 'text/javascript', '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream', '.png': 'image/png' };

// Only the local server supplies the arguments and the save. Never modify docs/play.
function pageFor(index) {
  const args = ['--web-art', `--scenario=res://data/scenarios/${mission}.json`, '--seed=31',
    '--autopilot', '--load=/late.nfcsave', '--run=' + index, '--perf=' + seconds, '--perf-hold-rate'];
  if (values['no-draw']) args.push('--perf-no-draw');
  const html = loader.replace('"--web-art"]', JSON.stringify(args).slice(1))
    .replace('Promise.all([engine.init', 'downloads.push(engine.preloadFile("late.nfcsave", "late.nfcsave")); Promise.all([engine.init');
  if (!html.includes('engine.preloadFile("late.nfcsave"') || !html.includes('--perf-hold-rate')) {
    throw Error('The web loader changed. Check the benchmark arguments and preload.');
  }
  return html;
}

async function sample(index, speed) {
  const html = pageFor(index);
  const server = http.createServer((req, res) => {
    const url = req.url.split('?')[0];
    if (url === '/play/') return res.writeHead(200, { 'Content-Type': 'text/html' }).end(html);
    if (url === '/play/late.nfcsave') return res.writeHead(200).end(save);
    const type = types[path.extname(url)];
    const file = 'docs' + url;
    if (!type || !/^\/(play|fonts)\/[\w.-]+$/.test(url) || !fs.existsSync(file)) return res.writeHead(404).end();
    res.writeHead(200, { 'Content-Type': type });
    fs.createReadStream(file).pipe(res);
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  let browser;
  try {
    browser = await chromium.launch({ executablePath: process.env.CHROMIUM, headless: !!values.headless,
      args: renderers[values.renderer] });
    const page = await browser.newPage({ viewport });
    const log = [];
    let done;
    const finished = new Promise(resolve => { done = resolve; });
    page.on('pageerror', e => done(e.message));
    page.on('crash', () => done('Chromium crashed'));
    page.on('response', r => { if (r.status() >= 400) done(r.status() + ' ' + r.url()); });
    page.on('console', msg => {
      log.push(msg.text());
      if (msg.type() === 'error' || /SCRIPT ERROR|cannot load/.test(msg.text())) done(msg.text());
      if (msg.text().includes('[Perf] draw calls')) done('');
    });
    await page.goto(`http://127.0.0.1:${server.address().port}/play/`);
    const renderer = await page.evaluate(() => {
      const gl = document.createElement('canvas').getContext('webgl2');
      if (!gl) throw Error('WebGL 2 unavailable');
      const ext = gl.getExtension('WEBGL_debug_renderer_info');
      const name = gl.getParameter(ext ? ext.UNMASKED_RENDERER_WEBGL : gl.RENDERER);
      gl.getExtension('WEBGL_lose_context')?.loseContext();
      return name;
    });
    const timer = setTimeout(() => done('Timed out waiting for Godot'), 180000 + seconds * 1000);
    const error = await finished;
    clearTimeout(timer);
    const output = log.join('\n');
    const timing = output.match(/\[Perf\] (\d+) frames in ([\d.]+) s: ([\d.]+) fps, frame avg [\d.]+ ms, p95 ([\d.]+) ms/);
    const simulated = output.match(/\[Perf\] simulated ([\d.]+) s per wall second/);
    const held = output.match(/the clock was held at (\d+)x; it dropped to real time (\d+) times/);
    const calls = output.match(/\[Perf\] draw calls (\d+)/);
    if (error || !timing || !simulated || !held || !calls || Number(held[1]) !== speed ||
        !output.includes('[Dev] loaded /late.nfcsave at 2027-04-07 22:10:00Z') ||
        !output.includes('[Perf] TAIWAN STRAIT: THE PICKET LINE at (1600.0, 900.0)') ||
        (Number(calls[1]) === 0) !== !!values['no-draw']) {
      throw Error((error || 'Unexpected benchmark output') + '\n' + output);
    }
    return { chromium: browser.version(), renderer, viewport, gamePack, saveHash,
      headless: !!values.headless, drawCalls: Number(calls[1]), requested: speed,
      frames: Number(timing[1]), seconds: Number(timing[2]), fps: Number(timing[3]), p95Ms: Number(timing[4]),
      simulatedSecondsPerSecond: Number(simulated[1]), speedResets: Number(held[2]) };
  } finally {
    await browser?.close();
    server.close();
  }
}

(async () => {
  for (const [index, speed] of [[3, 10], [5, 60]]) console.log(JSON.stringify(await sample(index, speed)));
})().catch(e => { console.error(e); process.exitCode = 1; });
