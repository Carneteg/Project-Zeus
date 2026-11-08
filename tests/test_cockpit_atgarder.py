"""Cockpit evidence: real gate semantics, no network or database writes."""
import copy
import datetime as dt
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import cockpit_atgarder as c

HEAD = 'a' * 40
NOW = dt.datetime(2026, 11, 8, 18, 0, tzinfo=dt.timezone.utc)


def checks(head=HEAD):
    return [{'id': i + 1, 'name': name, 'status': 'completed', 'conclusion': 'success', 'head_sha': head}
            for i, name in enumerate(c.REQUIRED)]


def pr():
    return {'number': 666, 'title': 'Baslinjefråga', 'head': {'sha': HEAD, 'ref': 'codex/fix'},
            'base': {'ref': 'main'}, 'state': 'open', 'draft': False, 'mergeable_state': 'clean', 'merged': False}


def review(head=HEAD):
    return {'id': 10, 'commit_id': head, 'user': {'id': c.GEMINI_ID, 'login': 'gemini-code-assist[bot]'},
            'state': 'COMMENTED', 'body': 'Reviewed', 'html_url': c.WEB + '/pull/666#pullrequestreview-10'}


class Evidence(unittest.TestCase):
    def gateway(self, changes=None):
        values = {'pr': pr(), 'files': [{'filename': 'supabase/migrations/270_example.sql'}],
                  'reviews': [review()], 'comments': []}
        values.update(changes or {})
        def get(url, token):
            if '/check-runs' in url:
                return {'check_runs': checks('c' * 40)}
            for key in ('files', 'reviews', 'comments'):
                if '/' + key + '?' in url:
                    return values[key]
            return copy.deepcopy(values['pr'])
        return get

    def result(self, changes=None):
        return c.evidence(pr(), checks(), 'not-a-key', self.gateway(changes), NOW)

    def test_666_green_ci_without_exact_review_is_not_owner_ready(self):
        item = self.result({'reviews': [review('b' * 40)]})
        self.assertTrue(item['kallor_ok'])
        self.assertEqual(item['granskning'], 'saknas')
        self.assertFalse(item['redo'])
        row = c.apply_to_row({'lage': 'klar', 'ansvarig': 'tobias'}, item)
        self.assertEqual(row['ansvarig'], 'codex')
        self.assertIn('Blockerad av granskning', row['vantar_pa'])

    def test_all_checks_and_actual_review_produce_readiness(self):
        item = self.result()
        self.assertTrue(item['redo'])
        self.assertTrue(item['agare_kravs'])
        self.assertEqual(item['granskning_url'], review()['html_url'])

    def test_fake_reviewer_and_quota_comment_do_not_count(self):
        forged = review();forged['user']['id'] = 42
        self.assertEqual(c.review([forged], [], HEAD), ('saknas', None))
        self.assertEqual(c.review([], [{'body': 'daily quota limit'}], HEAD), ('saknas', None))

    def test_high_findings_on_this_head_remain_blocking(self):
        item = self.result({'comments': [{'pull_request_review_id': 10, 'body': '![high](https://www.gstatic.com/codereviewagent/high-priority.svg)'}]})
        self.assertEqual(item['granskning'], 'fynd')
        self.assertFalse(item['redo'])

    def test_later_review_does_not_erase_unresolved_high_on_same_head(self):
        newer = review();newer['id'] = 11
        state, _ = c.review([review(), newer], [{'pull_request_review_id': 10, 'body': '[P1] flaw'}], HEAD)
        self.assertEqual(state, 'fynd')

    def test_missing_required_checks_and_wrong_head_are_unknown(self):
        self.assertEqual(c.ci(checks()[:-1], HEAD), 'okand')
        self.assertEqual(c.ci(checks('b' * 40), HEAD), 'okand')
        runs = checks() + [{**checks()[0], 'id': 99, 'conclusion': 'failure'}]
        self.assertEqual(c.ci(runs, HEAD), 'rod')

    def test_github_error_or_invalid_files_stays_unknown(self):
        def fail(url, token):
            raise OSError('untrusted raw error')
        item = c.evidence(pr(), checks(), '', fail, NOW)
        self.assertFalse(item['kallor_ok']);self.assertFalse(item['redo'])
        self.assertNotIn('untrusted', str(item))
        self.assertFalse(self.result({'files': []})['kallor_ok'])

    def test_head_race_never_produces_a_ready_decision(self):
        normal = self.gateway();n = 0
        def get(url, token):
            nonlocal n
            value = normal(url, token)
            if url.endswith('/pulls/666'):
                n += 1
                if n == 2:value['head']['sha'] = 'b' * 40
            return value
        self.assertFalse(c.evidence(pr(), checks(), '', get, NOW)['redo'])

    def test_stacked_or_draft_or_behind_pr_still_waits_for_zeus(self):
        for change in ({'draft': True}, {'base': {'ref': 'other'}}, {'mergeable_state': 'behind'}):
            p = {**pr(), **change}
            self.assertFalse(self.result({'pr': p})['redo'])

    def test_read_error_is_not_an_empty_paginated_list(self):
        with self.assertRaises(ValueError):c.pages('https://example', '', lambda *a: {'message': 'denied'})
        with self.assertRaises(ValueError):c.pages('https://example', '', lambda *a: {}, 'check_runs')

    def test_merge_needs_checks_on_actual_merge_commit(self):
        p = {**pr(), 'merged': True, 'state': 'closed', 'merge_commit_sha': 'c' * 40}
        item = self.result({'pr': p})
        self.assertEqual(item['merge_ci'], 'gron')
        row = c.apply_to_row({}, {**item, 'merge_ci': 'okand'})
        self.assertEqual(row['lage'], 'vantar')
        self.assertIn('inte en verifierad leverans', row['nasta'])

    def test_unprotected_css_does_not_ask_for_owner_merge(self):
        self.assertFalse(self.result({'files': [{'filename': 'sites-admin/style.css'}]})['agare_kravs'])

    def test_publish_is_a_narrow_rpc_not_a_github_merge_or_yes(self):
        seen = []
        c.publish({666: self.result()}, lambda item: seen.append(item) or {'head_sha': HEAD})
        self.assertEqual(len(seen), 1)
        self.assertNotIn('ja', seen[0])

    def test_client_requirements_run_in_existing_python_ci(self):
        run = subprocess.run(['node', str(ROOT / 'sites-admin/test-v3-cockpit-atgarder.cjs')],
                             text=True, capture_output=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)


if __name__ == '__main__':unittest.main()
