import json
import unittest
from unittest.mock import patch, Mock
import types

from cloud.vercel_keys import VercelKeys
from cloud.rpc_http import CloudRPC, HOST
from cloud.publish_flow import PublicationPending, DatabaseDenied
from cloud.publish_validate import PublicationRejected
from cloud import test_publication_pipeline as publications
from cloud import test_recover_preview as recoveries
from cloud.recover_preview import recover_one
from cloud.pipeline import preview_stage

WORKER = publications.WORKER
TASK = '11111111-1111-4111-8111-111111111111'
BUILD = publications.BUILD
SECRET = 'synthetic-vercel-test-only'


class CredentialTests(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.response = SECRET
        self.identity = dict(build_id=BUILD, task_id=TASK, run_id=123, run_attempt=1)
        self.keys = VercelKeys(rpc=CloudRPC(api_key='synthetic-db-only', request=self.request),
            worker_id=WORKER, owner_run_id=901, owner_attempt=2)

    def request(self, host, path, headers, maximum, *, method, body):
        self.assertEqual(host, HOST)
        self.assertEqual(method, 'POST')
        self.assertNotIn(SECRET, repr(headers))
        self.calls.append((path, json.loads(body)))
        if isinstance(self.response, Exception):
            raise self.response
        return 200, json.dumps(self.response).encode()

    def test_exact_deployment_signature_and_no_cached_key(self):
        for _ in range(2):
            self.assertEqual(self.keys.deployment(identity=self.identity, fence=7), SECRET)
        expected = ('/rest/v1/rpc/zeus_moln_vercel_nyckel_publicera', dict(
            p_bygge=BUILD, p_task=TASK, p_worker=WORKER, p_run_id=123, p_run_attempt=1,
            p_owner_run_id=901, p_owner_attempt=2, p_fence=7))
        self.assertEqual(self.calls, [expected, expected])
        self.assertNotIn(SECRET, repr(vars(self.keys)))

    def test_exact_preview_signature(self):
        self.assertEqual(self.keys.preview(preview={'preview_id':publications.PREVIEW,
            'task_id':TASK}), SECRET)
        self.assertEqual(self.calls, [('/rest/v1/rpc/zeus_moln_vercel_nyckel_verifiera', dict(
            p_preview=publications.PREVIEW, p_task=TASK, p_worker=WORKER, p_run_id=901))])

    def test_bad_identity_never_reaches_transport(self):
        for identity, fence in ((self.identity, True), (self.identity, 0),
                ({**self.identity,'task_id':'bad'},7),
                ({**self.identity,'run_attempt':101},7),
                ({**self.identity,'provider':'github'},7)):
            with self.assertRaises(PublicationRejected):
                self.keys.deployment(identity=identity, fence=fence)
        self.assertFalse(self.calls)

    def test_unavailable_or_header_unsafe_key_is_sanitized(self):
        for value in (None, {}, '', SECRET+'\n', SECRET+' '*8192, RuntimeError(SECRET)):
            self.response = value
            with self.assertRaises(PublicationPending) as error:
                self.keys.deployment(identity=self.identity, fence=7)
            self.assertNotIn(SECRET, str(error.exception))

    def test_database_denial_is_sanitized(self):
        def deny(*args):
            raise DatabaseDenied(SECRET)
        self.keys.rpc = deny
        with self.assertRaises(PublicationRejected) as error:
            self.keys.deployment(identity=self.identity, fence=7)
        self.assertNotIn(SECRET, str(error.exception))

    def test_no_arbitrary_provider_or_vault_method(self):
        rpc = CloudRPC(api_key='synthetic-db-only', request=self.request)
        with self.assertRaises(PublicationRejected):
            rpc('zeus_edge_read_secret', {'p_workspace':'zeus', 'p_kind':'vercel'})
        with self.assertRaises(PublicationRejected):
            rpc('zeus_moln_vercel_nyckel_verifiera', dict(
                p_preview=publications.PREVIEW, p_task=TASK, p_worker=WORKER,
                p_run_id=901, p_kind='github'))
        self.assertFalse(self.calls)

    def test_live_cli_supplies_lazy_ports_without_vercel_environment_secret(self):
        from cloud import live_pipeline
        env = dict(GITHUB_REPOSITORY='Carneteg/Project-Zeus', GITHUB_REF='refs/heads/main',
            GITHUB_RUN_ID='901', GITHUB_RUN_ATTEMPT='1', ZEUS_WORKER_ID=WORKER,
            SUPABASE_SERVICE_ROLE_KEY='synthetic-db-only')
        runtime = types.SimpleNamespace(EXECUTION_APPROVED=True, SPLIT_BUILD_READY=True)
        for operation, target, port in (('publish','publish_live','deployment'),
                ('recover','recover_one','deployment'), ('verify','verify_live','preview')):
            with self.subTest(operation=operation), patch.dict('os.environ', env, clear=True), \
                 patch.dict('sys.modules', {'cloud_runtime':runtime}), \
                 patch('cloud.live_pipeline.CloudRPC') as rpc, \
                 patch('cloud.live_pipeline.VercelKeys') as keys, \
                 patch('cloud.live_pipeline.'+target, return_value={}) as execute, \
                 patch('builtins.print'):
                argv = [operation]
                if operation == 'publish':
                    argv += ['--artifact','a','--results','b','--zeus-repo','z']
                self.assertEqual(live_pipeline.main(argv), 0)
                self.assertIs(execute.call_args.kwargs['vercel_token'], getattr(keys.return_value,port))
                keys.assert_called_once_with(rpc=rpc.return_value, worker_id=WORKER,
                                             owner_run_id=901, owner_attempt=1)
                getattr(keys.return_value,port).assert_not_called()

    def test_live_cli_attempt_two_stops_before_ports_database_or_vercel(self):
        from cloud import live_pipeline
        env = dict(GITHUB_REPOSITORY='Carneteg/Project-Zeus', GITHUB_REF='refs/heads/main',
            GITHUB_RUN_ID='901', GITHUB_RUN_ATTEMPT='2', ZEUS_WORKER_ID=WORKER,
            SUPABASE_SERVICE_ROLE_KEY='synthetic-db-only')
        runtime = types.SimpleNamespace(EXECUTION_APPROVED=True, SPLIT_BUILD_READY=True)
        for operation, target in (('publish','publish_live'),
                ('recover','recover_one'), ('verify','verify_live')):
            with self.subTest(operation=operation), patch.dict('os.environ', env, clear=True), \
                 patch.dict('sys.modules', {'cloud_runtime':runtime}), \
                 patch('cloud.live_pipeline.CloudRPC') as rpc, \
                 patch('cloud.live_pipeline.VercelKeys') as keys, \
                 patch('cloud.live_pipeline.'+target) as execute, \
                 patch('builtins.print'):
                argv = [operation]
                if operation == 'publish':
                    argv += ['--artifact','a','--results','b','--zeus-repo','z']
                self.assertEqual(live_pipeline.main(argv), 1)
                rpc.assert_not_called()
                keys.assert_not_called()
                execute.assert_not_called()


class LazyCompositionTests(unittest.TestCase):
    def fixture(self):
        f = publications.PipelineTests()
        f.setUp()
        self.addCleanup(f.doCleanups)
        return f

    def test_publication_reads_key_only_under_confirmed_checkpoint(self):
        f = self.fixture()
        calls = []
        def key(*, identity, fence):
            self.assertTrue(f.published)
            self.assertEqual(identity, f.identity)
            self.assertEqual(fence, 7)
            self.assertIn('zeus_moln_deployment_hamta', f.events)
            calls.append((dict(identity),fence))
            return publications.VERCEL_TOKEN
        self.assertEqual(f.run_pipeline(vercel_token=key)['stage'], 'preview_registered')
        self.assertEqual(len(calls), 3)  # initial lookup, pinned lookup, observer

    def test_busy_checkpoint_does_not_read_key(self):
        f = self.fixture()
        f.lock_busy = True
        calls = []
        def key(**kwargs):
            calls.append(kwargs)
            return publications.VERCEL_TOKEN
        with self.assertRaises(PublicationPending):
            f.run_pipeline(vercel_token=key)
        self.assertFalse(calls)

    def test_key_failure_never_queries_vercel_or_registers(self):
        f = self.fixture()
        def key(**kwargs):
            raise PublicationPending(SECRET)
        with self.assertRaises(PublicationPending) as error:
            f.run_pipeline(vercel_token=key)
        self.assertNotIn(SECRET, str(error.exception))
        self.assertNotIn('deployment-metadata', f.events)
        self.assertFalse(f.registered)

    def test_recovery_uses_original_identity_and_fresh_fence(self):
        f = recoveries.RecoveryTests()
        f.setUp()
        calls = []
        def key(*, identity, fence):
            self.assertEqual(identity, f.db.identity)
            self.assertEqual(fence, f.db.record['fence'])
            self.assertIn('zeus_moln_deployment_hamta', f.calls)
            calls.append(fence)
            return 'synthetic-test-only'
        result = recover_one(worker_id=WORKER, owner_run_id=901, owner_attempt=2,
            rpc=f.rpc, vercel_token=key, get=f.get)
        self.assertEqual(result['stage'], 'registered')
        self.assertEqual(len(calls), 3)

    def test_bad_preview_binding_does_not_read_key(self):
        calls = []
        row = dict(preview_id=publications.PREVIEW,task_id=TASK,
            commit_sha='c'*40,url=publications.URL,forsok=1)
        def key(**kw):
            calls.append(kw)
            return SECRET
        with self.assertRaises(PublicationPending):
            preview_stage(worker_id=WORKER, run_id=901,
                rpc=lambda *_:[row], load_binding=lambda *_:{}, vercel_token=key)
        self.assertFalse(calls)


if __name__ == '__main__':
    unittest.main()
