"""401: projektets tjänster (Stripe, e-post, Supabase, API-nycklar) till projektets eget Vercel-projekt.

Ett fejkat Vercel-API och en fejkad databas visar att miljövariabeln sätts från Vault genom servern (med lease), att
hemligheten bara finns i anropets kropp till api.vercel.com och aldrig i en loggrad, ett undantag, resultatet, databasens
kvitto eller ett anrop till GitHub (repot), och att mallvalet har ett fast gränssnitt för byggare 4.
"""
import contextlib
import copy
import io
import json
import unittest

from cloud import provision
from cloud.provision import Blocked, identity, mall_for_plan, mall_rot, run_tjanst_env_one, template_files

HEMLIGHET = 'sk_live_PROV401_aldrig_i_logg_9f3c'
VERCEL_NYCKEL = 'vercel_PROV401_token_77aa'
TJANST = '33333333-3333-4333-8333-333333333333'
PROJEKT = '11111111-1111-4111-8111-111111111111'
LEASE = '44444444-4444-4444-8444-444444444444'
JOBB = {'tjanst_id': TJANST, 'project_id': PROJEKT, 'team_id': 'team_demo', 'vercel_project': 'prj_demo123',
        'env_namn': 'STRIPE_SECRET_KEY', 'lease': LEASE, 'run_id': 77}


class FejkDB:
    """Databasens fyra funktioner för tjänsten, med lease-kontroll som i 401."""

    def __init__(self, jobb=JOBB, varde=HEMLIGHET):
        self.jobb, self.varde = copy.deepcopy(jobb), varde
        self.anrop = []
        self.kvitto = None

    def __call__(self, namn, args):
        self.anrop.append((namn, copy.deepcopy(args)))
        if namn == 'zeus_projekt_tjanst_ta_401':
            return copy.deepcopy(self.jobb)
        lease = {'p_tjanst': TJANST, 'p_lease': LEASE, 'p_run_id': 77}
        if {k: args.get(k) for k in lease} != lease:
            raise RuntimeError('zeus_spärr: tjänstens lease gäller inte (401)')
        if namn == 'zeus_projekt_tjanst_nyckel_401':
            return VERCEL_NYCKEL
        if namn == 'zeus_projekt_tjanst_varde_401':
            return self.varde
        if namn == 'zeus_projekt_tjanst_resultat_401':
            self.kvitto = args['p_resultat']
            return {'tjanst_id': TJANST, 'status': 'satt' if args['p_resultat'].get('ok') else 'fel'}
        raise AssertionError('okänd funktion ' + namn)


class FejkVercel:
    def __init__(self, status=200, svar=None):
        self.status = status
        self.svar = svar if svar is not None else {'created': {'key': 'STRIPE_SECRET_KEY', 'type': 'encrypted'}}
        self.anrop = []

    def __call__(self, host, path, headers, maximum, *, method='GET', body=None):
        self.anrop.append({'host': host, 'path': path, 'headers': dict(headers), 'method': method,
                           'body': None if body is None else json.loads(body)})
        return self.status, json.dumps(self.svar).encode()


def kor(db, vercel):
    ut, fel = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(ut), contextlib.redirect_stderr(fel):
        try:
            res = run_tjanst_env_one(run_id=77, rpc=db, request=vercel)
            undantag = None
        except Exception as e:  # noqa: BLE001  provet läser undantagets text
            res, undantag = None, e
        if res is not None:
            # Som main(): resultatet skrivs ut.
            print(json.dumps({'tjanst': res['status'], **({'code': res['code']} if 'code' in res else {})}))
    return res, undantag, ut.getvalue() + fel.getvalue()


class VercelMiljo(unittest.TestCase):
    def test_miljon_satts_krypterad_fran_vault_med_lease(self):
        db, vercel = FejkDB(), FejkVercel()
        res, undantag, logg = kor(db, vercel)
        self.assertIsNone(undantag)
        self.assertEqual(res, {'status': 'satt', 'tjanst_id': TJANST})
        self.assertEqual([n for n, _ in db.anrop], ['zeus_projekt_tjanst_ta_401', 'zeus_projekt_tjanst_nyckel_401',
                                                    'zeus_projekt_tjanst_varde_401', 'zeus_projekt_tjanst_resultat_401'])
        self.assertEqual(len(vercel.anrop), 1)
        a = vercel.anrop[0]
        self.assertEqual((a['host'], a['method']), ('api.vercel.com', 'POST'))
        self.assertEqual(a['path'], '/v10/projects/prj_demo123/env?upsert=true&teamId=team_demo')
        self.assertEqual(a['body'], {'key': 'STRIPE_SECRET_KEY', 'value': HEMLIGHET, 'type': 'encrypted',
                                     'target': ['production', 'preview']})
        self.assertEqual(a['headers']['Authorization'], 'Bearer ' + VERCEL_NYCKEL)
        self.assertEqual(db.kvitto, {'ok': True})
        # Hemligheten finns bara i Vercel-kroppen: inte i loggen, kvittot eller något databasanrop.
        self.assertNotIn(HEMLIGHET, logg)
        self.assertNotIn(HEMLIGHET, json.dumps(db.anrop))
        self.assertNotIn(VERCEL_NYCKEL, logg)

    def test_inget_anrop_till_github_och_inget_i_repot(self):
        db, vercel = FejkDB(), FejkVercel()
        kor(db, vercel)
        self.assertTrue(all(a['host'] == 'api.vercel.com' for a in vercel.anrop))
        self.assertFalse(any('/repos/' in a['path'] or '/contents/' in a['path'] for a in vercel.anrop))

    def test_vercels_nej_ger_bara_en_fast_kod_aven_nar_svaret_citerar_hemligheten(self):
        for status, kod in ((403, 'permission'), (429, 'quota'), (500, 'unavailable'), (409, 'conflict')):
            with self.subTest(status=status):
                db = FejkDB()
                vercel = FejkVercel(status, {'error': {'message': 'bad value ' + HEMLIGHET}})
                res, undantag, logg = kor(db, vercel)
                self.assertIsNone(undantag)
                self.assertEqual(res, {'status': 'fel', 'tjanst_id': TJANST, 'code': kod})
                self.assertEqual(db.kvitto, {'ok': False, 'service': 'vercel', 'code': kod})
                self.assertNotIn(HEMLIGHET, logg)
                self.assertNotIn(HEMLIGHET, json.dumps(db.kvitto))

    def test_transportfel_lacker_inget(self):
        db = FejkDB()

        def trasig(host, path, headers, maximum, *, method='GET', body=None):
            raise OSError('connection reset while sending ' + body.decode())
        res, undantag, logg = kor(db, trasig)
        self.assertIsNone(undantag)
        self.assertEqual(res['code'], 'transport')
        self.assertNotIn(HEMLIGHET, logg)
        self.assertNotIn(HEMLIGHET, json.dumps(db.kvitto))

    def test_ett_ovantat_fel_avslutar_leasen_med_fast_kod(self):
        db, vercel = FejkDB(), FejkVercel()
        original = provision.API

        class TrasigAPI:
            def __init__(self, *a, **k):
                raise KeyError('ovantat ' + HEMLIGHET)
        provision.API = TrasigAPI
        try:
            res, undantag, logg = kor(db, vercel)
        finally:
            provision.API = original
        self.assertIsNone(undantag)
        self.assertEqual(res, {'status': 'fel', 'tjanst_id': TJANST, 'code': 'transport'})
        self.assertEqual(db.kvitto, {'ok': False, 'service': 'system', 'code': 'transport'})
        self.assertEqual(db.anrop[-1][0], 'zeus_projekt_tjanst_resultat_401')
        self.assertNotIn(HEMLIGHET, logg + json.dumps(db.anrop))

    def test_databasens_nej_ger_inget_vercelanrop(self):
        db, vercel = FejkDB(), FejkVercel()

        def nej(namn, args):
            if namn == 'zeus_projekt_tjanst_varde_401':
                raise RuntimeError('zeus_spärr: tjänstens nyckel är inaktiv (401)')
            return db(namn, args)
        res, undantag, logg = kor(nej, vercel)
        self.assertIsNone(undantag)
        self.assertEqual(res, {'status': 'fel', 'tjanst_id': TJANST, 'code': 'credentials'})
        self.assertEqual(vercel.anrop, [])

    def test_ogiltig_hemlighet_skickas_inte(self):
        for varde in (None, '', 'kort', 'x' * 9000, 12345678):
            with self.subTest(varde=varde):
                db, vercel = FejkDB(varde=varde), FejkVercel()
                res, _, _ = kor(db, vercel)
                self.assertEqual(res['code'], 'credentials')
                self.assertEqual(vercel.anrop, [])

    def test_tom_ko(self):
        db = FejkDB()
        db.jobb = None
        res, undantag, _ = kor(db, FejkVercel())
        self.assertEqual(res, {'status': 'tom_ko'})
        self.assertEqual([n for n, _ in db.anrop], ['zeus_projekt_tjanst_ta_401'])

    def test_ett_avvikande_jobb_stoppas_innan_nagon_nyckel_lases(self):
        for andring in ({'env_namn': 'stripe; rm'}, {'vercel_project': '../prj'}, {'team_id': 'x'},
                        {'run_id': 78}, {'lease': 'inte-uuid'}, {'extra': 1}):
            with self.subTest(andring=andring):
                db, vercel = FejkDB(jobb={**JOBB, **andring}), FejkVercel()
                res, undantag, _ = kor(db, vercel)
                self.assertIsInstance(undantag, Blocked)
                self.assertEqual([n for n, _ in db.anrop], ['zeus_projekt_tjanst_ta_401'])
                self.assertEqual(vercel.anrop, [])

    def test_databasens_kvitto_maste_stamma(self):
        db, vercel = FejkDB(), FejkVercel()

        def fel_kvitto(namn, args):
            svar = db(namn, args)
            return {'tjanst_id': TJANST, 'status': 'fel'} if namn == 'zeus_projekt_tjanst_resultat_401' else svar
        _, undantag, logg = kor(fel_kvitto, vercel)
        self.assertIsInstance(undantag, Blocked)
        self.assertNotIn(HEMLIGHET, str(undantag) + logg)


class Mallval(unittest.TestCase):
    def test_grannssnittet_for_byggare_4(self):
        for plan in (None, {}, {'delar': []}, {'delar': [{'titel': 'Inloggning'}]}, 'skräp'):
            self.assertIn(mall_for_plan(plan), provision.MALLAR)
        self.assertEqual(mall_for_plan(None), 'statisk')
        self.assertEqual(mall_rot('statisk'), provision.MALL)
        for okand in ('saas', '', None, '../projektmall'):
            with self.assertRaises(Blocked):
                mall_rot(okand)

    def test_jobbets_mall_ar_valfri_och_provas(self):
        jobb = {'project_id': PROJEKT, 'lease': LEASE, 'run_id': 1, 'slug': 'poddar', 'repo': 'zeus-projekt/poddar',
                'team_id': 'team_demo', 'existing_project': None}
        self.assertEqual(identity(dict(jobb)), jobb)
        self.assertEqual(identity({**jobb, 'mall': 'statisk'})['mall'], 'statisk')
        with self.assertRaises(Blocked):
            identity({**jobb, 'mall': 'okand'})

    def test_statiska_mallen_ar_oforandrad(self):
        self.assertEqual(template_files('poddar'), template_files('poddar', mall_rot('statisk')))


if __name__ == '__main__':
    unittest.main()
