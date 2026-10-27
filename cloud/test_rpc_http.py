"""Contract transport tests without real keys or network."""
import json
import unittest
from cloud.rpc_http import CloudRPC, HOST
from cloud.publish_flow import DatabaseDenied, PublicationPending
from cloud.publish_validate import PublicationRejected


WORKER = '22222222-2222-4222-8222-222222222222'
TASK = '11111111-1111-4111-8111-111111111111'
NONCE = '33333333-3333-4333-8333-333333333333'
COMMON = {'p_task': TASK, 'p_worker': WORKER, 'p_run_id': 123, 'p_run_attempt': 1}


class RPCTests(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.status = 200
        self.response = b'{"ok":true}'

    def request(self, host, path, headers, maximum, *, method, body):
        self.calls.append((host, path, headers, maximum, method, json.loads(body)))
        return self.status, self.response

    def client(self, key='synthetic-test-key'):
        return CloudRPC(api_key=key, request=self.request)

    def test_fixed_project_post_and_exact_arguments(self):
        c = self.client()
        self.assertEqual(c('zeus_moln_bygge_hamta', COMMON), {'ok': True})
        host, path, headers, maximum, method, args = self.calls[0]
        self.assertEqual(host, HOST)
        self.assertEqual(path, '/rest/v1/rpc/zeus_moln_bygge_hamta')
        self.assertEqual(method, 'POST')
        self.assertEqual(args, COMMON)
        self.assertEqual(maximum, 64000)
        self.assertIn('apikey', headers)
        self.assertIn('Authorization', headers)
        self.assertNotIn('synthetic-test-key', repr(c))

    def test_new_secret_key_is_not_sent_as_jwt(self):
        self.client('sb_secret_synthetic')('zeus_moln_bygge_hamta', COMMON)
        self.assertNotIn('Authorization', self.calls[0][2])
        self.assertEqual(self.calls[0][2]['apikey'], 'sb_secret_synthetic')

    def test_disallowed_rpcs_and_path_injection_never_make_request(self):
        for name in ['claim_next_task', 'zeus_moln_preview_resultat/other',
                     '../agent_tasks', 'zeus_save_workspace_secret', None]:
            with self.assertRaises(PublicationRejected):
                self.client()(name, {})
        self.assertFalse(self.calls)

    def test_extra_missing_or_bad_identity_never_make_request(self):
        for args in [{}, {**COMMON, 'injected': 'x'}, {**COMMON, 'p_task': 'bad'},
                     {**COMMON, 'p_run_id': True}, {**COMMON, 'p_run_attempt': 0}]:
            with self.assertRaises(PublicationRejected):
                self.client()('zeus_moln_bygge_hamta', args)
        self.assertFalse(self.calls)

    def test_preview_lease_is_one_and_result_is_boolean(self):
        for count in [2, True, 0]:
            with self.assertRaises(PublicationRejected):
                self.client()('zeus_moln_preview_forsok', {
                    'p_worker': WORKER, 'p_run_id': 123, 'p_antal': count})
        with self.assertRaises(PublicationRejected):
            self.client()('zeus_moln_preview_resultat', {
                'p_preview': TASK, 'p_worker': WORKER, 'p_run_id': 123,
                'p_ok': 1, 'p_bevis': None, 'p_orsak': None})
        self.assertFalse(self.calls)

    def test_v5_dispatch_ports_are_exact_and_attempt_one_only(self):
        reserve = {'p_markor':'ZEUS_CLOUD_AUTH_V5_20261026',
            'p_bygg_task_id':TASK, 'p_github_repository':'Carneteg/Project-Zeus',
            'p_github_workflow':'.github/workflows/zeus-build-live.yml',
            'p_github_ref':'refs/heads/main', 'p_github_sha':'a'*40,
            'p_pris_sek_per_minut':0.078, 'p_max_minuter':100,
            'p_pris_kalla':'https://docs.github.com/billing',
            'p_pris_sha256':'b'*64, 'p_pris_kontrollerad_at':'2026-10-26T12:00:00Z'}
        self.client()('zeus_v5_dispatch_reservera', reserve)
        bind = {'p_markor':'ZEUS_CLOUD_AUTH_V5_20261026',
            'p_dispatch_nonce':NONCE, 'p_bygg_task_id':TASK,
            'p_github_repository':'Carneteg/Project-Zeus',
            'p_github_workflow':'.github/workflows/zeus-build-live.yml',
            'p_github_ref':'refs/heads/main', 'p_github_sha':'a'*40,
            'p_run_id':123, 'p_run_attempt':1}
        self.client()('zeus_v5_dispatch_bind', bind)
        self.assertEqual([call[5] for call in self.calls], [reserve, bind])
        self.calls.clear()
        for bad in ({**bind, 'p_run_attempt':2}, {**bind, 'p_dispatch_nonce':'bad'},
                    {**reserve, 'extra':'x'}):
            with self.assertRaises(PublicationRejected):
                self.client()('zeus_v5_dispatch_bind' if 'p_dispatch_nonce' in bad else
                              'zeus_v5_dispatch_reservera', bad)
        self.assertFalse(self.calls)

    def test_zeus_gate_is_hard_failure_without_raw_message(self):
        self.status = 400
        self.response = json.dumps({'code': 'P0001', 'message': 'zeus_spärr: synthetic-private-value'}).encode()
        with self.assertRaises(DatabaseDenied) as error:
            self.client()('zeus_moln_bygge_hamta', COMMON)
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertEqual(len(self.calls), 1)

    def test_auth_failures_are_denied_not_retried(self):
        for status in [401, 403]:
            self.calls.clear()
            self.status = status
            with self.assertRaises(DatabaseDenied):
                self.client()('zeus_moln_bygge_hamta', COMMON)
            self.assertEqual(len(self.calls), 1)

    def test_lock_conflict_is_pending_not_terminal_denial(self):
        self.status = 400
        self.response = json.dumps({'code': '55P03', 'message': 'zeus_vänta: synthetic-private-value'}).encode()
        with self.assertRaises(PublicationPending) as error:
            self.client()('zeus_moln_bygge_hamta', COMMON)
        self.assertNotIn('synthetic-private-value', str(error.exception))
        self.assertEqual(len(self.calls), 1)

    def test_redirect_timeout_or_server_error_is_pending_and_not_retried(self):
        for status in [302, 429, 500]:
            self.calls.clear()
            self.status = status
            with self.assertRaises(PublicationPending):
                self.client()('zeus_moln_bygge_hamta', COMMON)
            self.assertEqual(len(self.calls), 1)
        def broken(*args, **kwargs):
            raise TimeoutError('synthetic-private-value')
        with self.assertRaises(PublicationPending) as error:
            CloudRPC(api_key='synthetic', request=broken)('zeus_moln_bygge_hamta', COMMON)
        self.assertNotIn('synthetic-private-value', str(error.exception))

    def test_invalid_oversized_or_duplicate_json_stays_pending(self):
        for raw in [b'not-json', b'{"x":1,"x":2}', b'null trailing', b'x'*64001]:
            self.response = raw
            with self.assertRaises(PublicationPending):
                self.client()('zeus_moln_bygge_hamta', COMMON)

    def test_array_and_scalar_jsonb_results_are_preserved(self):
        for value in [[], [{'preview_id': TASK}], 0]:
            self.response = json.dumps(value).encode()
            self.assertEqual(self.client()('zeus_moln_preview_svep', {}), value)

    def test_wrong_origin_and_header_injection_are_rejected(self):
        for url in ['http://' + HOST, 'https://' + HOST + '/',
                    'https://' + HOST + '@localhost', 'https://other.invalid']:
            with self.assertRaises(PublicationRejected):
                CloudRPC(api_key='synthetic', url=url, request=self.request)
        for key in ['', 'value\r\nInjected: yes', 'contains space', 'å']:
            with self.assertRaises(PublicationRejected):
                self.client(key)
        self.assertFalse(self.calls)


if __name__ == '__main__':
    unittest.main()
