"""Read-only deployment discovery and restart boundaries; no network or keys."""
import copy
import json
import unittest
from urllib.parse import parse_qs, urlsplit

from cloud.deployment_lookup import DeploymentLookup, MAX_RESPONSE, MAX_PAGES
from cloud.preview_flow import PreviewConfigurationError, verify_ready
from cloud.preview_http import VercelObserver
from cloud.preview_register import register_published
from cloud.publish_flow import PublicationPending

TASK = '11111111-1111-4111-8111-111111111111'
WORKER = '22222222-2222-4222-8222-222222222222'
PREVIEW = '33333333-3333-4333-8333-333333333333'
COMMIT = 'a'*40
REF = 'zeus/p-demo-123'
URL = 'https://demo-123.vercel.app'


class DeploymentTests(unittest.TestCase):
    def setUp(self):
        self.config = {'task_id': TASK, 'commit': COMMIT, 'ref': REF,
                       'team_id': 'team_demo', 'project_id': 'prj_demo',
                       'repo_id': 12345, 'root_directory': 'demo'}
        self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                       'pagination': {'next': None}}]
        self.metadata = {'id': 'dpl_demo', 'projectId': 'prj_demo',
                         'url': URL[8:], 'readyState': 'READY', 'target': None,
                         'gitSource': {'type': 'github', 'repoId': 12345,
                                       'sha': COMMIT, 'ref': REF},
                         'projectSettings': {'rootDirectory': 'demo'},
                         'env': {'SYNTHETIC_PRIVATE': 'must-not-escape'}}
        self.calls = []

    def get(self, host, path, headers, maximum):
        self.calls.append((host, path, copy.deepcopy(headers), maximum))
        self.assertEqual(host, 'api.vercel.com')
        self.assertEqual(maximum, MAX_RESPONSE)
        self.assertEqual(headers['Authorization'], 'Bearer synthetic-test-only')
        if path.startswith('/v7/deployments?'):
            data = self.pages.pop(0)
        elif path.startswith('/v13/deployments/'):
            data = self.metadata
        else:
            self.fail(path)
        return 200, json.dumps(data).encode()

    def client(self, pinned=None):
        return DeploymentLookup(token='synthetic-test-only', binding=self.config,
                                pinned=pinned, get=self.get)

    def lookup(self, client=None):
        return (client or self.client())(TASK, COMMIT, REF)

    def test_exact_filters_and_minimal_binding_without_metadata_secrets(self):
        result = self.lookup()
        self.assertEqual(result, {'task_id': TASK, 'commit': COMMIT, 'ref': REF,
            'team_id': 'team_demo', 'project_id': 'prj_demo', 'deployment_id': 'dpl_demo',
            'url': URL, 'allowed_hosts': [URL[8:]]})
        query = parse_qs(urlsplit(self.calls[0][1]).query)
        self.assertEqual(query, {'teamId': ['team_demo'], 'projectId': ['prj_demo'],
                                'branch': [REF], 'sha': [COMMIT], 'limit': ['20']})
        self.assertIn('withGitRepoInfo=true', self.calls[1][1])
        self.assertNotIn('must-not-escape', repr(result))
        self.assertNotIn('synthetic-test-only', repr(self.client()))

    def test_lookup_rejects_another_task_commit_or_ref_before_network(self):
        client = self.client()
        for args in [(WORKER, COMMIT, REF), (TASK, 'b'*40, REF), (TASK, COMMIT, 'main')]:
            with self.assertRaises(PreviewConfigurationError):
                client(*args)
        self.assertFalse(self.calls)

    def test_bad_configuration_or_header_injection_is_rejected(self):
        for key, value in [('task_id', 'bad'), ('commit', 'main'), ('ref', 'main'),
                           ('team_id', '../team'), ('project_id', 'prj_a?bad=1'),
                           ('repo_id', True), ('repo_id', '0'),
                           ('root_directory', '../demo'), ('root_directory', 'demo/.git'),
                           ('root_directory', '')]:
            config = {**self.config, key: value}
            with self.subTest(key=key, value=value), self.assertRaises(PreviewConfigurationError):
                DeploymentLookup(token='synthetic', binding=config, get=self.get)
        for token in ['', 'bad\r\nheader', 'å', 'value with space']:
            with self.assertRaises(PreviewConfigurationError):
                DeploymentLookup(token=token, binding=self.config, get=self.get)
        self.assertFalse(self.calls)

    def test_wrong_project_repo_branch_commit_root_or_nonpreview_is_pending(self):
        changes = [('projectId', 'prj_other'), ('readyState', 'BUILDING'),
                   ('target', 'production'), ('deleted', 123),
                   ('gitSource', {'type': 'github', 'repoId': 99, 'sha': COMMIT, 'ref': REF}),
                   ('gitSource', {'type': 'github', 'repoId': 12345, 'sha': 'b'*40, 'ref': REF}),
                   ('gitSource', {'type': 'github', 'repoId': 12345, 'sha': COMMIT, 'ref': 'main'}),
                   ('gitSource', {'type': 'gitlab', 'repoId': 12345, 'sha': COMMIT, 'ref': REF}),
                   ('projectSettings', {'rootDirectory': 'other'})]
        original = copy.deepcopy(self.metadata)
        for key, value in changes:
            with self.subTest(key=key, value=value):
                self.metadata = {**original, key: value}
                self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                               'pagination': {'next': None}}]
                with self.assertRaises(PublicationPending):
                    self.lookup()

    def test_missing_required_metadata_fails_closed(self):
        for key in ['gitSource', 'projectSettings', 'target', 'projectId', 'url', 'id']:
            original = self.metadata.pop(key)
            self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                           'pagination': {'next': None}}]
            with self.subTest(key=key), self.assertRaises(PublicationPending):
                self.lookup()
            self.metadata[key] = original

    def test_null_repository_root_and_numeric_repo_string_are_supported(self):
        self.config['root_directory'] = None
        self.metadata['projectSettings']['rootDirectory'] = None
        self.metadata['gitSource']['repoId'] = '12345'
        self.assertEqual(self.lookup()['url'], URL)

    def test_unsafe_host_never_reaches_product(self):
        for host in ['localhost', '127.0.0.1', 'evil.example', 'x.vercel.app.evil.example',
                     'x.vercel.app/path', 'x.vercel.app:443', 'x@x.vercel.app',
                     'sub.x.vercel.app', '-bad.vercel.app', 'bad-.vercel.app', 'UPPER.vercel.app']:
            self.metadata['url'] = host
            self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                           'pagination': {'next': None}}]
            with self.subTest(host=host), self.assertRaises(PublicationPending):
                self.lookup()

    def test_no_candidate_is_pending_and_does_not_fetch_detail(self):
        self.pages = [{'deployments': [], 'pagination': {'next': None}}]
        with self.assertRaises(PublicationPending):
            self.lookup()
        self.assertEqual(len(self.calls), 1)

    def test_multiple_candidates_do_not_choose_latest_or_first(self):
        self.pages[0]['deployments'].append({'uid': 'dpl_second', 'projectId': 'prj_demo'})
        with self.assertRaises(PublicationPending):
            self.lookup()
        self.assertEqual(len(self.calls), 1)

    def test_pagination_is_completed_before_selecting_unique_candidate(self):
        self.pages[0]['pagination']['next'] = 123456
        self.pages.append({'deployments': [], 'pagination': {'next': None}})
        result = self.lookup()
        self.assertEqual(result['deployment_id'], 'dpl_demo')
        self.assertIn('until=123456', self.calls[1][1])
        self.assertEqual(len(self.calls), 3)

    def test_second_page_candidate_is_ambiguous(self):
        self.pages[0]['pagination']['next'] = 123456
        self.pages.append({'deployments': [{'uid': 'dpl_second', 'projectId': 'prj_demo'}],
                           'pagination': {'next': None}})
        with self.assertRaises(PublicationPending):
            self.lookup()
        self.assertEqual(len(self.calls), 2)

    def test_bad_or_unbounded_pagination_is_pending(self):
        for cursor in [True, 'https://evil.example', 0, -1]:
            self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                           'pagination': {'next': cursor}}]
            with self.subTest(cursor=cursor), self.assertRaises(PublicationPending):
                self.lookup()
        self.calls.clear()
        self.pages = [{'deployments': [{'uid': 'dpl_n' + str(i), 'projectId': 'prj_demo'}],
                       'pagination': {'next': 1000-i}} for i in range(MAX_PAGES)]
        with self.assertRaises(PublicationPending):
            self.lookup()
        self.assertEqual(len(self.calls), MAX_PAGES)

    def test_repeated_cursor_duplicate_ids_and_wrong_project_fail_closed(self):
        for second in [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                        'pagination': {'next': None}},
                       {'deployments': [{'uid': 'dpl_second', 'projectId': 'prj_demo'}],
                        'pagination': {'next': 1000}}]:
            self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_demo'}],
                           'pagination': {'next': 1000}}, second]
            with self.assertRaises(PublicationPending):
                self.lookup()
        self.pages = [{'deployments': [{'uid': 'dpl_demo', 'projectId': 'prj_other'}],
                       'pagination': {'next': None}}]
        with self.assertRaises(PublicationPending):
            self.lookup()

    def test_auth_transient_redirect_and_raw_errors_are_sanitized_without_retry(self):
        for status in [401, 403, 302, 429, 500]:
            calls = []
            def error(*args):
                calls.append(args)
                return status, b'{"error":"must-not-escape"}'
            client = DeploymentLookup(token='synthetic', binding=self.config, get=error)
            with self.assertRaises(PublicationPending) as caught:
                self.lookup(client)
            self.assertNotIn('must-not-escape', str(caught.exception))
            self.assertEqual(len(calls), 1)
        def timeout(*args):
            raise TimeoutError('must-not-escape')
        with self.assertRaises(PublicationPending) as caught:
            self.lookup(DeploymentLookup(token='synthetic', binding=self.config, get=timeout))
        self.assertNotIn('must-not-escape', str(caught.exception))

    def test_duplicate_json_oversized_response_and_malformed_page_are_pending(self):
        for raw in [b'{"deployments":[],"deployments":[]}', b'x'*(MAX_RESPONSE+1),
                    b'{"deployments":{},"pagination":{"next":null}}', b'not-json']:
            client = DeploymentLookup(token='synthetic', binding=self.config,
                                      get=lambda *args: (200, raw))
            with self.assertRaises(PublicationPending):
                self.lookup(client)

    def test_restart_uses_pin_and_never_discovers_a_replacement(self):
        pin = self.lookup()
        self.calls.clear()
        self.pages.clear()
        self.assertEqual(self.lookup(self.client(pinned=pin)), pin)
        self.assertEqual(len(self.calls), 1)
        self.assertTrue(self.calls[0][1].startswith('/v13/deployments/dpl_demo?'))
        self.metadata['id'] = 'dpl_new'
        with self.assertRaises(PublicationPending):
            self.lookup(self.client(pinned=pin))
        self.assertTrue(all('/v7/' not in c[1] for c in self.calls))

    def test_pin_identity_or_url_changes_are_rejected_before_network(self):
        pin = self.lookup()
        self.calls.clear()
        for key, value in [('task_id', WORKER), ('commit', 'b'*40), ('ref', 'main'),
                           ('project_id', 'prj_other'), ('team_id', 'team_other'),
                           ('url', 'http://localhost'), ('allowed_hosts', ['evil.example'])]:
            with self.subTest(key=key), self.assertRaises(PreviewConfigurationError):
                self.client(pinned={**pin, key: value})
        self.assertFalse(self.calls)

    def test_lookup_observer_registration_and_verification_are_separate(self):
        pin = self.lookup()
        calls = []
        def transport(host, path, headers, maximum):
            calls.append((host, headers))
            if host == 'api.vercel.com':
                return 200, json.dumps(self.metadata).encode()
            self.assertEqual(host, URL[8:])
            self.assertNotIn('Authorization', headers)
            return 200, b'<html>does not declare a commit</html>'
        observe = VercelObserver(token='synthetic-test-only', team_id=pin['team_id'],
            bindings={pin['url']: pin['deployment_id']}, get=transport)
        trusted = {'task_id': TASK, 'commit_sha': COMMIT, 'run_id': 123,
                   'run_attempt': 1, 'typ': 'projekt', 'projekt_slug': 'demo'}
        publication = {'steg': 'publicerad', 'commit': COMMIT, 'ref': REF}
        rpc_calls = []
        def rpc(name, args):
            rpc_calls.append(name)
            if name.endswith('_registrera'):
                self.assertEqual(args['p_run_attempt'], 1)
                return {'id': PREVIEW, 'status': 'vantar', 'ny': True}
            if name.endswith('_forsok'):
                return [{'preview_id': PREVIEW, 'task_id': TASK, 'commit_sha': COMMIT,
                         'url': URL, 'forsok': 1}]
            self.assertEqual(args['p_bevis'], {'http_status': 200, 'url': URL, 'commit': COMMIT})
            return {'status': 'verifierad', 'ny': True}
        registration = register_published(trusted=trusted, publication=publication,
            worker_id=WORKER, resolve=lambda *args: pin, observe=observe, rpc=rpc)
        self.assertEqual(registration['status'], 'vantar')
        result = verify_ready(worker_id=WORKER, run_id=124, rpc=rpc,
                              resolve=lambda task: pin, observe=observe)
        self.assertEqual(result[0]['status'], 'verifierad')
        self.assertEqual(rpc_calls, ['zeus_moln_preview_registrera',
                                    'zeus_moln_preview_forsok', 'zeus_moln_preview_resultat'])
        self.assertEqual(len(calls), 4)


if __name__ == '__main__':
    unittest.main()
