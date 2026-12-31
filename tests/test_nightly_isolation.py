"""Execute the real disposable SQL probes on CI's PostgreSQL major version.

The existing Python CI discovers this file. Docker is required, not skipped:
missing runtime, failed SQL, a surviving mutant or missing evidence fails CI.
No host database connection, production credentials, ports or new schedule.
"""
import json
import runpy
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'docs/reviews/nightly-isolation-2026-11-15'


class DriftEvidence(unittest.TestCase):
    def test_only_exact_catalogue_rejection_is_evidence(self):
        reject = runpy.run_path(str(ROOT / 'tests/db/nightly_isolation_probe.py'))['rejected_pass']
        uid = '2ae99ecd-676d-42b8-ba52-69731fff537d'
        message = f'ERROR: nightly_not_passed: pass {uid}, status catalog_changed, completed 1/10'
        result = subprocess.CompletedProcess
        self.assertEqual(str(reject('ACL', result([], 1, stderr=message))), uid)
        for code, error in [(1, None), (0, message), (1, 'statement timeout'), (1, 'nightly_already_running'),
                            (1, message.replace('catalog_changed', 'failed'))]:
            with self.subTest(error=error), self.assertRaises(AssertionError):
                reject('ACL', result([], code, stderr=error))


class NightlyIsolation(unittest.TestCase):
    def probe(self, script):
        with tempfile.TemporaryDirectory(prefix='zeus-nightly-ci-') as directory:
            evidence = Path(directory) / 'result.json'
            result = subprocess.run(
                [sys.executable, str(script), '--image', 'postgres:16-alpine',
                 '--evidence', str(evidence)],
                cwd=ROOT, text=True, capture_output=True, timeout=240)
            self.assertEqual(result.returncode, 0, (result.stdout + result.stderr)[-12000:])
            self.assertTrue(evidence.is_file(), 'SQL probe did not write evidence')
            report = json.loads(evidence.read_text())
            self.assertTrue(report.get('passed'), report)
            self.assertTrue(report.get('container_removed'), report)
            self.assertEqual(report['image'], 'postgres:16-alpine')
            return report

    def test_runner_and_mutation_scenarios(self):
        report = self.probe(ROOT / 'tests/db/nightly_isolation_probe.py')
        for label in ('ACL', 'source'):
            for evidence in ('drift stops pass', 'drift rejected before suite invocation',
                             'fixture restored'):
                self.assertIn(f'{label} {evidence}', report['checks'])
        self.assertGreaterEqual(len(report['mutations']), 15)
        self.assertTrue(all(case['detected'] for case in report['mutations']))

    def test_owner_approved_acceptance(self):
        report = self.probe(PACKAGE / 'acceptance_probe.py')
        self.assertGreaterEqual(len(report['checks']), 130)
        self.assertTrue(report['scenarios']['ordinary_positive']['green_night'])
        self.assertFalse(report['scenarios']['paused']['green_night'])
        self.assertFalse(report['scenarios']['separate_maintenance']['green_night'])
        for scenario, window in report['window_growth'].items():
            self.assertEqual(window['rows'], 200, scenario)
            self.assertEqual(window['controls'], 1, scenario)
            self.assertEqual(window['red'] == 0, scenario == 'passed_206', scenario)
        # N8: the guard after an ordinary suite step is itself proven necessary.
        self.assertEqual(report['step_guard']['candidate']['controls'], 1)
        self.assertEqual(report['step_guard']['mutant_no_guard_after_suite_step']['controls'], 0)
        self.assertTrue(report['step_guard']['mutant_detected'])
        # N9: a passed rerun on the same day does not turn Sites green.
        self.assertGreaterEqual(report['same_day_rerun']['candidate']['window']['red'], 1)
        self.assertFalse(report['same_day_rerun']['candidate']['day_all_green'])
        self.assertEqual(report['same_day_rerun']['mutant_rerun_hides_red_pass']['window']['red'], 0)
        # Gemini on #844: a reused session may start a new pass only after the old one finished.
        reuse = report['session_reuse']
        self.assertTrue(reuse['candidate']['reused_session_two_passes'])
        self.assertTrue(reuse['candidate']['unfinished_restart_refused'])
        self.assertFalse(reuse['mutant_marker_always_refuses']['reused_session_two_passes'])
        self.assertFalse(reuse['mutant_no_session_guard']['unfinished_restart_refused'])
        self.assertEqual(report['second_finish'], {'candidate': 'passed', 'mutant_reassesses': 'failed'})
        self.assertTrue(report['midnight']['passed'])
        self.assertTrue(report['midnight']['mutant']['detected'])
        self.assertEqual(len(report['midnight']['scenarios']), 4)

    def test_partial_pass_in_real_legacy_consumers(self):
        report = self.probe(PACKAGE / 'legacy_pass_probe.py')
        self.assertEqual(report['before_partial']['day'], True)
        for scenario in ('partial60', 'all_rows_without_finish', 'watchdog', 'cross_day_partial'):
            self.assertEqual(report[scenario]['day'], False, scenario)
        self.assertEqual(report['completed']['day'], True)


if __name__ == '__main__':
    unittest.main()
