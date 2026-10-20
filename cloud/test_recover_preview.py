"""Recovery composition with real clients and simulated durable DB/HTTP."""
import copy
import json
import unittest

from cloud.recover_preview import recover_one
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected
from cloud import test_deployment_checkpoint as checkpoints
from cloud import test_deployment_lookup as deployments


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        self.db = checkpoints.CheckpointTests()
        self.db.setUp()
        self.net = deployments.DeploymentTests()
        self.net.setUp()
        self.calls = []
        self.rows = [self.db.identity]
        self.save_lost = False
        self.registration_lost = False
        self.registered = False

    def rpc(self, name, args):
        self.calls.append(name)
        if name.endswith('_aterhamta'):
            self.assertEqual(args, {'p_worker': deployments.WORKER, 'p_antal': 1})
            return self.rows
        if name.startswith('zeus_moln_deployment_'):
            self.assertEqual(args['p_owner_run_id'], 901)
            self.assertEqual(args['p_owner_attempt'], 2)
            self.assertEqual(args['p_run_id'], 123)
            self.assertEqual(args['p_run_attempt'], 1)
            self.assertEqual(args['p_bygge'], self.db.identity['build_id'])
        if name.endswith('_hamta'):
            return copy.deepcopy(self.db.record)
        if name.endswith('_spara'):
            self.assertEqual(args['p_fence'], 7)
            self.db.record['pin'] = copy.deepcopy(args['p_pin'])
            if self.save_lost:
                raise TimeoutError('synthetic-private')
            return self.db.record['pin']
        if name.endswith('_registrera'):
            self.assertEqual(args['p_url'], deployments.URL)
            already = self.registered
            self.registered = True
            if self.registration_lost:
                raise TimeoutError('synthetic-private')
            return {'id': deployments.PREVIEW, 'status': 'vantar', 'ny': not already}
        self.fail(name)

    def get(self, host, path, headers, maximum):
        if host == 'api.vercel.com':
            return self.net.get(host, path, headers, maximum)
        self.assertEqual(host, deployments.URL[8:])
        self.assertNotIn('Authorization', headers)
        return 200, b'<html>preview</html>'

    def run_recovery(self):
        return recover_one(worker_id=deployments.WORKER, owner_run_id=901, owner_attempt=2,
                           rpc=self.rpc, vercel_token='synthetic-test-only', get=self.get)

    def test_end_to_end_queue_to_registration_uses_only_original_build_identity(self):
        result = self.run_recovery()
        self.assertEqual(result, {'stage': 'registered', 'status': 'vantar', 'preview_id': deployments.PREVIEW, 'ny': True})
        # register_checkpointed returns status vantar; it must not claim verified.
        self.assertFalse(any(name.endswith('_resultat') for name in self.calls))
        self.assertEqual(self.calls, ['zeus_moln_deployment_aterhamta', 'zeus_moln_deployment_hamta',
            'zeus_moln_deployment_spara', 'zeus_moln_deployment_hamta', 'zeus_moln_preview_registrera'])

    def test_database_denial_is_a_hard_stop_without_provider_access(self):
        def denied(*args):
            raise DatabaseDenied('synthetic-private')
        with self.assertRaises(PublicationRejected) as caught:
            recover_one(worker_id=deployments.WORKER, owner_run_id=901, owner_attempt=2,
                        rpc=denied, vercel_token='synthetic-test-only', get=self.get)
        self.assertNotIn('synthetic-private', str(caught.exception))
        self.assertFalse(self.net.calls)

    def test_empty_queue_does_not_touch_provider(self):
        self.rows = []
        self.assertEqual(self.run_recovery(), {'status': 'idle'})
        self.assertFalse(self.net.calls)

    def test_lost_pin_save_is_reconciled_before_registering(self):
        self.save_lost = True
        self.assertTrue(self.run_recovery()['ny'])
        self.assertEqual(self.calls.count('zeus_moln_deployment_spara'), 1)

    def test_lost_registration_then_restart_never_rediscovers(self):
        self.registration_lost = True
        with self.assertRaises(PublicationPending):
            self.run_recovery()
        self.registration_lost = False
        self.calls.clear()
        result = self.run_recovery()
        self.assertFalse(result['ny'])
        self.assertNotIn('zeus_moln_deployment_spara', self.calls)
        self.assertEqual(sum('/v7/' in row[1] for row in self.net.calls), 1)

    def test_invalid_queue_cannot_trigger_provider_or_mutation(self):
        for rows in [None, {}, [self.db.identity, self.db.identity], [{'run_id': True}]]:
            self.rows = rows
            with self.assertRaises((PublicationPending, PublicationRejected)):
                self.run_recovery()
        self.assertFalse(self.net.calls)
        self.assertNotIn('zeus_moln_deployment_spara', self.calls)


if __name__ == '__main__':
    unittest.main()
