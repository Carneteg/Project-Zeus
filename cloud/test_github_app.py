"""186: GitHub App installation token for the projects' own organisation."""
import base64
import json
import subprocess
import tempfile
import os
import unittest

from cloud.github_app import (AppTokenError, DISPATCH_PERMISSIONS, SJALV_PERMISSIONS, app_jwt, installation_token,
                              installation_token_dispatch)

KEY = '-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n'


def fake_sign(message, key):
    assert key == KEY
    return b's' * 256


class GitHubAppTests(unittest.TestCase):
    def setUp(self):
        self.calls = []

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

    def test_dispatch_token_only_for_project_zeus_with_actions_write(self):
        """242: starterna i Carneteg/Project-Zeus. Bara Actions: write och Metadata: read, bara det repot."""
        calls = []

        def request(host, path, headers, maximum, *, method='GET', body=None):
            calls.append((host, path, method, json.loads(body) if body else None))
            self.assertTrue(headers['Authorization'].startswith('Bearer ey'))
            if path == '/repos/Carneteg/Project-Zeus/installation':
                return 200, json.dumps({'id': 77, 'account': {'login': 'Carneteg'}}).encode()
            if path == '/app/installations/77/access_tokens':
                return 201, json.dumps({'token': 'ghs_' + 'd' * 36}).encode()
            return 404, b'{}'
        token = installation_token_dispatch('12345', KEY, request=request, sign=fake_sign, now=1000)
        self.assertEqual(token, 'ghs_' + 'd' * 36)
        self.assertEqual([c[1] for c in calls], ['/repos/Carneteg/Project-Zeus/installation',
                                                 '/app/installations/77/access_tokens'])
        self.assertEqual(calls[1][3], {'permissions': {'actions': 'write', 'metadata': 'read'},
                                       'repositories': ['Project-Zeus']})
        self.assertEqual(DISPATCH_PERMISSIONS, {'actions': 'write', 'metadata': 'read'})
        # Självbygget får aldrig Actions.
        self.assertNotIn('actions', SJALV_PERMISSIONS)

    def test_dispatch_token_refused_when_app_lacks_actions_or_wrong_account(self):
        for inst, tok in (((200, {'id': 77, 'account': {'login': 'zeus-projekt'}}), None),
                          ((200, {'id': 77, 'account': {'login': 'Carneteg'}}), (422, {'message': 'permissions ghs_x'})),
                          ((404, {}), None)):
            def request(host, path, headers, maximum, *, method='GET', body=None, inst=inst, tok=tok):
                if path.endswith('/installation'):
                    return inst[0], json.dumps(inst[1]).encode()
                return tok[0], json.dumps(tok[1]).encode()
            with self.subTest(inst=inst), self.assertRaises(AppTokenError) as e:
                installation_token_dispatch('12345', KEY, request=request, sign=fake_sign)
            self.assertEqual(str(e.exception), 'installation')
            self.assertIsNone(e.exception.__cause__)
        with self.assertRaises(AppTokenError):
            installation_token_dispatch('x', KEY, request=self.request, sign=fake_sign)
        self.assertFalse(self.calls)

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
