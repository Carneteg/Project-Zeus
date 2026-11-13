"""Failure injection for the K8 local tools; no database or network required."""
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

MODULE = Path(__file__).parent / 'db/k8/k8_cleanup.py'
spec = importlib.util.spec_from_file_location('k8_cleanup', MODULE)
cleanup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cleanup)


class CleanupTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        self.data, self.socket = root/'data', root/'socket'
        self.data.mkdir()
        self.socket.mkdir()
        self.out = root/'report.json'
        self.report = {'primary_error': {'type': 'RuntimeError', 'message': 'primary'}}

    def save(self):
        self.out.write_text(json.dumps(self.report))

    def run_cleanup(self):
        cleanup.cleanup_cluster(self.data, self.socket, Path('/unused/pg_ctl'), {}, self.report, self.save)

    def test_partial_init_without_pg_version_saves_original_error(self):
        self.run_cleanup()
        saved = json.loads(self.out.read_text())
        self.assertTrue(saved['cleanup'])
        self.assertEqual(saved['primary_error']['message'], 'primary')

    def test_failed_stop_retains_live_cluster_and_original_error(self):
        (self.data/'postmaster.pid').write_text('123')
        with patch.object(subprocess, 'run', side_effect=subprocess.TimeoutExpired('pg_ctl', 30)):
            self.run_cleanup()
        saved = json.loads(self.out.read_text())
        self.assertFalse(saved['cleanup'])
        self.assertTrue(self.data.exists() and self.socket.exists())
        self.assertEqual(saved['cleanup_errors'][0]['type'], 'TimeoutExpired')
        self.assertEqual(saved['primary_error']['message'], 'primary')

    def test_successful_stop_without_pid_removal_retains_data(self):
        (self.data/'postmaster.pid').write_text('123')
        with patch.object(subprocess, 'run'):
            self.run_cleanup()
        self.assertFalse(self.report['cleanup'])
        self.assertTrue(self.data.exists())

    def test_remove_failure_is_reported_without_masking_primary(self):
        with patch.object(cleanup.shutil, 'rmtree', side_effect=PermissionError('denied')):
            self.run_cleanup()
        self.assertFalse(self.report['cleanup'])
        self.assertEqual(json.loads(self.out.read_text())['primary_error']['message'], 'primary')

    def test_helper_database_failure_still_saves_report(self):
        def unavailable(_):
            raise ConnectionError('fixture unavailable')
        cleanup.restore_helper(unavailable, unavailable, {'schedule':'15 2 * * *','command':'select 1','database':'postgres','username':'postgres','active':False}, self.report, self.save)
        saved = json.loads(self.out.read_text())
        self.assertFalse(saved['helper_metadata_restored'])
        self.assertEqual(saved['cleanup_error']['type'], 'ConnectionError')
        self.assertEqual(saved['primary_error']['message'], 'primary')

    def test_helper_restores_exact_metadata_with_quoted_command(self):
        before = {'schedule':'7 3 * * *','command':"select 'quoted'",'database':'postgres',
                  'username':'postgres','active':False}
        calls = []
        cleanup.restore_helper(calls.append, lambda _:before, before, self.report, self.save)
        self.assertTrue(self.report['helper_metadata_restored'])
        self.assertIn("command:='select ''quoted'''", calls[0])
        self.assertIn("schedule:='7 3 * * *'", calls[0])
        self.assertIn('active:=false', calls[0])

    def test_helper_metadata_mismatch_is_not_reported_as_restored(self):
        before = {'schedule':'7 3 * * *','command':'select 1','database':'postgres',
                  'username':'postgres','active':False}
        cleanup.restore_helper(lambda _:None, lambda _:{**before,'active':True}, before, self.report, self.save)
        self.assertFalse(self.report['helper_metadata_restored'])


class ProofBindingTests(unittest.TestCase):
    def test_candidate_job_mutation_is_the_real_scheduler_tested_body(self):
        directory = Path(__file__).resolve().parents[1]/'docs/reviews/k8-job3-2026-11-13'
        # The staged candidate adds source guards and a read-only acceptance test.
        # Its actual cron mutation must remain the exact body run by the long proof.
        for historical, staged in [('forward.sql','install.sql'), ('rollback.sql','rollback.sql')]:
            def mutation(text):
                return text.split('  select * into strict r', 1)[1].split('end $k8_job3$;', 1)[0]
            self.assertEqual(mutation((directory/historical).read_text()),
                             mutation((directory/'candidate'/staged).read_text()))


if __name__ == '__main__':
    unittest.main()
