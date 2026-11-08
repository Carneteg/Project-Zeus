import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('readback_activate', ROOT / 'scripts/readback_activate.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
ENV = {'GITHUB_REPOSITORY': m.REPO, 'GITHUB_REF': 'refs/heads/main', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
       'GITHUB_SHA': 'a' * 40, 'ZEUS_RELEASE_GITHUB_TOKEN': 'github-only', 'SUPABASE_ACCESS_TOKEN': 'supabase-only'}


class Release(unittest.TestCase):
    def sender(self, changes=None):
        self.calls = []
        responses = {
            m.GH + m.ENV_PATH: (200, {'name': 'zeus-readback', 'deployment_branch_policy':
                {'protected_branches': False, 'custom_branch_policies': True}}),
            m.GH + m.ENV_PATH + '/deployment-branch-policies?per_page=100':
                (200, {'total_count': 1, 'branch_policies': [{'name': 'main', 'type': 'branch'}]}),
            m.GH + m.ENV_PATH + '/secrets?per_page=100': (200, {'total_count': 0, 'secrets': []}),
            m.SB + '/database/migrations': (200, [{'name': '267_drift_laskvitto'}]),
            m.SB + '/functions/drift-lasare': (200, {'verify_jwt': False, 'status': 'ACTIVE'}),
            m.SB + '/secrets': (201, None), m.EDGE: (401, {'error': 'unauthorized'})}
        responses.update(changes or {})
        def send(url, method, token=None, data=None):
            self.calls.append((url, method, token, data))
            self.assertEqual(token, 'github-only' if url.startswith(m.GH) else 'supabase-only' if url.startswith(m.SB) else None)
            self.assertIn(url, responses)
            return responses[url]
        return send

    def test_credentials_never_cross_services_and_only_activation_flag_is_written(self):
        m.activate('enable', ENV, self.sender())
        writes = [c for c in self.calls if c[1] != 'GET']
        self.assertEqual(writes, [(m.SB + '/secrets', 'POST', 'supabase-only',
            [{'name': 'ZEUS_READBACK_ENABLED', 'value': '1'}]), (m.EDGE, 'POST', None, {})])

    def test_new_environment_is_created_with_only_the_main_branch_and_no_secrets(self):
        base = self.sender()
        created = []
        def send(url, method, token=None, data=None):
            if url == m.GH + m.ENV_PATH and method == 'GET' and not created:
                return 404, {}
            if method == 'PUT':
                self.assertEqual(url, m.GH + m.ENV_PATH)
                self.assertEqual(data, {'deployment_branch_policy': {'protected_branches': False, 'custom_branch_policies': True}})
                created.append('environment')
                return 200, {}
            if method == 'POST':
                self.assertEqual(url, m.GH + m.ENV_PATH + '/deployment-branch-policies')
                self.assertEqual(data, {'name': 'main', 'type': 'branch'})
                created.append('main')
                return 201, {}
            return base(url, method, token, data)
        m.activate('configure', ENV, send)
        self.assertEqual(created, ['environment', 'main'])

    def test_untrusted_workflow_context_stops_before_any_network(self):
        for patch in [{'GITHUB_REF': 'refs/pull/1/merge'}, {'GITHUB_REPOSITORY': 'other/repo'},
                      {'GITHUB_EVENT_NAME': 'push'}, {'GITHUB_SHA': 'main'}]:
            with self.assertRaises(m.ReleaseError):
                m.activate('enable', {**ENV, **patch}, lambda *_a: self.fail('network'))

    def test_missing_migration_or_wrong_function_prevents_activation(self):
        for url, data in [(m.SB + '/database/migrations', []),
                (m.SB + '/functions/drift-lasare', {'verify_jwt': True, 'status': 'ACTIVE'})]:
            with self.assertRaises(m.ReleaseError):
                m.activate('enable', ENV, self.sender({url: (200, data)}))
            self.assertTrue(all(c[1] == 'GET' for c in self.calls))

    def test_environment_with_extra_branch_or_secret_is_refused_without_changes(self):
        for url, value in [(m.GH + m.ENV_PATH + '/deployment-branch-policies?per_page=100',
                {'total_count': 2, 'branch_policies': [{'name': 'main'}, {'name': '*'}]}),
                (m.GH + m.ENV_PATH + '/secrets?per_page=100', {'total_count': 1, 'secrets': [{'name': 'DB_KEY'}]})]:
            with self.assertRaises(m.ReleaseError):
                m.activate('configure', ENV, self.sender({url: (200, value)}))
            self.assertTrue(all(c[1] == 'GET' for c in self.calls))

    def test_probe_wait_does_not_repeat_the_flag_write(self):
        send = self.sender()
        probes = []
        def delayed(url, *args):
            if url == m.EDGE:
                probes.append(1)
                if len(probes) < 3:
                    return 503, {}
            return send(url, *args)
        m.activate('enable', ENV, delayed, pause=lambda _: None)
        self.assertEqual(len(probes), 3)
        self.assertEqual(sum(c[0] == m.SB + '/secrets' for c in self.calls), 1)

    def test_release_workflow_keeps_credentials_in_separate_environments(self):
        source = (ROOT / '.github/workflows/zeus-readback-activate.yml').read_text()
        configure, enable = source.split('  enable:\n')
        self.assertIn('environment: zeus-cloud', configure)
        self.assertNotIn('SUPABASE_ACCESS_TOKEN', configure)
        self.assertIn('environment: zeus-drift', enable)
        self.assertNotIn('ZEUS_PRODUKTER_TOKEN', enable)
        self.assertNotIn('id-token: write', source)
        self.assertNotIn('pull_request', source)
        self.assertNotIn('secrets: inherit', source)
