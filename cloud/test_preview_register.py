"""Registration, replay, and publisher-to-preview integration without live RPC."""
import copy
import json
import unittest
from cloud.preview_register import register_published
from cloud.preview_flow import verify_ready
from cloud.rpc_http import CloudRPC
from cloud.publish_flow import publish, DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected
from cloud import test_publish_validate as fixtures
from cloud.test_rpc_http import WORKER, TASK


class RegisterTests(unittest.TestCase):
    def setUp(self):
        self.trusted = {'task_id': TASK, 'run_id': 123, 'run_attempt': 1,
                        'commit_sha': 'a'*40, 'typ': 'projekt', 'projekt_slug': 'demo'}
        self.published = {'steg': 'publicerad', 'commit': 'a'*40,
                          'ref': 'zeus/p-demo-123', 'preview_verifierad': False}
        self.project = {'project_id': 'prj_demo', 'allowed_hosts': ['demo.vercel.app'],
                        'url': 'https://demo.vercel.app'}
        self.observed = {'source': 'vercel_metadata', 'project_id': 'prj_demo',
                         'commit': 'a'*40, 'url': self.project['url'], 'http_status': 200}
        self.reply = {'id': '33333333-3333-4333-8333-333333333333', 'status': 'vantar', 'ny': True}
        self.calls = []
        self.observations = []

    def rpc(self, name, args):
        self.calls.append((name, args))
        return self.reply

    def resolve(self, task, commit, ref):
        self.assertEqual((task, commit, ref), (TASK, self.trusted['commit_sha'], self.published['ref']))
        return self.project

    def observe(self, url):
        self.observations.append(url)
        return self.observed

    def run_registration(self):
        return register_published(trusted=self.trusted, publication=self.published,
                                  worker_id=WORKER, resolve=self.resolve,
                                  observe=self.observe, rpc=self.rpc)

    def test_observed_preview_registers_with_original_run_and_attempt(self):
        result = self.run_registration()
        self.assertEqual(result['status'], 'vantar')
        self.assertEqual(self.calls, [('zeus_moln_preview_registrera', {
            'p_task': TASK, 'p_worker': WORKER, 'p_run_id': 123,
            'p_run_attempt': 1, 'p_url': self.project['url']})])
        self.assertNotIn('completed', str(result))

    def test_replay_accepts_same_durable_id_without_new_creation(self):
        self.reply['ny'] = False
        self.assertFalse(self.run_registration()['ny'])
        self.reply['status'] = 'verifierad'
        self.assertEqual(self.run_registration()['status'], 'verifierad')

    def test_unconfirmed_wrong_commit_or_wrong_ref_never_observe_or_register(self):
        for key, value in [('steg', 'pushar'), ('commit', 'b'*40), ('ref', 'main')]:
            before = copy.deepcopy(self.published)
            self.published[key] = value
            with self.assertRaises(PublicationRejected):
                self.run_registration()
            self.published = before
        self.assertFalse(self.observations)
        self.assertFalse(self.calls)

    def test_wrong_deployment_proof_never_registers(self):
        for key, value in [('source', 'page_claim'), ('project_id', 'prj_other'),
                           ('commit', 'b'*40), ('url', 'https://other.vercel.app'),
                           ('http_status', 302), ('http_status', True)]:
            before = copy.deepcopy(self.observed)
            self.observed[key] = value
            with self.assertRaises(PublicationPending):
                self.run_registration()
            self.observed = before
        self.assertFalse(self.calls)

    def test_untrusted_origin_never_observed(self):
        self.project['url'] = 'http://localhost'
        with self.assertRaises(PublicationPending):
            self.run_registration()
        self.assertFalse(self.observations)
        self.assertFalse(self.calls)

    def test_lost_registration_ack_preserves_publication_and_can_replay(self):
        def timeout(name, args):
            self.calls.append((name, args))
            raise TimeoutError('synthetic-private-value')
        self.rpc = timeout
        with self.assertRaises(PublicationPending) as error:
            self.run_registration()
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertEqual(self.published['steg'], 'publicerad')
        self.assertEqual(len(self.calls), 1)

    def test_database_gate_is_hard_stop(self):
        def denied(name, args):
            raise DatabaseDenied('synthetic-private-value')
        self.rpc = denied
        with self.assertRaises(PublicationRejected) as error:
            self.run_registration()
        self.assertNotIn('synthetic-private-value', str(error.exception))

    def test_invalid_reply_is_pending(self):
        for reply in [{}, {'id': TASK, 'ny': 1, 'status': 'vantar'},
                      {'id': 'bad', 'ny': True, 'status': 'vantar'}]:
            self.reply = reply
            with self.assertRaises(PublicationPending):
                self.run_registration()

    def test_cancelled_or_failed_preview_is_not_misreported(self):
        for status in ['avbruten', 'misslyckad']:
            self.reply['status'] = status
            self.assertEqual(self.run_registration()['status'], status)


class IntegratedFlowTests(unittest.TestCase):
    setUp = fixtures.PublicationTests.setUp
    git = fixtures.PublicationTests.git
    bundle = fixtures.PublicationTests.bundle

    def test_real_bundle_publish_register_verify_through_http_rpc_adapter(self):
        bundle, manifest, test_result, trusted = self.bundle()
        events = []
        state = {'remote': None, 'registered': False, 'verified': False}
        preview_id = '33333333-3333-4333-8333-333333333333'
        url = 'https://demo.vercel.app'
        def transport(host, path, headers, maximum, *, method, body):
            args = json.loads(body)
            name = path.rsplit('/', 1)[1]
            events.append(name)
            if name.endswith('_hamta'):
                reply = {'ok': True, 'steg': 'publicerar', **{k: trusted[k] for k in
                         ('bas_sha', 'commit_sha', 'paket_sha256')}}
            elif name.endswith('_kontrollera'):
                reply = {'ok': True, 'steg': 'pushar', 'ny': True,
                         'commit_sha': trusted['commit_sha'], 'mal_ref': 'zeus/p-demo-123'}
            elif name.endswith('_avsluta'):
                reply = {'steg': 'publicerad', 'ny': True}
            elif name.endswith('_registrera'):
                self.assertEqual(state['remote'], trusted['commit_sha'])
                self.assertEqual(args['p_run_attempt'], 1)
                state['registered'] = True
                reply = {'id': preview_id, 'status': 'vantar', 'ny': True}
            elif name.endswith('_forsok'):
                self.assertTrue(state['registered'])
                reply = [{'preview_id': preview_id, 'task_id': TASK, 'url': url,
                          'commit_sha': trusted['commit_sha'], 'forsok': 1}]
            elif name.endswith('_resultat'):
                self.assertEqual(args['p_bevis']['commit'], trusted['commit_sha'])
                state['verified'] = args['p_ok']
                reply = {'status': 'verifierad', 'ny': True}
            else:
                self.fail(name)
            return 200, json.dumps(reply).encode()
        rpc = CloudRPC(api_key='synthetic', request=transport)
        class Remote:
            def head(self, typ, ref):
                return state['remote']
            def push(self, typ, snapshot, commit, ref):
                state['remote'] = commit
                return 'pushed'
        publication = publish(self.repo, bundle, manifest, test_result, trusted,
                              worker_id=WORKER, rpc=rpc, remote=Remote())
        self.assertFalse(state['verified'])
        def observe(address):
            return {'source': 'vercel_metadata', 'project_id': 'prj_demo', 'url': address,
                    'commit': trusted['commit_sha'], 'http_status': 200}
        config = {'project_id': 'prj_demo', 'url': url, 'allowed_hosts': ['demo.vercel.app']}
        registration = register_published(trusted=trusted, publication=publication,
                        worker_id=WORKER, rpc=rpc, resolve=lambda *args: config, observe=observe)
        self.assertEqual(registration['status'], 'vantar')
        self.assertFalse(state['verified'])
        result = verify_ready(worker_id=WORKER, run_id=124, rpc=rpc,
                              resolve=lambda task: config, observe=observe)
        self.assertEqual(result[0]['status'], 'verifierad')
        self.assertTrue(state['verified'])
        self.assertEqual(events, ['zeus_moln_bygge_hamta', 'zeus_moln_bygge_kontrollera',
                                 'zeus_moln_bygge_avsluta', 'zeus_moln_preview_registrera',
                                 'zeus_moln_preview_forsok', 'zeus_moln_preview_resultat'])


if __name__ == '__main__':
    unittest.main()
