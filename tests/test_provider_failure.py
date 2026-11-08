"""Exercise the actual worker HTTP client without importing desktop/runtime dependencies."""
import ast
import io
import json
from pathlib import Path
import unittest
import urllib.error
import urllib.request
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
tree = ast.parse((ROOT / 'worker_v1_2.py').read_text())
nodes = [n for n in tree.body if isinstance(n, (ast.FunctionDef, ast.ClassDef))
         and n.name in ('_ns', 'vaxel_provider_error', 'VaxelClient')]
scope = {'json': json, 'urllib': __import__('urllib'), 'VAXEL_TIMEOUT_S': 420}
exec(compile(ast.Module(body=nodes, type_ignores=[]), str(ROOT / 'worker_v1_2.py'), 'exec'), scope)


def envelope(reason, status, investigation=True):
    return {'fel': 'leverantor_fel', 'meddelande': 'HTTP 502 rate_limited token-secret must not escape',
            'leverantorsfel': {'provider': 'mistral', 'model': 'mistral-small-2603',
                              'http_status': status, 'orsak': reason,
                              'byt_utredningsmodell': investigation}}


class ProviderFailureTests(unittest.TestCase):
    def client_error(self, body, status):
        client = scope['VaxelClient']('https://example.invalid', 'fake-key', 'zeus', 'task', 'skriva', 'test', 100)
        error = urllib.error.HTTPError('https://example.invalid', status, '', {},
                                      io.BytesIO(json.dumps(body).encode()))
        with patch('urllib.request.urlopen', side_effect=error) as call:
            with self.assertRaises(RuntimeError) as caught:
                client.create(messages=[], max_tokens=20)
            self.assertEqual(call.call_count, 1)
        self.assertEqual(client.total_sek, 0)
        return str(caught.exception)

    def test_locked_rate_limit_ends_attempt_without_transient_provider_prose(self):
        message = self.client_error(envelope('taktgrans', 429), 429)
        self.assertIn('utredning_modell_otillganglig (taktgrans)', message)
        for word in ('429', '502', 'rate_limited', 'token-secret'):
            self.assertNotIn(word, message)

    def test_locked_balance_and_key_refusals_end_the_attempt(self):
        for reason, status in [('saldo_slut', 402), ('saldo_slut', 429), ('fel_nyckel', 401), ('fel_nyckel', 403)]:
            with self.subTest(reason=reason, status=status):
                message = self.client_error(envelope(reason, status), 402 if reason == 'saldo_slut' else status)
                self.assertIn('utredning_modell_otillganglig', message)

    def test_ordinary_balance_is_not_retried_but_rate_limit_keeps_delayed_retry(self):
        self.assertIn('leverantor_saldo_slut', self.client_error(envelope('saldo_slut', 402, False), 402))
        message = self.client_error(envelope('taktgrans', 429, False), 429)
        self.assertIn('HTTP 429', message)
        self.assertNotIn('utredning_modell_otillganglig', message)

    def test_unknown_transport_error_is_not_relabelled_as_a_definite_refusal(self):
        message = self.client_error({'fel': 'leverantor_fel', 'meddelande': 'reservation behålls'}, 502)
        self.assertIn('HTTP 502', message)
        self.assertIn('reservation behålls', message)

    def test_malformed_or_mismatched_metadata_cannot_force_model_reselection(self):
        for body, status in [(envelope('taktgrans', 429), 502), (envelope([], 429), 429),
                             (envelope('saldo_slut', True), 402), (envelope('unknown', 402), 402),
                             (envelope('taktgrans', 503), 503), ([], 502)]:
            with self.subTest(body=body):
                self.assertIn('HTTP', self.client_error(body, status))
        body = envelope('taktgrans', 429)
        body['fel'] = 'budget_sparr'
        self.assertIn('budget_sparr', self.client_error(body, 402))


if __name__ == '__main__':
    unittest.main()
