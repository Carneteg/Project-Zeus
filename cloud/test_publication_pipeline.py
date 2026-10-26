"""Real bundles/Git CAS; real controllers and RPC clients; simulated DB/HTTP.

No external push, live database, real credential, generated test execution or
activation. Network Git is explicitly redirected to a temporary local remote.
"""
import copy
import json
from pathlib import Path
import subprocess
import unittest

from cloud.git_remote import REPOSITORIES, bounded_git
from cloud.publication_pipeline import publish_and_register
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import PublicationRejected
from cloud.rpc_http import CloudRPC, HOST
from cloud import test_publish_validate as fixtures

WORKER = '22222222-2222-4222-8222-222222222222'
BUILD = '44444444-4444-4444-8444-444444444444'
PREVIEW = '33333333-3333-4333-8333-333333333333'
URL = 'https://demo-123.vercel.app'
REF = 'zeus/p-demo-123'
GIT_TOKEN = 'synthetic-git-private'
DB_TOKEN = 'synthetic-db-private'
VERCEL_TOKEN = 'synthetic-vercel-private'


class PipelineTests(unittest.TestCase):
    git = fixtures.PublicationTests.git
    bundle = fixtures.PublicationTests.bundle

    def setUp(self):
        fixtures.PublicationTests.setUp(self)
        self.b, self.manifest, self.result, self.trusted = self.bundle()
        self.identity = {'build_id': BUILD, 'task_id': self.trusted['task_id'],
                         'run_id': 123, 'run_attempt': 1}
        self.remote = self.root / 'remote.git'
        subprocess.run(['git', 'init', '--bare', '-q', str(self.remote)], check=True)
        subprocess.run(['git', '--git-dir', str(self.remote), 'fetch', '-q', str(self.repo),
                        self.base + ':refs/heads/main'], check=True)
        slim = {k: self.trusted[k] for k in ('task_id', 'run_id', 'run_attempt',
                                            'commit_sha', 'typ', 'projekt_slug')}
        self.record = {'identity': self.identity.copy(), 'fence': 7, 'trusted': slim,
            'publication': {'steg': 'publicerad', 'commit': self.trusted['commit_sha'], 'ref': REF},
            'binding': {'task_id': self.identity['task_id'], 'commit': self.trusted['commit_sha'],
                        'ref': REF, 'team_id': 'team_demo', 'project_id': 'prj_demo',
                        'repo_id': 12345, 'root_directory': 'demo'}, 'pin': None}
        self.typ, self.ref = 'projekt', REF
        self.events = []
        self.published = False
        self.registered = False
        self.lose_push_ack = self.lose_receipt_ack = False
        self.lose_save_ack = self.lose_register_ack = False
        self.gate_denied = self.lock_busy = self.wrong_metadata = False
        self.rpc = CloudRPC(api_key=DB_TOKEN, request=self.request)

    def request(self, host, path, headers, maximum, *, method, body):
        self.assertEqual(host, HOST)
        self.assertEqual(headers['apikey'], DB_TOKEN)
        self.assertNotIn(GIT_TOKEN, repr(headers))
        self.assertNotIn(VERCEL_TOKEN, repr(headers))
        self.assertEqual(method, 'POST')
        name = path.rsplit('/', 1)[1]
        args = json.loads(body)
        self.events.append(name)
        if name.startswith('zeus_moln_bygge_'):
            self.assertEqual(args['p_task'], self.identity['task_id'])
            self.assertEqual((args['p_run_id'], args['p_run_attempt']), (123, 1))
            if name.endswith('_hamta'):
                value = ({'steg': 'publicerad'} if self.published else
                         {'ok': True, 'steg': 'publicerar', **{k: self.trusted[k]
                          for k in ('commit_sha', 'bas_sha', 'paket_sha256')}})
            elif name.endswith('_kontrollera'):
                if self.gate_denied:
                    return 403, b'{"message":"synthetic-private-denial"}'
                value = {'ok': True, 'steg': 'pushar', 'ny': True,
                         'commit_sha': self.trusted['commit_sha'], 'mal_ref': self.ref}
            elif name.endswith('_avsluta'):
                if args['p_utfall'] == 'publicerad':
                    self.published = True
                    if self.lose_receipt_ack:
                        raise TimeoutError(DB_TOKEN)
                value = {'steg': args['p_utfall'], 'ny': True}
            else:
                self.fail(name)
        elif name.startswith('zeus_moln_deployment_'):
            self.assertTrue(self.published)
            self.assertEqual((args['p_owner_run_id'], args['p_owner_attempt']), (901, 2))
            self.assertEqual((args['p_run_id'], args['p_run_attempt']), (123, 1))
            self.assertEqual(args['p_bygge'], BUILD)
            if name.endswith('_hamta'):
                if self.lock_busy:
                    return 409, b'{"code":"55P03","message":"synthetic-private-lock"}'
                value = copy.deepcopy(self.record)
            elif name.endswith('_spara'):
                self.assertEqual(args['p_fence'], 7)
                self.record['pin'] = copy.deepcopy(args['p_pin'])
                if self.lose_save_ack:
                    raise TimeoutError(DB_TOKEN)
                value = self.record['pin']
            else:
                self.fail(name)
        elif name == 'zeus_moln_preview_registrera':
            self.assertTrue(self.published)
            self.assertEqual(args['p_url'], URL)
            self.assertIsNotNone(self.record['pin'])
            previous = self.registered
            self.registered = True
            if self.lose_register_ack:
                raise TimeoutError(DB_TOKEN)
            value = {'id': PREVIEW, 'status': 'vantar', 'ny': not previous}
        else:
            self.fail('Unexpected database operation: ' + name)
        return 200, json.dumps(value).encode()

    def run_git(self, cmd, env):
        network = REPOSITORIES[self.typ] in cmd
        if network:
            self.assertEqual(env['ZEUS_GIT_AUTH_TOKEN'], GIT_TOKEN)
            self.assertTrue(Path(env['GIT_ASKPASS']).is_file())
            self.assertNotIn(DB_TOKEN, repr(env))
            self.assertNotIn(VERCEL_TOKEN, repr(env))
            actual = [str(self.remote) if a == REPOSITORIES[self.typ] else a for a in cmd]
            actual = ['protocol.file.allow=always' if a == 'protocol.file.allow=never'
                      else a for a in actual]
        else:
            self.assertNotIn('ZEUS_GIT_AUTH_TOKEN', env)
            actual = cmd
        self.assertNotIn(GIT_TOKEN, repr(cmd))
        if 'push' in cmd:
            self.assertEqual(self.events[-1], 'zeus_moln_bygge_kontrollera')
            self.events.append('git-push')
        answer = bounded_git(actual, env)
        if network and 'push' in cmd and self.lose_push_ack:
            raise TimeoutError(GIT_TOKEN)
        return answer

    def get(self, host, path, headers, maximum):
        self.assertTrue(self.published)
        if host == 'api.vercel.com':
            self.assertEqual(headers['Authorization'], 'Bearer ' + VERCEL_TOKEN)
            self.assertNotIn(DB_TOKEN, repr(headers))
            self.assertNotIn(GIT_TOKEN, repr(headers))
            if path.startswith('/v7/'):
                self.events.append('deployment-search')
                data = {'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                        'pagination': {'next': None}}
            else:
                self.events.append('deployment-metadata')
                self.assertTrue(path.startswith('/v13/deployments/dpl_demo?'))
                data = {'id': 'dpl_demo', 'projectId': 'prj_demo', 'url': URL[8:],
                        'readyState': 'READY', 'target': None,
                        'gitSource': {'type': 'github', 'repoId': 12345, 'ref': self.ref,
                                      'sha': 'a' * 40 if self.wrong_metadata else self.trusted['commit_sha']},
                        'projectSettings': {'rootDirectory': 'demo'},
                        'env': {'PRIVATE': 'must-not-escape'}}
            return 200, json.dumps(data).encode()
        self.assertEqual(host, URL[8:])
        self.assertEqual(headers, {'Accept': 'text/html'})
        self.events.append('product-http')
        return 200, b'<h1>preview</h1>'

    def run_pipeline(self, **overrides):
        args = dict(repo=self.repo, bundle=self.b, manifest=self.manifest, test_result=self.result,
                    trusted=self.trusted, identity=self.identity, worker_id=WORKER,
                    owner_run_id=901, owner_attempt=2, rpc=self.rpc, git_token=GIT_TOKEN,
                    vercel_token=VERCEL_TOKEN, git_run=self.run_git, get=self.get)
        return publish_and_register(**{**args, **overrides})

    def test_complete_composition_registers_correct_commit_without_completion(self):
        out = self.run_pipeline()
        self.assertEqual(out, {'stage': 'preview_registered', 'commit': self.trusted['commit_sha'],
                               'ref': REF, 'preview_id': PREVIEW, 'status': 'vantar', 'ny': True})
        self.assertEqual(self.events, ['zeus_moln_bygge_hamta', 'zeus_moln_bygge_kontrollera',
            'git-push', 'zeus_moln_bygge_avsluta', 'zeus_moln_deployment_hamta',
            'deployment-search', 'deployment-metadata', 'zeus_moln_deployment_spara',
            'zeus_moln_deployment_hamta', 'deployment-metadata', 'deployment-metadata',
            'product-http', 'zeus_moln_preview_registrera'])
        self.assertNotIn('completed', repr(out))
        for secret in (GIT_TOKEN, DB_TOKEN, VERCEL_TOKEN, 'must-not-escape'):
            self.assertNotIn(secret, repr(out))

    def test_zeus_uses_reviewed_probe_pair_and_never_carries_product_slug(self):
        script = 'scripts/zeus_cloud_probe_20261027_v5.py'
        test = 'tests/test_zeus_cloud_probe_20261027_v5.py'
        self.git('reset', '--hard', self.base)
        self.b, self.manifest, self.result, self.trusted = self.bundle({
            script: 'print("ok")\n', test: 'x = 1\n',
        })
        self.result.pop('katalog')
        self.result['kommando'] = 'python -m unittest discover -v -s tests'
        self.typ = 'zeus'
        self.ref = 'zeus/b-' + self.identity['task_id'][:8] + '-123'
        self.trusted['typ'] = self.manifest['typ'] = 'zeus'
        del self.trusted['projekt_slug']
        del self.manifest['projekt_slug']
        self.trusted['allowed_paths'] = [script, test]
        self.record['trusted'] = {
            k: self.trusted[k] for k in ('task_id', 'run_id', 'run_attempt', 'commit_sha', 'typ')
        }
        self.record['publication']['commit'] = self.trusted['commit_sha']
        self.record['binding']['commit'] = self.trusted['commit_sha']
        self.record['publication']['ref'] = self.ref
        self.record['binding']['ref'] = self.ref
        out = self.run_pipeline()
        self.assertEqual(out['ref'], self.ref)
        self.assertEqual(out['status'], 'vantar')
        self.assertNotIn('projekt_slug', repr(out))
        self.assertEqual(self.events.count('git-push'), 1)

    def test_replayed_attempt_never_pushes_or_queries_deployment(self):
        self.manifest['run_attempt'] = 2
        with self.assertRaises(PublicationRejected):
            self.run_pipeline()
        self.assertFalse(self.published)
        self.assertNotIn('git-push', self.events)
        self.assertNotIn('deployment-search', self.events)

    def test_test_result_for_different_commit_never_reaches_final_gate(self):
        self.result['commit'] = 'a' * 40
        with self.assertRaises(PublicationRejected):
            self.run_pipeline()
        self.assertNotIn('zeus_moln_bygge_kontrollera', self.events)

    def test_mismatched_build_identity_stops_before_any_external_call(self):
        for change in ({'run_id': 124}, {'run_attempt': True}, {'build_id': 'bad'}):
            with self.subTest(change=change), self.assertRaises(PublicationRejected):
                self.run_pipeline(identity={**self.identity, **change})
        self.assertFalse(self.events)

    def test_bad_current_owner_identity_stops_before_publication(self):
        with self.assertRaises(PublicationRejected):
            self.run_pipeline(owner_attempt=True)
        self.assertFalse(self.events)

    def test_revoked_final_gate_never_pushes_or_registers(self):
        self.gate_denied = True
        with self.assertRaises(PublicationRejected) as caught:
            self.run_pipeline()
        self.assertNotIn('synthetic-private', str(caught.exception))
        self.assertNotIn('git-push', self.events)
        self.assertFalse(self.registered)

    def test_lost_git_ack_reconciles_one_real_push(self):
        self.lose_push_ack = True
        self.assertEqual(self.run_pipeline()['status'], 'vantar')
        self.assertEqual(self.events.count('git-push'), 1)

    def test_lost_publication_receipt_restarts_without_second_push(self):
        self.lose_receipt_ack = True
        with self.assertRaises(PublicationPending):
            self.run_pipeline()
        self.assertNotIn('deployment-search', self.events)
        self.lose_receipt_ack = False
        self.assertEqual(self.run_pipeline()['status'], 'vantar')
        self.assertEqual(self.events.count('git-push'), 1)

    def test_lost_pin_ack_uses_authoritative_reread(self):
        self.lose_save_ack = True
        self.assertEqual(self.run_pipeline()['status'], 'vantar')
        self.assertEqual(self.events.count('zeus_moln_deployment_spara'), 1)

    def test_lost_registration_restarts_with_same_pin_without_repush(self):
        self.lose_register_ack = True
        with self.assertRaises(PublicationPending):
            self.run_pipeline()
        self.lose_register_ack = False
        self.assertFalse(self.run_pipeline()['ny'])
        self.assertEqual(self.events.count('git-push'), 1)
        self.assertEqual(self.events.count('deployment-search'), 1)
        self.assertEqual(self.events.count('zeus_moln_deployment_spara'), 1)

    def test_checkpoint_for_another_publication_stops_before_metadata(self):
        self.record['trusted']['commit_sha'] = 'b' * 40
        with self.assertRaises(PublicationPending):
            self.run_pipeline()
        self.assertTrue(self.published)
        self.assertNotIn('deployment-search', self.events)
        self.assertFalse(self.registered)

    def test_busy_checkpoint_is_pending_after_publication_without_observation(self):
        self.lock_busy = True
        with self.assertRaises(PublicationPending):
            self.run_pipeline()
        self.assertTrue(self.published)
        self.assertNotIn('deployment-search', self.events)

    def test_wrong_vercel_commit_preserves_publication_without_registering(self):
        self.wrong_metadata = True
        with self.assertRaises(PublicationPending):
            self.run_pipeline()
        self.assertTrue(self.published)
        self.assertFalse(self.registered)
        self.assertNotIn('product-http', self.events)
        self.assertEqual(self.events.count('zeus_moln_bygge_avsluta'), 1)


if __name__ == '__main__':
    unittest.main()
