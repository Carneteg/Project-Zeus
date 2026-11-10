"""Livepubliceringen av typ 'zeus' pushar med en installationstoken från appen Zeus byggare.

Prövar: exakt repo Carneteg/Project-Zeus och bara Contents write + Metadata read; tokenen återkallas
också när publiceringen fallerar; saknat app-id eller saknad nyckel ger PublicationPending (exit 75)
som förut; tokenen syns aldrig i utdata; 'projekt' använder ZEUS_PRODUKTER_TOKEN oförändrat.
"""
import contextlib
import io
import json
import os
from pathlib import Path
import sys
import types
import unittest
from unittest import mock

from cloud import github_app, live_pipeline
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import PublicationRejected, _path

ROOT = Path(__file__).resolve().parents[1]
KEY = '-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n'
TOKEN = 'ghs_' + 'S3cr3tT0k3n' * 4
REAL_SJALV = github_app.installation_token_sjalv
WORKER = '22222222-2222-4222-8222-222222222222'
TRUSTED = {'typ': 'zeus', 'build_id': '33333333-3333-4333-8333-333333333333',
           'task_id': '44444444-4444-4444-8444-444444444444', 'run_id': 901, 'run_attempt': 1}


class FakeGitHub:
    """Svarar som GitHub på installationsuppslaget, tokenbegäran och återkallandet."""

    def __init__(self, revoke_status=204):
        self.calls, self.revoked, self.revoke_status = [], [], revoke_status

    def request(self, host, path, headers, maximum, *, method='GET', body=None):
        self.calls.append((host, path, method, json.loads(body) if body else None))
        if path == '/repos/Carneteg/Project-Zeus/installation':
            return 200, json.dumps({'id': 77, 'account': {'login': 'Carneteg'}}).encode()
        if path == '/app/installations/77/access_tokens':
            return 201, json.dumps({'token': TOKEN}).encode()
        return 404, b'{}'

    def issue(self, app_id, key, *, permissions=None):
        return REAL_SJALV(app_id, key, permissions=permissions, request=self.request,
                          sign=lambda m, k: b's' * 256)

    def revoke(self, token):
        self.revoked.append(token)
        return self.revoke_status == 204


def env(**extra):
    base = {'ZEUS_BYGGARE_APP_ID': '5564107', 'ZEUS_BYGGARE_APP_KEY': KEY}
    base.update(extra)
    return base


def live(fake, publish, environ):
    with mock.patch('cloud.live_pipeline.publication_inputs', return_value=({}, {}, dict(TRUSTED))), \
            mock.patch('cloud.live_pipeline.TrustedPorts'):
        return live_pipeline.publish_live(
            repos={'zeus': '/tmp/zeus.git', 'projekt': '/tmp/products.git'}, artifact='a', results='b',
            source_run=901, source_attempt=1, worker_id=WORKER, owner_run=901, owner_attempt=1, rpc=None,
            git_tokens={'zeus': lambda: live_pipeline.zeus_app_token(environ, issue=fake.issue, revoke=fake.revoke),
                        'projekt': 'products-token'},
            vercel_token='v', publish_operation=publish)


class ZeusAppToken(unittest.TestCase):
    def test_exakt_repo_och_minsta_rattigheter_begars(self):
        fake, seen = FakeGitHub(), []
        result = live(fake, lambda **kw: seen.append(kw['git_token']) or {'stage': 'ok'}, env())
        self.assertEqual(result, {'stage': 'ok'})
        self.assertEqual(seen, [TOKEN])
        self.assertEqual([(c[1], c[2]) for c in fake.calls],
                         [('/repos/Carneteg/Project-Zeus/installation', 'GET'),
                          ('/app/installations/77/access_tokens', 'POST')])
        self.assertEqual(fake.calls[1][3], {'permissions': {'contents': 'write', 'metadata': 'read'},
                                            'repositories': ['Project-Zeus']})
        self.assertNotIn('workflows', github_app.LIVE_PUSH_PERMISSIONS)
        self.assertEqual(fake.revoked, [TOKEN])

    def test_token_aterkallas_ocksa_nar_publiceringen_fallerar(self):
        for error in (PublicationPending('x'), PublicationRejected('x'), RuntimeError('boom')):
            fake = FakeGitHub()

            def publish(**kw):
                raise error
            with self.subTest(error=type(error).__name__), self.assertRaises(type(error)):
                live(fake, publish, env())
            self.assertEqual(fake.revoked, [TOKEN])

    def test_saknat_app_id_eller_nyckel_ger_pending_utan_anrop(self):
        for environ in ({}, env(ZEUS_BYGGARE_APP_ID=''), env(ZEUS_BYGGARE_APP_KEY=''),
                        env(ZEUS_BYGGARE_APP_ID='  '), {'ZEUS_BYGGARE_APP_ID': '5564107'}):
            fake, publish = FakeGitHub(), mock.Mock()
            with self.subTest(environ=sorted(environ)), self.assertRaises(PublicationPending):
                live(fake, publish, environ)
            self.assertEqual(fake.calls, [])
            publish.assert_not_called()

    def test_nekad_token_ger_pending_och_ingen_publicering(self):
        fake, publish = FakeGitHub(), mock.Mock()
        fake.request = lambda *a, **k: (403, b'{"message":"denied"}')
        with self.assertRaises(PublicationPending):
            live(fake, publish, env())
        publish.assert_not_called()
        self.assertEqual(fake.revoked, [])

    def test_projekt_anvander_produkttoken_oforandrat(self):
        seen = []
        with mock.patch('cloud.live_pipeline.publication_inputs',
                        return_value=({}, {}, {**TRUSTED, 'typ': 'projekt'})), \
                mock.patch('cloud.live_pipeline.TrustedPorts'):
            live_pipeline.publish_live(repos={'projekt': '/tmp/p.git'}, artifact='a', results='b', source_run=1,
                source_attempt=1, worker_id=WORKER, owner_run=1, owner_attempt=1, rpc=None,
                git_tokens={'zeus': mock.Mock(side_effect=AssertionError), 'projekt': 'products-token'},
                vercel_token='v', publish_operation=lambda **kw: seen.append(kw['git_token']))
        self.assertEqual(seen, ['products-token'])


class Revoke(unittest.TestCase):
    def test_delete_installation_token_med_tokenen_i_huvudet(self):
        with mock.patch('cloud.github_app._bounded_request', return_value=(204, b'')) as transport:
            self.assertTrue(github_app.revoke_installation_token(TOKEN))
        args, kwargs = transport.call_args
        self.assertEqual(args[:2], ('api.github.com', '/installation/token'))
        self.assertEqual((kwargs['method'], kwargs['methods'], kwargs['body']), ('DELETE', ('DELETE',), None))
        self.assertEqual(args[2]['Authorization'], 'token ' + TOKEN)

    def test_misslyckat_aterkallande_kastar_aldrig(self):
        for effect in (PublicationPending('x'), RuntimeError(TOKEN)):
            with mock.patch('cloud.github_app._bounded_request', side_effect=effect):
                self.assertFalse(github_app.revoke_installation_token(TOKEN))
        with mock.patch('cloud.github_app._bounded_request', return_value=(401, b'')):
            self.assertFalse(github_app.revoke_installation_token(TOKEN))
        self.assertFalse(github_app.revoke_installation_token(''))


class MainOutput(unittest.TestCase):
    ENV = {'GITHUB_REPOSITORY': 'Carneteg/Project-Zeus', 'GITHUB_REF': 'refs/heads/main',
           'GITHUB_RUN_ID': '901', 'GITHUB_RUN_ATTEMPT': '1', 'ZEUS_WORKER_ID': WORKER,
           'SUPABASE_SERVICE_ROLE_KEY': 'synthetic-db', 'ZEUS_PRODUKTER_TOKEN': 'products-token', **env()}

    def run_main(self, publish, environ=None, revoke_status=204):
        fake = FakeGitHub(revoke_status)
        runtime = types.SimpleNamespace(EXECUTION_APPROVED=True, SPLIT_BUILD_READY=True)
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, environ if environ is not None else self.ENV, clear=True), \
                mock.patch.dict(sys.modules, {'cloud_runtime': runtime}), \
                mock.patch('cloud.live_pipeline.CloudRPC'), mock.patch('cloud.live_pipeline.VercelKeys'), \
                mock.patch('cloud.live_pipeline.TrustedPorts'), \
                mock.patch('cloud.live_pipeline.publication_inputs', return_value=({}, {}, dict(TRUSTED))), \
                mock.patch.dict(live_pipeline.publish_live.__kwdefaults__, {'publish_operation': publish}), \
                mock.patch('cloud.github_app.installation_token_sjalv', fake.issue), \
                mock.patch('cloud.github_app.revoke_installation_token', fake.revoke), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            # Den riktiga installation_token_sjalv, med falsk transport och signatur.
            code = live_pipeline.main(['publish', '--artifact', 'a', '--results', 'b', '--zeus-repo', 'z'])
        return code, out.getvalue() + err.getvalue(), fake

    def test_token_syns_aldrig_i_utdata(self):
        cases = [(lambda **kw: {'stage': 'published'}, 0),
                 (mock.Mock(side_effect=RuntimeError('push failed for ' + TOKEN)), 75),
                 (mock.Mock(side_effect=PublicationPending('token ' + TOKEN)), 75),
                 (mock.Mock(side_effect=PublicationRejected('token ' + TOKEN)), 1)]
        for publish, expected in cases:
            for revoke_status in (204, 500):
                with self.subTest(expected=expected, revoke=revoke_status):
                    code, output, fake = self.run_main(publish, revoke_status=revoke_status)
                    self.assertEqual(code, expected)
                    self.assertNotIn(TOKEN, output)
                    self.assertNotIn('S3cr3t', output)
                    self.assertEqual(fake.revoked, [TOKEN])

    def test_saknad_nyckel_ger_pending_som_forut(self):
        environ = {k: v for k, v in self.ENV.items() if k != 'ZEUS_BYGGARE_APP_KEY'}
        publish = mock.Mock()
        code, output, fake = self.run_main(publish, environ)
        self.assertEqual(code, 75)
        self.assertEqual(json.loads(output.strip())['stage'], 'pending')
        publish.assert_not_called()
        self.assertEqual(fake.calls, [])


class WorkflowAndPolicy(unittest.TestCase):
    def test_publiceringssteget_far_appens_id_och_nyckel_och_ingen_gammal_token(self):
        text = (ROOT / '.github/workflows/zeus-build-live.yml').read_text()
        step = text.split('- name: Database-gated create-only publication and preview registration', 1)[1]
        step = step.split('\n  reconcile:', 1)[0]
        self.assertIn('ZEUS_BYGGARE_APP_ID: ${{ vars.ZEUS_BYGGARE_APP_ID }}', step)
        self.assertIn('ZEUS_BYGGARE_APP_KEY: ${{ secrets.ZEUS_BYGGARE_APP_KEY }}', step)
        self.assertIn('ZEUS_PRODUKTER_TOKEN: ${{ secrets.ZEUS_PRODUKTER_TOKEN }}', step)
        old = 'ZEUS_PUBLISH_' + 'GIT_TOKEN'
        for path in ('.github/workflows/zeus-build-live.yml', 'cloud/live_pipeline.py'):
            self.assertNotIn(old, (ROOT / path).read_text())

    def test_push_som_ror_workflows_nekas(self):
        # Valideringen nekar dolda sökvägar i en Zeus-publicering; tokenen saknar dessutom Workflows.
        for raw in (b'.github/workflows/x.yml', b'.github/CODEOWNERS', b'a/.github/workflows/x.yml'):
            with self.subTest(path=raw), self.assertRaises(PublicationRejected):
                _path(raw)
        self.assertEqual(set(github_app.LIVE_PUSH_PERMISSIONS), {'contents', 'metadata'})


if __name__ == '__main__':
    unittest.main()
