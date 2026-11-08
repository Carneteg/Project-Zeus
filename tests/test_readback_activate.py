import datetime as dt
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('readback_activate', ROOT / 'scripts/readback_activate.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
AUDIT = {'approved': True, 'owner': 'Carneteg', 'repository': m.REPO, 'environment': 'zeus-readback',
         'secret_count': 0, 'checked_at': dt.datetime.now(dt.timezone.utc).isoformat(),
         'read_workflow_sha256': hashlib.sha256((ROOT / '.github/workflows/zeus-readback.yml').read_bytes()).hexdigest()}
ENV = {'GITHUB_REPOSITORY': m.REPO, 'GITHUB_REF': 'refs/heads/main', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
       'GITHUB_ACTOR': 'Carneteg', 'GITHUB_ACTOR_ID': '83163288', 'GITHUB_TRIGGERING_ACTOR': 'Carneteg',
       'GITHUB_SHA': 'a' * 40, 'ZEUS_RELEASE_GITHUB_TOKEN': 'github-only', 'SUPABASE_ACCESS_TOKEN': 'supabase-only'}


class Release(unittest.TestCase):
    def activate(self, *args, **kwargs):
        kwargs.setdefault('audit', AUDIT)
        return m.activate(*args, **kwargs)

    def sender(self, changes=None):
        self.calls = []
        responses = {
            m.GH + m.ENV_PATH: (200, {'name': 'zeus-readback', 'deployment_branch_policy':
                {'protected_branches': False, 'custom_branch_policies': True}}),
            m.GH + m.ENV_PATH + '/deployment-branch-policies?per_page=100':
                (200, {'total_count': 1, 'branch_policies': [{'name': 'main', 'type': 'branch'}]}),
            m.SB + '/database/migrations': (200, [{'name': '267_drift_laskvitto'}]),
            m.SB + '/functions/drift-lasare': (200, {'verify_jwt': False, 'status': 'ACTIVE'}),
            m.SB + '/secrets': (201, None), m.EDGE: (401, {'error': 'unauthorized'})}
        responses.update(changes or {})
        def send(url, method, token=None, data=None):
            self.calls.append((url, method, token, data))
            if url == m.EDGE:
                self.assertIn(token, [None, m.INVALID_IDENTITY])
            else:
                self.assertEqual(token, 'github-only' if url.startswith(m.GH) else 'supabase-only')
            self.assertIn(url, responses)
            return responses[url]
        return send

    def test_credentials_never_cross_services_and_only_activation_flag_is_written(self):
        self.activate('enable', ENV, self.sender())
        writes = [c for c in self.calls if c[1] != 'GET']
        self.assertEqual(writes, [(m.SB + '/secrets', 'POST', 'supabase-only',
            [{'name': 'ZEUS_READBACK_ENABLED', 'value': '1'}]),
            (m.EDGE, 'POST', None, {}), (m.EDGE, 'POST', m.INVALID_IDENTITY, {})])
        self.assertTrue(all(c[1] == 'GET' for c in self.calls if c[0].startswith(m.GH)))

    def test_saved_owner_audit_uses_utf8_even_with_non_utf8_platform_default(self):
        read_text = Path.read_text
        def platform_read_text(path, encoding=None, errors=None):
            return read_text(path, encoding=encoding or 'ascii', errors=errors)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            audit_path = root / 'supabase/migrations/DRIFT_JA.json'
            audit_path.parent.mkdir(parents=True)
            owner_audit = {**AUDIT, 'notering': 'Ägarens godkännande för läsvägen'}
            audit_path.write_bytes(json.dumps({'readback_environment_audit': owner_audit},
                                            ensure_ascii=False).encode('utf-8'))
            workflow = root / '.github/workflows/zeus-readback.yml'
            workflow.parent.mkdir(parents=True)
            workflow.write_bytes((ROOT / '.github/workflows/zeus-readback.yml').read_bytes())
            verify_audit = m.verify_empty_environment_audit
            with patch.object(m, 'ROOT', root), patch.object(Path, 'read_text', platform_read_text), \
                    patch.object(m, 'verify_empty_environment_audit', wraps=verify_audit) as checked:
                m.activate('enable', ENV, self.sender())
                checked.assert_called_once_with(owner_audit)

    def test_secret_bearing_stale_or_unapproved_owner_audit_stops_before_network(self):
        for patch in [{'secret_count': 1}, {'secret_count': None}, {'approved': False},
                      {'checked_at': '2020-01-01T00:00:00Z'}, {'owner': 'other'},
                      {'read_workflow_sha256': 'f' * 64}]:
            with self.assertRaisesRegex(m.ReleaseError, '^empty_environment_owner_audit_required$'):
                self.activate('enable', ENV, lambda *_a: self.fail('network'), audit={**AUDIT, **patch})

    def test_untrusted_workflow_context_stops_before_any_network(self):
        for patch in [{'GITHUB_REF': 'refs/pull/1/merge'}, {'GITHUB_REPOSITORY': 'other/repo'},
                      {'GITHUB_EVENT_NAME': 'push'}, {'GITHUB_SHA': 'main'}, {'GITHUB_ACTOR': 'other'},
                      {'GITHUB_ACTOR_ID': '99'}, {'GITHUB_TRIGGERING_ACTOR': 'other'}]:
            with self.assertRaises(m.ReleaseError):
                self.activate('enable', {**ENV, **patch}, lambda *_a: self.fail('network'))
        with self.assertRaises(m.ReleaseError):
            self.activate('configure', ENV, lambda *_a: self.fail('no environment creation identity'))

    def test_missing_migration_or_wrong_function_prevents_activation(self):
        for url, data in [(m.SB + '/database/migrations', []),
                (m.SB + '/functions/drift-lasare', {'verify_jwt': True, 'status': 'ACTIVE'})]:
            with self.assertRaises(m.ReleaseError):
                self.activate('enable', ENV, self.sender({url: (200, data)}))
            self.assertTrue(all(c[1] == 'GET' for c in self.calls))

    def test_missing_or_mismatched_environment_is_refused_without_changes(self):
        for url, response in [(m.GH + m.ENV_PATH, (404, {})),
                (m.GH + m.ENV_PATH, (200, {'name': 'zeus-readback', 'deployment_branch_policy': None})),
                (m.GH + m.ENV_PATH + '/deployment-branch-policies?per_page=100',
                 (200, {'total_count': 2, 'branch_policies': [{'name': 'main'}, {'name': '*'}]}))]:
            with self.assertRaises(m.ReleaseError):
                self.activate('enable', ENV, self.sender({url: response}))
            self.assertTrue(all(c[1] == 'GET' for c in self.calls))

    def test_probe_wait_does_not_repeat_the_flag_write(self):
        send = self.sender()
        probes = []
        def delayed(url, method, token=None, data=None):
            if url == m.EDGE and token is None:
                probes.append(1)
                if len(probes) < 3:
                    return 503, {}
            return send(url, method, token, data)
        self.activate('enable', ENV, delayed, pause=lambda _: None)
        self.assertEqual(len(probes), 3)
        self.assertEqual(sum(c[0] == m.SB + '/secrets' for c in self.calls), 1)
        self.assertTrue(any(c[2] == m.INVALID_IDENTITY for c in self.calls))

    def test_accepting_a_supplied_invalid_identity_requests_disable_once(self):
        send = self.sender()
        def unsafe(url, method, token=None, data=None):
            if url == m.EDGE and token is not None:
                return 200, {}
            return send(url, method, token, data)
        with self.assertRaisesRegex(m.ReleaseError, 'invalid_identity_probe:invalid_identity_accepted:disable_requested'):
            self.activate('enable', ENV, unsafe)
        flags = [c[3][0]['value'] for c in self.calls if c[0] == m.SB + '/secrets']
        self.assertEqual(flags, ['1', '0'])

    def test_uncertain_enable_write_is_not_retried_and_requests_disable(self):
        send = self.sender()
        enables = []
        def uncertain(url, method, token=None, data=None):
            if url == m.SB + '/secrets' and data[0]['value'] == '1':
                enables.append(1)
                raise OSError('supabase-only')
            return send(url, method, token, data)
        with self.assertRaisesRegex(m.ReleaseError, '^enable_write:request_failed:disable_requested$'):
            self.activate('enable', ENV, uncertain)
        self.assertEqual(len(enables), 1)
        self.assertEqual([c[3][0]['value'] for c in self.calls if c[0] == m.SB + '/secrets'], ['0'])

    def test_disable_failure_keeps_original_safe_category_without_exception_secrets(self):
        send = self.sender()
        def broken(url, method, token=None, data=None):
            if url == m.EDGE and token is not None:
                return 200, {}
            if url == m.SB + '/secrets' and data[0]['value'] == '0':
                raise OSError('supabase-only')
            return send(url, method, token, data)
        with self.assertRaisesRegex(m.ReleaseError, '^invalid_identity_probe:invalid_identity_accepted:disable_unconfirmed$'):
            self.activate('enable', ENV, broken)

    def assert_workflow_boundaries(self, source):
        self.assertIn('actions: read', source)
        self.assertNotIn('actions: write', source)
        self.assertNotIn('ZEUS_PRODUKTER_TOKEN', source)
        self.assertNotIn('zeus-cloud', source)
        self.assertNotIn('id-token: write', source)
        self.assertNotIn('pull_request', source)
        self.assertNotIn('secrets: inherit', source)
        jobs = re.findall(r'(?ms)^  ([a-z_]+):\n(.*?)(?=^  [a-z_]+:\n|\Z)', source.split('jobs:\n', 1)[1])
        self.assertEqual([name for name, _ in jobs], ['enable'])
        for _, block in jobs:
            self.assertIn("if: github.ref == 'refs/heads/main' && github.repository == 'Carneteg/Project-Zeus'", block)
            self.assertIn("&& github.actor_id == '83163288' && github.triggering_actor == 'Carneteg'", block)
            self.assertIn('environment: zeus-drift', block)
            self.assertIn('ref: ${{ github.sha }}', block)
            self.assertIn('persist-credentials: false', block)
            self.assertRegex(block, r'actions/checkout@[a-f0-9]{40}')

    def test_release_workflow_has_exact_gates_and_no_environment_admin_identity(self):
        source = (ROOT / '.github/workflows/zeus-readback-activate.yml').read_text(encoding='utf-8')
        self.assert_workflow_boundaries(source)
        for fragment in ["if: github.ref == 'refs/heads/main' && github.repository == 'Carneteg/Project-Zeus'",
                         'persist-credentials: false', 'ref: ${{ github.sha }}',
                         "&& github.actor_id == '83163288' && github.triggering_actor == 'Carneteg'"]:
            with self.assertRaises(AssertionError):
                self.assert_workflow_boundaries(source.replace(fragment, '', 1))
