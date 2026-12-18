// Boots the browser build in headless Chromium and records what a player's browser would show:
// page and console errors, whether the engine started, and screenshots of the operations desk
// and of a running operation. It then plays the save path a browser player relies on: open the
// selected operation with the keyboard, take command, quicksave, reload the page, find the save
// still in the browser's storage (IndexedDB behind user://), load it from Saved Engagements, then
// delete it and reload again to see the deletion kept.
// Usage (from the repository root):
//   NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs [docs] [out-dir]
// Append --chart-drags for same-frame Escape, multiple ruler legs and named view recall on reload.
// Append --pause-timer to verify a countdown survives saving and reloading while paused.
// Use --air-wing alone to build a shore group and add a single aircraft using Enter.
// Use --air-watch alone for live queues, the compact header and a flight pause in F3.
// Use --airborne alone to open the lowest-fuel patrol flight, watch for RTB and cancel.
// Use --rescue alone to send a crew from the chart and revisit the casualty.
// Use --tasking alone to follow revised orders and return to the same chart.
// Use --player-session alone to check stored options and automatic saves with the shipped loader.
// Use --radio-log alone to read held traffic and reopen a call after a browser restart.
// Use --dive alone to follow a connected submarine, surface, and dive again.
// Use --escort alone to go aboard a friendly frigate and return to the same orbit.
// Use --moon alone for the night sky and hide/show checks with a shifted presentation clock.
// Use --return-visit alone to verify pack reuse in a fresh Chromium profile with a disk cache.
// Serves docs/ as GitHub Pages does (the page fetches its fonts from ../fonts) on a free local port
// and opens /play/index.html; needs Playwright and a Chromium.
const { chromium } = require('playwright');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');

(async () => {
const airWing = process.argv.slice(4).includes('--air-wing');
const builder = process.argv.slice(4).includes('--fleet-builder');
const returning = process.argv.slice(4).includes('--return-visit');
const dive = process.argv.slice(4).includes('--dive');
const escort = process.argv.slice(4).includes('--escort');
const moon = process.argv.slice(4).includes('--moon');
const airborne = process.argv.slice(4).includes('--airborne');
const airWatch = airborne || process.argv.slice(4).includes('--air-watch');
const playerSession = process.argv.slice(4).includes('--player-session');
const radioLog = process.argv.slice(4).includes('--radio-log');
const rescue = process.argv.slice(4).includes('--rescue');
const tasking = process.argv.slice(4).includes('--tasking');
const served = [];
const root = path.resolve(process.argv[2] || 'docs');
const out = path.resolve(process.argv[3] || 'work/browser-check');
fs.mkdirSync(out, { recursive: true });
const types = { '.woff2': 'font/woff2', '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };
const server = http.createServer((req, res) => {
  const file = path.join(root, decodeURIComponent(req.url.split('?')[0]).replace(/\/$/, '/index.html'));
  if (!file.startsWith(root) || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  const headers = { 'Content-Type': types[path.extname(file)] || 'application/octet-stream' };
  if (returning && file.endsWith('.pck')) {
    headers['Cache-Control'] = 'public, max-age=600';
    headers['Content-Length'] = fs.statSync(file).size;
    served.push(req.url);
  }
  res.writeHead(200, headers);
  if ((moon || airWatch || radioLog || rescue || tasking || escort || dive) && file === path.join(root, 'play', 'index.html') &&
      !req.url.endsWith('?resume=1')) {
    // Use the development harness over the unmodified release packs. Only the
    // test server supplies the arguments. Northern Passage runs to t=90 to
    // collect radio traffic. Race control moves the gate by t=400.
    // The sky, escort and air checks stay at t=0.
    const args = dive ? ['--web-art', '--scenario=res://data/scenarios/aegis_bastion.json',
      '--seed=31', '--pick=USS North Dakota (SSN 784)', '--no-ai', '--fastforward=0',
      '--world-view=full', '--world-quality=full'] :
      escort ? ['--web-art', '--scenario=res://data/scenarios/northern_passage.json',
      '--seed=2', '--pick=HNoMS Roald Amundsen (F 311)', '--no-ai', '--fastforward=0',
      '--world-view=full', '--world-azimuth=-168', '--world-pitch=13.2',
      '--world-zoom=0.68', '--world-quality=full'] :
      rescue ? ['--web-art', '--scenario=res://data/scenarios/lifeline_03_squall.json',
      '--seed=2', '--pick=USNS Pecos', '--start-paused', '--no-ai', '--fastforward=0', '--chart-view=-47,-7,12'] :
      tasking ? ['--web-art', '--scenario=res://data/scenarios/lifeline_01_marianas.json',
      '--seed=2', '--pick=USS Ohio', '--start-paused', '--no-ai', '--fastforward=401'] :
      radioLog ? ['--web-art', '--scenario=res://data/scenarios/northern_passage.json',
      '--seed=31', '--start-paused', '--no-ai', '--fastforward=90'] :
      airWatch ? ['--web-art', '--scenario=res://data/scenarios/carrier_qualification.json',
      '--seed=31', '--pick=USS America', '--no-ai', '--quick-cap', airborne ? '--fastforward=120' : '--fastforward=0'] :
      ['--web-art', '--scenario=res://data/scenarios/gulf_01_hormuz.json',
      '--seed=2', '--pick=USS Paul Ignatius', '--no-ai', '--fastforward=0',
      '--world-view=full', '--world-hours=63', '--world-look=106', '--world-pitch=3.1',
      '--world-zoom=0.95', '--world-quality=full'];
    res.end(fs.readFileSync(file, 'utf8').replace('"--web-art"]', JSON.stringify(args).slice(1)));
    return;
  }
  fs.createReadStream(file).pipe(res);
});
await new Promise(r => server.listen(0, '127.0.0.1', r));
const url = `http://127.0.0.1:${server.address().port}/play/index.html`;
// CHROMIUM names a browser outright; otherwise the newest chromium-* under the Playwright browser
// directory is used, whichever build is installed, and failing that Playwright's own.
function findChromium() {
  const base = process.env.PLAYWRIGHT_BROWSERS_PATH || '/opt/pw-browsers';
  if (!fs.existsSync(base)) return undefined;
  const builds = fs.readdirSync(base).filter(n => /^chromium-\d+$/.test(n)).sort((a, b) => Number(b.split('-')[1]) - Number(a.split('-')[1]));
  for (const build of builds) {
    for (const sub of ['chrome-linux64/chrome', 'chrome-linux/chrome', 'chrome-mac/Chromium.app/Contents/MacOS/Chromium', 'chrome-win/chrome.exe']) {
      const candidate = path.join(base, build, sub);
      if (fs.existsSync(candidate)) return candidate;
    }
  }
  return undefined;
}
const executablePath = process.env.CHROMIUM || findChromium();
const options = { executablePath, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] };
const viewport = { width: 1600, height: 900 };
// Playwright removes the temporary profile when this context closes.
const browser = returning
  ? await chromium.launchPersistentContext('', { ...options, viewport })
  : await chromium.launch(options);
const page = returning ? await browser.newPage() : await browser.newPage({ viewport });
// A large WebGL screenshot can take longer than the Playwright default on a
// machine rendering in software. Keep the same bound as the engine startup.
page.setDefaultTimeout(180000);
const report = { url, errors: [], console_errors: [], console_warnings: 0, started: false, screenshots: [] };
page.on('pageerror', e => report.errors.push(String(e)));
page.on('requestfailed', r => report.console_errors.push('request failed: ' + r.url()));
page.on('response', r => { if (r.status() >= 400) report.console_errors.push(r.status() + ' ' + r.url()); });
page.on('console', m => {
  if (m.type() === 'error') report.console_errors.push(m.text());
  else if (m.type() === 'warning') {
    report.console_warnings += 1;
    if (report.console_warnings <= 5) (report.warning_samples ??= []).push(m.text().slice(0, 400));
    if (/WebGL: INVALID_OPERATION/.test(m.text())) report.errors.push(m.text());
  }
});
const downloads = new Set();
page.on('response', response => {
  const u = new URL(response.url());
  if (response.ok() && u.pathname.endsWith('.pck')) {
    if (!u.searchParams.get('v')) report.errors.push('Unversioned resource pack ' + u.pathname);
    downloads.add(path.basename(u.pathname));
  }
});
const t0 = Date.now();
await page.goto(url);
// The engine replaces the status overlay with the canvas when the pack has loaded and main has run.
try {
  await page.waitForFunction(() => {
    // The loading overlay removes itself once the engine has started and main has run.
    return document.getElementById('status') === null;
  }, null, { timeout: 180000 });
  report.started = true;
  report.packs = Array.from(downloads).sort();
  for (const pack of ['index.pck', 'models.pck', 'models-2.pck', 'portraits.pck']) {
    if (!downloads.has(pack)) report.errors.push('Missing web download ' + pack);
  }
} catch (e) {
  report.errors.push('engine did not start within 180 s');
}
report.load_seconds = (Date.now() - t0) / 1000;
await page.waitForTimeout(8000);
const desk = path.join(out, moon ? 'browser-sky.png' : 'browser-desk.png');
await page.screenshot({ path: desk });
report.screenshots.push(desk);
if (report.started) {
  try {
    if (playerSession) {
      await checkPlayerSession(page, report, out);
    } else if (returning) {
      // Count actual network requests. A browser response event can be a cache hit.
      report.initial_packs = served.splice(0);
      downloads.clear();
      await page.goto('about:blank');
      await page.goto(url);
      await waitForEngine(page);
      await shot(page, report, out, 'browser-return.png');
      report.repeated_packs = served.slice();
      if (!report.packs.every(pack => downloads.has(pack))) {
        report.errors.push('Missing pack response on the second visit');
      }
      if (report.initial_packs.length !== report.packs.length || served.length) {
        report.errors.push('Expected one network request per pack across both visits');
      }
    } else if (escort || dive) {
      await checkViewToggle(page, report, out, dive);
    } else if (rescue) {
      await checkRescue(page, report, out);
    } else if (tasking) {
      await checkTasking(page, report, out);
    } else if (radioLog) {
      await checkRadioLog(page, report, out);
    } else if (airWatch) {
      if (airborne) await checkAirborne(page, report, out);
      else await checkAirWatch(page, report, out);
    } else if (moon) {
      await frames(page);
      await shot(page, report, out, 'browser-moon.png');
      report.moon = await moonLight(page);
      await checkObserverControls(page, report, out);
      if (report.moon.disc < 30 || report.moon.glints < 100) {
        report.errors.push('Expected a moon and its reflected path on the water');
      }
    } else if (airWing) await buildAirWing(page, report, out);
    else if (builder) await buildFleet(page, report, out);
    else await playAndSave(page, report, out);
  } catch (error) {
    report.errors.push(error.message);
    await shot(page, report, out, 'browser-failure.png').catch(() => {});
  }
}
fs.writeFileSync(path.join(out, 'browser-check.json'), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
await browser.close();
server.close();
const saved = report.save && report.save.after_save.length > 0 &&
  report.save.after_reload.some(name => report.save.after_save.includes(name)) &&
  report.save.loaded && Array.isArray(report.save.after_delete) && report.save.after_delete.length === 0;
const verified = playerSession ? report.player_session : airWing ? report.wing_reloaded : returning ? report.repeated_packs?.length === 0 :
  dive ? report.dive_restored : escort ? report.escort_restored : rescue ? report.pickup_booked : tasking ? report.tasking_reviewed :
  radioLog ? report.radio_log_restored : airWatch ? report.flight_queues_restored : moon ? !!report.moon : builder ? report.fleet_reloaded : saved;
process.exit(report.started && verified && !report.errors.length && !report.console_errors.length ? 0 : 1);
})();

// Godot's web build keeps user:// in Emscripten's IDBFS: an IndexedDB database named after the
// mount point, one record per file keyed by its full path.
async function readStorage(page, file = '') {
  return page.evaluate(file => new Promise((resolve, reject) => {
    const open = indexedDB.open('/userfs');
    open.onerror = () => reject(open.error);
    open.onsuccess = () => {
      const db = open.result;
      if (!db.objectStoreNames.contains('FILE_DATA')) { db.close(); resolve(file ? '' : []); return; }
      const store = db.transaction('FILE_DATA').objectStore('FILE_DATA');
      const request = file ? store.get(file) : store.getAllKeys();
      db.close();
      request.onsuccess = () => {
        if (!file) resolve(request.result.map(String));
        else resolve(request.result ? new TextDecoder().decode(request.result.contents) : '');
      };
      request.onerror = () => reject(request.error);
    };
  }), file);
}

async function savedFiles(page, all = false) {
  return (await readStorage(page)).filter(k => all ? k.includes('/saves') : k.endsWith('.nfcsave'));
}

// Until the browser flushes IDBFS, a change on the screen alone is not a
// saved choice. Check the file and toggle the same action on a second visit.
async function waitForVoice(page, expected) {
  const until = Date.now() + 60000;
  do {
    const name = (await readStorage(page)).find(path => path.endsWith('/settings.cfg'));
    if (name) {
      const cfg = await readStorage(page, name);
      if (cfg.split(/\r?\n/).includes('voice=' + expected)) return;
    }
    await page.waitForTimeout(250);
  } while (Date.now() < until);
  throw new Error('Crew voice did not persist as ' + expected);
}

// Use the shipped launch arguments and a clean player profile. A new player
// starts with voice on. Choosing it once switches it off, then back on after
// reloading. The second action also checks that the stored setting was read.
async function checkPlayerSession(page, report, out) {
  async function press(key) {
    await page.keyboard.press(key);
    await frames(page);
  }
  async function voice(label, expected) {
    await page.click('canvas', { position: { x: 5, y: 5 } });
    await press('Enter');  // Briefing
    await press('Enter');  // Take command
    await press('Space');
    await press('Control+k');
    await page.keyboard.type('crew voice');
    await frames(page);
    await shot(page, report, out, 'player-' + label + '.png');
    await press('Enter');
    await waitForVoice(page, expected);
  }
  await voice('first-visit', false);
  await press('Control+Shift+s');
  const initial = await waitForSaveState(page, true);
  if (initial.length !== 1 || !initial[0].endsWith('/quicksave.nfcsave')) {
    throw new Error('Expected a single quicksave in the new profile');
  }
  await press('Control+Shift+l');
  const until = Date.now() + 60000;
  let autosave;
  do {
    autosave = (await savedFiles(page)).find(p => /\/autosave-\d+\.nfcsave$/.test(p));
    if (autosave) break;
    await page.waitForTimeout(250);
  } while (Date.now() < until);
  if (!autosave) throw new Error('Quickload replaced the engagement without an autosave');
  await page.reload();
  await waitForEngine(page);
  report.player_slots = await savedFiles(page);
  if (![initial[0], autosave].every(p => report.player_slots.includes(p))) {
    throw new Error('Quick or automatic save missing after reload');
  }
  await waitForVoice(page, false);
  await voice('return-visit', true);
  report.player_session = true;
}

// A fixed delay may elapse before the input and layout passes on software
// WebGL. Wait for actual frames before sending input to a newly opened panel.
async function frames(page) {
  await page.evaluate(() => new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error('No rendered frames within 180 seconds')), 180000);
    requestAnimationFrame(() => requestAnimationFrame(() => requestAnimationFrame(() => {
      clearTimeout(timeout);
      resolve();
    })));
  }));
}

// The file-system sync is asynchronous. A reload before it finishes will
// discard the change, however long the previous draw happened to take.
async function waitForSaveState(page, present) {
  const until = Date.now() + 60000;
  do {
    const files = await savedFiles(page);
    if (Boolean(files.length) === present) return files;
    await page.waitForTimeout(250);
  } while (Date.now() < until);
  throw new Error('Browser storage did not reflect the ' + (present ? 'save' : 'deletion') + ' in 60 seconds');
}

async function shot(page, report, out, name) {
  const file = path.join(out, name);
  await page.screenshot({ path: file });
  report.screenshots.push(file);
}

async function waitForEngine(page) {
  await page.waitForFunction(() => document.getElementById('status') === null, null, { timeout: 180000 });
  await page.waitForTimeout(8000);
}

// Compare the actual lines on a stopped clock. The input, caret and
// lamp can blink independently and are outside the comparison area.
async function checkViewToggle(page, report, out, dive) {
  const prefix = dive ? 'dive' : 'escort';
  async function view(label) {
    await page.mouse.move(478, 310);
    await frames(page);
    await shot(page, report, out, prefix + '-' + label + '.png');
    return page.screenshot({ clip: { x: 310, y: 175, width: 1000, height: 596 } });
  }
  const orbit = await view('orbit');
  await page.mouse.click(1325, 18);  // On deck or Surface
  const alternate = await view(dive ? 'surface' : 'bridge');
  await page.mouse.click(1325, 18);  // Orbit or Dive
  const restored = await view('return');
  report[prefix + '_restored'] = !orbit.equals(alternate) && restored.equals(orbit);
  if (!report[prefix + '_restored']) report.errors.push('Expected a different view and the same orbit on return');
}

async function checkRescue(page, report, out) {
  async function view(label) {
    await page.mouse.move(605, 247);
    await frames(page);
    await shot(page, report, out, 'pickup-' + label + '.png');
    return {
      menu: await page.screenshot({ clip: { x: 820, y: 308, width: 270, height: 80 } }),
      watch: await page.screenshot({ clip: { x: 1159, y: 17, width: 362, height: 48 } }),
    };
  }
  const start = await view('start');
  await page.mouse.click(800, 291, { button: 'right' });  // USNS Pecos
  const choices = await view('menu');
  await page.mouse.click(866, 305);  // Osprey 1 has room for all six.
  const booked = await view('booked');
  await page.mouse.click(800, 291, { button: 'right' });
  const assigned = await view('assigned');
  await page.mouse.click(866, 305);  // All pickups assigned. No second launch.
  await page.keyboard.press('Escape');
  const returned = await view('return');
  report.pickup_booked = !start.menu.equals(choices.menu) && start.menu.equals(booked.menu) &&
    !booked.menu.equals(assigned.menu) && !assigned.menu.equals(choices.menu) &&
    start.watch.equals(choices.watch) && !start.watch.equals(booked.watch) &&
    booked.watch.equals(assigned.watch) && booked.watch.equals(returned.watch) &&
    returned.menu.equals(start.menu);
  if (!report.pickup_booked) report.errors.push('Expected one launch, a changed rescue menu and the same plot on return');
}

async function checkTasking(page, report, out) {
  async function panel(label) {
    await page.mouse.move(572, 191);
    await frames(page);
    await shot(page, report, out, 'orders-' + label + '.png');
    return page.screenshot({ clip: { x: 20, y: 79, width: 385, height: 54 } });
  }
  const gate = () => page.screenshot({ clip: { x: 692, y: 228, width: 216, height: 136 } });
  const notice = await panel('unread');
  const original = await gate();
  await page.mouse.click(136, 110, { button: 'right' });
  await panel('located');
  const located = await gate();
  await page.keyboard.press('BracketLeft');
  const back = await panel('back');
  const previous = await gate();
  await page.mouse.click(136, 110);
  const briefing = await panel('briefing');
  await page.keyboard.press('F1');
  const read = await panel('read');
  const returned = await gate();
  report.tasking_reviewed = !original.equals(located) && previous.equals(original) &&
    returned.equals(original) && notice.equals(back) && !back.equals(briefing) && !back.equals(read);
  if (!report.tasking_reviewed) report.errors.push('Changed orders, location or chart return did not match');
}

async function checkRadioLog(page, report, out) {
  async function lines(label) {
    await page.mouse.move(780, 280);
    await frames(page);
    await shot(page, report, out, 'radio-' + label + '.png');
    const clip = (x, y, width, height) => page.screenshot({ clip: { x, y, width, height } });
    return {
      top: await clip(48, 420, 800, 17),
      rows: await clip(48, 420, 1024, 118),
      hold: await clip(1128, 386, 180, 22)
    };
  }
  await page.mouse.click(1545, 881);  // COMMS label
  const all = await lines('all');
  await page.mouse.click(200, 397);
  await page.keyboard.type('Gorshkov');
  const search = await lines('search');
  await page.mouse.click(1212, 397);  // Hold log
  const held = await lines('held');
  async function review(prefix) {
    async function plot(name) {
      await page.mouse.move(36, 98);
      await frames(page);
      await shot(page, report, out, 'radio-' + prefix + name + '.png');
      return page.screenshot({ clip: { x: 120, y: 148, width: 1350, height: 602 } });
    }
    await page.mouse.click(132, 427);  // Gorshkov report time
    const call = await plot('call');
    await page.keyboard.press('Home');
    const opening = await plot('opening');
    await page.keyboard.press('End');
    const last = await plot('end');
    await page.keyboard.press('Escape');
    await frames(page);
    return { call, opening, last };
  }
  const before = await review('');
  const returned = await lines('returned');
  await page.mouse.click(1385, 397);  // Latest
  const latest = await lines('latest');
  await page.mouse.click(1505, 397);  // Expand
  const expanded = await lines('expanded');
  await page.mouse.click(1505, 211);  // Compact
  const compact = await lines('compact');
  await page.mouse.click(1579, 881);  // Lamp
  const chart = await lines('chart');
  // The top report at this time is Gorshkov. It must survive the filter
  // even as the other lines disappear. Holding must change the button.
  report.radio_log_restored = all.top.equals(search.top) && !all.rows.equals(search.rows) &&
    search.rows.equals(held.rows) && !search.hold.equals(held.hold) &&
    held.rows.equals(returned.rows) && held.hold.equals(returned.hold) &&
    latest.hold.equals(all.hold) && all.rows.equals(latest.rows) &&
    !latest.rows.equals(expanded.rows) && compact.rows.equals(all.rows) && !chart.rows.equals(all.rows);
  if (!report.radio_log_restored) report.errors.push('Unexpected change in COMMS traffic or chart return');

  // Reopen at the unmodified operations desk. The previous watch must
  // come from the IndexedDB save, never another scripted advance.
  await page.keyboard.press('Control+Shift+S');
  await frames(page);
  const files = await waitForSaveState(page, true);
  await page.goto(report.url + '?resume=1');
  await waitForEngine(page);
  const reloaded = await savedFiles(page);
  await page.click('canvas', { position: { x: 5, y: 5 } });
  await page.keyboard.press('Control+Shift+O');
  await frames(page);
  await shot(page, report, out, 'radio-saves.png');
  await page.keyboard.press('Enter');
  await frames(page);
  await page.mouse.click(1545, 881);
  await frames(page);
  await page.mouse.click(200, 397);
  await page.keyboard.type('Gorshkov');
  await frames(page);
  await page.mouse.click(1212, 397);
  await lines('reloaded');
  const after = await review('saved-');
  report.replay_restored = files.some(name => reloaded.includes(name)) &&
    !before.call.equals(before.opening) && !before.call.equals(before.last) &&
    before.call.equals(after.call) && before.opening.equals(after.opening) && before.last.equals(after.last);
  if (!report.replay_restored) report.errors.push('The saved radio call, opening plot or last plot did not match');
}

// Start a real two-aircraft mission using the test server's startup
// arguments. Opening Air Operations through the header must also return
// the queues and the chart exactly where they were.
// Compare the actual patrol table, the selection, the pending watch and
// the returned chart. A key swallowed by the browser cannot pass by
// leaving the same image on screen throughout.
async function checkAirborne(page, report, out) {
  async function snapshot(label) {
    await page.mouse.move(850, 424);
    await frames(page);
    await shot(page, report, out, 'air-' + label + '.png');
    return {
      chart: await page.screenshot({ clip: { x: 270, y: 392, width: 820, height: 70 } }),
      row: await page.screenshot({ clip: { x: 1138, y: 34, width: 436, height: 26 } }),
      details: await page.screenshot({ clip: { x: 255, y: 542, width: 785, height: 31 } })
    };
  }

  const start = await snapshot('start');
  await page.keyboard.down('Shift');
  await page.mouse.click(1245, 48);
  await page.keyboard.up('Shift');
  const flight = await snapshot('patrol');
  await page.mouse.click(1130, 594);  // Pause on RTB call
  const armed = await snapshot('armed');
  await page.keyboard.press('Escape');
  const pending = await snapshot('return');
  await page.keyboard.press('Shift+F3');
  const key = await snapshot('keyboard');
  await page.mouse.click(1325, 594);  // Clear flight pause
  await frames(page);
  await page.keyboard.press('Escape');
  const finish = await snapshot('finish');
  report.flight_queues_restored = start.chart.equals(finish.chart) && start.row.equals(finish.row) &&
    !start.chart.equals(flight.chart) && flight.chart.equals(key.chart) && flight.details.equals(key.details) &&
    !pending.row.equals(start.row) && !armed.row.equals(flight.row);
  if (!report.flight_queues_restored) report.errors.push('Patrol shortcut, RTB watch or restored chart differs');
}

async function checkAirWatch(page, report, out) {
  async function snapshot(label) {
    await page.mouse.move(850, 425);
    await frames(page);
    await shot(page, report, out, 'air-' + label + '.png');
    return {
      queues: await page.screenshot({ clip: { x: 1128, y: 14, width: 458, height: 64 } }),
      chart: await page.screenshot({ clip: { x: 400, y: 115, width: 700, height: 310 } })
    };
  }
  const visible = await snapshot('queues');
  await page.mouse.click(1573, 25);
  const folded = await snapshot('folded');
  await page.mouse.click(1573, 25);
  const reopened = await snapshot('reopened');
  await page.mouse.click(1168, 25);
  const board = await snapshot('operations');
  const status = () => page.screenshot({ clip: { x: 1000, y: 302, width: 405, height: 34 } });
  const off = await status();
  await page.mouse.click(1180, 594);  // Pause at launch
  await page.mouse.move(850, 425);
  await frames(page);
  const on = await status();
  await page.keyboard.press('Escape');
  const armed = await snapshot('armed');
  await page.mouse.click(1168, 25);
  const pending = await snapshot('pending');
  const restored = await status();
  await page.mouse.click(1325, 594);  // Clear flight pause
  await page.mouse.move(850, 425);
  await frames(page);
  const cleared = await status();
  await page.keyboard.press('Escape');
  const returned = await snapshot('chart');
  report.flight_pause_restored = !off.equals(on) && on.equals(restored) &&
    cleared.equals(off) && !visible.queues.equals(armed.queues) &&
    visible.chart.equals(armed.chart) && pending.chart.equals(board.chart);
  if (!report.flight_pause_restored) report.errors.push('Could not arm and clear the same flight pause through F3');
  report.flight_queues_restored = !visible.queues.equals(folded.queues) &&
    visible.queues.equals(reopened.queues) && visible.queues.equals(returned.queues) &&
    visible.chart.equals(folded.chart) && visible.chart.equals(reopened.chart) &&
    !visible.chart.equals(board.chart) && visible.chart.equals(returned.chart);
  if (!report.flight_queues_restored) report.errors.push('Flight queues, chart or F3 round trip changed unexpectedly');
}

// Only the controls should change. The paused observer must retain the
// subject, camera angle and lighting, including after the top-edge button.
async function checkObserverControls(page, report, out) {
  async function snapshot() {
    await frames(page);
    return {
      hud: await page.screenshot({ clip: { x: 12, y: 9, width: 260, height: 52 } }),
      view: await page.screenshot({ clip: { x: 400, y: 80, width: 1100, height: 690 } }),
      watch: await page.screenshot({ clip: { x: 1100, y: 864, width: 480, height: 23 } })
    };
  }
  await page.mouse.move(600, 550);
  const visible = await snapshot();
  await page.keyboard.press('Shift+h');
  const clear = await snapshot();
  await shot(page, report, out, 'browser-clear.png');
  await page.keyboard.press('Escape');
  const restored = await snapshot();
  if (visible.hud.equals(clear.hud) || visible.watch.equals(clear.watch) || !visible.view.equals(clear.view) ||
      !visible.hud.equals(restored.hud) || !visible.watch.equals(restored.watch) || !visible.view.equals(restored.view)) {
    report.errors.push('Shift+H and Escape did not hide and restore the observer controls around the same view');
  }
  await page.keyboard.press('Shift+h');
  await frames(page);
  await page.mouse.move(1520, 18);
  await frames(page);
  await page.mouse.click(1520, 18);
  await page.mouse.move(600, 550);
  const clicked = await snapshot();
  if (!visible.hud.equals(clicked.hud) || !visible.watch.equals(clicked.watch) || !visible.view.equals(clicked.view)) {
    report.errors.push('Top edge did not restore the observer controls around the same view');
  }
}

// Look in two fixed patches on a 1600×900 frame clear of the ship, wake
// and watch controls. A blank render or a few stars must not pass.
async function moonLight(page) {
  const patch = await page.screenshot({ clip: { x: 1200, y: 90, width: 300, height: 480 } });
  return page.evaluate(async png => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + png;
    await image.decode();
    const canvas = document.createElement('canvas');
    canvas.width = image.width;
    canvas.height = image.height;
    const ctx = canvas.getContext('2d', {willReadFrequently: true});
    ctx.drawImage(image, 0, 0);
    function bright(x, y, width, height, threshold) {
      const pixels = ctx.getImageData(x, y, width, height).data;
      let found = 0;
      for (let i = 0; i < pixels.length; i += 4) {
        if (pixels[i] + pixels[i + 1] + pixels[i + 2] > 3 * threshold) found++;
      }
      return found;
    }
    return { disc: bright(80, 0, 140, 135, 145), glints: bright(0, 355, 300, 125, 65) };
  }, patch.toString('base64'));
}

// The amber index below the compass is painted only aboard a friendly
// ship. Read the captured image so even software WebGL has finished.
async function bridgeView(page, report, out, name) {
  await frames(page);
  await shot(page, report, out, name);
  const patch = await page.screenshot({ clip: { x: 790, y: 23, width: 20, height: 18 } });
  const gold = await page.evaluate(async png => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + png;
    await image.decode();
    const ctx = document.createElement('canvas').getContext('2d');
    ctx.drawImage(image, 0, 0);
    const pixels = ctx.getImageData(0, 0, image.width, image.height).data;
    let found = 0;
    for (let i = 0; i < pixels.length; i += 4) {
      if (pixels[i] > 215 && pixels[i + 1] > 175 && pixels[i + 2] < 150) found++;
    }
    return found;
  }, patch.toString('base64'));
  if (gold < 6) report.errors.push('No shipboard compass in ' + name);
  return gold;
}

// Pause over a distinctive stretch of coastline, clear of the pointer card,
// message strip and ships. The same location should draw the same pixels.
async function coastPatch(page, report, out, name) {
  await frames(page);
  const file = path.join(out, 'coast-' + name + '.png');
  const png = await page.screenshot({ path: file, clip: { x: 413, y: 355, width: 354, height: 149 } });
  report.screenshots.push(file);
  return png;
}

async function dragChart(page, button, x, y, dx, dy) {
  await page.mouse.move(x, y);
  await page.mouse.down({ button });
  await page.mouse.move(x + dx, y + dy, { steps: 2 });
}

const panCoast = page => dragChart(page, 'right', 1131, 219, 140, 60);

async function chartDrags(page, report, out) {
  await page.keyboard.press('Space');
  const coast = name => coastPatch(page, report, out, name);
  // Insert a complete Escape stroke immediately before the real mouseup.
  // Separate Playwright calls can accidentally let a frame run between them.
  const escapeOnRelease = async () => page.evaluate(() => {
    window.addEventListener('mouseup', () => {
      const canvas = document.getElementById('canvas');
      for (const type of ['keydown', 'keyup']) {
        canvas.dispatchEvent(new KeyboardEvent(type, {
          key: 'Escape', code: 'Escape', cancelable: true, bubbles: true
        }));
      }
    }, { once: true, capture: true });
  });
  const original = await coast('start');
  await panCoast(page);
  const preview = await coast('drag');
  await escapeOnRelease();
  await page.mouse.up({ button: 'right' });
  const canceled = await coast('cancel');
  await panCoast(page);
  await page.mouse.up({ button: 'right' });
  const moved = await coast('release');
  if (preview.equals(original) || !canceled.equals(original) || !moved.equals(preview)) {
    report.errors.push('Chart drag did not preview, cancel or commit at the expected position');
  }
  await dragChart(page, 'left', 123, 741, 25, 12);
  const regional = await coast('regional');
  await escapeOnRelease();
  await page.mouse.up();
  const returned = await coast('regional-cancel');
  if (regional.equals(moved) || !returned.equals(moved)) {
    report.errors.push('Regional drag did not move and then restore the chart');
  }
  // Name the second view, then save the engagement at the first one. Z
  // must still return to exactly the named coast after a page reload.
  await page.keyboard.press('Shift+z');
  await frames(page);
  await page.keyboard.type('Convoy');
  await frames(page);
  await page.keyboard.press('Enter');
  await frames(page);
  await page.keyboard.press('[');
  const beforeSave = await coast('back');
  if (!beforeSave.equals(original)) report.errors.push('Back did not restore the first chart view');
  // Both legs cross the same patch. Keep the cursor outside it for all
  // four comparisons so a pointer change cannot stand in for a new leg.
  await page.keyboard.press('Shift+b');
  await frames(page);
  await dragChart(page, 'left', 386, 392, 427, 57);
  await page.mouse.up();
  await page.mouse.move(1015, 203);
  const single = await coast('ruler');
  await page.keyboard.down('Shift');
  await page.mouse.click(390, 487);
  await page.keyboard.up('Shift');
  await page.mouse.move(1015, 203);
  const extended = await coast('ruler-extended');
  await page.keyboard.press('Backspace');
  const undone = await coast('ruler-back');
  await page.keyboard.press('Escape');
  const cleared = await coast('ruler-clear');
  if (single.equals(original) || extended.equals(single) || !undone.equals(single) || !cleared.equals(original)) {
    report.errors.push('Ruler did not extend, remove one point and clear over the original chart');
  }
  // The bridge check below also proves that Escape did not drop the selection.
}

async function pauseKey(page, report, out, name) {
  await frames(page);
  const file = path.join(out, 'pause-' + name + '.png');
  const image = await page.screenshot({ path: file, clip: { x: 1468, y: 593, width: 126, height: 22 } });
  report.screenshots.push(file);
  return image;
}

async function playAndSave(page, report, out) {
  report.save = { before: await savedFiles(page), after_save: [], after_reload: [], loaded: false };
  await page.click('canvas', { position: { x: 5, y: 5 } }).catch(() => {});
  // The desk's operation list has focus with its first operation selected; Enter opens its
  // briefing, whose TAKE COMMAND button then has focus.
  await page.keyboard.press('Enter');
  await page.waitForTimeout(4000);
  await shot(page, report, out, 'browser-briefing.png');
  await page.keyboard.press('Enter');
  await page.waitForTimeout(6000);
  await page.keyboard.press('Space');
  await page.waitForTimeout(5000);
  await page.keyboard.press('Space');
  await shot(page, report, out, 'browser-command.png');
  // Find the same ship using actual browser keystrokes. The first Enter
  // selects the row. The second returns keyboard focus to the chart.
  await page.keyboard.press('Shift+f');
  await frames(page);
  await page.keyboard.type('#0001');
  await frames(page);
  await page.keyboard.press('Enter');
  await frames(page);
  await shot(page, report, out, 'browser-finder.png');
  await page.keyboard.press('Enter');
  await frames(page);
  await shot(page, report, out, 'browser-centered.png');
  const named = process.argv.slice(4).includes('--chart-drags');
  if (named) await chartDrags(page, report, out);
  let timer;
  if (process.argv.slice(4).includes('--pause-timer')) {
    if (!named) await page.keyboard.press('Space');
    const stopped = await pauseKey(page, report, out, 'idle');
    await page.keyboard.press('Shift+t');
    await frames(page);
    await page.keyboard.type('07:35');
    await frames(page);
    await shot(page, report, out, 'browser-timer.png');
    await page.keyboard.press('Enter');
    timer = await pauseKey(page, report, out, 'countdown');
    if (timer.equals(stopped)) report.errors.push('The timer did not change the pause key');
  }
  // Resizing the observer redraws the coastline masks. Wait for real
  // frames on both sides of the transition, including on software WebGL.
  for (let i = 0; i < 2; i++) {
    await page.keyboard.press('F10');
    await frames(page);
    if (i === 0) {
      await shot(page, report, out, 'browser-observer.png');
      // On deck sits immediately before the camera selector.
      await page.mouse.click(1338, 18);
      await page.mouse.move(800, 450);
      report.save.bridge = await bridgeView(page, report, out, 'browser-bridge.png');
    }
  }
  await page.keyboard.press('Control+Shift+S');
  // The engine syncs IDBFS shortly after a file closes.
  await frames(page);
  report.save.after_save = await waitForSaveState(page, true);
  await page.reload();
  try {
    await waitForEngine(page);
  } catch (e) {
    report.errors.push('engine did not restart after the reload');
    return;
  }
  report.save.after_reload = await savedFiles(page);
  await page.click('canvas', { position: { x: 5, y: 5 } }).catch(() => {});
  await page.keyboard.press('Control+Shift+O');
  await page.waitForTimeout(2500);
  await shot(page, report, out, 'browser-saved-engagements.png');
  // The newest save is selected; Enter loads it.
  const before = await page.screenshot();
  await page.keyboard.press('Enter');
  await page.waitForTimeout(6000);
  await shot(page, report, out, 'browser-restored.png');
  const after = await page.screenshot();
  // The restored command screen replaces the dialog over the desk; an unchanged frame means the
  // load never happened.
  report.save.loaded = Buffer.compare(before, after) !== 0;
  await page.keyboard.press('F10');
  report.save.restored_bridge = await bridgeView(page, report, out, 'browser-restored-bridge.png');
  await page.keyboard.press('F10');
  await frames(page);
  if (timer) {
    const loaded = await pauseKey(page, report, out, 'restored');
    report.save.timer_restored = timer.equals(loaded);
    if (!report.save.timer_restored) report.errors.push('The paused countdown changed after reload');
  }
  if (named) {
    const beforeRecall = await coastPatch(page, report, out, 'loaded');
    // Render an independent reference by repeating the original gesture.
    // Keep both pixel comparisons in this WebGL context. A fresh context
    // can round a handful of shoreline colours differently.
    await panCoast(page);
    await page.mouse.up({ button: 'right' });
    const reference = await coastPatch(page, report, out, 'reference');
    await page.keyboard.press('[');
    const back = await coastPatch(page, report, out, 'returned');
    await page.keyboard.press('z');
    const recalled = await coastPatch(page, report, out, 'recalled');
    report.save.view_recalled = !beforeRecall.equals(reference) && beforeRecall.equals(back) && recalled.equals(reference);
    if (!report.save.view_recalled) report.errors.push('The named chart view changed after reload');
    await shot(page, report, out, 'browser-view.png');
  }
  // Delete it from the list and reload: a deletion has to reach the browser's storage too.
  await page.keyboard.press('Control+Shift+O');
  await frames(page);
  // The dialog is a fixed 760 x 470 panel centred in the 1600 x 900 page; DELETE is its third button.
  await page.mouse.click(728, 655);
  await frames(page);
  await shot(page, report, out, 'browser-delete-question.png');
  // The game asks before a save is thrown away, with KEEP IT focused; the question's DELETE is
  // the right-hand of its two buttons.
  await page.mouse.click(960, 506);
  await frames(page);
  await waitForSaveState(page, false);
  await shot(page, report, out, 'browser-deleted.png');
  report.save.storage_after_delete = await savedFiles(page, true);
  await page.reload();
  try {
    await waitForEngine(page);
  } catch (e) {
    report.errors.push('engine did not restart after the second reload');
    return;
  }
  report.save.after_delete = await savedFiles(page);
}

// A fresh profile contains just the mission authored in this run. Read the
// synchronized file after a reload too, without reaching into the game.
async function savedFleet(page, airWing = false) {
  return page.evaluate(airWing => new Promise((resolve, reject) => {
    const open = indexedDB.open('/userfs');
    open.onerror = () => reject(open.error);
    open.onsuccess = () => {
      const db = open.result;
      const tx = db.transaction('FILE_DATA');
      db.close();
      tx.onabort = () => reject(tx.error);
      const store = tx.objectStore('FILE_DATA');
      const keys = store.getAllKeys();
      keys.onsuccess = () => {
        const path = keys.result.find(k => k.includes('/scenarios/') && k.endsWith('.json'));
        if (!path) return resolve(null);
        const file = store.get(path);
        file.onsuccess = () => {
          try {
            const mission = JSON.parse(new TextDecoder().decode(file.result.contents));
            if (airWing) {
              const station = mission.units.find(u => u.platform === 'shore_air_station');
              return resolve(station?.air_wing?.map(f => [f.platform, f.count]) || []);
            }
            const boats = mission.units.filter(u => u.faction === 'BLUE' && u.platform === 'usn_sub_ohio');
            const classes = mission.recipe.blue_classes || [];
            resolve({ hulls: mission.units.length, names: boats.map(u => u.callsign), classes });
          } catch (e) { reject(e); }
        };
      };
    };
  }), airWing);
}

async function buildAirWing(page, report, out) {
  const click = async (x, y) => { await page.mouse.click(x, y); await frames(page); };
  await page.keyboard.press('Control+e');
  await frames(page);
  await click(166, 142);
  await page.keyboard.type('shore air');
  await frames(page);
  await click(630, 372);
  await shot(page, report, out, 'browser-station.png');
  await click(1518, 589);   // USAF watch
  await click(1352, 642);   // one additional aircraft
  await page.keyboard.type('p8a');
  await frames(page);
  await shot(page, report, out, 'browser-aircraft-search.png');
  await page.keyboard.press('Enter');
  await frames(page);
  await click(1187, 90);
  await shot(page, report, out, 'browser-wing.png');
  const until = Date.now() + 60000;
  do {
    report.wing = await savedFleet(page, true);
    if (report.wing) break;
    await page.waitForTimeout(250);
  } while (Date.now() < until);
  const expected = [
    ['usaf_aew_e3', 1], ['usaf_fighter_f15ex', 2], ['usaf_fighter_f35a', 2],
    ['usaf_kc46a', 1], ['usn_mpa_p8a', 1]
  ];
  if (JSON.stringify(report.wing) !== JSON.stringify(expected)) {
    throw new Error('The saved shore station does not have the selected group and extra aircraft');
  }
  await page.reload();
  await waitForEngine(page);
  report.wing_reloaded = JSON.stringify(await savedFleet(page, true)) === JSON.stringify(report.wing);
  if (!report.wing_reloaded) throw new Error('The air wing changed after reloading the page');
}


async function buildFleet(page, report, out) {
  const click = async (x, y) => { await page.mouse.click(x, y); await frames(page); };
  const key = async k => { await page.keyboard.press(k); await frames(page); };
  await key('Control+e');
  await click(92, 93);    // Fleet Builder
  await click(1178, 212);
  await click(1189, 316); // 1,000 hulls
  await click(704, 312);  // choose blue classes
  await page.keyboard.type('ohio');
  await frames(page);
  // The browser moves focus from a hidden text input back to the canvas.
  // Losing the popup in that transition discards the player's selection.
  await key('Enter');
  await key('Enter');
  await shot(page, report, out, 'browser-classes.png');
  await click(1240, 736);
  await click(407, 689);  // generate
  await click(1186, 90);  // save
  await shot(page, report, out, 'browser-fleets.png');
  const until = Date.now() + 60000;
  do {
    report.fleet = await savedFleet(page);
    if (report.fleet) break;
    await page.waitForTimeout(250);
  } while (Date.now() < until);
  const f = report.fleet;
  if (!f || f.hulls !== 1000 || f.names.length !== 1 || f.classes.length !== 1 ||
      f.classes[0].platform !== 'usn_sub_ohio' || f.classes[0].count !== 1) {
    throw new Error('The saved mission does not match the fleet and class selections');
  }
  await page.reload();
  await waitForEngine(page);
  report.fleet_reloaded = JSON.stringify(await savedFleet(page)) === JSON.stringify(f);
  if (!report.fleet_reloaded) throw new Error('The fleet changed after reloading the page');
}
