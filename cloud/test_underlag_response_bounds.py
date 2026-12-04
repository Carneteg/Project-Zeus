"""Underlag transport regressions: real framing; synthetic input, no network."""
import contextlib
import io
import json
import os
import unittest
from unittest.mock import patch

from cloud import provision
from cloud.preview_http import bounded_infrastructure_request
from cloud.test_preview_http_framing import _WireConnection, _wire
from cloud import test_projektimport as import_tests


class UnderlagResponseBounds(unittest.TestCase):
    def run_failure(self, *, payload=None, status=200, length=True, timeout=False):
        fixture = import_tests.UnderlagTests()
        fixture.setUp()
        fake = import_tests.GitHubFake(self)
        def request(host, path, headers, maximum, **kwargs):
            if '/commits?' not in path:
                return fake(host, path, headers, maximum, **kwargs)
            wire = _wire(payload or b'', len(payload or b'') if length else None)
            wire = wire.replace(b'200 OK', str(status).encode() + b' Synthetic')
            connection = _WireConnection(wire)
            if timeout:
                connection.request = lambda *a, **kw: (_ for _ in ()).throw(TimeoutError('SECRET_REMOTE_TEXT'))
            with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
                 patch('cloud.preview_http._PinnedTLS', return_value=connection):
                try:
                    return bounded_infrastructure_request(host, path, headers, maximum, **kwargs)
                finally:
                    self.assertTrue(connection.closed)
        result = provision.run_underlag_one(run_id=9, rpc=fixture.rpc,
            github_token=lambda job: 'synthetic-key', storage=lambda path: fixture.owner_file, request=request)
        sent = next(a['p_result'] for n, a in fixture.sent if n == 'zeus_projekt_underlag_klar')
        self.assertEqual(sent['status'], 'blockerad')
        self.assertNotIn('atgard', sent)
        self.assertNotIn('SECRET_REMOTE_TEXT', json.dumps([result, sent]))
        return result, sent

    def test_oversized_content_length_has_fixed_reason_in_queue_and_kind_in_receipt(self):
        result, sent = self.run_failure(payload=b'SECRET_REMOTE_TEXT' * 70000)
        self.assertEqual(result['felklass'], 'for_stort_svar')
        self.assertEqual(sent['code'], 'configuration')
        self.assertTrue(sent['orsak'].startswith('for_stort_svar:'))

    def test_oversized_close_delimited_body_has_same_classification(self):
        result, sent = self.run_failure(payload=b'SECRET_REMOTE_TEXT' * 70000, length=False)
        self.assertEqual(result['felklass'], 'for_stort_svar')

    def test_timeout_has_safe_reason_and_preserves_transport_retry_class(self):
        result, sent = self.run_failure(timeout=True)
        self.assertEqual((result['felklass'], sent['code']), ('timeout', 'transport'))
        self.assertTrue(sent['orsak'].startswith('timeout:'))

    def test_bad_json_is_configuration_not_network_failure(self):
        result, sent = self.run_failure(payload=b'{SECRET_REMOTE_TEXT')
        self.assertEqual((result['felklass'], sent['code']), ('json', 'configuration'))
        self.assertTrue(sent['orsak'].startswith('json:'))

    def test_invalid_json_http_error_keeps_status_classification(self):
        result, sent = self.run_failure(payload=b'<SECRET_REMOTE_TEXT>', status=503)
        self.assertEqual((result['felklass'], sent['code']), ('http_status', 'unavailable'))
        self.assertIn('503', sent['orsak'])

    def test_http_json_error_never_persists_provider_message(self):
        result, sent = self.run_failure(payload=b'{"message":"SECRET_REMOTE_TEXT"}', status=429)
        self.assertEqual((result['felklass'], sent['code']), ('http_status', 'quota'))

    def test_injected_transport_cannot_bypass_byte_limit(self):
        for raw in (b'[]' * 40000, bytearray(b'[]' * 40000)):
            with self.subTest(type=type(raw).__name__):
                api = provision.API('github', 'synthetic', lambda *a, **kw: (200, raw))
                with self.assertRaises(provision.Blocked) as error:
                    api.call('/repos/synthetic/demo/commits')
                self.assertEqual(error.exception.kind, 'for_stort_svar')

    def test_main_logs_safe_fixed_classification(self):
        output = io.StringIO()
        env = {'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus', 'GITHUB_REF': 'refs/heads/main', 'GITHUB_RUN_ID': '9'}
        with patch.dict(os.environ, env), patch.object(provision, 'CloudRPC'), \
             patch.object(provision, 'run_one', return_value={'status': 'tom_ko'}), \
             patch.object(provision, 'run_planrepo_one', return_value=None), \
             patch.object(provision, 'run_underlag_one', side_effect=[
                 {'status': 'blockerad', 'felklass': 'for_stort_svar'}, {'status': 'tom_ko'}]), \
             contextlib.redirect_stdout(output):
            self.assertEqual(provision.main(), 0)
        rows = [json.loads(row) for row in output.getvalue().splitlines()]
        self.assertIn({'underlag': 'blockerad', 'felklass': 'for_stort_svar'}, rows)

    def test_planrepo_failure_stops_its_batch_and_leaves_underlag_running(self):
        env = {'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus', 'GITHUB_REF': 'refs/heads/main', 'GITHUB_RUN_ID': '9'}
        for earlier_responses in ([], [None]):
            with self.subTest(during_followup=bool(earlier_responses)):
                output = io.StringIO()
                with patch.dict(os.environ, env), patch.object(provision, 'CloudRPC') as make_rpc, \
                     patch.object(provision, 'run_one', return_value={'status': 'tom_ko'}), \
                     patch.object(provision, 'run_tjanst_env_one', return_value={'status': 'tom_ko'}), \
                     patch.object(provision, 'run_underlag_one', return_value={'status': 'tom_ko'}) as underlag, \
                     contextlib.redirect_stdout(output):
                    rpc = make_rpc.return_value
                    rpc.side_effect = [*earlier_responses, provision.DatabaseDenied('SECRET_REMOTE_TEXT')]
                    self.assertEqual(provision.main(), 1)

                rpc_names = [call.args[0] for call in rpc.call_args_list]
                expected = ['zeus_planrepo_ta_383']
                if earlier_responses:
                    expected.append('zeus_planrepo_forlagg_383')
                self.assertEqual(rpc_names, expected)
                underlag.assert_called_once()
                self.assertNotIn('SECRET_REMOTE_TEXT', output.getvalue())
                rows = [json.loads(row) for row in output.getvalue().splitlines()]
                self.assertEqual(rows[-2:], [
                    {'planrepo': 'oklar', 'code': 'infrastructure_transport_or_configuration'},
                    {'underlag': 'tom_ko'},
                ])
