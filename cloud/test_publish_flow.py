"""Real bundles, fake transport: no live RPC, token, push or activation."""
import hashlib
from pathlib import Path
import unittest

from cloud.publish_flow import publish, PublicationPending, DatabaseDenied
from cloud.publish_validate import PublicationRejected
from cloud import test_publish_validate as fixtures


class FlowTests(unittest.TestCase):
    setUp = fixtures.PublicationTests.setUp
    git = fixtures.PublicationTests.git
    bundle = fixtures.PublicationTests.bundle

    def prepare(self):
        self.values = self.bundle()
        self.b, self.m, self.result, self.trusted = self.values
        self.events = []
        self.remote_sha = None
        self.gates = []
        self.pushes = []
        self.acquired = {'ok': True, 'steg': 'publicerar', **{
            k: self.trusted[k] for k in ('bas_sha', 'commit_sha', 'paket_sha256')}}
        self.gate = {'ok': True, 'steg': 'pushar', 'ny': True,
                     'commit_sha': self.trusted['commit_sha'], 'mal_ref': 'zeus/p-demo-123'}
        self.push_effect = None
        self.on_gate = None
        return self

    def rpc(self, name, args):
        self.events.append((name, args))
        self.assertEqual(args['p_task'], self.trusted['task_id'])
        self.assertEqual(args['p_run_id'], 123)
        self.assertEqual(args['p_run_attempt'], 1)
        if name.endswith('_hamta'):
            return self.acquired
        if name.endswith('_kontrollera'):
            if self.on_gate:
                self.on_gate()
            value = self.gates.pop(0) if self.gates else self.gate
            if isinstance(value, Exception):
                raise value
            return value
        if name.endswith('_avsluta'):
            return {'steg': args['p_utfall'], 'ny': True}
        self.fail('unexpected RPC')

    def head(self, typ, ref):
        self.events.append(('head', ref))
        self.assertEqual((typ, ref), ('projekt', 'zeus/p-demo-123'))
        return self.remote_sha

    def push(self, typ, snapshot, commit, ref):
        self.events.append(('push', ref))
        self.pushes.append((typ, commit, ref))
        self.assertNotEqual(Path(snapshot), self.b)
        self.assertEqual(hashlib.sha256(Path(snapshot).read_bytes()).hexdigest(), self.trusted['paket_sha256'])
        writes = [e[0] for e in self.events[:-1] if e[0].startswith('zeus_')]
        self.assertTrue(writes[-1].endswith('_kontrollera'))
        if self.push_effect:
            return self.push_effect()
        self.remote_sha = commit
        return 'pushed'

    def run_flow(self):
        return publish(self.repo, self.b, self.m, self.result, self.trusted,
                       worker_id='22222222-2222-4222-8222-222222222222', rpc=self.rpc, remote=self)

    def test_gate_before_push_receipt_after_verified_remote(self):
        self.prepare()
        out = self.run_flow()
        self.assertEqual(out['steg'], 'publicerad')
        self.assertFalse(out['preview_verifierad'])
        self.assertEqual(len(self.pushes), 1)
        self.assertEqual(self.events[-1][1]['p_kvitto'], {'commit': self.trusted['commit_sha'], 'ref': 'zeus/p-demo-123'})
        self.assertNotIn('completed', str(self.events))

    def test_tampered_bundle_fails_before_gate_or_push(self):
        self.prepare()
        self.b.write_bytes(b'wrong')
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertFalse(self.pushes)
        self.assertFalse(any(e[0].endswith('_kontrollera') for e in self.events))

    def test_red_tests_never_reach_gate(self):
        self.prepare()
        self.result['ok'] = False
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertFalse(self.pushes)

    def test_gate_denial_never_pushes_or_overwrites_db_failure(self):
        self.prepare()
        self.gate = {'ok': False, 'steg': 'misslyckad'}
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertFalse(self.pushes)
        self.assertFalse(any(e[0].endswith('_avsluta') for e in self.events))

    def test_gate_transport_error_is_pending_and_sanitized(self):
        self.prepare()
        self.gates = [TimeoutError('synthetic-private-value')]
        with self.assertRaises(PublicationPending) as error:
            self.run_flow()
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertFalse(self.pushes)

    def test_gate_identity_mismatch_never_pushes(self):
        self.prepare()
        self.gate['mal_ref'] = 'main'
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertFalse(self.pushes)

    def test_unclear_push_is_reconciled_not_blindly_repeated(self):
        self.prepare()
        def effect():
            self.remote_sha = self.trusted['commit_sha']
            raise TimeoutError('unknown ACK')
        self.push_effect = effect
        self.assertEqual(self.run_flow()['steg'], 'publicerad')
        self.assertEqual(len(self.pushes), 1)

    def test_unknown_absent_gets_one_retry_with_new_gate(self):
        self.prepare()
        self.push_effect = lambda: 'unknown'
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertEqual(len(self.pushes), 2)
        self.assertEqual(sum(e[0].endswith('_kontrollera') for e in self.events), 2)
        self.assertFalse(any(e[0].endswith('_avsluta') for e in self.events))

    def test_revoked_gate_between_attempts_stops_second_push(self):
        self.prepare()
        self.push_effect = lambda: 'unknown'
        self.gates = [dict(self.gate), {'ok': False, 'avstam': True, 'steg': 'pushar'}]
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertEqual(len(self.pushes), 1)

    def test_resume_known_commit_only_records_receipt(self):
        self.prepare()
        self.acquired = {'ok': False, 'steg': 'oklar', 'avstam': True,
                         'commit_sha': self.trusted['commit_sha'], 'mal_ref': 'zeus/p-demo-123'}
        self.remote_sha = self.trusted['commit_sha']
        self.assertEqual(self.run_flow()['steg'], 'publicerad')
        self.assertFalse(self.pushes)
        self.assertFalse(any(e[0].endswith('_kontrollera') for e in self.events))

    def test_expired_resume_missing_ref_reaches_terminal_failure(self):
        self.prepare()
        self.acquired = {'ok': False, 'steg': 'oklar', 'avstam': True,
                         'commit_sha': self.trusted['commit_sha'], 'mal_ref': 'zeus/p-demo-123'}
        self.gate = {'ok': False, 'steg': 'oklar', 'avstam': True}
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertFalse(self.pushes)
        self.assertEqual(self.events[-1][1]['p_utfall'], 'misslyckad')

    def test_crash_after_gate_before_push_recovers_with_one_push(self):
        self.prepare()
        self.acquired = {'ok': False, 'steg': 'pushar', 'avstam': True,
                         'commit_sha': self.trusted['commit_sha'], 'mal_ref': 'zeus/p-demo-123'}
        self.gate['ny'] = False
        self.assertEqual(self.run_flow()['steg'], 'publicerad')
        self.assertEqual(len(self.pushes), 1)

    def test_resumed_push_has_only_one_attempt_before_next_reconciliation(self):
        self.prepare()
        self.acquired = {'ok': False, 'steg': 'pushar', 'avstam': True,
                         'commit_sha': self.trusted['commit_sha'], 'mal_ref': 'zeus/p-demo-123'}
        self.gate['ny'] = False
        self.push_effect = lambda: 'unknown'
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertEqual(len(self.pushes), 1)

    def test_database_denial_is_hard_stop_without_echo(self):
        self.prepare()
        self.gates = [DatabaseDenied('zeus_spärr: synthetic-private-value')]
        with self.assertRaises(PublicationRejected) as error:
            self.run_flow()
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertFalse(self.pushes)

    def test_existing_different_commit_is_never_overwritten(self):
        self.prepare()
        self.remote_sha = 'a' * 40
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertFalse(self.pushes)

    def test_original_artifact_swap_does_not_change_pushed_snapshot(self):
        self.prepare()
        self.on_gate = lambda: self.b.write_bytes(b'swapped after validation')
        self.assertEqual(self.run_flow()['steg'], 'publicerad')

    def test_remote_read_failure_preserves_pending_state(self):
        self.prepare()
        def broken(typ, ref):
            raise TimeoutError('synthetic-key')
        self.head = broken
        with self.assertRaises(PublicationPending) as error:
            self.run_flow()
        self.assertNotIn('synthetic-key', str(error.exception))
        self.assertFalse(self.pushes)

    def test_lost_receipt_ack_does_not_repeat_push(self):
        self.prepare()
        original = self.rpc
        def lose_ack(name, args):
            if name.endswith('_avsluta'):
                raise TimeoutError('receipt stored, ACK lost')
            return original(name, args)
        self.rpc = lose_ack
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertEqual(len(self.pushes), 1)
        self.rpc = original
        self.acquired = {'ok': False, 'steg': 'publicerad'}
        self.assertEqual(self.run_flow()['steg'], 'publicerad')
        self.assertEqual(len(self.pushes), 1)

    def test_acknowledged_push_without_remote_ref_is_pending(self):
        self.prepare()
        self.push_effect = lambda: 'pushed'
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertEqual(len(self.pushes), 1)
        self.assertFalse(any(e[0].endswith('_avsluta') for e in self.events))

    def test_rejected_push_is_recorded_failed_only_when_ref_absent(self):
        self.prepare()
        self.push_effect = lambda: 'rejected'
        with self.assertRaises(PublicationRejected):
            self.run_flow()
        self.assertEqual(self.events[-1][1]['p_utfall'], 'misslyckad')

    def test_wrong_acquisition_digest_never_reaches_remote(self):
        self.prepare()
        self.acquired['paket_sha256'] = 'a' * 64
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertFalse(self.pushes)
        self.assertFalse(any(e[0] == 'head' for e in self.events))

    def test_idempotent_second_gate_reconciles_before_retry(self):
        self.prepare()
        self.push_effect = lambda: 'unknown'
        self.gates = [dict(self.gate), {**self.gate, 'ny': False}]
        with self.assertRaises(PublicationPending):
            self.run_flow()
        self.assertEqual(len(self.pushes), 2)

    def test_existing_expected_ref_requires_gate_but_no_push(self):
        self.prepare()
        self.remote_sha = self.trusted['commit_sha']
        self.assertEqual(self.run_flow()['steg'], 'publicerad')
        self.assertFalse(self.pushes)
        self.assertEqual(sum(e[0].endswith('_kontrollera') for e in self.events), 1)


if __name__ == '__main__':
    unittest.main()
