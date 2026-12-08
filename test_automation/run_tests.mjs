// Runs FeedTech's automatic tests without anybody touching the computer or the phone, and writes the results
// to a folder. Start it with run_tests.ps1 (Windows) or run_tests.sh (Linux, macOS); see README.md.
//
// It works in two places:
// - the project: the unit and widget tests run on this computer with Flutter, then the two APKs are built from the
//   current code and the integration tests run on the phone;
// - the ready-made package (made with --package): the APKs are in apk/, so neither Flutter nor the code is needed
//   and every test runs on the phone.
//
// On the phone they are Android instrumentation tests. The integration tests use local Firebase emulators of this
// run's own (ports in firebase.test.json), so emulators you already use are left alone.

import { spawn, spawnSync } from 'node:child_process';
import { appendFileSync, copyFileSync, createWriteStream, existsSync, mkdirSync, readFileSync, readdirSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { connect } from 'node:net';
import { homedir } from 'node:os';
import { basename, delimiter, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { forPeople, fromFlutter, fromInstrumentation, junit, summary, tally } from './report.mjs';

const APP = 'com.feedtech.app.dev', PROJECT = 'feedtech-fabe2'; // the test app and its Firebase project
const RUNNER = `${APP}.test/androidx.test.runner.AndroidJUnitRunner`;
const PERMISSIONS = ['CAMERA', 'READ_MEDIA_IMAGES', 'READ_EXTERNAL_STORAGE', 'POST_NOTIFICATIONS'];
const ANIMATIONS = ['window_animation_scale', 'transition_animation_scale', 'animator_duration_scale'];
const LIMIT = 45 * 60e3; // for the tests on the phone

const here = dirname(fileURLToPath(import.meta.url)), win = process.platform === 'win32', mac = process.platform === 'darwin';
const inProject = existsSync(join(here, '..', 'pubspec.yaml'));
const base = inProject ? dirname(here) : here; // where the rules, functions/ and firebase.test.json are
const casesDoc = inProject ? join(base, 'docs', 'TEST_CASES.md') : join(base, 'TEST_CASES.md');
const documented = (type) => [...new Set(readFileSync(casesDoc, 'utf8')
  .match(new RegExp(`TC-${{ unit: 'UNIT', widget: 'WIDGET', integration: 'INT' }[type]}-\\d+`, 'g')))].sort();
const apks = inProject
  ? ['build/app/outputs/apk/dev/debug/app-dev-debug.apk', 'build/app/outputs/apk/androidTest/dev/debug/app-dev-debug-androidTest.apk'].map((p) => join(base, p))
  : ['app-dev-debug.apk', 'app-dev-debug-androidTest.apk'].map((p) => join(base, 'apk', p));

class Stop extends Error {} // a problem to show as one clear sentence, without a stack trace
const say = (text = '') => console.log(text);
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const undo = []; // put back at the end, newest first: emulators, animations, the phone emulator

// ── Options ─────────────────────────────────────────────────────────────────

const USAGE = `Options:
  device ID     the phone to use (adb devices). Default: the first one connected, or an Android emulator is started
  tests TYPE    all (default), unit, widget or integration
  out FOLDER    where the results folder is made. Default: test_results
  package       build FeedTech_TestPackage.zip (project only); the tests on the phone are not run
Windows: run_tests.ps1 -Device ID -Tests TYPE -Out FOLDER -Package
Linux, macOS: run_tests.sh --device ID --tests TYPE --out FOLDER --package`;

function options() {
  let values;
  try {
    values = parseArgs({
      options: {
        device: { type: 'string', default: '' }, tests: { type: 'string', default: 'all' }, out: { type: 'string', default: '' },
        package: { type: 'boolean', default: false }, help: { type: 'boolean', default: false },
      },
    }).values;
  } catch (e) {
    throw new Stop(`${e.message}\n${USAGE}`);
  }
  if (values.help) { say(USAGE); process.exit(0); }
  if (!['all', 'unit', 'widget', 'integration'].includes(values.tests)) throw new Stop(`Unknown tests "${values.tests}".\n${USAGE}`);
  if (values.package && !inProject) throw new Stop('--package works in the project only: this already is the package.');
  return values;
}

// ── Programs ────────────────────────────────────────────────────────────────

/** Full path of a program on PATH (or in [more] folders), or null. */
function which(name, more = []) {
  const ends = win ? ['.exe', '.cmd', '.bat'] : [''];
  for (const dir of [...(process.env.PATH ?? '').split(delimiter), ...more]) {
    for (const end of ends) if (dir && existsSync(join(dir, name + end))) return join(dir, name + end);
  }
  return null;
}

/** [program, args, options] for spawn: .cmd and .bat files need the Windows shell, which needs its own quoting. */
function command(file, args, opts = {}) {
  if (!win || !/\.(cmd|bat)$/i.test(file)) return [file, args, opts];
  const q = (s) => (/[\s&()^;,=]/.test(s) ? `"${s}"` : s);
  return [q(file), args.map(q), { ...opts, shell: true }];
}

/** Runs a program to its end with its output in [log] (and returned). */
function run(file, args, { log, ...opts } = {}) {
  return new Promise((done, failed) => {
    const p = spawn(...command(file, args, { cwd: base, stdio: ['ignore', 'pipe', 'pipe'], ...opts }));
    let text = '';
    for (const s of [p.stdout, p.stderr]) s.setEncoding('utf8').on('data', (d) => { text += d; appendFileSync(log, d); });
    p.on('error', failed).on('close', (code) => done({ code, text }));
  });
}

const sdkFolders = [process.env.ANDROID_HOME, process.env.ANDROID_SDK_ROOT, win && process.env.LOCALAPPDATA && join(process.env.LOCALAPPDATA, 'Android', 'Sdk'),
  join(homedir(), 'Android', 'Sdk'), join(homedir(), 'Library', 'Android', 'sdk')].filter(Boolean);

/** A Java home of version 21 or newer (the Firebase emulators need it), or null. */
function java21() {
  const list = (dir, sub = '') => { try { return readdirSync(dir).map((d) => join(dir, d, sub)); } catch { return []; } };
  const homes = [process.env.JAVA_HOME, ...(win
    ? ['Java', 'Eclipse Adoptium', 'Microsoft', 'Zulu', 'Amazon Corretto'].flatMap((v) => list(join(process.env.ProgramFiles ?? 'C:\\Program Files', v)))
    : mac ? list('/Library/Java/JavaVirtualMachines', 'Contents/Home') : list('/usr/lib/jvm'))];
  const onPath = which('java');
  if (onPath) homes.push(dirname(dirname(realpathSync(onPath))));
  return homes.find((h) => {
    try { return Number(/JAVA_VERSION="(\d+)/.exec(readFileSync(join(h, 'release'), 'utf8'))[1]) >= 21; } catch { return false; }
  }) ?? null;
}

/** Finds everything this run needs, or stops with the list of what is missing. */
function tools(need) {
  const t = {}, missing = [];
  const find = (name, found, how) => { if (found) t[name] = found; else missing.push(`- ${how}`); };
  if (Number(process.versions.node.split('.')[0]) < 20) missing.push('- Node.js 20 or newer (this is ' + process.version + '): https://nodejs.org');
  if (need.flutter) find('flutter', which('flutter'), 'Flutter SDK: https://docs.flutter.dev/get-started/install (put flutter/bin on PATH)');
  if (need.phone) {
    find('adb', which('adb', sdkFolders.map((d) => join(d, 'platform-tools'))),
      'adb (Android SDK Platform-Tools): https://developer.android.com/tools/releases/platform-tools (put it on PATH or set ANDROID_HOME)');
  }
  if (need.firebase) {
    find('firebase', which('firebase'), 'Firebase CLI: npm install -g firebase-tools');
    find('java', java21(), 'Java 21 or newer, for the Firebase emulators: https://adoptium.net (set JAVA_HOME if it is not found)');
  }
  if (missing.length) throw new Stop(`These programs are needed and were not found:\n${missing.join('\n')}`);
  return t;
}

// ── Unit and widget tests (on the computer) ─────────────────────────────────

async function flutterTests(t, type, out) {
  say(`\n${type} tests…`);
  const json = join(out, `${type}.json`);
  const r = await run(t.flutter, ['test', `test/${type}`, '--reporter', 'expanded', '--file-reporter', `json:${json}`], { log: join(out, `${type}.log`) });
  const cases = existsSync(json) ? fromFlutter(readFileSync(json, 'utf8'), type) : [];
  rmSync(json, { force: true });
  if (r.code && cases.every((c) => c.status !== 'failed')) {
    cases.push({ type, name: `flutter test test/${type} did not finish`, status: 'failed', seconds: 0, error: r.text.slice(-2000).trim() });
  }
  say(`  ${tally(cases)}`);
  return cases;
}

// ── The APKs ────────────────────────────────────────────────────────────────

async function buildApks(t, out) {
  say('\nBuilding the app and test APKs (the first time takes several minutes)…');
  const log = join(out, 'build.log');
  // In a fresh clone this also makes android/gradlew, which is not in Git.
  const ready = await run(t.flutter, ['build', 'apk', '--config-only', '--debug', '--flavor', 'dev'], { log });
  const gradle = join(base, 'android', win ? 'gradlew.bat' : 'gradlew');
  const r = ready.code ? ready : await run(win ? gradle : 'bash', [...(win ? [] : [gradle]), 'app:assembleDevDebug', 'app:assembleDevDebugAndroidTest',
    `-Ptarget=${join(base, 'integration_test', 'app_test.dart')}`, '--console=plain', '--no-daemon'], { cwd: join(base, 'android'), log });
  if (r.code || !apks.every(existsSync)) throw new Stop(`The APKs could not be built. See ${log}\n${r.text.slice(-1500)}`);
}

// ── The phone ───────────────────────────────────────────────────────────────

function phone(t, id) {
  const adb = (args) => spawnSync(t.adb, ['-s', id, ...args], { encoding: 'utf8', maxBuffer: 64e6 });
  const shell = (...args) => (adb(['shell', ...args]).stdout ?? '').trim();
  return { id, adb, shell };
}

const connected = (t) => [...spawnSync(t.adb, ['devices'], { encoding: 'utf8' }).stdout.matchAll(/^(\S+)\t(\w+)/gm)].map((m) => ({ id: m[1], state: m[2] }));

/** Finds the phone to use and returns how to get it: a connected one is ready, an Android emulator is started then. */
function findPhone(t, wanted) {
  const all = connected(t), ready = all.filter((d) => d.state === 'device');
  if (wanted && !ready.some((d) => d.id === wanted)) {
    throw new Stop(`The phone "${wanted}" is not ready. Connected: ${all.map((d) => `${d.id} (${d.state})`).join(', ') || 'none'}`);
  }
  if (ready.length) return () => phone(t, wanted || ready[0].id);
  if (all.some((d) => d.state === 'unauthorized')) {
    throw new Stop('A phone is connected but does not trust this computer: unlock it and accept "Allow USB debugging".');
  }
  const emulator = which('emulator', sdkFolders.map((d) => join(d, 'emulator')));
  const avd = emulator && spawnSync(emulator, ['-list-avds'], { encoding: 'utf8' }).stdout.split(/\r?\n/).find((l) => /^[\w.-]+$/.test(l));
  if (!avd) {
    throw new Stop('No phone is connected and there is no Android emulator to start.\n'
      + 'Connect a phone with USB debugging switched on, or create an emulator in Android Studio (Device Manager).');
  }
  return () => startAvd(t, emulator, avd, all.map((d) => d.id));
}

async function startAvd(t, emulator, avd, before) {
  say(`\nNo phone connected: starting the Android emulator ${avd}…`);
  const p = spawn(emulator, ['-avd', avd, '-no-snapshot-save', '-no-boot-anim', '-no-audio', ...(win || mac || process.env.DISPLAY ? [] : ['-no-window'])],
    { detached: true, stdio: 'ignore' });
  p.unref();
  const ours = () => connected(t).find((x) => x.id.startsWith('emulator-') && !before.includes(x.id));
  undo.push(() => { const e = ours(); if (e) phone(t, e.id).adb(['emu', 'kill']); });
  for (const end = Date.now() + 8 * 60e3; Date.now() < end; await wait(2000)) {
    const found = ours();
    if (found?.state !== 'device') continue;
    const d = phone(t, found.id);
    if (d.shell('getprop', 'sys.boot_completed') === '1' && d.shell('pm', 'path', 'android').startsWith('package:')) return d;
  }
  throw new Stop(`The Android emulator ${avd} did not start within 8 minutes.`);
}

function preparePhone(d) {
  const setting = (key) => d.shell('settings', 'get', 'global', key);
  const put = (key, value) => (value === 'null' || value === '' ? d.shell('settings', 'delete', 'global', key) : d.shell('settings', 'put', 'global', key, value));

  // Awake, unlocked, and staying on while plugged in.
  const before = Object.fromEntries(['stay_on_while_plugged_in', ...ANIMATIONS].map((k) => [k, setting(k)]));
  undo.push(() => Object.entries(before).forEach(([k, v]) => put(k, v)));
  d.shell('svc', 'power', 'stayon', 'true');
  d.shell('input', 'keyevent', 'KEYCODE_WAKEUP');
  d.shell('wm', 'dismiss-keyguard');
  if (/mDreamingLockscreen=true/.test(d.shell('dumpsys', 'window'))) {
    throw new Stop('The phone is locked with a PIN, pattern or password, which adb cannot open. Unlock it and start again.');
  }
  ANIMATIONS.forEach((k) => put(k, '0'));

  for (const apk of apks) {
    let r = d.adb(['install', '-r', '-t', apk]);
    if (/INSTALL_FAILED_(UPDATE_INCOMPATIBLE|VERSION_DOWNGRADE|INSUFFICIENT_STORAGE)/.test(r.stdout + r.stderr)) {
      // Signed on another computer, newer, or no room for two copies. Its data is cleared anyway.
      d.adb(['uninstall', apk === apks[0] ? APP : `${APP}.test`]);
      r = d.adb(['install', '-r', '-t', apk]);
    }
    if (r.status && !r.stderr.includes('INSTALL_')) {
      // No reason from Android: sending the app broke off, which a busy computer can cause. Copy it first, then install.
      r = d.adb(['install', '--no-streaming', '-r', '-t', apk]);
    }
    if (r.status) throw new Stop(`Could not install ${apk}:\n${(r.stdout + r.stderr).trim()}`);
  }
  d.shell('pm', 'clear', APP);
  const info = d.shell('dumpsys', 'package', APP);
  for (const p of PERMISSIONS) {
    // The app opens the phone's own camera and gallery, so it does not ask for those permissions itself.
    const name = `android.permission.${p}`, granted = info.includes(name) && d.adb(['shell', 'pm', 'grant', APP, name]).status === 0;
    say(`  ${p}: ${granted ? 'granted' : 'not needed by the app on this phone'}`);
  }
  return `${/versionName=(\S+)/.exec(info)?.[1]} (${/versionCode=(\d+)/.exec(info)?.[1]})`;
}

// ── Firebase emulators ──────────────────────────────────────────────────────

const ports = Object.fromEntries(Object.entries(JSON.parse(readFileSync(join(base, 'firebase.test.json'), 'utf8')).emulators)
  .filter(([, v]) => v.port).map(([k, v]) => [k, v.port]));
const answers = (port) => new Promise((done) => {
  const s = connect(port, '127.0.0.1', () => { s.destroy(); done(true); });
  s.on('error', () => done(false));
});

async function startFirebase(t, d, out) {
  say('\nStarting the Firebase emulators…');
  for (const [name, port] of Object.entries(ports)) {
    if (await answers(port)) throw new Stop(`Port ${port} (${name}) is taken: another test run may be going on. Wait for it or close it.`);
  }
  if (!existsSync(join(base, 'functions', 'node_modules'))) {
    say('  installing the packages of the Cloud Functions (first time only)…');
    const r = await run(which('npm'), ['ci', '--omit=dev', '--no-audit', '--no-fund'], { cwd: join(base, 'functions'), log: join(out, 'firebase.log') });
    if (r.code) throw new Stop(`npm could not install the packages in functions/:\n${r.text.slice(-1500)}`);
  }
  // The npm version of the CLI is run directly, so that stopping it stops the emulators and not only a shell around them.
  const script = join(dirname(t.firebase), 'node_modules', 'firebase-tools', 'lib', 'bin', 'firebase.js');
  const [file, first] = win && existsSync(script) ? [process.execPath, [script]] : [t.firebase, []];
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => k.toUpperCase() !== 'PATH'));
  Object.assign(env, { JAVA_HOME: t.java, PATH: join(t.java, 'bin') + delimiter + process.env.PATH });
  // --inspect-functions keeps all functions in one process that is up before the tests start. Otherwise each function starts
  // its own on first use, and on a slow computer that takes so long that the emulator gives up and the event is lost.
  env.FUNCTIONS_DISCOVERY_TIMEOUT = '120';
  const p = spawn(...command(file, [...first, 'emulators:start', '--only', 'auth,firestore,storage,functions', '--inspect-functions', '19229',
    '--config', join(base, 'firebase.test.json'), '--project', PROJECT], { cwd: out, env, stdio: ['ignore', 'pipe', 'pipe'], detached: !win }));
  let text = '', ended = false;
  for (const s of [p.stdout, p.stderr]) s.setEncoding('utf8').on('data', (d) => { text += d; appendFileSync(join(out, 'firebase.log'), d); });
  const exit = new Promise((done) => p.on('close', () => { ended = true; done(); }));
  undo.push(async () => {
    if (ended) return;
    if (win) spawnSync('taskkill', ['/PID', String(p.pid), '/T', '/F']);
    else process.kill(-p.pid, 'SIGINT');
    await Promise.race([exit, wait(20e3)]);
    if (!ended && !win) process.kill(-p.pid, 'SIGKILL');
  });
  for (const end = Date.now() + 5 * 60e3; !text.includes('All emulators ready'); await wait(500)) {
    if (ended || Date.now() > end) throw new Stop(`The Firebase emulators did not start:\n${text.slice(-2000)}`);
  }

  // The test data every test expects: the product catalogue. Each test makes (and deletes) the rest itself.
  const value = (v) => Array.isArray(v) ? { arrayValue: { values: v.map(value) } } : Number.isInteger(v) ? { integerValue: String(v) } : { stringValue: v };
  for (const [path, doc] of Object.entries(JSON.parse(readFileSync(join(here, 'seed.json'), 'utf8')))) {
    const r = await fetch(`http://127.0.0.1:${ports.firestore}/v1/projects/${PROJECT}/databases/(default)/documents/${path}`, {
      method: 'PATCH', headers: { authorization: 'Bearer owner' }, // the emulators' built-in admin token
      body: JSON.stringify({ fields: Object.fromEntries(Object.entries(doc).map(([k, v]) => [k, value(v)])) }),
    });
    if (!r.ok) throw new Stop(`The test data could not be loaded: ${r.status} ${await r.text()}`);
  }

  // The app looks for the emulators on the phone's own 127.0.0.1; adb carries that to this run's emulators.
  for (const [there, port] of [[8085, ports.firestore], [9099, ports.auth], [9199, ports.storage]]) {
    const r = d.adb(['reverse', `tcp:${there}`, `tcp:${port}`]);
    if (r.status) throw new Stop(`adb reverse failed: ${r.stderr.trim()}`);
    undo.push(() => d.adb(['reverse', '--remove', `tcp:${there}`]));
  }
}

// ── Tests on the phone ──────────────────────────────────────────────────────

async function phoneTests(t, d, types, out) {
  say(`\n${types.join(', ')} tests on the phone…`);
  d.shell('setprop', 'debug.feedtech.tests', types.join(','));
  undo.push(() => d.shell('setprop', 'debug.feedtech.tests', '""'));

  // The phone's log: saved, and followed to show progress and to take a picture the moment a test fails.
  d.adb(['logcat', '-c']);
  const logcat = spawn(t.adb, ['-s', d.id, 'logcat', '-v', 'threadtime', 'flutter:V', 'TestRunner:V', 'AndroidRuntime:V', 'DEBUG:V', 'ActivityManager:W', '*:E'],
    { stdio: ['ignore', 'pipe', 'ignore'] });
  const file = createWriteStream(join(out, 'logcat.log')), lines = [], pictures = {};
  let shown;
  createInterface({ input: logcat.stdout }).on('line', (line) => {
    file.write(`${line}\n`);
    const said = /\sflutter\s*: (.*)/.exec(line)?.[1];
    if (said === undefined) return;
    lines.push({ at: Date.now(), said });
    const failed = /FEEDTECH_TEST_FAILED: (TC-\w+-\d+)/.exec(said)?.[1];
    if (failed && !pictures[failed]) pictures[failed] = screenshot(d, out, failed);
    const now = /^\d+:\d\d \+\d+.*?: .*?(TC-\w+-\d+ .*)/.exec(said)?.[1];
    if (now && now !== shown) say(`  ${now.endsWith('[E]') ? 'FAILED: ' : ''}${now.replace(/ \[E\]$/, '')}`);
    shown = now ?? shown;
  });

  const p = spawn(t.adb, ['-s', d.id, 'shell', 'am', 'instrument', '-w', '-r', RUNNER], { stdio: ['ignore', 'pipe', 'pipe'] });
  let text = '', late = false;
  for (const s of [p.stdout, p.stderr]) s.setEncoding('utf8').on('data', (x) => { text += x; });
  const limit = setTimeout(() => { late = true; d.shell('am', 'force-stop', APP); p.kill(); }, LIMIT);
  await new Promise((done) => p.on('close', done));
  clearTimeout(limit);
  await wait(1500); // the last lines of the phone's log
  logcat.kill();
  file.end();
  if (late) text += `\nStopped: not finished after ${LIMIT / 60e3} minutes.`;

  const cases = fromInstrumentation(text, { lines, expected: types.flatMap(documented) });
  for (const c of cases) c.screenshot = pictures[c.name.split(' ')[0]];
  for (const type of types) {
    const own = cases.filter((c) => c.type === type);
    writeFileSync(join(out, `${type}.log`), `${forPeople(own)}\n\n── What Android reported (am instrument -r) ──\n${text}`);
    say(`${type}: ${tally(own)}`);
  }
  return cases;
}

/** Takes a picture of the phone's screen; returns its file name. */
function screenshot(d, out, id) {
  const there = '/data/local/tmp/feedtech_failure.png', name = `${id}.png`;
  d.shell('screencap', '-p', there);
  const r = d.adb(['pull', there, join(out, name)]);
  d.shell('rm', there);
  return r.status ? undefined : name;
}

/** TEST_CASES.md must describe exactly the tests there are, under their names. */
function checkDocument(cases, types) {
  const text = readFileSync(casesDoc, 'utf8'), ids = cases.map((c) => c.name.split(' ')[0]);
  for (const type of types) {
    const wrong = [
      ...cases.filter((c) => c.type === type && c.name.includes(' ') && c.name.startsWith('TC-') && !text.includes(`"${c.name}"`))
        .map((c) => `Not in the document, or under another name: ${c.name}`),
      ...documented(type).filter((id) => !ids.includes(id)).map((id) => `In the document, but there is no such test: ${id}`),
    ];
    if (wrong.length) cases.push({ type, name: 'TEST_CASES.md does not match the tests', status: 'failed', seconds: 0, error: wrong.join('\n') });
  }
}

// ── The package ─────────────────────────────────────────────────────────────

function makePackage() {
  const name = 'FeedTech_TestPackage', dir = join(base, 'build', name), zip = `${dir}.zip`;
  rmSync(dir, { recursive: true, force: true });
  rmSync(zip, { force: true });
  for (const d of ['apk', 'functions']) mkdirSync(join(dir, d), { recursive: true });
  for (const f of ['run_tests.ps1', 'run_tests.sh', 'run_tests.mjs', 'report.mjs', 'seed.json', 'README.md']) copyFileSync(join(here, f), join(dir, f));
  for (const f of ['firebase.test.json', 'firestore.rules', 'firestore.indexes.json', 'storage.rules']) copyFileSync(join(base, f), join(dir, f));
  for (const f of readdirSync(join(base, 'functions')).filter((n) => /\.(js|json)$/.test(n))) copyFileSync(join(base, 'functions', f), join(dir, 'functions', f));
  for (const apk of apks) copyFileSync(apk, join(dir, 'apk', basename(apk)));
  copyFileSync(casesDoc, join(dir, 'TEST_CASES.md'));
  const r = win ? spawnSync(join(process.env.SystemRoot, 'System32', 'tar.exe'), ['-a', '-c', '-f', zip, name], { cwd: dirname(dir), encoding: 'utf8' })
    : spawnSync('python3', ['-m', 'zipfile', '-c', zip, name], { cwd: dirname(dir), encoding: 'utf8' });
  if (r.status) throw new Stop(`The zip could not be made: ${r.error?.message ?? r.stderr}`);
  return zip;
}

// ── Everything in order ─────────────────────────────────────────────────────

function stamp(between = '_', inTime = '-') {
  const n = new Date(), two = (x) => String(x).padStart(2, '0');
  return `${n.getFullYear()}-${two(n.getMonth() + 1)}-${two(n.getDate())}${between}${two(n.getHours())}${inTime}${two(n.getMinutes())}`;
}

async function cleanUp() {
  while (undo.length) {
    try { await undo.pop()(); } catch (e) { say(`  (clean-up: ${e.message})`); }
  }
}

async function main() {
  const o = options(), began = Date.now();
  const types = o.tests !== 'all' ? [o.tests] : o.package ? ['unit', 'widget'] : ['unit', 'widget', 'integration'];
  const onComputer = inProject ? types.filter((x) => x !== 'integration') : [], onPhone = types.filter((x) => !onComputer.includes(x));
  const firebase = onPhone.includes('integration');
  const t = tools({ flutter: inProject, phone: onPhone.length, firebase });

  const parent = o.out ? resolve(o.out) : join(base, 'test_results');
  let out = join(parent, stamp());
  for (let i = 2; existsSync(out); i++) out = join(parent, `${stamp()}_${i}`);
  mkdirSync(out, { recursive: true });

  const facts = { Date: stamp(' ', ':'), Computer: `${process.platform} ${process.arch}` }, cases = [];
  const failed = () => cases.some((c) => c.status === 'failed');
  try {
    for (const type of onComputer) cases.push(...await flutterTests(t, type, out));
    if (onPhone.length) {
      const start = findPhone(t, o.device);
      if (inProject) await buildApks(t, out); // before the emulator starts: together they need much memory
      const d = await start();
      const prop = (name) => d.shell('getprop', `ro.${name}`);
      facts.Device = `${prop('product.manufacturer')} ${prop('product.model')} (${d.id})`;
      facts.Android = `${prop('build.version.release')} (API ${prop('build.version.sdk')})`;
      say(`\nPhone: ${facts.Device}, Android ${facts.Android}`);
      facts.App = `${APP} ${preparePhone(d)}`;
      if (firebase) await startFirebase(t, d, out);
      cases.push(...await phoneTests(t, d, onPhone, out));
    }
    checkDocument(cases, types);
    if (o.package) {
      if (failed()) throw new Stop('No package was made: fix the failed tests first.');
      await buildApks(t, out);
      facts.Package = makePackage();
    }
  } catch (e) {
    cases.push({ type: onPhone.at(-1) ?? 'unit', name: 'The run could not be completed', status: 'failed', seconds: 0, error: e instanceof Stop ? e.message : e.stack });
  } finally {
    await cleanUp();
  }
  const text = summary(cases, facts, Date.now() - began);
  writeFileSync(join(out, 'summary.log'), `${text}\n`);
  writeFileSync(join(out, 'junit.xml'), junit(cases));
  say(`\n${text}\n\nResults: ${out}`);
  return failed() || !cases.length ? 1 : 0;
}

for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, async () => { say('\nStopping…'); await cleanUp(); process.exit(130); });
try {
  process.exitCode = await main();
} catch (e) {
  say(e instanceof Stop ? e.message : e.stack);
  process.exitCode = 2;
}
