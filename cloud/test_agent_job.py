import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch, Mock
import types

from cloud.agent_job import receipt, write_outputs, main
from cloud.publish_validate import PublicationRejected

TASK = '11111111-1111-4111-8111-111111111111'
WORKER = '22222222-2222-4222-8222-222222222222'


class AgentJobTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.manifest = dict(schema=1, task_id=TASK, run_id=123, run_attempt=1,
            bas_sha='b'*40, commit_sha='c'*40, paket_sha256='d'*64,
            typ='projekt', projekt_slug='demo')
        self.trusted = {k:v for k,v in self.manifest.items() if k != 'schema'}
        self.trusted.update(build_id='33333333-3333-4333-8333-333333333333',
            worker_id=WORKER, steg='parkerad', mal_ref='zeus/p-demo-123',
            utgar_at='2026-10-20T10:00:00+00:00')
        self.calls = []

    def rpc(self, name, args):
        self.calls.append((name, args))
        return self.trusted

    def package(self):
        (self.root / 'bygge.json').write_text(json.dumps(self.manifest))
        (self.root / 'bygge.bundle').write_bytes(b'synthetic-locator-only')

    def receipt(self, **kw):
        return receipt(**(dict(artifact=self.root, worker_rows=[{'id':WORKER}],
            run_id=123, run_attempt=1, rpc=self.rpc) | kw))

    def test_worker_from_database_and_current_snapshot(self):
        self.package()
        self.assertEqual(self.receipt(), {'build_ready':'true', 'worker_id':WORKER})
        self.assertEqual(self.calls, [('zeus_moln_publicering_snapshot', dict(
            p_task=TASK, p_worker=WORKER, p_run_id=123, p_run_attempt=1))])

    def test_no_artifact_skips_without_snapshot(self):
        self.assertEqual(self.receipt(worker_rows=[]), {'build_ready':'false'})
        self.assertEqual(self.calls, [])

    def test_incomplete_artifact_is_not_ready(self):
        self.package()
        (self.root / 'bygge.bundle').unlink()
        with self.assertRaises(PublicationRejected):
            self.receipt()

    def test_old_attempt_cannot_supply_build(self):
        self.package()
        with self.assertRaises(PublicationRejected):
            self.receipt(run_attempt=2)

    def test_changed_manifest_cannot_override_snapshot(self):
        self.manifest['commit_sha'] = 'f'*40
        self.package()
        with self.assertRaises(PublicationRejected):
            self.receipt()

    def test_manifest_worker_and_run_never_override_control_plane_identity(self):
        self.manifest.update(worker_id='44444444-4444-4444-8444-444444444444',
                             run_id=999, run_attempt=2)
        self.package()
        with self.assertRaises(PublicationRejected):
            self.receipt()
        self.assertEqual(self.calls, [('zeus_moln_publicering_snapshot', dict(
            p_task=TASK, p_worker=WORKER, p_run_id=123, p_run_attempt=1))])

    def test_missing_ambiguous_or_forged_worker_rejected(self):
        self.package()
        for rows in ([], [{'id':WORKER}]*2, [{'id':'worker\nbuild_ready=true'}]):
            with self.subTest(rows=rows), self.assertRaises(PublicationRejected):
                self.receipt(worker_rows=rows)

    def test_command_file_only_contains_validated_fields(self):
        output = self.root / 'output'
        write_outputs(output, {'build_ready':'true', 'worker_id':WORKER})
        self.assertEqual(output.read_text(), 'build_ready=true\nworker_id='+WORKER+'\n')
        for values in ({'build_ready':'true','worker_id':'x\nsecret=value'},
                       {'build_ready':'false','worker_id':WORKER},
                       {'build_ready':'true'}, {'build_ready':'false','extra':'x'}):
            with self.assertRaises(PublicationRejected):
                write_outputs(output, values)


    def invoke_main(self, *, attempt='1', create_artifact=False):
        if create_artifact:
            self.package()
        output = self.root / 'output'
        env = dict(GITHUB_REPOSITORY='Carneteg/Project-Zeus',
            GITHUB_REF='refs/heads/main', GITHUB_RUN_ID='123',
            GITHUB_RUN_ATTEMPT=attempt, GITHUB_OUTPUT=str(output))
        runtime = types.SimpleNamespace(EXECUTION_APPROVED=True,
            SPLIT_BUILD_READY=True, build_output_dir=Mock(return_value=self.root),
            main=Mock(return_value=0), control_client=Mock(), WORKER_NAME='zeus-cloud')
        rows = (runtime.control_client.return_value.table.return_value.select
                .return_value.eq.return_value.execute.return_value)
        rows.data = [{'id':WORKER}]
        live_pipeline = types.ModuleType('cloud.live_pipeline')
        live_pipeline.workflow_identity = Mock(return_value=(123, int(attempt)))
        with patch.dict('sys.modules', {'cloud_runtime':runtime,
                                        'cloud.live_pipeline':live_pipeline}), \
             patch.dict('os.environ', env, clear=True), patch('builtins.print'), \
             patch('cloud.rpc_http.CloudRPC', return_value=self.rpc):
            result = main()
        return result, runtime, output

    def test_rerun_attempt_two_stops_before_model_or_database(self):
        result, runtime, output = self.invoke_main(attempt='2')
        self.assertEqual(result, 1)
        runtime.build_output_dir.assert_not_called()
        runtime.main.assert_not_called()
        runtime.control_client.assert_not_called()
        self.assertFalse(output.exists())

    def test_attempt_one_without_parked_build_fails_the_targeted_job(self):
        result, runtime, output = self.invoke_main(attempt='1')
        self.assertEqual(result, 1)
        runtime.main.assert_called_once_with()
        runtime.control_client.assert_called_once_with()
        self.assertEqual(output.read_text(), 'build_ready=false\n')

    def test_attempt_one_with_parked_build_succeeds(self):
        result, runtime, output = self.invoke_main(attempt='1', create_artifact=True)
        self.assertEqual(result, 0)
        runtime.main.assert_called_once_with()
        self.assertEqual(output.read_text(),
                         'build_ready=true\nworker_id=' + WORKER + '\n')

    def test_activation_gate_before_worker_import_or_database(self):
        env = dict(GITHUB_REPOSITORY='Carneteg/Project-Zeus',
            GITHUB_REF='refs/heads/main', GITHUB_RUN_ID='123', GITHUB_RUN_ATTEMPT='1',
            GITHUB_OUTPUT=str(self.root / 'output'))
        for execution, split in ((True, False), (False, True), (False, False)):
            runtime = types.SimpleNamespace(EXECUTION_APPROVED=execution,
                SPLIT_BUILD_READY=split, build_output_dir=Mock(return_value=self.root),
                main=Mock(return_value=0), control_client=Mock(), WORKER_NAME='zeus-cloud')
            worker = types.SimpleNamespace(get_client=Mock())
            worker.get_client.return_value.table.return_value.select.return_value.eq.return_value.execute.return_value.data = [{'id':WORKER}]
            with self.subTest(execution=execution, split=split), \
                 patch.dict('sys.modules', {'cloud_runtime':runtime, 'worker_v1_2':worker}), \
                 patch.dict('os.environ', env, clear=True), patch('builtins.print'), \
                 patch('cloud.rpc_http.CloudRPC') as transport:
                self.assertEqual(main(), 1)
                runtime.build_output_dir.assert_not_called()
                runtime.main.assert_not_called()
                worker.get_client.assert_not_called()
                runtime.control_client.assert_not_called()
                transport.assert_not_called()
                self.assertFalse((self.root / 'output').exists())


if __name__ == '__main__':
    unittest.main()

