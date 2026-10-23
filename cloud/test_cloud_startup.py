"""Regression for live run 39434824468: no provider key at DB startup."""
import contextlib
import io
import os
from pathlib import Path
import tempfile
import types
import unittest
from unittest.mock import Mock, patch

import cloud_runtime as runtime
from cloud import agent_job, reconcile_job


class CloudStartupTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.env = dict(SUPABASE_URL='https://zxxxmxrhvhxpvgqebqhb.supabase.co',
            SUPABASE_SERVICE_ROLE_KEY='synthetic-server-credential',
            GITHUB_ACTIONS='true', GITHUB_SERVER_URL='https://github.com',
            GITHUB_EVENT_NAME='workflow_dispatch',
            GITHUB_REPOSITORY='Carneteg/Project-Zeus', GITHUB_REF='refs/heads/main',
            GITHUB_WORKFLOW_REF='Carneteg/Project-Zeus/.github/workflows/zeus-build-live.yml@refs/heads/main',
            GITHUB_SHA='a' * 40, GITHUB_RUN_ID='123', GITHUB_RUN_ATTEMPT='1',
            GITHUB_OUTPUT=str(self.root / 'output'), ZEUS_BYGGE_UT=str(self.root))
        self.db = Mock()
        self.db.table.return_value.select.return_value.eq.return_value.execute.return_value.data = [
            dict(id='22222222-2222-4222-8222-222222222222', name='zeus-cloud', enabled=True)]
        self.factory = Mock(return_value=self.db)
        self.worker = types.SimpleNamespace(get_client=Mock(side_effect=SystemExit('PC key check')))
        self.stack = contextlib.ExitStack()
        self.addCleanup(self.stack.close)
        self.stack.enter_context(patch.dict(os.environ, self.env, clear=True))
        self.stack.enter_context(patch.dict('sys.modules', {
            'supabase': types.SimpleNamespace(create_client=self.factory),
            'worker_v1_2': self.worker, 'cloud_runtime': runtime}))
        self.stack.enter_context(patch.object(runtime, 'ROOT', self.root))
        self.stack.enter_context(patch.object(runtime, 'EXECUTION_APPROVED', True))
        self.stack.enter_context(patch.object(runtime, 'SPLIT_BUILD_READY', True))
        self.stack.enter_context(contextlib.redirect_stdout(io.StringIO()))

    def test_database_client_needs_no_model_key_and_logs_no_credential(self):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertIs(runtime.control_client(), self.db)
        self.factory.assert_called_once_with(self.env['SUPABASE_URL'], self.env['SUPABASE_SERVICE_ROLE_KEY'])
        self.assertNotIn(self.env['SUPABASE_SERVICE_ROLE_KEY'], output.getvalue())
        self.worker.get_client.assert_not_called()

    def test_bad_config_blocks_before_client_creation(self):
        for changes in ({'SUPABASE_SERVICE_ROLE_KEY': ''}, {'SUPABASE_URL': 'https://invalid.example'},
                        {'GITHUB_REF': 'refs/heads/other'}, {'ANTHROPIC_API_KEY': 'forbidden'},
                        {'OPENAI_API_KEY': 'forbidden'}, {'GITHUB_TOKEN': 'forbidden'}):
            with self.subTest(changes=changes), patch.dict(os.environ, changes):
                with self.assertRaises(ValueError):
                    runtime.control_client()
        self.factory.assert_not_called()

    def test_local_dotenv_blocks_before_client_creation(self):
        (self.root / '.env').write_text('SYNTHETIC=only')
        with self.assertRaises(ValueError):
            runtime.control_client()
        self.factory.assert_not_called()

    def test_runtime_main_passes_database_client_without_pc_key_check(self):
        with patch.object(runtime.os, 'chdir'), patch.object(runtime, 'run_once', return_value=0) as run:
            self.assertEqual(runtime.main(), 0)
        run.assert_called_once_with(self.worker, self.db, self.root)
        self.worker.get_client.assert_not_called()

    def test_agent_receipt_uses_database_client_without_pc_key_check(self):
        with patch.object(runtime, 'main', return_value=0), patch.object(runtime, 'build_output_dir', return_value=self.root):
            self.assertEqual(agent_job.main(), 0)
        self.assertEqual((self.root / 'output').read_text(), 'build_ready=false\n')
        self.factory.assert_called_once()
        self.worker.get_client.assert_not_called()

    def test_both_reconciliation_operations_use_database_client(self):
        for operation in ('recover', 'verify'):
            with self.subTest(operation=operation), patch('cloud.live_pipeline.main', return_value=0) as live:
                self.assertEqual(reconcile_job.main([operation]), 0)
                live.assert_called_once_with([operation])
            self.assertNotIn('ZEUS_WORKER_ID', os.environ)
        self.assertEqual(self.factory.call_count, 2)
        self.worker.get_client.assert_not_called()
