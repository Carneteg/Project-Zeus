"""186: provisioning of a project's own repository in the projects' organisation."""
import base64
import copy
import json
import unittest

from cloud.provision import Blocked, prepare, own_repo
from cloud.preview_http import bounded_infrastructure_request
from cloud.publish_flow import PublicationPending

PROJECT = '11111111-1111-4111-8111-111111111111'
LEASE = '22222222-2222-4222-8222-222222222222'
REPO = 'zeus-projekt/poddar'
JOB = {'project_id': PROJECT, 'lease': LEASE, 'run_id': 123, 'slug': 'poddar',
       'repo': REPO, 'team_id': 'team_demo', 'existing_project': None}
MARKER = {'schema': 1, 'project_id': PROJECT, 'slug': 'poddar'}


def b64(value):
    return base64.b64encode((json.dumps(value, sort_keys=True) + '\n').encode()).decode()


class OwnRepoTests(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.repo = None
        self.marker = None
        self.commits = 1
        self.vc = None
        self.revoked = False
        self.head = 'd' * 40
        self.tree = None
        self.patch_status = 200

    def rpc(self, name, args):
        if self.revoked:
            raise Blocked('system', 'permission')
        return copy.deepcopy(JOB)

    def request(self, host, path, headers, maximum, *, method, body):
        self.calls.append((host, path, method))
        data = json.loads(body) if body else None
        if host == 'api.github.com':
            self.assertEqual(headers['Authorization'], 'Bearer app-token')
            self.assertNotIn('Carneteg', path)
            if path == '/repos/' + REPO:
                return (200, json.dumps(self.repo).encode()) if self.repo else (404, b'{}')
            if path == '/orgs/zeus-projekt/repos':
                self.assertEqual(method, 'POST')
                self.assertEqual(data['name'], 'poddar')
                self.assertIs(data['private'], True)
                self.repo = {'id': 77, 'full_name': REPO, 'private': True, 'default_branch': 'main'}
                return 201, b'{}'
            if path == '/repos/' + REPO + '/contents/ZEUS-PROJECT.json?ref=main':
                return (200, json.dumps({'type': 'file', 'content': self.marker}).encode()) if self.marker else (404, b'{}')
            if path == '/repos/' + REPO + '/commits?sha=main&per_page=2':
                return 200, json.dumps([{}] * self.commits).encode()
            if path == '/repos/' + REPO + '/git/ref/heads/main':
                return 200, json.dumps({'object': {'sha': self.head}}).encode()
            if path == '/repos/' + REPO + '/git/commits/' + 'd' * 40:
                return 200, json.dumps({'tree': {'sha': 'e' * 40}}).encode()
            if path == '/repos/' + REPO + '/git/trees':
                self.assertEqual((method, data['base_tree']), ('POST', 'e' * 40))
                self.tree = {x['path']: x['content'] for x in data['tree']}
                return 201, json.dumps({'sha': 'f' * 40}).encode()
            if path == '/repos/' + REPO + '/git/commits':
                self.assertEqual((method, data['tree'], data['parents']), ('POST', 'f' * 40, ['d' * 40]))
                return 201, json.dumps({'sha': 'a' * 40}).encode()
            if path == '/repos/' + REPO + '/git/refs/heads/main':
                self.assertEqual((method, data), ('PATCH', {'sha': 'a' * 40, 'force': False}))
                if self.patch_status != 200:
                    return self.patch_status, b'{}'
                self.head = 'a' * 40
                self.marker = base64.b64encode(self.tree['ZEUS-PROJECT.json'].encode()).decode()
                return 200, json.dumps({'object': {'sha': self.head}}).encode()
        if host == 'api.vercel.com':
            if method == 'POST':
                self.assertEqual(data['gitRepository'], {'type': 'github', 'repo': REPO})
                self.assertNotIn('rootDirectory', data)
                self.vc = {'id': 'prj_own', 'name': 'zeus-poddar', 'rootDirectory': None, 'accountId': 'team_demo',
                           'link': {'type': 'github', 'org': 'zeus-projekt', 'repo': 'poddar', 'repoId': 77}}
                return 200, json.dumps(self.vc).encode()
            return (200, json.dumps(self.vc).encode()) if self.vc else (404, b'{}')
        self.fail('unexpected request ' + host + path)

    def prepare(self, job=None):
        return prepare(job or copy.deepcopy(JOB), rpc=self.rpc, github_token='app-token',
                       vercel_token='vercel-token', request=self.request)

    def writes(self):
        return [c for c in self.calls if c[2] != 'GET']

    def test_creates_private_repo_marker_and_vercel_on_whole_repo_then_replay_writes_nothing(self):
        self.assertEqual(self.prepare(), {'status': 'klar', 'repo_id': '77', 'repo_sha': 'a' * 40,
                                          'vercel_project': 'prj_own'})
        self.assertEqual(json.loads(base64.b64decode(self.marker)), MARKER)
        before = len(self.writes())
        self.prepare()
        self.assertEqual(len(self.writes()), before)

    def test_template_is_seeded_with_the_marker_in_one_non_force_commit(self):
        self.prepare()
        self.assertEqual(json.loads(self.tree['ZEUS-PROJECT.json']), MARKER)
        for f in ('.github/workflows/ci.yml', 'package.json', 'package-lock.json', 'tests/mall.test.js',
                  'ORDER.md', 'README.md', 'index.html', '.zeus/mall.json', 'AGENTS.md'):
            self.assertIn(f, self.tree)
        self.assertEqual(json.loads(self.tree['package.json'])['name'], 'poddar')
        self.assertNotIn('{{slug}}', ''.join(self.tree.values()))
        ci = self.tree['.github/workflows/ci.yml']
        self.assertNotIn('secrets.', ci)
        self.assertIn('contents: read', ci)
        for line in ci.splitlines():
            if 'uses:' in line:
                self.assertRegex(line, r'@[0-9a-f]{40}$')
        self.assertIn('@sha256:', ci)
        self.assertEqual(sum(1 for c in self.calls if c[2] == 'PATCH'), 1)

    def test_a_concurrent_commit_stops_the_seed(self):
        self.patch_status = 422
        with self.assertRaises(Blocked) as e:
            self.prepare()
        self.assertEqual(e.exception.code, 'conflict')
        self.assertIsNone(self.marker)

    def test_infrastructure_patch_only_for_main_in_an_own_repo(self):
        ok = b'{"sha":"' + b'a' * 40 + b'","force":false}'
        for path, body in (('/repos/Carneteg/poddar/git/refs/heads/main', ok),
                           ('/repos/zeus-projekt/poddar/git/refs/heads/zeus/x', ok),
                           ('/repos/zeus-projekt/poddar/git/refs/heads/main', b'{"sha":"' + b'a' * 40 + b'","force":true}')):
            with self.subTest(path=path), self.assertRaises(PublicationPending):
                bounded_infrastructure_request('api.github.com', path, {}, 1024, method='PATCH', body=body)

    def test_repo_bound_to_another_project_is_never_adopted(self):
        self.repo = {'id': 77, 'full_name': REPO, 'private': True, 'default_branch': 'main'}
        self.marker = b64({'schema': 1, 'project_id': LEASE, 'slug': 'poddar'})
        with self.assertRaises(Blocked) as e:
            self.prepare()
        self.assertEqual(e.exception.code, 'conflict')
        self.assertFalse(self.writes())

    def test_existing_repo_with_history_and_no_marker_is_not_adopted(self):
        self.repo = {'id': 77, 'full_name': REPO, 'private': True, 'default_branch': 'main'}
        self.commits = 2
        with self.assertRaises(Blocked) as e:
            self.prepare()
        self.assertEqual(e.exception.code, 'conflict')
        self.assertFalse(self.writes())

    def test_public_or_archived_repo_stops_before_writes(self):
        for field, value in (('private', False), ('archived', True), ('full_name', 'zeus-projekt/annat')):
            self.calls.clear()
            self.repo = {'id': 77, 'full_name': REPO, 'private': True, 'default_branch': 'main', field: value}
            with self.subTest(field=field), self.assertRaises(Blocked):
                self.prepare()
            self.assertFalse(self.writes())

    def test_vercel_bound_to_a_subfolder_or_other_repo_is_not_adopted(self):
        self.prepare()
        for field, value in (('rootDirectory', 'poddar'), ('link', {'type': 'github', 'org': 'Carneteg',
                                                                   'repo': 'zeus-produkter', 'repoId': 77})):
            original = copy.deepcopy(self.vc)
            self.vc[field] = value
            with self.subTest(field=field), self.assertRaises(Blocked):
                self.prepare()
            self.vc = original

    def test_repo_outside_the_rule_is_refused_before_any_request(self):
        for repo in ('Carneteg/poddar', 'carneteg/poddar', 'zeus-projekt/annat', 'zeus-projekt/poddar/x',
                     'Carneteg/Project-Zeus'):
            job = dict(JOB, repo=repo)
            with self.subTest(repo=repo), self.assertRaises(Blocked):
                self.prepare(job)
        self.assertFalse(self.calls)

    def test_revoked_mandate_stops_before_any_request(self):
        self.revoked = True
        with self.assertRaises(Blocked):
            self.prepare()
        self.assertFalse(self.calls)

    def test_own_repo_rule(self):
        self.assertTrue(own_repo('zeus-projekt/poddar', 'poddar'))
        self.assertFalse(own_repo('Carneteg/poddar', 'poddar'))
        self.assertFalse(own_repo('zeus-projekt/poddar', 'annat'))
        self.assertFalse(own_repo('zeus-projekt/Poddar', 'Poddar'))

    def test_infrastructure_http_allows_only_the_marker_put_in_an_own_repo(self):
        for path in ('/repos/Carneteg/poddar/contents/ZEUS-PROJECT.json',
                     '/repos/zeus-projekt/poddar/contents/index.html',
                     '/repos/zeus-projekt/poddar/contents/ZEUS-PROJECT.json/../x'):
            with self.subTest(path=path), self.assertRaises(PublicationPending):
                bounded_infrastructure_request('api.github.com', path, {}, 1024, method='PUT', body=b'{}')


if __name__ == '__main__':
    unittest.main()
