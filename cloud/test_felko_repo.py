"""419: molnets signal till felkön (cloud/felko_repo.py). Inga nycklar, inga anrop utåt."""
import json
import unittest

from cloud import felko_repo as fr

TASK = '6d28501b-5f41-41e8-9139-f48c437a5dd0'
SHA = '412e79da' + '0' * 32


def github(svar):
    anrop = []

    def request(host, path, headers, maximum, *, method='GET', body=None):
        anrop.append((host, path, method, headers.get('Authorization')))
        return svar[path]
    return request, anrop


class MainHead(unittest.TestCase):
    def test_laser_standardgrenens_head_och_tid(self):
        req, anrop = github({
            '/repos/zeus-projekt/dagens-vattenstand-och-bad': (200, json.dumps({'default_branch': 'main'}).encode()),
            '/repos/zeus-projekt/dagens-vattenstand-och-bad/commits/main':
                (200, json.dumps({'sha': SHA, 'commit': {'committer': {'date': '2026-12-05T17:10:00Z'}}}).encode())})
        sha, at = fr.main_head('zeus-projekt/dagens-vattenstand-och-bad', 'tok', request=req)
        self.assertEqual((sha, at), (SHA, '2026-12-05T17:10:00+00:00'))
        self.assertTrue(all(h == 'api.github.com' and m == 'GET' and a == 'Bearer tok' for h, _, m, a in anrop))

    def test_nekar_carneteg_och_ogiltigt_repo(self):
        for repo in ('Carneteg/project-zeus', 'carneteg/x-y', 'zeus-projekt/../x', 'zeus-projekt', ''):
            with self.assertRaises(ValueError):
                fr.main_head(repo, 'tok', request=lambda *a, **k: self.fail('inget anrop'))

    def test_ogiltig_commit(self):
        req, _ = github({
            '/repos/zeus-projekt/abc': (200, b'{"default_branch":"main"}'),
            '/repos/zeus-projekt/abc/commits/main': (200, b'{"sha":"x","commit":{}}')})
        with self.assertRaises(ValueError):
            fr.main_head('zeus-projekt/abc', 'tok', request=req)


class Kor(unittest.TestCase):
    def test_signal_per_kandidat_och_fel_stoppar_inte_andra(self):
        lamnat = []

        def rpc(namn, args):
            if namn == 'zeus_felko_repo_kandidater_419':
                return [{'task': TASK, 'repo': 'zeus-projekt/dagens-vattenstand-och-bad'},
                        {'task': TASK.replace('6', '7'), 'repo': 'zeus-projekt/elpriskollen'},
                        {'task': 'inte-en-uuid', 'repo': 'zeus-projekt/x1'}]
            lamnat.append(args)
            return {'utfall': 'kors_igen'}

        def head(repo, token):
            if repo.endswith('elpriskollen'):
                raise ValueError('commit 500')
            return SHA, '2026-12-05T17:10:00+00:00'
        ut = fr.kor(rpc, lambda org, slug: f'tok-{org}-{slug}', head=head)
        self.assertEqual(lamnat, [{'p_task': TASK, 'p_sha': SHA, 'p_commit_at': '2026-12-05T17:10:00+00:00'}])
        self.assertEqual([r['felko419'] for r in ut], ['kors_igen', 'fel', 'ogiltig_kandidat'])
        self.assertNotIn('tok', json.dumps(ut))

    def test_utan_419_i_drift(self):
        def rpc(namn, args):
            raise fr.Saknas(namn)
        self.assertEqual(fr.kor(rpc, lambda *a: self.fail('ingen nyckel')), [{'felko419': 'saknas'}])

    def test_rpc_saknas_ger_saknas(self):
        def request(host, path, headers, maximum, *, method='GET', body=None):
            self.assertEqual((host, path, method), (fr.HOST, '/rest/v1/rpc/zeus_felko_repo_kandidater_419', 'POST'))
            return 404, b'{"code":"PGRST202","message":"x"}'
        with self.assertRaises(fr.Saknas):
            fr.rpc_anrop('nyckel', request=request)('zeus_felko_repo_kandidater_419', {})
        with self.assertRaises(ValueError):
            fr.rpc_anrop('nyckel', request=request)('zeus_byggorder_kor_igen', {})

    def test_main_utan_nycklar(self):
        self.assertEqual(fr.main({}), 0)


if __name__ == '__main__':
    unittest.main()
