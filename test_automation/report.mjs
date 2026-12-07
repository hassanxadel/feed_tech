// Reads what Flutter and Android report about the tests, and writes it as logs, a summary and JUnit XML.
// A case is { type: 'unit' | 'widget' | 'integration', name, status: 'passed' | 'failed' | 'skipped', seconds, error }.

const STATUSES = ['passed', 'failed', 'skipped'], TYPES = ['unit', 'widget', 'integration'];
const idOf = (name) => /TC-[A-Z]+-\d+/.exec(name)?.[0];
const typeOf = (name) => ({ UNIT: 'unit', WIDGET: 'widget', INT: 'integration' })[/TC-([A-Z]+)/.exec(name)?.[1]];

/** The cases in the JSON events of `flutter test --file-reporter json:…`. */
export function fromFlutter(text, type) {
  const tests = new Map(), cases = [];
  for (const line of text.split('\n')) {
    let e;
    try { e = JSON.parse(line); } catch { continue; }
    if (e.type === 'testStart') tests.set(e.test.id, { name: e.test.name, at: e.time, errors: [] });
    else if (e.type === 'error') tests.get(e.testID)?.errors.push(`${e.error}\n${e.stackTrace}`.trim());
    else if (e.type === 'testDone' && !(e.hidden && e.result === 'success')) {
      const t = tests.get(e.testID);
      cases.push({
        type, name: t.name.replace(/^.*?(?=TC-)/, ''), seconds: (e.time - t.at) / 1000,
        status: e.skipped ? 'skipped' : e.result === 'success' ? 'passed' : 'failed', error: t.errors.join('\n\n'),
      });
    }
  }
  return cases;
}

/**
 * The cases in the output of `adb shell am instrument -r`.
 * [lines] is what Flutter said in the phone's log ({ at, said }), for the times. [expected] are the ids that must
 * be there: after a crash Android reports nothing at all, and a test that did not run must not look like a pass.
 */
export function fromInstrumentation(text, { lines = [], expected = [] } = {}) {
  const cases = new Map(), end = {};
  let now = {}, into = now, key;
  for (const line of text.split(/\r?\n/)) {
    const m = /^INSTRUMENTATION_(STATUS_CODE|STATUS|RESULT|CODE|FAILED|ABORTED): ?(.*)/.exec(line);
    if (!m) {
      if (key) into[key] += `\n${line}`;
      continue;
    }
    key = undefined;
    if (m[1] === 'STATUS' || m[1] === 'RESULT') {
      const at = m[2].indexOf('=');
      [into, key] = [m[1] === 'STATUS' ? now : end, m[2].slice(0, at)];
      into[key] = m[2].slice(at + 1);
    } else if (m[1] === 'STATUS_CODE') {
      const code = Number(m[2]), name = now.test?.trim(); // 1 started, 0 passed, -1 and -2 failed, -3 and -4 skipped
      if (name && code !== 1) {
        cases.set(name, {
          type: typeOf(name) ?? 'integration', name, seconds: 0, error: now.stack?.trim().replace(/^java\.lang\.Exception: /, '') ?? '',
          status: code === 0 ? 'passed' : code <= -3 ? 'skipped' : 'failed',
        });
      }
      now = {};
    } else if (m[1] !== 'CODE') end.shortMsg = line; // the runner could not even start
  }

  // Times: from the line that announces a test to the next such line.
  const steps = lines.map((l) => ({ at: l.at, name: /^\d+:\d\d \+\d+.*?: (.*)/.exec(l.said)?.[1] })).filter((l) => l.name);
  const seconds = {}, begun = [];
  steps.forEach((s, i) => {
    const id = idOf(s.name);
    if (!id) return;
    if (!begun.includes(id)) begun.push(id);
    seconds[id] = (seconds[id] ?? 0) + ((steps[i + 1]?.at ?? lines.at(-1).at) - s.at) / 1000;
  });
  for (const c of cases.values()) c.seconds = seconds[idOf(c.name)] ?? 0;

  const ran = new Set([...cases.keys()].map(idOf)), missing = expected.filter((id) => !ran.has(id));
  const crash = [end.shortMsg, end.longMsg, /^(Stopped|Error|java\.|android\.).*/m.exec(text)?.[0]].filter(Boolean).join(' ');
  const setUp = lines.findIndex((l) => /\(setUpAll\) \[E\]$/.test(l.said));
  const why = crash || (setUp >= 0 ? lines.slice(setUp + 1, setUp + 6).map((l) => l.said.trim()).join('\n') : 'No result came back for it.');
  for (const id of missing) {
    const last = id === begun.at(-1) && crash;
    cases.set(id, { type: typeOf(id), name: id, status: 'failed', seconds: seconds[id] ?? 0, error: `${last ? 'It was running when the run ended' : 'Did not run'}: ${why}` });
  }
  if (!cases.size) cases.set('', { type: 'integration', name: 'No test ran on the phone', status: 'failed', seconds: 0, error: why });
  return [...cases.values()].sort((a, b) => TYPES.indexOf(a.type) - TYPES.indexOf(b.type) || (a.name < b.name ? -1 : 1));
}

const indent = (text) => text.split('\n').map((l) => `    ${l}`).join('\n');
const count = (cases, status) => cases.filter((c) => c.status === status).length;
export const tally = (cases) => STATUSES.map((s) => `${count(cases, s)} ${s}`).join(', ');

/** One line per case, with the error under a failed one. */
export const forPeople = (cases) => cases
  .map((c) => `${c.status.toUpperCase().padEnd(8)}${c.name} (${c.seconds.toFixed(1)} s)${c.error ? `\n${indent(c.error)}` : ''}`).join('\n');

export function summary(cases, facts, ms) {
  const row = (name, list) => [name.padEnd(13), ...[...STATUSES.map((s) => count(list, s)), list.length].map((n) => String(n).padStart(8))].join('');
  const failed = cases.filter((c) => c.status === 'failed'), total = Math.round(ms / 1000);
  return [
    `FeedTech tests: ${failed.length || !cases.length ? 'FAILED' : 'PASSED'}`, '',
    ...Object.entries(facts).map(([k, v]) => `${`${k}:`.padEnd(13)}${v}`),
    `${'Total time:'.padEnd(13)}${Math.floor(total / 60)} min ${total % 60} s`, '',
    ['Tests'.padEnd(13), ...[...STATUSES, 'total'].map((s) => s.padStart(8))].join(''),
    ...TYPES.map((t) => [t, cases.filter((c) => c.type === t)]).filter(([, list]) => list.length).map(([t, list]) => row(t, list)),
    row('all', cases),
    ...(failed.length ? ['', 'Failed tests:'] : []),
    // The first lines say what went wrong; the rest is in the log of that type.
    ...failed.map((c) => `\n- ${c.name}${c.screenshot ? ` (screenshot: ${c.screenshot})` : ''}\n${indent(c.error.split('\n').slice(0, 12).join('\n'))}`),
  ].join('\n');
}

export function junit(cases) {
  const x = (s) => String(s).replace(/[^\t\n\r\x20-퟿-�]/g, '').replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);
  const suite = (t, list) => `  <testsuite name="${t}" tests="${list.length}" failures="${count(list, 'failed')}" skipped="${count(list, 'skipped')}" time="${list.reduce((n, c) => n + c.seconds, 0).toFixed(1)}">\n${list.map((c) => {
    const inside = c.status === 'failed' ? `<failure message="${x(c.error.split('\n')[0])}">${x(c.error)}</failure>` : c.status === 'skipped' ? '<skipped/>' : '';
    return `    <testcase classname="feedtech.${t}" name="${x(c.name)}" time="${c.seconds.toFixed(1)}">${inside}</testcase>`;
  }).join('\n')}\n  </testsuite>`;
  return `<?xml version="1.0" encoding="UTF-8"?>\n<testsuites>\n${TYPES.map((t) => [t, cases.filter((c) => c.type === t)]).filter(([, l]) => l.length).map(([t, l]) => suite(t, l)).join('\n')}\n</testsuites>\n`;
}
