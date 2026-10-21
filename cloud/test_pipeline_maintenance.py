"""Regression for detached Git maintenance racing fixture directory cleanup."""
import subprocess
import unittest
from unittest.mock import patch

from cloud import test_pipeline


class FixtureMaintenanceTests(unittest.TestCase):
    def test_all_fixture_fetches_disable_automatic_maintenance(self):
        # Wrap real processes: keep Git errors and all original assertions.
        fixture = test_pipeline.SyntheticJobProofTests(
            'test_fixture_starts_without_tests_and_variants_differ_only_as_intended')
        with patch('subprocess.Popen', wraps=subprocess.Popen) as processes:
            fixture.debug()
        fetches = [call.args[0] for call in processes.call_args_list
                   if call.args[0][0] == 'git' and 'fetch' in call.args[0]]
        self.assertEqual(len(fetches), 4)
        for command in fetches:
            with self.subTest(command=command):
                self.assertIn('gc.auto=0', command)
                self.assertIn('maintenance.auto=false', command)


if __name__ == '__main__':
    unittest.main()
