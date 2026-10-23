"""137 wire contracts and fresh authoritative identity; no live credentials."""
import copy
import json
import os
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from cloud.trusted_ports import TrustedPorts
from cloud.live_pipeline import publish_live, main, _required
from cloud.workflow_identity import workflow_identity
from cloud.rpc_http import CloudRPC, HOST
from cloud.publish_validate import PublicationRejected
from cloud.test_deployment_lookup import TASK, WORKER, PREVIEW, COMMIT, URL
from cloud import test_pipeline as fixtures

BUILD = '44444444-4444-4444-8444-444444444444'


class PortTests(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.data = {'build_id': BUILD, 'task_id': TASK, 'run_id': 123, 'run_attempt': 1,
            'worker_id': WORKER, 'steg': 'parkerad', 'paket_sha256': 'a'*64,
            'bas_sha': 'b'*40, 'commit_sha': COMMIT, 'typ': 'projekt', 'projekt_slug': 'demo',
            'mal_ref': 'zeus/p-demo-123', 'utgar_at': '2026-10-20T08:00:00+00:00'}
        self.ports = TrustedPorts(CloudRPC(api_key='synthetic-not-a-key', request=self.request))

    def request(self, host, path, headers, maximum, *, method, body):
        self.assertEqual((host, method), (HOST, 'POST'))
        self.calls.append((path, json.loads(body)))
        return 200, json.dumps(self.data).encode()

    def test_snapshot_wire_names_and_exact_identity(self):
        self.assertEqual(self.ports.snapshot(TASK, WORKER, 123, 1), self.data)
        self.assertEqual(self.calls, [('/rest/v1/rpc/zeus_moln_publicering_snapshot',
            {'p_task': TASK, 'p_worker': WORKER, 'p_run_id': 123, 'p_run_attempt': 1})])

    def test_snapshot_rejects_changed_actor_build_target_or_fields(self):
        original = copy.deepcopy(self.data)
        for field, value in [('worker_id', TASK), ('build_id', 'bad'), ('mal_ref', 'main'),
                             ('run_id', True), ('run_attempt', 2), ('extra', 'x'),
                             ('utgar_at', 'yesterday'), ('projekt_slug', 42)]:
            self.data = {**original, field: value}
            with self.subTest(field=field), self.assertRaises(PublicationRejected):
                self.ports.snapshot(TASK, WORKER, 123, 1)

    def test_zeus_policy_must_be_unique_nonempty_without_python_collation(self):
        del self.data['projekt_slug']
        self.data.update(typ='zeus', mal_ref='zeus/b-'+TASK[:8]+'-123')
        for paths in ([], ['a.md','a.md'], [None]):
            self.data['allowed_paths'] = paths
            with self.assertRaises(PublicationRejected):
                self.ports.snapshot(TASK, WORKER, 123, 1)
        self.data['allowed_paths'] = ['z.md', 'a.md']
        self.assertEqual(self.ports.snapshot(TASK, WORKER, 123, 1)['allowed_paths'], ['z.md', 'a.md'])

    def test_binding_wire_requires_preview_id_and_unwraps_only_valid_record(self):
        self.data = {'preview_id': PREVIEW, 'task_id': TASK, 'build_id': BUILD,
            'run_id': 123, 'run_attempt': 1, 'commit_sha': COMMIT, 'url': URL,
            'forsok': 1, 'lease_until': '2026-10-20T08:00:00Z', 'pin': {}}
        self.assertEqual(self.ports.binding(PREVIEW, TASK, WORKER, 901), self.data)
        self.assertEqual(self.calls[0], ('/rest/v1/rpc/zeus_moln_preview_bindning',
            {'p_preview': PREVIEW, 'p_task': TASK, 'p_worker': WORKER, 'p_run_id': 901}))
        self.data['preview_id'] = TASK
        with self.assertRaises(PublicationRejected):
            self.ports.binding(PREVIEW, TASK, WORKER, 901)

    def test_invalid_identity_stops_before_transport(self):
        for run, attempt in [(True,1), (0,1), (1,True), (1,101)]:
            with self.assertRaises(PublicationRejected):
                self.ports.snapshot(TASK, WORKER, run, attempt)
        self.assertFalse(self.calls)

    def test_workflow_identity_comes_only_from_main_runtime(self):
        env = {'GITHUB_ACTIONS':'true', 'GITHUB_SERVER_URL':'https://github.com',
               'GITHUB_EVENT_NAME':'workflow_dispatch',
               'GITHUB_REPOSITORY':'Carneteg/Project-Zeus', 'GITHUB_REF':'refs/heads/main',
               'GITHUB_WORKFLOW_REF':'Carneteg/Project-Zeus/.github/workflows/zeus-build-live.yml@refs/heads/main',
               'GITHUB_SHA':'a' * 40, 'GITHUB_RUN_ID':'123', 'GITHUB_RUN_ATTEMPT':'1'}
        self.assertEqual(workflow_identity(env), (123,1))
        env['GITHUB_REF'] = 'refs/pull/80/merge'
        with self.assertRaises(PublicationRejected):
            workflow_identity(env)


class LiveBridgeTests(unittest.TestCase):
    def test_all_live_cli_operations_stop_before_credentials_when_either_flag_is_off(self):
        env = {'GITHUB_ACTIONS':'true', 'GITHUB_SERVER_URL':'https://github.com',
               'GITHUB_EVENT_NAME':'workflow_dispatch',
               'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus',
               'GITHUB_REF': 'refs/heads/main',
               'GITHUB_WORKFLOW_REF':'Carneteg/Project-Zeus/.github/workflows/zeus-build-live.yml@refs/heads/main',
               'GITHUB_SHA':'a' * 40, 'GITHUB_RUN_ID': '123',
               'GITHUB_RUN_ATTEMPT': '1', 'ZEUS_WORKER_ID': WORKER,
               'SUPABASE_SERVICE_ROLE_KEY': 'synthetic-dummy-key',
               'VERCEL_TOKEN': 'synthetic-dummy-token'}
        for execution, split in ((False, True), (True, False), (False, False)):
            runtime = SimpleNamespace(EXECUTION_APPROVED=execution, SPLIT_BUILD_READY=split)
            with self.subTest(execution=execution, split=split), \
                    patch.dict(os.environ, env, clear=True), \
                    patch.dict(sys.modules, {'cloud_runtime': runtime}), \
                    patch('cloud.live_pipeline._required', wraps=_required) as required, \
                    patch('cloud.live_pipeline.CloudRPC') as rpc, \
                    patch('cloud.live_pipeline.VercelKeys') as keys, \
                    patch('cloud.live_pipeline.publish_live', return_value={}) as publish, \
                    patch('cloud.live_pipeline.recover_one', return_value={}) as recover, \
                    patch('cloud.live_pipeline.verify_live', return_value={}) as verify, \
                    patch('builtins.print') as output:
                for operation in ('publish', 'recover', 'verify'):
                    argv = [operation]
                    if operation == 'publish':
                        argv += ['--artifact', 'a', '--results', 'b', '--zeus-repo', 'z']
                    with self.subTest(operation=operation):
                        self.assertEqual(main(argv), 1)
                for target in (rpc, keys, publish, recover, verify):
                    target.assert_not_called()
                required.assert_not_called()
                self.assertEqual([json.loads(call.args[0])['stage'] for call in output.call_args_list],
                                 ['blocked'] * 3)

    def test_database_build_identity_selects_78_component_before_publication(self):
        f = fixtures.PipelineTests()
        f.setUp()
        self.addCleanup(f.doCleanups)
        trusted = {**f.flow.trusted, 'build_id':BUILD, 'worker_id':WORKER, 'steg':'parkerad',
                   'mal_ref':'zeus/p-demo-123', 'utgar_at':'2026-10-20T08:00:00Z'}
        calls = []
        def rpc(name, args):
            self.assertEqual(name, 'zeus_moln_publicering_snapshot')
            return trusted
        def publish(**args):
            calls.append(args)
            return {'stage':'preview_registered'}
        result = publish_live(repos={'projekt':str(f.flow.repo)}, artifact=str(f.artifact),
            results=str(f.results), source_run=123, source_attempt=1, worker_id=WORKER,
            owner_run=901, owner_attempt=2, rpc=rpc, git_tokens={'projekt':'synthetic-git'},
            vercel_token='synthetic-vercel', publish_operation=publish)
        self.assertEqual(result, {'stage':'preview_registered'})
        self.assertEqual(calls[0]['identity'], {'build_id':BUILD,'task_id':TASK,'run_id':123,'run_attempt':1})
        self.assertEqual(calls[0]['owner_run_id'],901)
        self.assertEqual(calls[0]['trusted']['mal_ref'],'zeus/p-demo-123')


if __name__ == '__main__':
    unittest.main()
