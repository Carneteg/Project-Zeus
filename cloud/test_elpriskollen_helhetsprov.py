import contextlib
from copy import deepcopy
from io import StringIO
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts import elpriskollen_helhetsprov as cli


BEFORE_AT = '2026-12-01T10:00:00.000000Z'
STARTED_AT = '2026-12-01T10:00:01.000000Z'
FINISHED_AT = '2026-12-01T10:03:00.000000Z'
AFTER_AT = '2026-12-01T10:03:01.000000Z'
SHA = 'a1' * 20
FIXED_URL = 'https://elpriskollen-fixture-3xy.vercel.app'


def observation():
    return {
        'alias': cli.ALIAS, 'team_id': 'team_fixture', 'project_id': cli.PROJECT_ID,
        'repo_id': cli.REPO_ID, 'sha': SHA, 'deployment_id': 'dpl_abc123', 'deployment_url': FIXED_URL,
        'alias_id': 'alias123', 'alias_updated_at': 1796118000000, 'rolling_release_revision': None,
    }


def results(keys):
    return {key: {'status': 'pass', 'detail': f'Prov för {key}.'} for key in keys}


class Helhetsprov(unittest.TestCase):
    def setUp(self):
        area = tempfile.TemporaryDirectory()
        self.addCleanup(area.cleanup)
        self.root = Path(area.name)
        self.checkout = self.root / 'checkout'
        self.before = {
            'schema_version': 1, 'status': 'observed', 'project_requirements_verified': False,
            'observation': observation(), 'observed_at': BEFORE_AT,
        }
        self.after = {
            **deepcopy(self.before), 'status': 'same_release', 'before_observed_at': BEFORE_AT, 'observed_at': AFTER_AT,
        }
        self.probe = {
            'schema_version': 1, 'status': 'probed', 'project_requirements_verified': False,
            'observation': observation(), 'before_observed_at': BEFORE_AT, 'started_at': STARTED_AT,
            'finished_at': FINISHED_AT, 'source': results(cli.SOURCE_KEYS), 'browser': results(cli.BROWSER_KEYS),
        }

    def write(self, name, data):
        path = self.root / name
        path.write_text(json.dumps(data), encoding='utf-8')
        return str(path)

    def run_cli(self, args):
        stdout = StringIO()
        with contextlib.redirect_stdout(stdout):
            code = cli.main(args)
        return code, json.loads(stdout.getvalue())

    def run_probe(self, *extra):
        return self.run_cli(['probe', '--before-file', self.write('before.json', self.before),
                             '--checkout', str(self.checkout), *extra])

    def run_report(self):
        return self.run_cli(['report', '--before-file', self.write('before.json', self.before),
                             '--probe-file', self.write('probe.json', self.probe),
                             '--after-file', self.write('after.json', self.after)])

    def assert_inconclusive(self, result, code):
        exit_code, report = result
        self.assertEqual(exit_code, 1)
        self.assertEqual(report, {
            'schema_version': 1, 'status': 'inconclusive', 'code': code, 'project_requirements_verified': False,
        })

    def test_probe_uses_exact_checkout_sha_and_pinned_url(self):
        profile = {'price_rows': '[data-hour]'}
        path = self.write('profile.json', {'schema_version': 1, 'git_sha': SHA, 'selectors': profile})
        with (patch.dict(os.environ, {'VERCEL_READ_TOKEN': ''}), patch.object(cli, '_now',
                  side_effect=[STARTED_AT, FINISHED_AT]),
              patch.object(cli, '_source_probe', return_value=results(cli.SOURCE_KEYS)) as source,
              patch.object(cli, '_browser_probe', return_value=results(cli.BROWSER_KEYS)) as browser):
            code, proof = self.run_probe('--profile', path)
        source.assert_called_once_with(self.checkout, SHA)
        browser.assert_called_once_with(FIXED_URL, profile)
        self.assertEqual((code, proof), (0, self.probe))

    def test_probe_rejects_token_even_if_proof_is_valid(self):
        with (patch.dict(os.environ, {'VERCEL_READ_TOKEN': 'synthetic-only'}),
              patch.object(cli, '_browser_probe') as browser, patch.object(cli, '_source_probe') as source):
            code, result = self.run_probe()
        self.assertEqual((code, result['status'], result['code']), (
            2, 'configuration_error', 'token_in_probe_environment',
        ))
        self.assertNotIn('synthetic-only', json.dumps(result))
        source.assert_not_called()
        browser.assert_not_called()

    def test_probe_rejects_profile_for_another_revision(self):
        wrong_profile = self.write('profile.json', {'schema_version': 1, 'git_sha': 'b2' * 20, 'selectors': {}})
        with patch.dict(os.environ, {'VERCEL_READ_TOKEN': ''}), patch.object(cli, '_browser_probe') as browser:
            self.assert_inconclusive(self.run_probe('--profile', wrong_profile), 'invalid_profile')
        browser.assert_not_called()

    def test_probe_rejects_unregistered_scope_or_nonimmutable_host(self):
        cases = {
            'repo_id': '111',
            'project_id': 'prj_wrong',
            'alias': 'other-site.vercel.app',
            'sha': 'a1',
            'deployment_url': 'https://' + cli.ALIAS,
            'rolling_release_revision': 'ACTIVE:1:2',
        }
        for field, value in cases.items():
            with self.subTest(field=field):
                self.before['observation'] = observation()
                self.before['observation'][field] = value
                with patch.dict(os.environ, {'VERCEL_READ_TOKEN': ''}), patch.object(cli, '_browser_probe') as browser:
                    self.assert_inconclusive(self.run_probe(), 'invalid_before_observation')
                browser.assert_not_called()

    def test_probe_reports_missing_browser_without_erasing_source_proof(self):
        with (patch.dict(os.environ, {'VERCEL_READ_TOKEN': ''}),
              patch.object(cli, '_now', side_effect=[STARTED_AT, FINISHED_AT]),
              patch.object(cli, '_source_probe', return_value=results(cli.SOURCE_KEYS)),
              patch.object(cli, '_browser_probe', side_effect=RuntimeError('raw provider message'))):
            code, proof = self.run_probe()
        self.assertEqual(code, 0)
        self.assertEqual(proof['source'], results(cli.SOURCE_KEYS))
        self.assertEqual({value['status'] for value in proof['browser'].values()}, {'unknown'})
        self.assertNotIn('raw provider message', json.dumps(proof))

    def test_matching_report_keeps_beacon_unknown_without_trusted_registration(self):
        code, report = self.run_report()
        self.assertEqual((code, report['status'], report['project_requirements_verified']), (1, 'unknown', False))
        self.assertEqual([row['id'] for row in report['criteria']], ['K1', 'K2', 'K3', 'K4', 'K5'])
        self.assertEqual([row['status'] for row in report['criteria']], ['pass', 'pass', 'pass', 'unknown', 'pass'])
        self.assertEqual(report['observation'], observation())
        self.assertEqual(report['browser']['beacon_och_kalla']['status'], 'pass')
        self.assertIn('läskvitto', report['criteria'][3]['detail'])

    def test_component_failure_takes_precedence_over_unknown(self):
        self.probe['source']['npm_tests'] = {'status': 'fail', 'detail': 'npm test föll.'}
        self.probe['browser']['mobil_och_resurser'] = {'status': 'unknown', 'detail': 'Mobilutfall saknas.'}
        self.probe['browser']['beacon_och_kalla'] = {'status': 'fail', 'detail': 'Cookien var otillåten.'}
        code, report = self.run_report()
        self.assertEqual((code, report['status']), (1, 'fail'))
        self.assertEqual([row['status'] for row in report['criteria']], ['pass', 'pass', 'pass', 'fail', 'fail'])
        self.assertIn('npm test föll.', report['criteria'][4]['detail'])

    def test_same_commit_on_different_deployment_is_inconclusive(self):
        self.after['observation']['deployment_id'] = 'dpl_other'
        self.assert_inconclusive(self.run_report(), 'release_changed')

    def test_probe_result_cannot_be_substituted_from_another_release(self):
        self.probe['observation']['sha'] = 'b2' * 20
        self.assert_inconclusive(self.run_report(), 'release_changed')

    def test_after_receipt_must_reference_the_exact_before_file(self):
        self.after['before_observed_at'] = '2026-12-01T09:59:49.000000Z'
        self.assert_inconclusive(self.run_report(), 'observation_mismatch')

    def test_observations_must_bracket_the_whole_probe(self):
        self.after['observed_at'] = '2026-12-01T10:01:00.000000Z'
        self.assert_inconclusive(self.run_report(), 'invalid_observation_order')

    def test_report_rejects_unknown_file_version_and_missing_probe_details(self):
        self.probe['schema_version'] = 2
        self.assert_inconclusive(self.run_report(), 'invalid_probe_file')
        self.probe['schema_version'] = 1
        del self.probe['browser']['felhantering']
        self.assert_inconclusive(self.run_report(), 'invalid_probe_file')


if __name__ == '__main__':
    unittest.main()
