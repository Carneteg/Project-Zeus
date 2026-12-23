"""186: GitHub App installation token for the projects' own organisation."""
import base64
import contextlib
import http.client
import io
import json
import subprocess
import tempfile
import os
import unittest
from unittest import mock

from cloud import github_app
from cloud.github_app import (AppTokenError, GitHubSvaradeInte, app_jwt, installation_token, installation_token_import,
                              installation_token_sjalv)
from cloud.preview_http import PublicationPending, ResponseTooLarge, bounded_request

KEY = '-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n'


def fake_sign(message, key):
    assert key == KEY
    return b's' * 256


class GitHubAppTests(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.vantat = []
        sov = mock.patch.object(github_app.time, 'sleep', self.vantat.append)
        sov.start()
        self.addCleanup(sov.stop)

    def svar(self, *replies):
        """A scripted transport: each reply is returned or raised once, and every call is recorded."""
        pending = iter(replies)

        def request(host, path, headers, maximum, *, method='GET', body=None):
            self.calls.append((method, path))
            reply = next(pending)
            if isinstance(reply, BaseException):
                raise reply
            return reply
        return request

    def request(self, host, path, headers, maximum, *, method='GET', body=None):
        self.calls.append((host, path, method, json.loads(body) if body else None))
        self.assertTrue(headers['Authorization'].startswith('Bearer ey'))
        if path == '/orgs/zeus-projekt/installation':
            return 200, json.dumps({'id': 55, 'account': {'login': 'zeus-projekt'}}).encode()
        if path == '/app/installations/55/access_tokens':
            return 201, json.dumps({'token': 'ghs_' + 'x' * 36}).encode()
        return 404, b'{}'

    def test_jwt_is_short_lived_and_names_the_app(self):
        token = app_jwt('12345', KEY, now=1000, sign=fake_sign)
        header, payload, signature = token.split('.')
        claims = json.loads(base64.urlsafe_b64decode(payload + '=='))
        self.assertEqual(claims, {'iat': 940, 'exp': 1480, 'iss': '12345'})
        self.assertEqual(json.loads(base64.urlsafe_b64decode(header + '==')), {'alg': 'RS256', 'typ': 'JWT'})

    def test_token_for_the_projects_organisation_with_limited_permissions(self):
        token = installation_token('zeus-projekt', '12345', KEY, request=self.request, sign=fake_sign, now=1000)
        self.assertTrue(token.startswith('ghs_'))
        body = self.calls[-1][3]
        self.assertEqual(body['permissions'], {'administration': 'write', 'contents': 'write', 'workflows': 'write', 'metadata': 'read'})
        token = installation_token('zeus-projekt', '12345', KEY, permissions={'contents': 'write'},
                                   repositories=['poddar'], request=self.request, sign=fake_sign, now=1000)
        self.assertEqual(self.calls[-1][3], {'permissions': {'contents': 'write'}, 'repositories': ['poddar']})

    def test_carneteg_and_bad_input_are_refused_before_any_request(self):
        for org, app, key, perms in (('Carneteg', '1', KEY, None), ('carneteg', '1', KEY, None),
                                     ('zeus-projekt', 'x', KEY, None), ('zeus-projekt', '1', 'nyckel', None),
                                     ('zeus-projekt', '1', KEY, {'workflows': 'write'})):
            with self.subTest(org=org, app=app), self.assertRaises(AppTokenError):
                installation_token(org, app, key, permissions=perms, request=self.request, sign=fake_sign)
        self.assertFalse(self.calls)

    def test_installation_in_another_account_is_refused(self):
        def request(host, path, headers, maximum, *, method='GET', body=None):
            return 200, json.dumps({'id': 55, 'account': {'login': 'Carneteg'}}).encode()
        with self.assertRaises(AppTokenError):
            installation_token('zeus-projekt', '12345', KEY, request=request, sign=fake_sign)

    def test_errors_carry_no_key_or_token(self):
        def request(host, path, headers, maximum, *, method='GET', body=None):
            raise RuntimeError('provider said ' + headers['Authorization'])
        with self.assertRaises(AppTokenError) as e:
            installation_token('zeus-projekt', '12345', KEY, request=request, sign=fake_sign)
        self.assertNotIn('Bearer', str(e.exception))
        self.assertIsNone(e.exception.__cause__)

    def test_installation_diagnostics_are_specific_safe_and_keep_error_contract(self):
        secret = 'SENSITIVE-URL-KEY-TOKEN-RESPONSE'
        ok = json.dumps({'id': 55, 'account': {'login': 'zeus-projekt'}}).encode()
        cases = (
            ('lookup-404', [(404, secret.encode())], 'stage=lookup kind=http status=404'),
            ('lookup-malformed', [(200, secret.encode())], 'stage=lookup kind=response status=200'),
            ('token-403', [(200, ok), (403, secret.encode())], 'stage=token kind=http status=403'),
            ('lookup-timeout', [TimeoutError(secret)], 'stage=lookup kind=transport status=unknown'),
            ('token-timeout', [(200, ok), TimeoutError(secret)], 'stage=token kind=transport status=unknown'),
            ('token-malformed', [(200, ok), (201, secret.encode())], 'stage=token kind=response status=201'),
        )
        for name, replies, expected in cases:
            with self.subTest(case=name):
                pending = iter(replies)

                def request(*args, **kwargs):
                    response = next(pending)
                    if isinstance(response, Exception):
                        raise response
                    return response

                log = io.StringIO()
                with contextlib.redirect_stderr(log), self.assertRaises(AppTokenError) as e:
                    installation_token('zeus-projekt', '12345', KEY, request=request,
                                       sign=fake_sign, now=1000)
                self.assertEqual(str(e.exception), 'installation')
                self.assertIsNone(e.exception.__cause__)
                self.assertIn(expected, log.getvalue())
                for hidden in (secret, KEY, 'Bearer', 'api.github.com'):
                    self.assertNotIn(hidden, log.getvalue())

    def test_lookup_is_repeated_when_github_does_not_answer(self):
        # 23 december 2026: ett enda tappat svar stannade hela byggordern före första modellanropet.
        nere = PublicationPending('no reply')
        token = json.dumps({'token': 'ghs_' + 'x' * 36}).encode()
        for nr, (account, issue) in enumerate(self.alla_vagar()):
            ok = json.dumps({'id': 55, 'account': {'login': account}}).encode()
            for fel in (nere, (500, b''), (502, b''), (503, b''), (504, b'')):
                with self.subTest(vag=nr, fel=str(fel)), contextlib.redirect_stderr(io.StringIO()):
                    self.calls.clear()
                    self.vantat.clear()
                    self.assertTrue(issue(self.svar(fel, fel, fel, (200, ok), (201, token))).startswith('ghs_'))
                    self.assertEqual([m for m, _ in self.calls], ['GET'] * 4 + ['POST'])
                    self.assertEqual(self.vantat, [2, 5, 15])

    def test_lookup_gives_up_after_the_last_attempt_with_the_same_error(self):
        for fel, spar in ((PublicationPending('no reply'), 'kind=transport status=unknown'),
                          ((503, b''), 'kind=http status=503')):
            with self.subTest(spar=spar):
                self.calls.clear()
                log = io.StringIO()
                with contextlib.redirect_stderr(log), self.assertRaises(AppTokenError) as e:
                    installation_token('zeus-projekt', '1', KEY, request=self.svar(*[fel] * 9), sign=fake_sign)
                self.assertEqual(str(e.exception), 'installation')
                self.assertEqual(len(self.calls), 4)
                self.assertEqual(log.getvalue(), ('GitHub App installation: stage=lookup-retry ' + spar + '\n') * 3
                                 + 'GitHub App installation: stage=lookup ' + spar + '\n')

    def test_only_an_unanswered_lookup_is_marked_as_no_answer(self):
        # Databasen kör om en byggorder på det här beskedet. Ett nekande eller ett tappat nyckelsvar får aldrig ge det.
        nere, avbrott = PublicationPending('no reply'), PublicationPending('stopped')
        avbrott.__context__ = RuntimeError('SIGTERM')
        for nr, (account, issue) in enumerate(self.alla_vagar()):
            ok = json.dumps({'id': 55, 'account': {'login': account}}).encode()
            for name, replies, vantat in (
                    ('tyst', [nere] * 4, True), ('503', [(503, b'')] * 4, True), ('blandat', [nere, (502, b'')] * 2, True),
                    ('401', [(401, b'')], False), ('403', [(403, b'')], False), ('404', [(404, b'')], False),
                    ('nekad-efter-tystnad', [nere, (403, b'')], False), ('for-stort', [ResponseTooLarge()], False),
                    ('trasigt', [(200, b'x')], False), ('avbrott', [avbrott], False),
                    ('avbrott-sist', [nere] * 3 + [avbrott], False),
                    ('nyckel-503', [(200, ok), (503, b'')], False), ('nyckel-tyst', [(200, ok), nere], False)):
                with self.subTest(vag=nr, case=name), contextlib.redirect_stderr(io.StringIO()), \
                        self.assertRaises(AppTokenError) as e:
                    issue(self.svar(*replies))
                with self.subTest(vag=nr, case=name):
                    self.assertEqual(isinstance(e.exception, GitHubSvaradeInte), vantat)
                    self.assertEqual(str(e.exception), 'not_installed' if (nr, name) == (2, '404') else 'installation')

    def alla_vagar(self):
        """The three functions that issue a token, with the account their lookup must return."""
        kwargs = {'sign': fake_sign, 'now': 1000}
        return (
            ('zeus-projekt', lambda r: installation_token('zeus-projekt', '1', KEY, request=r, **kwargs)),
            ('Carneteg', lambda r: installation_token_sjalv('1', KEY, request=r, **kwargs)),
            ('Carneteg', lambda r: installation_token_import('Carneteg', 'Mingle', '1', KEY, request=r, **kwargs)))

    def test_refusals_oversized_replies_and_token_requests_are_never_repeated(self):
        for nr, (account, issue) in enumerate(self.alla_vagar()):
            ok = json.dumps({'id': 55, 'account': {'login': account}}).encode()
            for name, replies in (('401', [(401, b'')]), ('403', [(403, b'')]), ('404', [(404, b'')]),
                                  ('429', [(429, b'')]), ('oversized', [ResponseTooLarge()]),
                                  ('token-503', [(200, ok), (503, b'')]),
                                  ('token-lost', [(200, ok), PublicationPending('no reply')])):
                with self.subTest(vag=nr, case=name):
                    self.calls.clear()
                    with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(AppTokenError):
                        issue(self.svar(*replies))
                    self.assertEqual(len(self.calls), len(replies))
                    self.assertEqual(self.vantat, [])

    def test_the_real_transport_is_repeated_for_network_errors_but_never_for_an_interruption(self):
        # Molnets SIGTERM-hanterare kastar en vanlig Exception, och _bounded_request gör om den till
        # PublicationPending. Den får stoppa körningen; den är inte ett svar som uteblev.
        class Avbruten(Exception):
            pass

        dns = subprocess.CalledProcessError(1, 'dns')
        for fel, anrop in ((TimeoutError(), 4), (ConnectionResetError(), 4), (http.client.RemoteDisconnected(), 4),
                           (http.client.BadStatusLine('x'), 4), (ValueError('trasigt svar'), 4),
                           (dns, 4), (Avbruten(), 1)):
            for var in ('namnuppslag', 'anslutning', 'svar'):
                for nr, (_, issue) in enumerate(self.alla_vagar()):
                    with self.subTest(fel=type(fel).__name__, var=var, vag=nr), \
                            mock.patch('cloud.preview_http.subprocess.run') as run, \
                            mock.patch('cloud.preview_http._PinnedTLS') as tls, \
                            contextlib.redirect_stderr(io.StringIO()):
                        run.return_value.stdout = b'["140.82.121.6"]'
                        {'namnuppslag': run, 'anslutning': tls.return_value.request,
                         'svar': tls.return_value.getresponse}[var].side_effect = fel
                        with self.assertRaises(AppTokenError):
                            issue(bounded_request)
                        self.assertEqual(run.call_count, anrop)

    def test_an_interruption_while_waiting_stops_at_once(self):
        class Avbruten(Exception):
            pass

        with mock.patch.object(github_app.time, 'sleep', side_effect=Avbruten()), \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(AppTokenError):
            installation_token('zeus-projekt', '1', KEY, request=self.svar((503, b''), (200, b'')), sign=fake_sign)
        self.assertEqual(len(self.calls), 1)

    def test_diagnostic_stream_failure_preserves_error_but_not_baseexception(self):
        def request(*args, **kwargs):
            return 404, b'{}'

        class BrokenLog:
            def __init__(self, error):
                self.error = error

            def write(self, _message):
                raise self.error

        for error in (ValueError('closed'), OSError('broken'), RuntimeError('bad stream')):
            with self.subTest(error=type(error).__name__), mock.patch('sys.stderr', BrokenLog(error)):
                with self.assertRaises(AppTokenError) as caught:
                    installation_token('zeus-projekt', '12345', KEY, request=request,
                                       sign=fake_sign, now=1000)
                self.assertEqual(str(caught.exception), 'installation')
        with mock.patch('sys.stderr', BrokenLog(KeyboardInterrupt())):
            with self.assertRaises(KeyboardInterrupt):
                installation_token('zeus-projekt', '12345', KEY, request=request,
                                   sign=fake_sign, now=1000)

    def test_real_openssl_signature_verifies(self):
        with tempfile.TemporaryDirectory() as d:
            key = os.path.join(d, 'k.pem')
            subprocess.run(['openssl', 'genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:2048',
                            '-out', key], check=True, capture_output=True)
            with open(key) as handle:
                pem = handle.read()
            token = app_jwt('12345', pem, now=1000)
            unsigned, signature = token.rsplit('.', 1)
            pub = os.path.join(d, 'p.pem')
            subprocess.run(['openssl', 'pkey', '-in', key, '-pubout', '-out', pub], check=True, capture_output=True)
            sig = os.path.join(d, 's.bin')
            with open(sig, 'wb') as handle:
                handle.write(base64.urlsafe_b64decode(signature + '=='))
            out = subprocess.run(['openssl', 'dgst', '-sha256', '-verify', pub, '-signature', sig],
                                 input=unsigned.encode(), capture_output=True)
            self.assertEqual(out.returncode, 0, out.stdout + out.stderr)


if __name__ == '__main__':
    unittest.main()
