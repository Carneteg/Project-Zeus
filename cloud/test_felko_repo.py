"""419: molnets kontroll av felköns krav (cloud/felko_repo.py). Inga nycklar, inga anrop utåt."""
import json
import unittest

from cloud import felko_repo as fr

TASK = '6d28501b-5f41-41e8-9139-f48c437a5dd0'
REPO = 'zeus-projekt/dagens-vattenstand-och-bad'
LAS = 'a' * 40
FILER = ['data/hav-id.json', 'tests/fixtures/svar.json']


def github(svar):
    anrop = []

    def request(host, path, headers, maximum, *, method='GET', body=None):
        anrop.append((host, path, method, headers.get('Authorization')))
        return svar[path]
    return request, anrop


def kandidat(**kw):
    k = {'task': TASK, 'order': TASK.replace('6', '8'), 'repo': REPO, 'las_sha': LAS, 'sokvagar': list(FILER)}
    k.update(kw)
    return k


class Main(object):
    """Projektrepots main över tid: head och filerna (sökväg -> blob) per revision."""

    def __init__(self):
        self.revisioner = {LAS: {}}
        self.head_sha = LAS

    def commit(self, sha, **filer):
        self.revisioner[sha] = {**self.revisioner[self.head_sha], **filer}
        self.head_sha = sha

    def head(self, repo, token):
        assert repo == REPO and token == 'tok'
        return self.head_sha

    def blob(self, repo, token, sha, sokvag):
        return self.revisioner[sha].get(sokvag)


class Databasen(object):
    """Signalens regler i korthet (beteendet prövas på riktigt i tests/db/felko_omkorning_419.sql)."""

    def __init__(self, kandidater):
        self.kandidater, self.signaler, self.omkorningar = kandidater, [], 0

    def rpc(self, namn, args):
        if namn == 'zeus_felko_repo_kandidater_419':
            return self.kandidater
        self.signaler.append(args)
        if sorted(f['sokvag'] for f in args['p_filer']) != FILER or args['p_head_sha'] == args['p_las_sha']:
            raise AssertionError('molnet lämnade fel underlag')
        if any(f['blob'] is None for f in args['p_filer']):
            return {'utfall': 'hinder_kvar'}
        self.omkorningar += 1
        self.kandidater = []
        return {'utfall': 'kors_igen', 'nr': self.omkorningar}


class MainHead(unittest.TestCase):
    def test_laser_main_som_bygget(self):
        # Granskningen på PR #1387: bygget läser main (cloud/projektpr.py), så kontrollen läser main, inte standardgrenen.
        req, anrop = github({'/repos/' + REPO + '/commits/main': (200, json.dumps({'sha': 'b' * 40}).encode())})
        self.assertEqual(fr.main_head(REPO, 'tok', request=req), 'b' * 40)
        self.assertEqual(anrop, [('api.github.com', '/repos/' + REPO + '/commits/main', 'GET', 'Bearer tok')])

    def test_nekar_carneteg_och_ogiltigt_repo(self):
        for repo in ('Carneteg/project-zeus', 'carneteg/x-y', 'zeus-projekt/../x', 'zeus-projekt', ''):
            with self.assertRaises(ValueError):
                fr.main_head(repo, 'tok', request=lambda *a, **k: self.fail('inget anrop'))
            with self.assertRaises(ValueError):
                fr.fil_blob(repo, 'tok', 'b' * 40, 'a.json', request=lambda *a, **k: self.fail('inget anrop'))

    def test_ogiltig_commit(self):
        req, _ = github({'/repos/zeus-projekt/abc/commits/main': (200, b'{"sha":"x"}')})
        with self.assertRaises(ValueError):
            fr.main_head('zeus-projekt/abc', 'tok', request=req)


class FilBlob(unittest.TestCase):
    STIG = '/repos/' + REPO + '/contents/data/hav-id.json?ref=' + 'b' * 40

    def test_filen_finns_saknas_eller_ar_en_mapp(self):
        for svar, vant in (((200, json.dumps({'type': 'file', 'path': 'data/hav-id.json', 'sha': 'c' * 40}).encode()), 'c' * 40),
                           ((404, b'{"message":"Not Found"}'), None),
                           ((200, b'[{"type":"file","path":"data/hav-id.json/x","sha":"' + b'c' * 40 + b'"}]'), None),
                           ((200, json.dumps({'type': 'symlink', 'path': 'data/hav-id.json', 'sha': 'c' * 40}).encode()), None)):
            req, anrop = github({self.STIG: svar})
            self.assertEqual(fr.fil_blob(REPO, 'tok', 'b' * 40, 'data/hav-id.json', request=req), vant)
            self.assertEqual(anrop, [('api.github.com', self.STIG, 'GET', 'Bearer tok')])

    def test_fel_fran_github_ar_inget_svar(self):
        req, _ = github({self.STIG: (500, b'{}')})
        with self.assertRaises(ValueError):
            fr.fil_blob(REPO, 'tok', 'b' * 40, 'data/hav-id.json', request=req)

    def test_sokvagen_kodas_och_provas(self):
        req, anrop = github({'/repos/' + REPO + '/contents/data/a%20b%3F.json?ref=' + 'b' * 40: (404, b'{}')})
        self.assertIsNone(fr.fil_blob(REPO, 'tok', 'b' * 40, 'data/a b?.json', request=req))
        for p in ('../x', '/x', 'a//b', 'a/./b', 'a\\b', '', 'a\x01', ':(bogus)x', ':!README.md'):
            with self.assertRaises(ValueError):
                fr.fil_blob(REPO, 'tok', 'b' * 40, p, request=lambda *a, **k: self.fail('inget anrop'))


class Kor(unittest.TestCase):
    def kor(self, db, main):
        return fr.kor(db.rpc, lambda org, slug: 'tok', head=main.head, blob=main.blob)

    def test_rattning_som_landade_under_bygget_kors_om(self):
        # Försöket läste A; filerna kom på main i B medan bygget körde, före felkön. B är inte A och filerna finns.
        main, db = Main(), Databasen([kandidat()])
        main.commit('b' * 40, **{'data/hav-id.json': '1' * 40, 'tests/fixtures/svar.json': '2' * 40})
        ut = self.kor(db, main)
        self.assertEqual(ut, [{'felko419': 'kors_igen', 'task': TASK, 'sha': 'b' * 12, 'saknas': 0}])
        self.assertEqual(db.signaler, [{'p_task': TASK, 'p_las_sha': LAS, 'p_head_sha': 'b' * 40, 'p_filer': [
            {'sokvag': 'data/hav-id.json', 'blob': '1' * 40}, {'sokvag': 'tests/fixtures/svar.json', 'blob': '2' * 40}]}])

    def test_orelaterade_commits_kor_inte_om_och_sedan_den_riktiga_filen(self):
        main, db = Main(), Databasen([kandidat()])
        main.commit('c' * 40, **{'README.md': '3' * 40})
        self.assertEqual(self.kor(db, main)[0]['felko419'], 'hinder_kvar')
        main.commit('d' * 40, **{'data/hav-id.json': '1' * 40})
        self.assertEqual(self.kor(db, main)[0], {'felko419': 'hinder_kvar', 'task': TASK, 'sha': 'd' * 12, 'saknas': 1})
        self.assertEqual(db.omkorningar, 0)
        main.commit('e' * 40, **{'tests/fixtures/svar.json': '2' * 40})
        self.assertEqual(self.kor(db, main)[0]['felko419'], 'kors_igen')
        self.assertEqual(db.omkorningar, 1)
        self.assertEqual([s['p_head_sha'][0] for s in db.signaler], ['c', 'd', 'e'])

    def test_samma_revision_lamnar_ingen_signal(self):
        main, db = Main(), Databasen([kandidat()])
        self.assertEqual(self.kor(db, main), [{'felko419': 'oforandrad', 'task': TASK, 'sha': 'a' * 12}])
        self.assertEqual(db.signaler, [])

    def test_okant_hinder_ger_ingen_kontroll(self):
        # Databasen ger aldrig ett uppdrag utan krav; ett svar utan läst revision eller sökvägar prövas inte heller här.
        main, db = Main(), Databasen([kandidat(las_sha=None), kandidat(sokvagar=[]), kandidat(sokvagar=None),
                                      kandidat(sokvagar=['../x']), kandidat(task='inte-en-uuid')])
        main.commit('b' * 40, **{'data/hav-id.json': '1' * 40, 'tests/fixtures/svar.json': '2' * 40})
        main.head = lambda *a: self.fail('ingen head läses')
        self.assertEqual([r['felko419'] for r in self.kor(db, main)], ['ogiltig_kandidat'] * 5)
        self.assertEqual(db.signaler, [])

    def test_anrop_och_tid_ar_begransade(self):
        # Granskningen på PR #1387: steget delar jobbet med provisioneringen. Varje kandidat kostar nyckeln, main och en
        # per fil (här 4); det som inte ryms skjuts upp till nästa timme.
        main, db = Main(), Databasen([kandidat(task=TASK[:-1] + str(i)) for i in range(5)])
        ut = fr.kor(db.rpc, lambda org, slug: 'tok', head=main.head, blob=main.blob, max_anrop=10)
        self.assertEqual([r['felko419'] for r in ut], ['oforandrad', 'oforandrad', 'uppskjuten', 'uppskjuten', 'uppskjuten'])
        klocka = iter([0, 0] + [300] * 4)
        ut = fr.kor(db.rpc, lambda org, slug: 'tok', head=main.head, blob=main.blob, now=lambda: next(klocka))
        self.assertEqual([r['felko419'] for r in ut], ['oforandrad', 'uppskjuten', 'uppskjuten', 'uppskjuten', 'uppskjuten'])

    def test_fel_for_ett_repo_stoppar_inte_andra(self):
        lamnat = []

        def rpc(namn, args):
            if namn == 'zeus_felko_repo_kandidater_419':
                return [kandidat(repo='zeus-projekt/elpriskollen', task=TASK.replace('6', '7')), kandidat()]
            lamnat.append(args['p_task'])
            return {'utfall': 'kors_igen'}

        def head(repo, token):
            if repo.endswith('elpriskollen'):
                raise ValueError('commit 500')
            return 'b' * 40
        ut = fr.kor(rpc, lambda org, slug: f'tok-{org}-{slug}', head=head, blob=lambda *a: '1' * 40)
        self.assertEqual([r['felko419'] for r in ut], ['fel', 'kors_igen'])
        self.assertEqual(lamnat, [TASK])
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
