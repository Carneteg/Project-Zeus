"""250: planeraren läser projektets eget repo vid en fast commit, med appens läsnyckel."""
import base64
import json
import unittest

from cloud import github_app
from cloud import repo_las as rl

SHA = 'a' * 40
KEY = '-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n'
TOKEN = 'ghs_' + 'x' * 36


class FakeGitHub:
    def __init__(self, repo_status=200, tree=None, size=10, files=None, commit_status=200, truncated=False,
                 meta=None, modes=None):
        self.calls = []
        self.meta = meta or {}      # JSON-svar (utan raw-huvudet) som ersätter filens objekt: mapp, undermodul, länk
        self.modes = modes or {}    # trädets läge per sökväg (120000 = symbolisk länk)
        self.truncated = truncated
        self.repo_status = repo_status
        self.commit_status = commit_status
        self.size = size
        self.tree = tree if tree is not None else ['README.md', 'src/app.js', 'src/lib/x.js', '.env', 'docs/UNDERLAG.md']
        self.files = files or {'README.md': b'# Polymorphic\n', 'src/app.js': b'export default 1;\n'}

    def __call__(self, host, path, headers, maximum, *, method='GET', body=None):
        self.calls.append((host, path, method, headers.get('Authorization'), json.loads(body) if body else None))
        assert host == 'api.github.com'
        if path == '/orgs/zeus-projekt/installation':
            return 200, json.dumps({'id': 7, 'account': {'login': 'zeus-projekt'}}).encode()
        if path == '/app/installations/7/access_tokens':
            return 201, json.dumps({'token': TOKEN}).encode()
        assert headers['Authorization'] == 'Bearer ' + TOKEN
        base = '/repos/zeus-projekt/polymorphic-ai-engine-ai-s'
        if path == base:
            return self.repo_status, json.dumps({'default_branch': 'main', 'size': self.size}).encode()
        if path == base + '/commits/main':
            return self.commit_status, json.dumps({'sha': SHA}).encode()
        if path == base + '/git/trees/' + SHA + '?recursive=1':
            return 200, json.dumps({'truncated': self.truncated,
                                    'tree': [{'path': p, 'type': 'blob', 'mode': self.modes.get(p, '100644')} for p in self.tree]
                                    + [{'path': 'src', 'type': 'tree', 'mode': '040000'}]}).encode()
        if path.startswith(base + '/contents/') and path.endswith('?ref=' + SHA):
            name = path[len(base + '/contents/'):-len('?ref=' + SHA)]
            raw = headers.get('Accept') == 'application/vnd.github.raw+json'
            if not raw and name in self.meta:
                return 200, json.dumps(self.meta[name]).encode()
            if name in self.files:
                if raw:
                    return 200, self.files[name]
                return 200, json.dumps({'type': 'file', 'name': name.rsplit('/', 1)[-1], 'path': name, 'sha': 'c' * 40,
                                        'size': len(self.files[name]), 'encoding': 'base64',
                                        'content': base64.encodebytes(self.files[name]).decode(),
                                        '_links': {}}).encode()
        return 404, b'{}'


def oppna(gh, **kw):
    return rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '12345', KEY, request=gh, **kw)


class RepoLasTests(unittest.TestCase):
    def lasare(self, gh=None):
        gh = gh or FakeGitHub()
        return gh, rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)

    def test_nyckeln_galler_bara_projektets_repo_och_bara_lasning(self):
        gh = FakeGitHub()
        orig = github_app.installation_token
        seen = {}

        def spy(org, app_id, key, **kw):
            seen.update(org=org, **{k: kw[k] for k in ('permissions', 'repositories')})
            return orig(org, app_id, key, sign=lambda m, k: b's' * 256, **kw)
        github_app.installation_token = spy
        try:
            las = oppna(gh)
        finally:
            github_app.installation_token = orig
        self.assertEqual(seen, {'org': 'zeus-projekt', 'permissions': {'contents': 'read', 'metadata': 'read'},
                                'repositories': ['polymorphic-ai-engine-ai-s']})
        token_body = next(c[4] for c in gh.calls if c[1].endswith('/access_tokens'))
        self.assertEqual(token_body, {'permissions': {'contents': 'read', 'metadata': 'read'},
                                      'repositories': ['polymorphic-ai-engine-ai-s']})
        self.assertEqual(las.sha, SHA)
        self.assertEqual(las.repo, 'zeus-projekt/polymorphic-ai-engine-ai-s')
        self.assertTrue(all(c[2] == 'GET' for c in gh.calls if 'access_tokens' not in c[1]))

    def test_carneteg_och_ogiltiga_repon_nekas(self):
        with self.assertRaises(rl.RepoLasFel):
            rl.RepoLasare('Carneteg', 'project-zeus', TOKEN)
        with self.assertRaises(rl.RepoLasFel):
            rl.oppna('zeus-projekt', '../x', '1', KEY, request=FakeGitHub())
        with self.assertRaises(rl.RepoLasFel) as e:
            rl.oppna('Carneteg', 'project-zeus', '1', KEY, request=FakeGitHub())
        self.assertNotIn(KEY, str(e.exception))

    def test_las_vid_fast_commit_bara_filer_i_tradet(self):
        gh, las = self.lasare()
        svar = las.las('README.md')
        self.assertTrue(svar['success'])
        self.assertEqual(svar['innehall'], '# Polymorphic\n')
        self.assertEqual(svar['sha'], SHA)
        self.assertIn('?ref=' + SHA, gh.calls[-1][1])
        self.assertFalse(las.las('src/gissad.js')['success'])
        self.assertFalse(las.las('../etc/passwd')['success'])
        self.assertFalse(las.las('.env')['success'], 'en fil med nycklar läses aldrig')
        for hemlig in ('id_ed25519', 'deploy/id_ecdsa', 'id_dsa', '.pypirc', '.envrc', 'app.jks', 'a/b.keystore', '.htpasswd'):
            self.assertTrue(rl.HEMLIG.search(hemlig), hemlig)
        self.assertFalse(rl.HEMLIG.search('src/keystore.js'))
        self.assertEqual(las.lasta, ['README.md'])
        lista = las.lista('src/')
        self.assertEqual(lista['sokvagar'], ['src/app.js', 'src/lib/x.js'])
        self.assertEqual(rl.lasning(las)['lasta'], ['README.md'])
        self.assertEqual(rl.lasning(las)['sha'], SHA)

    def test_felklasser_for_atkomstuppdraget(self):
        with self.assertRaises(rl.RepoLasFel) as e:
            rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=FakeGitHub())
        self.assertEqual(e.exception.felklass, 'ingen_nyckel')
        for status, klass in ((404, 'saknas'), (403, 'behorighet'), (502, 'natverk')):
            with self.assertRaises(rl.RepoLasFel) as e:
                self.lasare(FakeGitHub(repo_status=status))
            self.assertEqual(e.exception.felklass, klass)

        def ingen_installation():
            raise github_app.AppTokenError('installation')
        with self.assertRaises(rl.RepoLasFel) as e:
            rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=FakeGitHub(), token_fn=ingen_installation)
        self.assertEqual(e.exception.felklass, 'installation')
        fel = rl.lasning(fel=e.exception, repo='zeus-projekt/polymorphic-ai-engine-ai-s')
        self.assertEqual(fel['status'], 'fel')
        self.assertEqual(fel['felklass'], 'installation')

    def test_github_som_inte_svarar_ar_inte_en_saknad_installation(self):
        """Pant 2026-12-26 (körning 51864797707): GitHub svarade inte och ägaren fick kortet "installera appen"."""
        def svarar_inte():
            raise github_app.GitHubSvaradeInte('installation')
        with self.assertRaises(rl.RepoLasFel) as e:
            rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=FakeGitHub(), token_fn=svarar_inte)
        self.assertEqual(e.exception.felklass, 'natverk')
        self.assertNotIn(e.exception.felklass, rl.AGARE)

    def test_tomt_repo_ar_last_och_tomt(self):
        _, las = self.lasare(FakeGitHub(size=0, commit_status=409))
        self.assertIsNone(las.sha)
        self.assertEqual(las.sokvagar, [])
        self.assertEqual(rl.lasning(las)['status'], 'ok')

    def test_blocket_sager_vad_som_lastes_eller_varfor_inte(self):
        _, las = self.lasare()
        b = rl.block(las)
        self.assertIn(SHA, b)
        self.assertIn('repo_las', b)
        self.assertIn('"nya"', b)
        f = rl.block(fel=rl.RepoLasFel('ingen_nyckel', 'appens nyckel finns inte'))
        self.assertIn('"kraver_kod": true', f)
        self.assertIn('fortsätter', f)

    def test_verktygen_i_board_ops_formen(self):
        _, las = self.lasare()
        ops = rl.repo_ops(las)
        self.assertEqual(sorted(ops), ['repo_las', 'repo_lista'])
        self.assertTrue(ops['repo_las']({'sokvag': 'src/app.js'})['success'])
        self.assertEqual(ops['repo_lista']({})['antal'], 5)


class InnehalletLoggasAldrig(unittest.TestCase):
    """250 (Qodo, hög): filinnehåll ur projektets privata repo ("innehall") når aldrig körningens logg eller
    händelserna (agent_events). Agentens loop prövas i tests/test_repo_lasning_250.py."""

    MARK = 'PRIVAT-KOD-7f3a91 konfidentiell affärslogik'

    def lasare(self):
        gh = FakeGitHub(files={'README.md': ('# ' + self.MARK + '\n').encode(), 'src/app.js': b'x'})
        return rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)

    def test_maskeraren_hashar_innehall(self):
        import safety_v2
        svar = self.lasare().las('README.md')
        self.assertIn(self.MARK, svar['innehall'])
        ut = json.dumps(safety_v2.maskera({'result': svar}), ensure_ascii=False)
        self.assertNotIn(self.MARK, ut)
        self.assertIn('sha256:', ut)
        self.assertEqual(safety_v2.maskera(svar)['sokvag'], 'README.md')


class AvkortatTrad(unittest.TestCase):
    """250 (Qodo, hög): ett avkortat träd bevisar inte att en fil saknas. Filen läses direkt vid den fasta commiten
    och räknas då som läst; en fil som verkligen saknas (404) nekas som förut."""

    def lasare(self, truncated):
        gh = FakeGitHub(truncated=truncated, tree=['README.md'],
                        files={'README.md': b'# x\n', 'src/djup/motor.js': b'export const m = 1;\n'})
        return gh, rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)

    def test_avkortat_trad_las_direkt_vid_fast_commit(self):
        gh, las = self.lasare(True)
        self.assertTrue(las.trunkerad)
        self.assertNotIn('src/djup/motor.js', las.sokvagar)
        svar = las.las('src/djup/motor.js')
        self.assertTrue(svar['success'], svar)
        self.assertIn('?ref=' + SHA, gh.calls[-1][1])
        self.assertIn('src/djup/motor.js', rl.lasning(las)['lasta'])
        self.assertTrue(rl.lasning(las)['trunkerad'])
        fel = las.las('src/finns_inte.js')
        self.assertFalse(fel['success'])
        self.assertNotIn('src/finns_inte.js', las.lasta)
        self.assertFalse(las.las('.env')['success'], 'en fil med nycklar läses aldrig, inte ens i ett avkortat träd')
        self.assertIn('avkortat', las.lista()['message'])
        self.assertIn('repo_las', rl.block(las))

    def test_helt_trad_laser_inte_utanfor_tradet(self):
        gh, las = self.lasare(False)
        n = len(gh.calls)
        self.assertFalse(las.las('src/djup/motor.js')['success'])
        self.assertEqual(len(gh.calls), n, 'ett fullständigt träd är beviset; ingen läsning utanför det')

    def test_avkortat_trad_metadata_ar_ingen_fil(self):
        """Qodo (medel) och den oberoende granskningen av #588: utanför trädet läses filen i JSON-läget, där type och
        path säger vad sökvägen är. En mapp, en undermodul och en symbolisk länk (till en mapp eller till en fil) blir
        aldrig en läst fil; en vanlig JSON-fil gör det, även [] och ett objekt med type, sha och path."""
        def post(typ, path, **extra):
            return dict({'type': typ, 'name': path.rsplit('/', 1)[-1], 'path': path, 'sha': 'b' * 40, 'size': 0,
                         '_links': {}, 'git_url': None, 'html_url': None, 'download_url': None}, **extra)
        meta = {
            'src/djup': [post('file', 'src/djup/motor.js'), post('dir', 'src/djup/inre')],
            'vendor/lib': post('submodule', 'vendor/lib', submodule_git_url='https://github.com/x/y.git'),
            'lank': post('symlink', 'lank', target='src/djup'),
            # En länk till en fil: GitHub svarar med målfilen (målets path), här en fil med nycklar.
            'notes.txt': post('file', 'config/.env', size=4, encoding='base64', content=base64.b64encode(b'K=v\n').decode()),
        }
        filer = {
            'package.json': json.dumps({'name': 'polymorphic', 'type': 'module'}).encode(),
            'data.json': b'[1, 2, 3]\n',
            'config/empty.json': b'[]',
            'config/ser-ut-som-metadata.json': json.dumps(post('file', 'x', size=0)).encode(),
        }
        gh = FakeGitHub(truncated=True, tree=['README.md'], files=filer, meta=meta)
        las = rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)
        for path, ord_ in (('src/djup', 'mapp'), ('vendor/lib', 'undermodul'), ('lank', 'symbolisk länk'),
                           ('notes.txt', 'symbolisk länk')):
            svar = las.las(path)
            self.assertFalse(svar['success'], (path, svar))
            self.assertIn(ord_, svar['message'])
            self.assertNotIn('innehall', svar)
            self.assertNotIn(path, las.lasta)
        for path in filer:
            svar = las.las(path)
            self.assertTrue(svar['success'], (path, svar))
            self.assertEqual(svar['innehall'], filer[path].decode())
        self.assertEqual(rl.lasning(las)['lasta'], list(filer))
        self.assertIn('config/empty.json', rl.lasning(las)['lasta'], 'en tom lista är en fil, ingen mapp')

    def test_tom_lista_ar_ingen_mapp(self):
        """Den oberoende granskningen av #588: [] är en fil (GitHub listar aldrig en tom mapp)."""
        self.assertIsNone(rl.contents_slag({'type': 'file', 'path': 'a.json', 'sha': 'c' * 40}, 'a.json'))
        self.assertEqual(rl.contents_slag([], 'a'), 'dir')  # JSON-läget: en lista är alltid en mapps innehåll
        self.assertEqual(rl.contents_slag({'type': 'file', 'path': '.env'}, 'notes.txt'), 'symlink')
        self.assertEqual(rl.contents_slag({'type': 'submodule', 'path': 'v'}, 'v'), 'submodule')

    def test_stort_trad_ar_avkortat(self):
        gh = FakeGitHub(tree=['f%05d.txt' % i for i in range(rl.MAX_SOKVAGAR + 1)])
        las = rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)
        self.assertTrue(las.trunkerad)
        self.assertEqual(len(las.sokvagar), rl.MAX_SOKVAGAR)


class HemligaFiler(unittest.TestCase):
    """Den oberoende granskningen av #588: en symbolisk länk i trädet läses aldrig (GitHub skulle följa den till
    målet), och listan över filer med nycklar omfattar Terraforms tillstånd och tjänstekontonas nyckelfiler."""

    def test_symbolisk_lank_i_tradet_lases_aldrig(self):
        gh = FakeGitHub(tree=['README.md', 'notes.txt'], modes={'notes.txt': '120000'},
                        files={'README.md': b'# x\n', 'notes.txt': b'HEMLIG=1\n'})
        las = rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)
        n = len(gh.calls)
        svar = las.las('notes.txt')
        self.assertFalse(svar['success'])
        self.assertIn('symbolisk länk', svar['message'])
        self.assertEqual(len(gh.calls), n, 'länken hämtas aldrig')
        self.assertNotIn('notes.txt', las.lasta)
        self.assertTrue(las.las('README.md')['success'])

    def test_fler_nyckelfiler_lases_aldrig(self):
        vagar = ['infra/prod.tfstate', 'infra/prod.tfstate.backup', 'infra/prod.tfvars', 'deploy/bygg-sa.json',
                 'gcp/service-account.json', 'gcp/service_account_key.json', 'credentials.json']
        gh = FakeGitHub(tree=['README.md'] + vagar, files={v: b'{"private_key": "x"}' for v in vagar})
        las = rl.oppna('zeus-projekt', 'polymorphic-ai-engine-ai-s', '', '', request=gh, token_fn=lambda: TOKEN)
        n = len(gh.calls)
        for v in vagar:
            svar = las.las(v)
            self.assertFalse(svar['success'], v)
            self.assertIn('nycklar', svar['message'])
        self.assertEqual(len(gh.calls), n)
        self.assertEqual(las.lasta, [])
        for v in ('package.json', 'src/sa.json.js', 'docs/account.json'):
            self.assertIsNone(rl.HEMLIG.search(v), v)


if __name__ == '__main__':
    unittest.main()
