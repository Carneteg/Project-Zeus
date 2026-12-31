"""237: an imported repository is only verified and read, never created or written."""
import base64
import hashlib
import json
import unittest
from unittest import mock
from urllib.parse import quote

from cloud import provision
from cloud.github_app import AppTokenError, installation_token_import
from cloud.provision import Blocked, identity, prepare, run_one, run_underlag_one, underlag_identity, RPC_MAX
from cloud.publish_flow import DatabaseDenied
from cloud.rpc_http import METHODS

PROJECT = '11111111-1111-4111-8111-111111111111'
LEASE = '22222222-2222-4222-8222-222222222222'
FILE_ID = '33333333-3333-4333-8333-333333333333'
JOB = {'project_id': PROJECT, 'lease': LEASE, 'run_id': 123, 'slug': 'mingle', 'repo': 'Carneteg/Mingle',
       'team_id': 'team_demo', 'existing_project': None, 'importerad': True}
KEY = '-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n'


class GitHubFake:
    """Answers GET only; any write fails the test."""

    def __init__(self, test, branch='main', repo_id=1261338101, full_name='Carneteg/Mingle', fork=False, owner=None):
        self.test, self.branch, self.repo_id, self.full_name = test, branch, repo_id, full_name
        self.fork, self.owner = fork, owner or full_name.split('/')[0]
        self.truncated = False
        self.calls = []
        self.files = {'AGENTS.md': b'# Agents\nRead docs first.', 'README.md': 'Mingle är gratis.'.encode(),
                      'package.json': b'{"dependencies": {"expo": "57.0.0"}}',
                      'src/App.tsx': b'export default function App() { return null }',
                      'src/screens/AdminScreen.tsx': ('// Admin\n' + 'const rad = 1;\n' * 1500).encode(),
                      'assets/logo.png': b'\x89PNG\x00\x00', 'package-lock.json': b'{}'}

    def __call__(self, host, path, headers, maximum, *, method='GET', body=None):
        self.calls.append((host, path, method))
        self.test.assertEqual(method, 'GET', 'an imported repository is never written: ' + path)
        self.test.assertEqual(host, 'api.github.com')
        base = '/repos/' + self.full_name
        if path.lower().startswith(base.lower()):  # GitHub names are case-insensitive
            path = base + path[len(base):]
        if path == base:
            return 200, json.dumps({'id': self.repo_id, 'full_name': self.full_name, 'private': True, 'fork': self.fork,
                                    'owner': {'login': self.owner}, 'default_branch': self.branch}).encode()
        if path == base + '/git/ref/heads/' + quote(self.branch, safe='/'):
            return 200, json.dumps({'object': {'sha': 'a' * 40}}).encode()
        if path == base + '/git/trees/' + 'a' * 40 + '?recursive=1':
            return 200, json.dumps({'sha': 'b' * 40, 'truncated': self.truncated, 'tree': [
                {'path': p, 'type': 'blob', 'size': len(self.files.get(p, b'x')), 'sha': hashlib.sha1(p.encode()).hexdigest()}
                for p in ['package.json', 'src/App.tsx', 'node_modules/x/index.js', 'src/screens/AdminScreen.tsx',
                          'assets/logo.png', 'package-lock.json']]}).encode()
        if path.startswith(base + '/commits?sha=' + 'a' * 40):
            return 200, json.dumps([{'sha': 'c' * 40, 'commit': {'message': 'Pilot fix\n\nbody',
                                                                 'committer': {'date': '2026-11-02T10:00:00Z'}}}]).encode()
        if path.startswith(base + '/git/blobs/'):
            sha = path[len(base + '/git/blobs/'):]
            for name, data in self.files.items():
                if hashlib.sha1(name.encode()).hexdigest() == sha:
                    return 200, json.dumps({'encoding': 'base64', 'content': base64.b64encode(data).decode()}).encode()
            return 404, b'{}'
        if path.startswith(base + '/contents/'):
            name = path[len(base + '/contents/'):].split('?')[0]
            self.test.assertTrue(path.endswith('?ref=' + 'a' * 40))
            if name in self.files:
                return 200, json.dumps({'type': 'file', 'encoding': 'base64', 'sha': 'd' * 40,
                                        'content': base64.b64encode(self.files[name]).decode()}).encode()
            return 404, b'{}'
        return 404, b'{}'


class ImportVerificationTests(unittest.TestCase):
    def rpc(self, name, args):
        self.rpc_calls.append((name, args))
        if name == 'zeus_projekt_infra_ta':
            return dict(JOB)
        if name == 'zeus_projekt_infra_resultat':
            return {'project_id': PROJECT, 'status': args['p_result']['status']}
        return dict(JOB)

    def setUp(self):
        self.rpc_calls = []

    def test_identity_accepts_imported_repositories_but_never_zeus_own(self):
        self.assertEqual(identity(dict(JOB))['repo'], 'Carneteg/Mingle')
        self.assertEqual(identity(dict(JOB, repo='Carneteg/aurefold', slug='aurefold'))['repo'], 'Carneteg/aurefold')
        for repo in ('Carneteg/Project-Zeus', 'carneteg/zeus-produkter', 'Carneteg/..', 'Mingle', 'Carneteg/a/b'):
            with self.assertRaises(Blocked):
                identity(dict(JOB, repo=repo))
        # Without the flag a Carneteg repository is still refused, exactly as before 237.
        with self.assertRaises(Blocked):
            identity(dict(JOB, importerad=False))
        old = dict(JOB)
        del old['importerad']
        with self.assertRaises(Blocked):
            identity(old)

    def test_verification_reads_only_and_returns_no_vercel_target(self):
        fake = GitHubFake(self)
        result = prepare(dict(JOB), rpc=self.rpc, github_token='synthetic-key', vercel_token='unused', request=fake)
        self.assertEqual(result, {'status': 'klar', 'repo_id': '1261338101', 'repo_sha': 'a' * 40})
        self.assertTrue(all(method == 'GET' for _, _, method in fake.calls))
        self.assertFalse(any('vercel' in host for host, _, _ in fake.calls))

    def test_default_branch_with_slash_is_read_not_renamed(self):
        fake = GitHubFake(self, branch='claude/interactive-house-map-rzboaq', full_name='Carneteg/aurefold')
        job = dict(JOB, repo='Carneteg/Aurefold', slug='aurefold')
        result = provision.verify_import(job, gh=provision.API('github', 'synthetic-key', fake), gate=lambda: None)
        self.assertEqual(result['status'], 'klar')
        self.assertIn(('api.github.com', '/repos/Carneteg/Aurefold/git/ref/heads/claude/interactive-house-map-rzboaq', 'GET'),
                      fake.calls)

    def test_every_valid_default_branch_is_read_url_encoded(self):
        # Qodo #560, fynd 6: git godtar namn utanför [A-Za-z0-9._/-]; de läses, kodade i sökvägen.
        for branch, kodad in (('release+2026', 'release%2B2026'), ('utveckling/ö', 'utveckling/%C3%B6'),
                              ('v1@2026', 'v1%402026'), ('fix#12', 'fix%2312')):
            fake = GitHubFake(self, branch=branch)
            result = provision.verify_import(dict(JOB), gh=provision.API('github', 'synthetic-key', fake), gate=lambda: None)
            self.assertEqual(result['status'], 'klar')
            self.assertIn(('api.github.com', '/repos/Carneteg/Mingle/git/ref/heads/' + kodad, 'GET'), fake.calls)
        # Namn som git inte godtar för en gren stoppas före anropet.
        for branch in ('a..b', 'x~1', 'x^', 'a:b', 'a?b', 'a*b', 'a[b', 'a\\b', 'a b', '-x', '/x', 'x/', 'x.', 'a//b',
                       'x.lock', 'a/.dold', '.dold', 'a@{1}', '@', 'a\x7fb', 'a\tb', '', 'x' * 201):
            with self.assertRaises(Blocked, msg=repr(branch)) as e:
                provision._ref_path(branch)
            self.assertEqual(e.exception.code, 'configuration')

    def test_missing_app_access_is_a_permission_hindrance(self):
        def denied(host, path, headers, maximum, *, method='GET', body=None):
            self.assertEqual(method, 'GET')
            return 404, b'{"message":"Not Found"}'
        receipt = run_one(run_id=123, rpc=self.rpc, github_token='synthetic-key', vercel_token='unused', request=denied)
        self.assertEqual(receipt['status'], 'blockerad')
        sent = [a for n, a in self.rpc_calls if n == 'zeus_projekt_infra_resultat'][0]['p_result']
        self.assertEqual((sent['service'], sent['code'], sent['http_status']), ('github', 'permission', 404))

    def test_only_the_owners_actions_reach_the_infrastructure_receipt(self):
        # Granskningen av 7fc844fa (P2, P3): ett val av repo (fork) och en app som inte ser repot (404) är ägarens;
        # en 401, provisioneringens egen grind (service system) och oklassade svar är tekniska och får ingen åtgärd.
        def sent_for(request, rpc=None):
            self.rpc_calls = []
            run_one(run_id=123, rpc=rpc or self.rpc, github_token='synthetic-key', vercel_token='unused', request=request)
            return [a for n, a in self.rpc_calls if n == 'zeus_projekt_infra_resultat'][0]['p_result']
        fork = sent_for(GitHubFake(self, fork=True))
        self.assertEqual((fork['service'], fork['code'], fork['http_status'], fork['atgard']),
                         ('github', 'configuration', None, 'valj_repo'))
        for status, code in ((401, 'permission'), (404, 'permission'), (400, 'configuration'), (502, 'unavailable')):
            sent = sent_for(lambda h, p, hd, mx, method='GET', body=None, status=status: (status, b'{"message":"x"}'))
            self.assertEqual((sent['code'], sent['http_status']), (code, status))
            self.assertNotIn('atgard', sent, status)  # 404 is judged by the database from service, code and status

        def moved_lease(name, args):
            self.rpc_calls.append((name, args))
            if name == 'zeus_projekt_infra_resultat':
                return {'project_id': PROJECT, 'status': args['p_result']['status']}
            return dict(JOB, lease='00000000-0000-4000-8000-000000000009') if name == 'zeus_projekt_infra_kontrollera' else dict(JOB)
        gate = sent_for(GitHubFake(self), rpc=moved_lease)
        self.assertEqual((gate['service'], gate['code']), ('system', 'configuration'))
        self.assertNotIn('atgard', gate)

    def test_a_new_repository_id_behind_the_same_name_is_a_conflict(self):
        fake = GitHubFake(self, repo_id=99)
        with self.assertRaises(Blocked) as e:
            provision.verify_import(dict(JOB, repo_id='1261338101'), gh=provision.API('github', 'synthetic-key', fake),
                                    gate=lambda: None)
        self.assertEqual((e.exception.code, e.exception.status, e.exception.atgard), ('conflict', None, 'valj_repo'))
        self.assertEqual(provision.verify_import(dict(JOB, repo_id='99'), gh=provision.API('github', 'synthetic-key', fake),
                                                 gate=lambda: None)['repo_id'], '99')

    def test_another_repository_with_the_same_name_is_refused(self):
        fake = GitHubFake(self, full_name='Carneteg/Other')
        fake.full_name = 'Carneteg/Other'
        with self.assertRaises(Blocked):
            provision.verify_import(dict(JOB), gh=provision.API('github', 'synthetic-key',
                                    lambda h, p, hd, mx, method='GET', body=None: (200, json.dumps(
                                        {'id': 1, 'full_name': 'Carneteg/Other', 'default_branch': 'main'}).encode())),
                                    gate=lambda: None)


class ImportTokenTests(unittest.TestCase):
    def test_read_only_token_for_exactly_the_imported_repository(self):
        calls = []

        def request(host, path, headers, maximum, *, method='GET', body=None):
            calls.append((path, method, json.loads(body) if body else None))
            if path == '/repos/Carneteg/Mingle/installation':
                return 200, json.dumps({'id': 77, 'account': {'login': 'Carneteg'}}).encode()
            if path == '/app/installations/77/access_tokens':
                return 201, json.dumps({'token': 'ghs_' + 'y' * 36}).encode()
            return 404, b'{}'
        token = installation_token_import('Carneteg', 'Mingle', '12345', KEY, request=request,
                                          sign=lambda m, k: b's' * 256, now=1000)
        self.assertTrue(token.startswith('ghs_'))
        self.assertEqual(calls[1][2], {'permissions': {'contents': 'read', 'metadata': 'read'}, 'repositories': ['Mingle']})

    def test_zeus_own_repositories_and_bad_names_are_refused(self):
        for owner, repo in (('Carneteg', 'Project-Zeus'), ('carneteg', 'zeus-produkter'), ('Carneteg', '..'),
                            ('-bad', 'x'), ('Carneteg', 'a/b')):
            with self.assertRaises(AppTokenError):
                installation_token_import(owner, repo, '12345', KEY, request=lambda *a, **k: (200, b'{}'),
                                          sign=lambda m, k: b's' * 256)

    def test_app_not_installed_on_the_repository(self):
        with self.assertRaisesRegex(AppTokenError, 'not_installed'):
            installation_token_import('Carneteg', 'Aurefold', '12345', KEY,
                                      request=lambda *a, **k: (404, b'{"message":"Not Found"}'), sign=lambda m, k: b's' * 256)


class UnderlagTests(unittest.TestCase):
    def setUp(self):
        self.sent = []
        self.owner_file = 'Videoutvärdering: korta klipp.'.encode()
        self.job = {'project_id': PROJECT, 'lease': LEASE, 'run_id': 9, 'omgang': 1, 'repo': 'Carneteg/Mingle', 'repo_id': '1261338101',
                    'importerad': True, 'djup': 'standard', 'las_forst': ['AGENTS.md', 'docs/GO_NO_GO.md'],
                    'filer': [{'id': FILE_ID, 'filnamn': 'video.md', 'typ': 'md',
                               'storage_sokvag': PROJECT + '/' + FILE_ID + '/video.md',
                               'sha256': hashlib.sha256(self.owner_file).hexdigest()}]}
        self.deny_klar = False

    def rpc(self, name, args):
        self.assertIn(name, METHODS)
        required, optional = METHODS[name]
        self.assertTrue(required <= set(args) <= required | optional)
        self.sent.append((name, args))
        if name == 'zeus_projekt_underlag_ta':
            return json.loads(json.dumps(self.job))
        if name == 'zeus_projekt_underlag_klar':
            if self.deny_klar and args['p_result']['status'] == 'klar':
                raise DatabaseDenied('gate')
            return {'project_id': PROJECT, 'status': args['p_result']['status']}
        return {'project_id': PROJECT, 'omgang': 1}

    def test_collects_owner_files_docs_dependencies_structure_and_commits_read_only(self):
        fake = GitHubFake(self)
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=fake)
        self.assertEqual(receipt['status'], 'klar')
        files = {a['p_fil']['sokvag']: a['p_fil'] for n, a in self.sent if n == 'zeus_projekt_underlag_fil'}
        self.assertIn('korta klipp', files['agarfil/video.md']['text'])
        self.assertTrue(files['AGENTS.md']['last'])
        self.assertFalse(files['docs/GO_NO_GO.md']['last'])
        self.assertIn('package.json', files)  # dependency file found in the tree
        self.assertIn('README.md', files)
        self.assertNotIn('node_modules', files['(struktur)']['text'])
        self.assertIn('Pilot fix', files['(commits)']['text'])
        self.assertTrue(all(m == 'GET' for _, _, m in fake.calls))
        for f in files.values():
            self.assertEqual(set(f), {'kalla', 'sokvag', 'sha', 'text', 'last', 'avkortad', 'del'})
            self.assertEqual(f['del'], 1)
        # Standard reads no other source files.
        self.assertNotIn('src/App.tsx', files)

    def test_commit_history_over_64k_is_read_without_truncating_or_writing(self):
        # Real transport framing and size bound, only DNS/TLS are replaced.
        from unittest.mock import patch
        from cloud.test_preview_http_framing import _WireConnection, _wire
        from cloud.preview_http import bounded_infrastructure_request
        fake = GitHubFake(self)
        payload = json.dumps([{'sha': 'c' * 40, 'commit': {
            'message': 'Pilot fix\n' + 'details' * 1000,
            'committer': {'date': '2026-11-02T10:00:00Z'}}} for _ in range(15)]).encode()
        self.assertGreater(len(payload), 65536)
        def request(host, path, headers, maximum, **kwargs):
            if '/commits?' not in path:
                return fake(host, path, headers, maximum, **kwargs)
            connection = _WireConnection(_wire(payload, len(payload)))
            with patch('cloud.preview_http.public_addresses', return_value=['8.8.8.8']), \
                 patch('cloud.preview_http._PinnedTLS', return_value=connection):
                return bounded_infrastructure_request(host, path, headers, maximum, **kwargs)
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                  storage=lambda path: self.owner_file, request=request)
        self.assertEqual(receipt['status'], 'klar')
        files = [a['p_fil'] for n, a in self.sent if n == 'zeus_projekt_underlag_fil']
        commits = next(f for f in files if f['sokvag'] == '(commits)')
        self.assertEqual(len(commits['text'].splitlines()), 15)
        self.assertTrue(all('Pilot fix' in line for line in commits['text'].splitlines()))

    def test_a_changed_owner_file_is_listed_as_unreadable(self):
        run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                         storage=lambda path: b'annat innehall', request=GitHubFake(self))
        fil = [a['p_fil'] for n, a in self.sent if n == 'zeus_projekt_underlag_fil' and a['p_fil']['kalla'] == 'agarfil'][0]
        self.assertFalse(fil['last'])
        self.assertEqual(fil['text'], '')

    def test_large_text_fits_the_rpc_bound(self):
        fil = provision._fits(PROJECT, provision._utdrag('repo', 'x.md', 'åäö' * 20000))
        self.assertLessEqual(len(json.dumps({'p_project': PROJECT, 'p_fil': fil}, ensure_ascii=True)), RPC_MAX)
        self.assertTrue(fil['avkortad'])

    def test_no_readable_excerpt_becomes_a_visible_hindrance(self):
        self.deny_klar = True
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: None, request=GitHubFake(self))
        self.assertEqual(receipt['status'], 'blockerad')

    def test_failed_structure_or_commits_is_a_hindrance_not_a_gap(self):
        # Qodo #560, fynd 5: filstrukturen eller commitarna som inte kan läsas ger ett hinder, inga utdrag och ingen
        # klar omgång (annars rensas begäran och analysen startar utan repots bevis).
        for del_, status, kod in (('/git/trees/', 502, 'unavailable'), ('/commits?', 403, 'permission'),
                                  ('/git/trees/', 200, 'configuration')):
            self.sent = []
            fake = GitHubFake(self)

            def svar(host, path, headers, maximum, *, method='GET', body=None, fake=fake, del_=del_, status=status):
                if del_ in path:
                    fake.calls.append((host, path, method))
                    return status, b'{"message":"fel"}'
                return fake(host, path, headers, maximum, method=method, body=body)
            receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                       storage=lambda path: self.owner_file, request=svar)
            self.assertEqual(receipt['status'], 'blockerad', del_)
            klar = [a['p_result'] for n, a in self.sent if n == 'zeus_projekt_underlag_klar']
            self.assertEqual([{k: v for k, v in r.items() if k not in ('orsak', 'atgard')} for r in klar],
                             [{'status': 'blockerad', 'code': kod}], del_)
            # Only an app that cannot see the repository is the owner's action; a server error or a bad tree is not.
            self.assertEqual([r.get('atgard') for r in klar], ['installera_app' if kod == 'permission' else None], del_)
            self.assertTrue(all(len(r.get('orsak', 'xxx')) >= 3 for r in klar), del_)
            self.assertFalse([a for n, a in self.sent if n == 'zeus_projekt_underlag_fil'], del_)

    def test_underlag_with_another_repository_id_is_a_conflict(self):
        self.job['repo_id'] = '5'
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=GitHubFake(self))
        self.assertEqual(receipt['status'], 'blockerad')
        self.assertFalse([a for n, a in self.sent if n == 'zeus_projekt_underlag_fil' and a['p_fil']['kalla'] == 'repo'])

    def test_job_shape_is_checked(self):
        for bad in (dict(self.job, repo='Carneteg/Project-Zeus'), dict(self.job, las_forst=['../x']),
                    dict(self.job, extra=1), dict(self.job, importerad=True, repo=None), dict(self.job, repo_id=None),
                    dict(self.job, repo_id='x'), dict(self.job, djup='allt')):
            with self.assertRaises(Blocked):
                underlag_identity(bad)
        f = dict(self.job['filer'][0], storage_sokvag='44444444-4444-4444-8444-444444444444/' + FILE_ID + '/video.md')
        with self.assertRaises(Blocked):
            underlag_identity(dict(self.job, filer=[f]))

    def test_deep_read_takes_every_text_file_in_overlapping_parts(self):
        self.job['djup'] = 'djup'
        fake = GitHubFake(self)
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=fake)
        self.assertEqual(receipt['status'], 'klar')
        fils = [a['p_fil'] for n, a in self.sent if n == 'zeus_projekt_underlag_fil']
        admin = [f for f in fils if f['sokvag'] == 'src/screens/AdminScreen.tsx']
        self.assertGreaterEqual(len(admin), 2)
        self.assertEqual([f['del'] for f in admin], list(range(1, len(admin) + 1)))
        self.assertEqual(admin[0]['text'][-provision.DJUP_OVERLAP:], admin[1]['text'][:provision.DJUP_OVERLAP])
        whole = ('// Admin\n' + 'const rad = 1;\n' * 1500)
        self.assertTrue(all(f['text'] in whole for f in admin))
        names = {f['sokvag'] for f in fils}
        self.assertIn('src/App.tsx', names)
        self.assertNotIn('assets/logo.png', names)       # binary
        self.assertNotIn('package-lock.json', names)     # lock file
        self.assertNotIn('node_modules/x/index.js', names)
        self.assertTrue(all(m == 'GET' for _, _, m in fake.calls))
        self.assertLessEqual(len(fils), provision.DJUP_MAX_FILES)
        for f in fils:
            self.assertLessEqual(len(json.dumps({'p_project': PROJECT, 'p_fil': f}, ensure_ascii=True)), RPC_MAX)

    def test_deep_read_on_a_truncated_tree_is_a_visible_hindrance(self):
        self.job['djup'] = 'djup'
        fake = GitHubFake(self)
        fake.truncated = True
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=fake)
        self.assertEqual(receipt['status'], 'blockerad')
        sent = [a for n, a in self.sent if n == 'zeus_projekt_underlag_klar'][0]['p_result']
        self.assertEqual(sent['code'], 'configuration')
        self.assertIn('avkortat', sent['orsak'])
        self.assertEqual(sent['atgard'], 'valj_djup')
        self.assertFalse([a for n, a in self.sent if n == 'zeus_projekt_underlag_fil'])
        # Standard reads a truncated tree as before (the structure excerpt is marked avkortad).
        self.job['djup'] = 'standard'
        self.sent = []
        self.assertEqual(run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                          storage=lambda path: self.owner_file, request=fake)['status'], 'klar')

    def test_a_fork_or_another_owner_is_refused_with_a_reason(self):
        for fake in (GitHubFake(self, fork=True), GitHubFake(self, owner='someone-else')):
            self.sent = []
            receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                       storage=lambda path: self.owner_file, request=fake)
            self.assertEqual(receipt['status'], 'blockerad')
            sent = [a for n, a in self.sent if n == 'zeus_projekt_underlag_klar'][0]['p_result']
            self.assertEqual(sent['code'], 'configuration')
            self.assertTrue(sent['orsak'])
            self.assertEqual(sent['atgard'], 'valj_repo')
            self.assertFalse([a for n, a in self.sent if n == 'zeus_projekt_underlag_fil' and a['p_fil']['kalla'] == 'repo'])

    def test_an_invalid_token_is_technical_not_an_owner_question(self):
        # Granskningen av 7fc844fa (P3): GitHub 401 är en ogiltig eller utgången nyckel som arbetsflödet själv
        # hämtar, inte något ägaren gör: ett hinder med omförsök, ingen åtgärd.
        def unauthorized(host, path, headers, maximum, *, method='GET', body=None):
            return 401, b'{"message":"Bad credentials"}'
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=unauthorized)
        self.assertEqual(receipt['status'], 'blockerad')
        sent = [a for n, a in self.sent if n == 'zeus_projekt_underlag_klar'][0]['p_result']
        self.assertEqual(sent['code'], 'permission')
        self.assertNotIn('atgard', sent)

    def test_a_private_repository_the_app_cannot_see_fails_loudly(self):
        def missing(host, path, headers, maximum, *, method='GET', body=None):
            return 404, b'{"message":"Not Found"}'
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=missing)
        self.assertEqual(receipt['status'], 'blockerad')
        sent = [a for n, a in self.sent if n == 'zeus_projekt_underlag_klar'][0]['p_result']
        self.assertEqual(sent['code'], 'permission')
        self.assertIn('404', sent['orsak'])
        self.assertEqual(sent['atgard'], 'installera_app')
        self.assertLessEqual(len(json.dumps(sent, ensure_ascii=False).encode()), 512)

    def test_app_not_installed_is_a_permission_hindrance_with_a_reason(self):
        with self.assertRaises(Blocked) as e:
            provision.import_token('Carneteg', 'Aurefold', '12345', KEY,
                                   request=lambda *a, **k: (404, b'{"message":"Not Found"}'), sign=lambda m, k: b's' * 256)
        self.assertEqual((e.exception.code, e.exception.status), ('permission', 404))
        self.assertIn('inte installerad', e.exception.reason)
        self.assertEqual(e.exception.atgard, 'installera_app')

    def test_quota_and_missing_keys_are_technical_not_questions(self):
        def quota(host, path, headers, maximum, *, method='GET', body=None):
            return 429, b'{"message":"API rate limit exceeded"}'
        receipt = run_underlag_one(run_id=9, rpc=self.rpc, github_token=lambda job: 'synthetic-key',
                                   storage=lambda path: self.owner_file, request=quota)
        self.assertEqual(receipt['status'], 'blockerad')
        sent = [a for n, a in self.sent if n == 'zeus_projekt_underlag_klar'][0]['p_result']
        self.assertEqual(sent['code'], 'quota')
        self.assertNotIn('atgard', sent)
        self.sent = []

        def no_key(job):
            raise Blocked('github', 'credentials', None, 'ingen läsnyckel')
        run_underlag_one(run_id=9, rpc=self.rpc, github_token=no_key, storage=lambda path: self.owner_file, request=quota)
        sent = [a for n, a in self.sent if n == 'zeus_projekt_underlag_klar'][0]['p_result']
        self.assertEqual(sent['code'], 'credentials')
        self.assertNotIn('atgard', sent)
        with mock.patch('cloud.github_app.time.sleep'), self.assertRaises(Blocked) as e:
            provision.import_token('Carneteg', 'Aurefold', '12345', KEY, request=lambda *a, **k: (500, b'{}'),
                                   sign=lambda m, k: b's' * 256)
        self.assertEqual((e.exception.code, e.exception.atgard), ('credentials', None))

    def test_docx_text_with_stdlib(self):
        import io
        import zipfile
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, 'w') as z:
            z.writestr('word/document.xml', '<w:document><w:p><w:r><w:t>Hej &amp; v&#228;lkommen</w:t></w:r></w:p></w:document>')
        self.assertEqual(provision.file_text(buf.getvalue(), 'docx').strip(), 'Hej & välkommen')
        self.assertEqual(provision.file_text(b'%PDF', 'pdf'), '')


if __name__ == '__main__':
    unittest.main()
