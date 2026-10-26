import json
import os
import re
from pathlib import Path
import tempfile
import types
import unittest
from unittest.mock import Mock, patch

from cloud import reconcile_job, test_job
from cloud.base_transfer import BaseTransferError

WORKER = '22222222-2222-4222-8222-222222222222'


class WorkflowIsolation(unittest.TestCase):
    def test_live_workflow_is_manual_and_has_a_secret_free_test_job(self):
        path = Path(__file__).resolve().parents[1] / '.github/workflows/zeus-build-live.yml'
        text = path.read_text()
        header = text.split('jobs:', 1)[0]
        self.assertIn('workflow_dispatch:', header)
        for name in ('task_id:', 'v5_marker:', 'v5_dispatch_nonce:', 'v5_sha:'):
            self.assertIn(name, header)
        self.assertNotIn('schedule:', header)
        self.assertNotIn('pull_request_target', text)
        self.assertIn('group: zeus-cloud-executor', header)
        blocks = dict(re.findall(r'^  (\w+):\n(.*?)(?=^  \w+:\n|\Z)',
                                 text.split('jobs:', 1)[1], re.M | re.S))
        isolated = blocks['isolated_test']
        self.assertNotIn('secrets.', isolated)
        self.assertNotIn('github.token', isolated)
        self.assertNotIn('\n    environment:', '\n' + isolated,
                         msg='test job must not use protected environment')
        self.assertIn('python -m cloud.test_job', isolated)
        self.assertIn("if: needs.agent.outputs.build_ready == 'true'", isolated)
        self.assertIn('run: python -m cloud.agent_job', blocks['agent'])
        self.assertEqual(blocks['prepare'].splitlines()[0].strip(), 'needs: gate')
        self.assertIn('python -m cloud.v5_dispatch bind', blocks['prepare'])
        self.assertIn('SUPABASE_SERVICE_ROLE_KEY:', blocks['prepare'])
        self.assertLess(blocks['prepare'].index('python -m cloud.v5_dispatch bind'),
                        blocks['prepare'].index('actions/setup-python@'))
        self.assertLess(blocks['prepare'].index('python -m cloud.v5_dispatch bind'),
                        blocks['prepare'].index('ZEUS_PRODUKTER_TOKEN'))
        for value in ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_WORKFLOW_REF',
                      'GITHUB_REF', 'GITHUB_SHA'):
            self.assertIn(value, Path(__file__).with_name('v5_dispatch.py').read_text())
        self.assertIn('needs.prepare.outputs.products_sha', isolated)
        self.assertIn('live-build-${{ github.run_id }}-${{ github.run_attempt }}', blocks['publish'])
        self.assertIn('r.EXECUTION_APPROVED and r.SPLIT_BUILD_READY', blocks['gate'])
        rerun_gate = 'if [ "$GITHUB_RUN_ATTEMPT" != "1" ]; then'
        self.assertEqual(text.count(rerun_gate), len(blocks))
        for job, block in blocks.items():
            with self.subTest(job=job):
                steps = block.split('    steps:\n', 1)[1]
                self.assertTrue(steps.startswith(
                    '      - name: Reject reruns before checkout, credentials or database access\n'))
                self.assertLess(block.index(rerun_gate),
                                block.index('uses: actions/checkout@'))
                for boundary in ('actions/setup-python@', 'pip install', 'secrets.',
                                 'python -m cloud.v5_dispatch bind',
                                 'python -m cloud.agent_job',
                                 'python -m cloud.live_pipeline',
                                 'python -m cloud.reconcile_job'):
                    if boundary in block:
                        self.assertLess(block.index(rerun_gate), block.index(boundary))
        self.assertLess(text.index(rerun_gate), text.index('environment: zeus-cloud'))
        self.assertLess(text.index(rerun_gate), text.index('secrets.'))
        self.assertLess(text.index(rerun_gate), text.index('pip install'))
        self.assertLess(text.index(rerun_gate), text.index('environment: zeus-cloud'))
        self.assertLess(text.index(rerun_gate), text.index('python -m cloud.v5_dispatch bind'))
        self.assertNotIn('secrets.', blocks['gate'])
        self.assertIn("if: github.ref == 'refs/heads/main'", blocks['gate'])
        self.assertIn("if: always() && needs.gate.result == 'success' && needs.prepare.result == 'success'",
                      blocks['reconcile'])
        self.assertIn('python -m cloud.reconcile_job recover || { code=$?; if [ "$code" -ne 75 ]; then exit "$code"; fi; }',
                      blocks['reconcile'])
        self.assertEqual(text.count('uses: actions/checkout@'), text.count('persist-credentials: false'))
        self.assertNotIn('VERCEL_TOKEN', text)
        self.assertIn("raise PublicationRejected('Targeted build produced no parked build')",
                      Path(__file__).with_name('agent_job.py').read_text())
        actions = re.findall(r'uses: ([^\s]+)', text)
        self.assertTrue(actions)
        self.assertTrue(all(re.fullmatch(r'actions/[a-z-]+@[0-9a-f]{40}', a) for a in actions))


class TestBaseSelection(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def call(self, manifest):
        (self.root / 'bygge.json').write_text(json.dumps(manifest))
        self.execute = Mock(return_value=0)
        return test_job.run(bases=self.root, artifact=self.root,
            output=self.root / 'out', store=self.root / 'base.git',
            zeus_sha='a'*40, products_sha='b'*40, execute=self.execute)

    def test_both_repository_types_use_the_preparation_pin(self):
        for typ, name, sha in (('zeus', 'zeus', 'a'*40), ('projekt', 'products', 'b'*40)):
            with self.subTest(typ=typ), patch('cloud.test_job.restore') as restore:
                self.assertEqual(self.call(dict(typ=typ, bas_sha=sha)), 0)
                restore.assert_called_once_with(self.root / (name+'.bundle'),
                                               self.root / 'base.git', sha)
                self.execute.assert_called_once()

    def test_old_or_forged_base_stops_before_restore_and_execution(self):
        for manifest in (dict(typ='projekt', bas_sha='a'*40),
                         dict(typ='other', bas_sha='b'*40), {}):
            with self.subTest(manifest=manifest), patch('cloud.test_job.restore') as restore:
                with self.assertRaises(BaseTransferError):
                    self.call(manifest)
                restore.assert_not_called()
                self.execute.assert_not_called()

    def test_invalid_bundle_never_reaches_test_engine(self):
        with patch('cloud.test_job.restore', side_effect=BaseTransferError('bad')):
            with self.assertRaises(BaseTransferError):
                self.call(dict(typ='projekt', bas_sha='b'*40))
            self.execute.assert_not_called()


class RecoveryIdentity(unittest.TestCase):
    def setUp(self):
        self.env = dict(GITHUB_REPOSITORY='Carneteg/Project-Zeus',
            GITHUB_REF='refs/heads/main', GITHUB_RUN_ID='456', GITHUB_RUN_ATTEMPT='1',
            ZEUS_WORKER_ID='forged-environment-worker')
        self.runtime = types.SimpleNamespace(EXECUTION_APPROVED=True,
            SPLIT_BUILD_READY=True, WORKER_NAME='zeus-cloud', control_client=Mock())
        self.worker = types.SimpleNamespace(get_client=Mock())
        self.rows = self.runtime.control_client.return_value.table.return_value.select.return_value.eq.return_value.execute.return_value
        self.rows.data = [dict(id=WORKER, name='zeus-cloud', enabled=True)]

    def invoke(self, operation):
        with patch.dict('sys.modules', {'cloud_runtime':self.runtime, 'worker_v1_2':self.worker}), \
             patch.dict('os.environ', self.env, clear=True), patch('builtins.print'), \
             patch('cloud.live_pipeline.main') as run:
            def execute(argv):
                self.assertEqual(os.environ['ZEUS_WORKER_ID'], WORKER)
                self.assertEqual(argv, [operation])
                return 75
            run.side_effect = execute
            result = reconcile_job.main([operation])
            self.assertEqual(os.environ['ZEUS_WORKER_ID'], 'forged-environment-worker')
            return result, run

    def test_database_identity_overrides_environment_for_recover_and_verify(self):
        for operation in ('recover', 'verify'):
            self.assertEqual(self.invoke(operation)[0], 75)

    def test_disabled_flags_stop_before_database(self):
        for execution, split in ((True, False), (False, True), (False, False)):
            self.runtime.EXECUTION_APPROVED, self.runtime.SPLIT_BUILD_READY = execution, split
            self.runtime.control_client.reset_mock()
            result, run = self.invoke('recover')
            self.assertEqual(result, 1)
            self.runtime.control_client.assert_not_called()
            run.assert_not_called()

    def test_missing_disabled_ambiguous_or_invalid_worker_blocks_execution(self):
        for rows in ([], self.rows.data*2, [dict(id=WORKER,name='zeus-cloud',enabled=False)],
                     [dict(id='bad',name='zeus-cloud',enabled=True)]):
            self.rows.data = rows
            result, run = self.invoke('verify')
            self.assertEqual(result, 1)
            run.assert_not_called()

    def test_other_workflow_branch_stops_before_database(self):
        self.env['GITHUB_REF'] = 'refs/heads/unreviewed'
        result, run = self.invoke('verify')
        self.assertEqual(result, 1)
        self.runtime.control_client.assert_not_called()
        run.assert_not_called()


if __name__ == '__main__':
    unittest.main()


