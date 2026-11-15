"""Execute the real disposable SQL probes on CI's PostgreSQL major version.

The existing Python CI discovers this file. Docker is required, not skipped:
missing runtime, failed SQL, a surviving mutant or missing evidence fails CI.
No host database connection, production credentials, ports or new schedule.
"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / 'docs/reviews/nightly-isolation-2026-11-15'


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
