"""Crash/restart and competing-owner proofs with a simulated durable DB."""
import copy
import unittest

from cloud.deployment_checkpoint import register_checkpointed
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected
from cloud.test_deployment_lookup import TASK, WORKER, PREVIEW, COMMIT, REF, URL

BUILD = '44444444-4444-4444-8444-444444444444'


class CheckpointTests(unittest.TestCase):
    def setUp(self):
        self.identity = {'build_id': BUILD, 'task_id': TASK, 'run_id': 123, 'run_attempt': 1}
        self.pin = {'task_id': TASK, 'commit': COMMIT, 'ref': REF,
                    'team_id': 'team_demo', 'project_id': 'prj_demo',
                    'deployment_id': 'dpl_demo', 'url': URL, 'allowed_hosts': [URL[8:]]}
        self.record = {'identity': self.identity.copy(), 'fence': 7,
            'trusted': {'task_id': TASK, 'run_id': 123, 'run_attempt': 1,
                        'commit_sha': COMMIT, 'typ': 'projekt', 'projekt_slug': 'demo'},
            'publication': {'steg': 'publicerad', 'commit': COMMIT, 'ref': REF},
            'binding': {'task_id': TASK, 'commit': COMMIT, 'ref': REF,
                        'team_id': 'team_demo', 'project_id': 'prj_demo',
                        'repo_id': 12345, 'root_directory': 'demo'}, 'pin': None}
        self.events = []
        self.save_hook = None
        self.read_hook = None
        self.lookup_hook = None
        self.rpc_hook = None

    def read(self, identity, worker):
        self.events.append('read')
        self.assertEqual(identity, self.identity)
        self.assertEqual(worker, WORKER)
        if self.read_hook:
            return self.read_hook()
        return copy.deepcopy(self.record)

    def save(self, identity, worker, fence, pin):
        self.events.append('save')
        self.assertEqual((identity, worker, fence), (self.identity, WORKER, 7))
        if self.save_hook:
            return self.save_hook(pin)
        self.record['pin'] = copy.deepcopy(pin)
        return {'ignored': 'not an authoritative read'}

    def lookup(self, binding, pinned):
        self.events.append('lookup-pinned' if pinned is not None else 'lookup-search')
        self.assertEqual(binding, self.record['binding'])
        if self.lookup_hook:
            return self.lookup_hook(pinned)
        return copy.deepcopy(pinned if pinned is not None else self.pin)

    def observer(self, pin):
        self.events.append('observer')
        self.assertEqual(pin, self.record['pin'])
        def observe(url):
            self.events.append('http')
            self.assertEqual(url, pin['url'])
            return {'source': 'vercel_metadata', 'project_id': pin['project_id'],
                    'commit': COMMIT, 'url': url, 'http_status': 200}
        return observe

    def rpc(self, name, args):
        self.events.append('register')
        self.assertEqual(name, 'zeus_moln_preview_registrera')
        self.assertEqual(args, {'p_task': TASK, 'p_worker': WORKER, 'p_run_id': 123,
            'p_run_attempt': 1, 'p_url': self.record['pin']['url']})
        if self.rpc_hook:
            return self.rpc_hook()
        return {'id': PREVIEW, 'ny': True, 'status': 'vantar'}

    def run_flow(self, **overrides):
        args = dict(identity=self.identity, worker_id=WORKER, read=self.read,
                    save=self.save, lookup=self.lookup, observer=self.observer, rpc=self.rpc)
        return register_checkpointed(**{**args, **overrides})

    def assert_no_observation(self):
        self.assertNotIn('observer', self.events)
        self.assertNotIn('http', self.events)
        self.assertNotIn('register', self.events)

    def test_persist_reread_revalidate_before_observation_and_registration(self):
        self.assertEqual(self.run_flow()['status'], 'vantar')
        self.assertEqual(self.events, ['read', 'lookup-search', 'save', 'read',
            'lookup-pinned', 'observer', 'http', 'register'])

    def test_restart_never_searches_or_saves_again(self):
        self.run_flow()
        self.events.clear()
        self.run_flow()
        self.assertEqual(self.events, ['read', 'lookup-pinned', 'observer', 'http', 'register'])

    def test_save_ack_lost_after_commit_recovers_from_authoritative_read(self):
        def lost(pin):
            self.record['pin'] = copy.deepcopy(pin)
            raise TimeoutError('synthetic-private-value')
        self.save_hook = lost
        self.assertEqual(self.run_flow()['status'], 'vantar')
        self.assertEqual(self.events.count('save'), 1)

    def test_save_ack_lost_before_commit_stops_without_retry(self):
        def lost(pin):
            raise TimeoutError('synthetic-private-value')
        self.save_hook = lost
        with self.assertRaises(PublicationPending) as caught:
            self.run_flow()
        self.assertNotIn('synthetic-private-value', str(caught.exception))
        self.assertEqual(self.events.count('save'), 1)
        self.assert_no_observation()

    def test_success_ack_without_durable_pin_does_not_register(self):
        self.save_hook = lambda pin: pin
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assert_no_observation()

    def test_competing_writer_winner_is_used_instead_of_local_candidate(self):
        winner = {**self.pin, 'deployment_id': 'dpl_winner',
                  'url': 'https://winner.vercel.app', 'allowed_hosts': ['winner.vercel.app']}
        def lose(pin):
            self.record['pin'] = winner
            return pin
        self.save_hook = lose
        self.assertEqual(self.run_flow()['status'], 'vantar')
        self.assertEqual(self.record['pin'], winner)

    def test_registration_ack_loss_then_restart_keeps_original_run_and_pin(self):
        def lost():
            raise TimeoutError('synthetic-private-value')
        self.rpc_hook = lost
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.events.clear()
        self.rpc_hook = lambda: {'id': PREVIEW, 'status': 'vantar', 'ny': False}
        self.assertFalse(self.run_flow()['ny'])
        self.assertNotIn('save', self.events)
        self.assertNotIn('lookup-search', self.events)

    def test_old_owner_denied_before_network_or_write(self):
        def denied():
            raise DatabaseDenied('synthetic-private-value')
        self.read_hook = denied
        with self.assertRaises(PublicationRejected) as caught:
            self.run_flow()
        self.assertNotIn('synthetic-private-value', str(caught.exception))
        self.assertEqual(self.events, ['read'])

    def test_owner_changes_during_save_no_read_or_registration_under_old_fence(self):
        def denied(pin):
            raise DatabaseDenied('synthetic-private-value')
        self.save_hook = denied
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertEqual(self.events, ['read', 'lookup-search', 'save'])
        self.assert_no_observation()

    def test_changed_fence_or_context_on_reread_stops(self):
        for field in ['fence', 'binding', 'trusted', 'publication']:
            with self.subTest(field=field):
                self.setUp()
                def change(pin):
                    self.record['pin'] = pin
                    if field == 'fence':
                        self.record['fence'] += 1
                    elif field == 'binding':
                        self.record[field]['repo_id'] += 1
                    else:
                        self.record[field]['extra'] = 'changed'
                self.save_hook = change
                with self.assertRaises(PublicationPending):
                    self.run_flow()
                self.assert_no_observation()

    def test_wrong_original_run_attempt_or_build_fails_before_lookup(self):
        for key, value in [('run_id', 124), ('run_attempt', 2), ('build_id', WORKER)]:
            with self.subTest(key=key):
                self.setUp()
                self.record['identity'][key] = value
                with self.assertRaises(PublicationPending):
                    self.run_flow()
                self.assertEqual(self.events, ['read'])

    def test_malformed_pin_stops_without_product_request(self):
        for key, value in [('task_id', WORKER), ('commit', 'b'*40),
                           ('deployment_id', '../bad'), ('url', 'https://127.0.0.1'),
                           ('allowed_hosts', ['evil.example'])]:
            with self.subTest(key=key):
                self.setUp()
                self.record['pin'] = {**self.pin, key: value}
                with self.assertRaises(PublicationPending):
                    self.run_flow()
                self.assert_no_observation()

    def test_pinned_metadata_cannot_switch_deployment(self):
        self.record['pin'] = self.pin
        self.lookup_hook = lambda pin: {**pin, 'deployment_id': 'dpl_replacement'}
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assert_no_observation()

    def test_missing_pinned_deployment_never_discovers_replacement(self):
        self.record['pin'] = self.pin
        def missing(pin):
            raise RuntimeError('synthetic-private-value')
        self.lookup_hook = missing
        with self.assertRaises(PublicationPending) as caught:
            self.run_flow()
        self.assertNotIn('synthetic-private-value', str(caught.exception))
        self.assertNotIn('lookup-search', self.events)
        self.assert_no_observation()

    def test_invalid_request_never_reaches_database(self):
        for changes in [{'run_id': True}, {'run_attempt': 0}, {'build_id': 'bad'}, {'extra': 'x'}]:
            with self.subTest(changes=changes), self.assertRaises(PublicationRejected):
                self.run_flow(identity={**self.identity, **changes})
        self.assertFalse(self.events)

    def test_real_lookup_and_observer_resume_after_lost_save_ack(self):
        import json
        from cloud.deployment_lookup import DeploymentLookup
        from cloud.preview_http import VercelObserver
        from cloud.test_deployment_lookup import DeploymentTests
        network = DeploymentTests()
        network.setUp()
        def lookup(binding, pin):
            client = DeploymentLookup(token='synthetic-test-only', binding=binding,
                                      pinned=pin, get=network.get)
            return client(TASK, COMMIT, REF)
        product_calls = []
        def observe_get(host, path, headers, maximum):
            if host == 'api.vercel.com':
                return 200, json.dumps(network.metadata).encode()
            product_calls.append((host, headers))
            self.assertEqual(host, URL[8:])
            self.assertNotIn('Authorization', headers)
            return 200, b'<html>preview</html>'
        def observer(pin):
            return VercelObserver(token='synthetic-test-only', team_id=pin['team_id'],
                bindings={pin['url']: pin['deployment_id']}, get=observe_get)
        def lost(pin):
            self.record['pin'] = copy.deepcopy(pin)
            raise TimeoutError('lost save response')
        self.save_hook = lost
        self.run_flow(lookup=lookup, observer=observer)
        self.run_flow(lookup=lookup, observer=observer)
        self.assertEqual(sum('/v7/' in row[1] for row in network.calls), 1)
        self.assertEqual(len(product_calls), 2)
        self.assertEqual(self.events.count('save'), 1)

    def test_boolean_run_in_database_is_not_an_integer_identity(self):
        self.identity['run_id'] = 1
        self.record['identity']['run_id'] = True
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertEqual(self.events, ['read'])

    def test_discovery_failure_does_not_save(self):
        self.lookup_hook = lambda pin: {}
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertNotIn('save', self.events)
        self.assert_no_observation()

    def test_reread_transport_failure_preserves_state_without_local_fallback(self):
        def save_then_read_fails(pin):
            self.record['pin'] = pin
            def fail():
                raise TimeoutError('synthetic-private-value')
            self.read_hook = fail
        self.save_hook = save_then_read_fails
        with self.assertRaises(PublicationPending) as caught:
            self.run_flow()
        self.assertNotIn('synthetic-private-value', str(caught.exception))
        self.assert_no_observation()


if __name__ == '__main__':
    unittest.main()
