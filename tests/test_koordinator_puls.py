"""Run the actual pulse publisher with a closed, synthetic GitHub transport."""
import json
import os
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / '.github' / 'scripts' / 'koordinator-puls.mjs'
HARNESS = r'''
import fs from 'node:fs';
import vm from 'node:vm';
const fixture = JSON.parse(fs.readFileSync(0, 'utf8'));
const writes = [], logs = [];
let commentRead = 0;
const sandbox = {
  process: {env: {GH_TOKEN: 'synthetic-pulse-test', GITHUB_REPOSITORY: 'fixture/repo'}, exit: () => {throw Error('exit');}},
  console: {log: s => logs.push(s), error: s => logs.push(s)}, Date,
  fetch: async (url, opts = {}) => {
    const path = new URL(url).pathname;
    const method = opts.method || 'GET';
    let data;
    if (method !== 'GET') {
      if (method !== 'PATCH' && method !== 'POST') throw Error('unexpected method');
      if (!/^\/repos\/fixture\/repo\/issues\/(comments\/17|503\/comments)$/.test(path)) throw Error('unexpected write');
      writes.push({method, path, ...JSON.parse(opts.body)});
      data = {};
    } else if (path === '/repos/fixture/repo/pulls') data = fixture.prs;
    else if (path.endsWith('/check-runs')) {
      const sha = path.split('/')[5];
      if (!(sha in fixture.checks)) throw Error('unexpected SHA ' + sha);
      if (fixture.http_error) return {ok: false, status: fixture.http_error};
      data = fixture.checks[sha];
    } else if (path === '/repos/fixture/repo/actions/runs') data = {workflow_runs: fixture.main || []};
    else if (path === '/search/issues') data = {items: [{number:503, title:'Koordinatorns puls'}]};
    else if (path === '/repos/fixture/repo/issues/503/comments') {
      data = fixture.comments_by_read && commentRead < fixture.comments_by_read.length
        ? fixture.comments_by_read[commentRead] : [{id:17, body:fixture.previous || '<!-- zeus-koordinatorpuls -->'}];
      commentRead++;
    }
    else throw Error('unexpected read ' + path);
    return {ok: true, json: async () => data};
  }
};
let source = fs.readFileSync(process.env.PULSE_SCRIPT, 'utf8');
source = source.replace(/main\(\)\.catch\(e => \{ console\.error\(e\.message\); process\.exit\(1\); \}\);\s*$/, 'globalThis.finished = main();');
vm.runInNewContext(source, sandbox);
try {await sandbox.finished; process.stdout.write(JSON.stringify({writes, logs}));}
catch(e) {process.stdout.write(JSON.stringify({writes, logs, error:String(e)}));}
'''


def pr(n):
    return {'number': n, 'head': {'sha': str(n), 'ref': 'codex/fixture'},
            'title': 'PR with unresolved owner/security gates', 'draft': False,
            'mergeable_state': None, 'updated_at': '2026-11-09T16:00:00Z'}


def run_state(conclusion, status='completed'):
    return {'status': status, 'conclusion': conclusion}


def checks(*rows, total=None):
    return {'total_count': len(rows) if total is None else total, 'check_runs': list(rows)}


class PulseTests(unittest.TestCase):
    def publish(self, states, **extra):
        fixture = {'prs': [pr(n) for n in states], 'checks': {str(k): v for k, v in states.items()}, **extra}
        # Node's real fetch/process are never exposed to the repository script.
        result = subprocess.run(['node', '--input-type=module', '-e', HARNESS],
                                input=json.dumps(fixture), text=True, capture_output=True,
                                env={**os.environ, 'PULSE_SCRIPT': str(SCRIPT)}, timeout=15, check=True)
        self.result = json.loads(result.stdout)
        self.assertNotIn('error', self.result, self.result.get('error'))
        reports = [w['body'] for w in self.result['writes'] if w['method'] == 'PATCH']
        self.assertEqual(len(reports), 1)
        return reports[0]

    def test_success_is_only_check_evidence_not_merge_or_ack(self):
        report = self.publish({565: checks(run_state('success'), run_state('skipped'), run_state('neutral'))})
        self.assertIn('1 utan fel i l\u00e4sta kontroller', report)
        self.assertIn('1/3 lyckade; 1 \u00f6verhoppade; 1 neutrala', report)
        self.assertIn('s\u00e4kerhetsfynd', report)
        self.assertIn('\u00e4garbeslut', report)
        for w in self.result['writes']:
            self.assertNotIn('klara att merga', w['body'])
            self.assertNotIn('klar att granska/merga', w['body'])
            self.assertNotIn('PR-ACK', w['body'])
        self.assertTrue(any('mergevillkor \u00e4r inte bed\u00f6mda' in w['body'] for w in self.result['writes']))
        self.assertIn('n\u00e4sta faktiska k\u00f6rning och leverans \u00e4r inte verifierade', report)

    def test_empty_partial_and_unrecognized_results_remain_unknown(self):
        report = self.publish({1: checks(), 2: checks(run_state('success'), total=101),
                               3: checks(run_state(None)), 4: checks(run_state('future_status')),
                               5: {'check_runs': [run_state('success')]},
                               6: None, 7: checks(None)})
        self.assertIn('0 utan fel i l\u00e4sta kontroller', report)
        self.assertIn('7 med ok\u00e4nt kontrollunderlag', report)
        self.assertIn('### Ok\u00e4nt kontrollunderlag', report)
        for n in range(1, 8):
            self.assertIn(f'| #{n} |', report)
        self.assertFalse(any('har inga fel' in w['body'] for w in self.result['writes']))

    def test_failures_and_pending_are_never_in_clean_section(self):
        conclusions = ['failure', 'cancelled', 'timed_out', 'action_required', 'startup_failure', 'stale']
        states = {n: checks(run_state(c)) for n, c in enumerate(conclusions, 1)}
        states[7] = checks(run_state(None, 'in_progress'))
        states[8] = checks(run_state('success', 'in_progress'))
        report = self.publish(states)
        self.assertIn('0 utan fel i l\u00e4sta kontroller', report)
        self.assertIn('6 med r\u00f6tt', report)
        self.assertIn('2 v\u00e4ntar p\u00e5 CI', report)
        self.assertNotIn('### Utan fel i l\u00e4sta kontroller', report)
        self.assertIn('0/1 lyckade', report)

    def test_unknown_pending_or_failed_to_clean_notifies_once(self):
        for earlier in (checks(), checks(run_state(None, 'in_progress')), checks(run_state('failure'))):
            with self.subTest(earlier=earlier):
                first = self.publish({1: earlier})
                second = self.publish({1: checks(run_state('success'))}, previous=first)
                notices = [w['body'] for w in self.result['writes'] if w['method'] == 'POST']
                self.assertEqual(len(notices), 1)
                self.assertIn('PR #1 ', notices[0])
                self.assertIn('har inga fel', notices[0])
                self.assertIn('mergevillkor \u00e4r inte bed\u00f6mda', notices[0])
                self.publish({1: checks(run_state('success'))}, previous=second)
                self.assertFalse(any(w['method'] == 'POST' for w in self.result['writes']))

    def test_legacy_clean_section_does_not_include_other_tables(self):
        previous = '\n'.join([
            '<!-- zeus-koordinatorpuls -->', '### Klara att granska/merga',
            '| #2 | already reported |', '### Med r\u00f6da checkar', '| #3 | failed |',
            '### Ok\u00e4nt kontrollunderlag', '| #1 | unknown |',
            '### Utkast', '| #4 | draft |'])
        self.publish({n: checks(run_state('success')) for n in range(1, 5)}, previous=previous)
        notices = [w['body'] for w in self.result['writes'] if w['method'] == 'POST']
        self.assertEqual(len(notices), 1)
        for n in (1, 3, 4):
            self.assertIn(f'PR #{n} ', notices[0])
        self.assertNotIn('PR #2 ', notices[0])

    def test_main_pending_and_empty_slice_are_unknown_not_red(self):
        report = self.publish(
            {1: checks()},
            main=[{'event': 'push', 'name': 'pending push', 'conclusion': None,
                   'created_at': '2026-11-09T16:00:00Z'}])
        self.assertIn('P\u00e5g\u00e5r eller ok\u00e4nt utfall: pending push', report)
        self.assertFalse(any(w['method'] == 'POST' for w in self.result['writes']))
        report = self.publish({1: checks()})
        self.assertIn('CI p\u00e5 aktuell main \u00e4r inte verifierad', report)

    def test_invalid_comment_reads_never_duplicate_or_overwrite(self):
        valid = [{'id': 17, 'body': '<!-- zeus-koordinatorpuls -->'}]
        for replies in ([None], [[{'id': 17}]], [valid, None], [valid, [None]]):
            with self.subTest(replies=replies):
                fixture = {'prs': [pr(1)], 'checks': {'1': checks(run_state('success'))},
                           'comments_by_read': replies}
                result = subprocess.run(['node', '--input-type=module', '-e', HARNESS],
                                        input=json.dumps(fixture), text=True, capture_output=True,
                                        env={**os.environ, 'PULSE_SCRIPT': str(SCRIPT)}, timeout=15, check=True)
                data = json.loads(result.stdout)
                self.assertIn('kommentarer kunde inte verifieras', data['error'])
                self.assertEqual(data['writes'], [])

    def test_transport_error_produces_no_published_success(self):
        fixture = {'prs': [pr(1)], 'checks': {'1': checks(run_state('success'))}, 'http_error': 403}
        result = subprocess.run(['node', '--input-type=module', '-e', HARNESS],
                                input=json.dumps(fixture), text=True, capture_output=True,
                                env={**os.environ, 'PULSE_SCRIPT': str(SCRIPT)}, timeout=15, check=True)
        data = json.loads(result.stdout)
        self.assertIn('HTTP 403', data['error'])
        self.assertEqual(data['writes'], [])


if __name__ == '__main__':
    unittest.main()
