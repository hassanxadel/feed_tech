// The report must never turn a failure, a crash or a test that did not run into a pass.  node --test test_automation

import assert from 'node:assert/strict';
import test from 'node:test';
import { fromFlutter, fromInstrumentation, junit, summary } from './report.mjs';

const status = (name, code, stack = '') => `INSTRUMENTATION_STATUS: class=com.feedtech.app.MainActivityTest
INSTRUMENTATION_STATUS: current=1
${stack && `INSTRUMENTATION_STATUS: stack=${stack}\n`}INSTRUMENTATION_STATUS: test=${name}
INSTRUMENTATION_STATUS_CODE: ${code}
`;

test('a pass, a failure with its whole error, and the times', () => {
  const [a, b] = fromInstrumentation(
    `${status('TC-INT-001 signs up', 1)}${status('TC-INT-001 signs up', 0)}${status('TC-INT-002 <asks>', 1)}${status('TC-INT-002 <asks>', -2, 'java.lang.Exception: Expected: 1\n  Actual: 2')}INSTRUMENTATION_CODE: -1`,
    {
      expected: ['TC-INT-001', 'TC-INT-002'],
      lines: [{ at: 0, said: '00:00 +0: integration TC-INT-001 signs up' }, { at: 4000, said: '00:04 +1: integration TC-INT-002 <asks>' },
        { at: 5000, said: '00:05 +1 -1: integration TC-INT-002 <asks> [E]' }, { at: 9000, said: '00:09 +1 -1: Some tests failed.' }],
    });
  assert.deepEqual(a, { type: 'integration', name: 'TC-INT-001 signs up', status: 'passed', seconds: 4, error: '' });
  assert.deepEqual(b, { type: 'integration', name: 'TC-INT-002 <asks>', status: 'failed', seconds: 5, error: 'Expected: 1\n  Actual: 2' });
  assert.match(summary([a, b], { Date: 'today' }, 9000), /FAILED[\s\S]*integration +1 +1 +0 +2[\s\S]*Failed tests:\n\n- TC-INT-002 <asks>\n +Expected: 1/);
  assert.match(junit([a, b]), /failures="1"[\s\S]*name="TC-INT-002 &#60;asks&#62;"[^>]*><failure message="Expected: 1">/);
});

test('a crash fails every expected test and names the one that was running', () => {
  const cases = fromInstrumentation('INSTRUMENTATION_RESULT: shortMsg=Process crashed.\nINSTRUMENTATION_CODE: 0', {
    expected: ['TC-INT-001', 'TC-INT-002', 'TC-UNIT-001'],
    lines: [{ at: 0, said: '00:00 +0: integration TC-INT-001 a' }, { at: 1, said: '00:00 +1: integration TC-INT-002 b' }],
  });
  assert.deepEqual(cases.map((c) => [c.name, c.type, c.status]),
    [['TC-UNIT-001', 'unit', 'failed'], ['TC-INT-001', 'integration', 'failed'], ['TC-INT-002', 'integration', 'failed']]);
  assert.match(cases[0].error, /^Did not run: Process crashed\./);
  assert.match(cases[2].error, /^It was running when the run ended: Process crashed\./);
});

test('nothing at all is a failure', () => assert.equal(fromInstrumentation('')[0].status, 'failed'));

test('flutter test: results, and a file that does not compile', () => {
  const events = [
    { type: 'testStart', time: 0, test: { id: 1, name: 'loading a_test.dart' } }, { type: 'testDone', time: 1, testID: 1, result: 'success', hidden: true },
    { type: 'testStart', time: 0, test: { id: 2, name: 'prices TC-UNIT-030 the average' } }, { type: 'testDone', time: 500, testID: 2, result: 'success' },
    { type: 'testStart', time: 0, test: { id: 3, name: 'TC-UNIT-031 off' } }, { type: 'testDone', time: 0, testID: 3, result: 'success', skipped: true },
    { type: 'testStart', time: 0, test: { id: 4, name: 'loading b_test.dart' } }, { type: 'error', testID: 4, error: 'Compilation failed', stackTrace: '' },
    { type: 'testDone', time: 1, testID: 4, result: 'error', hidden: false },
  ];
  assert.deepEqual(fromFlutter(events.map((e) => JSON.stringify(e)).join('\n'), 'unit').map((c) => [c.name, c.status, c.error]),
    [['TC-UNIT-030 the average', 'passed', ''], ['TC-UNIT-031 off', 'skipped', ''], ['loading b_test.dart', 'failed', 'Compilation failed']]);
});
