"""Migration136 ports and fixed-origin HTTP, no real network or credentials."""
import json
import unittest

from cloud.checkpoint_rpc import DeploymentCheckpointPorts
from cloud.rpc_http import CloudRPC, HOST
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected
from cloud import test_deployment_checkpoint as fixtures


class CheckpointRPCTests(unittest.TestCase):
    def setUp(self):
        self.fixture = fixtures.CheckpointTests()
        self.fixture.setUp()
        self.calls = []
        self.status = 200
        self.response = None
        self.ports = DeploymentCheckpointPorts(rpc=CloudRPC(api_key='synthetic-test', request=self.request),
                                               owner_run_id=901, owner_attempt=2)

    def request(self, host, path, headers, maximum, *, method, body):
        args = json.loads(body)
        self.calls.append((host, path, method, args))
        self.assertEqual(host, HOST)
        if self.response is not None:
            return self.status, json.dumps(self.response).encode()
        if path.endswith('_hamta'):
            result = self.fixture.record
        elif path.endswith('_spara'):
            result = args['p_pin']
        elif path.endswith('_aterhamta'):
            result = [self.fixture.identity]
        else:
            self.fail(path)
        return self.status, json.dumps(result).encode()

    def test_read_keeps_original_identity_separate_from_current_workflow(self):
        f = self.fixture
        self.assertEqual(self.ports.read(f.identity, f.record['trusted']['task_id']), f.record)
        self.assertEqual(self.calls[0][3], {'p_bygge': f.identity['build_id'],
            'p_task': f.identity['task_id'], 'p_worker': f.identity['task_id'],
            'p_run_id': 123, 'p_run_attempt': 1, 'p_owner_run_id': 901, 'p_owner_attempt': 2})
        self.assertEqual(self.calls[0][1], '/rest/v1/rpc/zeus_moln_deployment_hamta')

    def test_save_sends_fence_and_pin_without_cache_or_retry(self):
        f = self.fixture
        self.assertEqual(self.ports.save(f.identity, f.identity['task_id'], 7, f.pin), f.pin)
        self.assertEqual(self.calls[0][3]['p_fence'], 7)
        self.assertEqual(self.calls[0][3]['p_pin'], f.pin)
        self.assertEqual(len(self.calls), 1)

    def test_recovery_is_bounded_to_one_candidate_and_never_claims(self):
        self.assertEqual(self.ports.recover(self.fixture.identity['task_id']), [self.fixture.identity])
        self.assertTrue(self.calls[0][1].endswith('_aterhamta'))
        self.assertEqual(self.calls[0][3]['p_antal'], 1)

    def test_checkpoint_lock_race_stays_pending_through_orchestration(self):
        from cloud.deployment_checkpoint import register_checkpointed
        self.status = 400
        self.response = {'code': '55P03', 'message': 'zeus_vänta: synthetic-private-value'}
        f = self.fixture
        with self.assertRaises(PublicationPending) as error:
            register_checkpointed(identity=f.identity, worker_id=f.identity['task_id'],
                read=self.ports.read, save=self.ports.save,
                lookup=lambda *_: self.fail('lookup after lock denial'),
                observer=lambda *_: self.fail('observe after lock denial'),
                rpc=lambda *_: self.fail('register after lock denial'))
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertEqual(len(self.calls), 1)

    def test_invalid_current_identity_stops_before_http(self):
        for run, attempt in [(True, 1), (0, 1), (1, True), (1, 101)]:
            with self.assertRaises(PublicationRejected):
                DeploymentCheckpointPorts(rpc=lambda *_: None, owner_run_id=run, owner_attempt=attempt)
        self.assertFalse(self.calls)

    def test_bad_original_identity_or_fence_stops_before_http(self):
        for values in [{'run_id': True}, {'run_attempt': 0}, {'build_id': 'bad'}, {'extra': 'x'}]:
            with self.assertRaises(PublicationRejected):
                self.ports.read({**self.fixture.identity, **values}, self.fixture.identity['task_id'])
        for fence in [True, 0, '7']:
            with self.assertRaises(PublicationRejected):
                self.ports.save(self.fixture.identity, self.fixture.identity['task_id'], fence, self.fixture.pin)
        self.assertFalse(self.calls)

    def test_database_gate_and_transport_errors_remain_distinct(self):
        self.status = 400
        self.response = {'code': 'P0001', 'message': 'zeus_spärr: synthetic-private'}
        with self.assertRaises(DatabaseDenied) as caught:
            self.ports.read(self.fixture.identity, self.fixture.identity['task_id'])
        self.assertNotIn('synthetic-private', str(caught.exception))
        self.assertEqual(len(self.calls), 1)
        self.calls.clear()
        self.status = 500
        self.response = {"error": "synthetic-private"}
        with self.assertRaises(PublicationPending):
            self.ports.read(self.fixture.identity, self.fixture.identity['task_id'])
        self.assertEqual(len(self.calls), 1)

    def test_wire_adapter_rejects_injected_rpc_and_current_identity(self):
        rpc = self.ports._rpc
        for args in [
            {'p_bygge': 'bad'},
            {**self.ports._arguments(self.fixture.identity, self.fixture.identity['task_id']), 'p_owner_attempt': True},
            {**self.ports._arguments(self.fixture.identity, self.fixture.identity['task_id']), 'p_owner_attempt': 101},
            {**self.ports._arguments(self.fixture.identity, self.fixture.identity['task_id']), 'p_owner_run_id': 0}]:
            with self.assertRaises(PublicationRejected):
                rpc('zeus_moln_deployment_hamta', args)
        with self.assertRaises(PublicationRejected):
            rpc('zeus_moln_deployment_mal_satt', {})
        self.assertFalse(self.calls)


if __name__ == '__main__':
    unittest.main()
