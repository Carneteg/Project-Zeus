"""K1 del 2 (Tobias "rätta k1" 2026-12-19): publiceringsgrinden stoppar en del bara för K1-fel som den publika
sidan inte redan har. Hela paketet krävs fortfarande i leveranskvittot och vid projektslutet."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest import mock

try:
    from playwright.sync_api import sync_playwright
except ImportError:
    sync_playwright = None

from cloud import projektpr as pp
from cloud.test_projektpr import KvittoDb, FakeGitHub, MERGE_SHA, vercel, pris_prov, order

PAKET = ['robots.txt', 'sitemap.xml', 'standardsida /om']


class K1Db(KvittoDb):
    """Leveranskvittot med 466:s villkor: klar kräver att både byggd och publik K1 är godkända."""

    def bedom(self):
        k = super().bedom()
        g = self.kv.get('publiceringsgrind')
        if not (g and g['byggd'].get('godkand') and g['publik'].get('godkand')):
            k['saknas'] = k['saknas'] + ['publiceringsgrind']
            k['status'] = self.kv['status'] = 'ofullstandig'
        return k

    def rpc(self, name, args):
        if name == 'zeus_publiceringskrav_466':
            return {'projektklass': 'prov', 'projekt': 'p1'}
        if name == 'zeus_publiceringskvitto_466':
            self.rpcs.append((name, args))
            self.kv['publiceringsgrind'] = args['p_kvitto']
            return None
        return super().rpc(name, args)

    def egna_erbjudanden(self, projekt):
        return {'egna_betallankar': [f'https://buy.stripe.com/{projekt}'], 'egna_priser': ['7']}


def resultat(fel):
    return {'godkand': not fel, 'fel': sorted(fel), 'varningar': []}


class NyaFel(unittest.TestCase):
    def test_bara_fel_som_inte_fanns_fore(self):
        self.assertEqual(pp.k1_nya_fel(PAKET + ['säkerhetsheaders'], PAKET), ['säkerhetsheaders'])
        self.assertEqual(pp.k1_nya_fel(PAKET, PAKET), [])
        self.assertEqual(pp.k1_nya_fel(['robots.txt'], PAKET), [])  # delen rättade en del av paketet

    def test_krav_och_innehall_stoppar_alltid(self):
        # Granskningen av #1668: fel som hänger på projektets krav eller inte säger var de sitter får aldrig
        # räknas som "fanns redan". Löfteslistans fel (K1_SLUTFEL) prövas i stället vid projektslutet, se
        # test_loftesfel_provas_vid_projektslutet.
        for fel in ('DPIA', 'S11', 'ångerrätt', 'köpvillkor', 'datafärskhet', 'kontrast', 'osäker länk',
                    'axe color-contrast', 'platshållare', 'projektklass eller skuggläge'):
            with self.subTest(fel=fel):
                self.assertEqual(pp.k1_nya_fel(PAKET + [fel], PAKET + [fel], {'projektklass': 'prov'}), [fel])

    def test_testprojektets_klass(self):
        fel = PAKET + ['projektklass eller skuggläge']
        self.assertEqual(pp.k1_nya_fel(fel, fel, {'projektklass': 'test'}), [])
        self.assertEqual(pp.k1_nya_fel(fel, fel, {'projektklass': 'test', 'skugglage': True}),
                         ['projektklass eller skuggläge'])
        self.assertEqual(pp.k1_nya_fel(fel, PAKET, {'projektklass': 'test'}), [])

    def test_fore_med_lasning_utan_svar_ar_okant(self):
        def granska(bas, krav, katalog, *, get):
            get(bas + '/')
            get(bas + '/robots.txt')
            return resultat(['robots.txt'])
        svar = {'https://x.vercel.app/': (200, b'<html>', {}), 'https://x.vercel.app/robots.txt': (0, b'', {})}
        with mock.patch.object(pp.k1, 'granska', side_effect=granska), \
                mock.patch.object(pp.k1, 'hamta', side_effect=svar.get), \
                mock.patch.object(pp.k1, 'kvittomapp', return_value='/tmp'):
            self.assertIsNone(pp.k1_fore('https://x.vercel.app', {}))
            svar['https://x.vercel.app/robots.txt'] = (404, b'', {})
            self.assertEqual(pp.k1_fore('https://x.vercel.app', {}), ['robots.txt'])

    def test_kallans_driftstopp_gor_inte_fore_laget_okant(self):
        kalla = 'https://kalla.se/'

        def granska(bas, krav, katalog, *, get):
            get(kalla)
            return resultat(['extern länk', 'robots.txt'])
        with mock.patch.object(pp.k1, 'granska', side_effect=granska), \
                mock.patch.object(pp.k1, 'hamta', return_value=(0, b'', {})), \
                mock.patch.object(pp.k1, 'kvittomapp', return_value='/tmp'):
            self.assertEqual(pp.k1_fore('https://x.vercel.app', {'kallankar': {kalla: 'Källa'}}),
                             ['extern länk', 'robots.txt'])
            self.assertIsNone(pp.k1_fore('https://x.vercel.app', {}))

    @unittest.skipUnless(sync_playwright and (shutil.which('chromium') or shutil.which('google-chrome')),
                         'Chromium och Playwright krävs')
    def test_hela_grinden_laser_kallan_ur_datakallor(self):
        from scripts import publiceringsgrind as k1
        bas = 'https://zeus-elpriskollen.vercel.app'
        krav = {'projektklass': 'prov', 'kallankar': k1.KALLANKAR['elpriskollen']}

        def fel(kalla):
            def get(url):
                if url == bas + '/datakallor.json':
                    return 200, json.dumps({'kallor': [{'kalla': kalla}]}).encode(), {}
                html = '<h1>Rubrik</h1><a href="https://www.elprisetjustnu.se">Källa</a>'
                return 200, html.encode(), {'content-type': 'text/html; charset=utf-8'}
            with tempfile.TemporaryDirectory() as mapp:
                return k1.granska(bas, krav, mapp, get=get)['fel']
        self.assertNotIn('extern länk', fel('Elpriset just nu.se'))
        self.assertIn('extern länk', fel('Annan källa'))

    def test_sidbundna_fel_jamfors_per_sida(self):
        # Codex på #1668: att /om redan saknar en säkerhetsheader får inte släppa igenom att startsidan tappar den.
        fore = pp.k1_id({'fel': ['säkerhetsheaders'], 'sidfel': {'/om': ['säkerhetsheaders']}})
        self.assertEqual(fore, ['säkerhetsheaders /om'])
        efter = pp.k1_id({'fel': ['säkerhetsheaders', 'metadata'],
                          'sidfel': {'/om': ['säkerhetsheaders'], '/': ['säkerhetsheaders', 'metadata']}})
        self.assertEqual(pp.k1_nya_fel(efter, fore), ['metadata /', 'säkerhetsheaders /'])
        samma = pp.k1_id({'fel': ['säkerhetsheaders'], 'sidfel': {'/om': ['säkerhetsheaders']}})
        self.assertEqual(pp.k1_nya_fel(samma, fore), [])

    def test_sidbundet_fel_utan_sida_tals_aldrig(self):
        # Ett resultat utan sidfel (äldre grind) ger bara namnet, som inte finns bland de tålda.
        utan = pp.k1_id({'fel': ['metadata', 'robots.txt']})
        self.assertEqual(utan, ['metadata', 'robots.txt'])
        self.assertEqual(pp.k1_nya_fel(utan, utan), ['metadata'])

    def test_innehallsfel_pa_sida_stannar_som_namn(self):
        # sidfel kan bära innehållsfel som inte är sidbundna paketfel; de jämförs bara som namn och stoppar.
        r = {'fel': ['platshållare'], 'sidfel': {'/': ['platshållare']}}
        self.assertEqual(pp.k1_id(r), ['platshållare'])
        self.assertEqual(pp.k1_nya_fel(pp.k1_id(r), pp.k1_id(r)), ['platshållare'])

    def test_loftesfel_provas_vid_projektslutet(self):
        # Tobias 2026-12-22: ägarens löfteslista (strategi och externa länkar) stoppar inte en del, varken nya
        # eller gamla fel och inte heller vid okänt före-läge. Andra innehållsfel stoppar som förut.
        fel = ['extern länk', 'målytor', 'strategi data', 'strategi pengar']
        self.assertEqual(pp.k1_nya_fel(fel, []), ['målytor'])
        self.assertEqual(pp.k1_nya_fel(fel, None), ['målytor'])
        self.assertEqual(pp.k1_nya_fel(['strategi geografi', 'strategi agande'], ['metadata /']), [])
        self.assertTrue(pp.K1_SLUTFEL.isdisjoint(pp.K1_TALS))

    def test_osaker_lank_har_eget_namn(self):
        # Granskningsrunda 1/3 (#1721): en länk som inte är https får inte heta 'extern länk', annars släpper
        # K1_SLUTFEL javascript:, http: och data: ända till projektslutet.
        from scripts import publiceringsgrind as k1
        bas = 'https://zeus-x.vercel.app'
        sida = {'html': '', 'text': '', 'avsandare': 'a', 'epost': False, 'integritet': True,
                'meta': ['t', 'd', bas + '/', bas + '/f.png', 'i', bas + '/b.png'], 'h1': 'Rubrik',
                'formular': [], 'loften': [],
                'lankar': ['javascript:alert(1)', 'http://example.com/', 'https://example.com/']}
        las = lambda url: (200, b'', {'content-type': 'image/png'})
        fel = k1.innehall(sida, {'avsandare': 'a', 'namn': 'x'}, bas, las)
        self.assertIn('osäker länk', fel)
        self.assertIn('extern länk', fel)
        self.assertEqual(pp.k1_nya_fel(sorted(fel), []), ['osäker länk'])

    def test_bara_projektets_egen_betallank_godtas(self):
        # Elpriskollen plan 15 del 5 (provkörd 2026-12-22): betallänken skapas under bygget och kan inte stå i
        # ägarens lista i förväg. Bara exakt den sparade länken släpps; andra Stripe-länkar stoppar som förut.
        from scripts import publiceringsgrind as k1
        bas = 'https://zeus-x.vercel.app'
        egen = 'https://buy.stripe.com/test_egen1'

        def fel(lank, **krav):
            sida = {'html': '', 'text': '', 'avsandare': 'a', 'epost': False, 'integritet': True,
                    'meta': ['t', 'd', bas + '/', bas + '/f.png', 'i', bas + '/b.png'], 'h1': 'Rubrik',
                    'formular': [], 'loften': [], 'lankar': [lank]}
            las = lambda url: (200, b'', {'content-type': 'image/png'})
            return pp.k1_nya_fel(sorted(k1.innehall(sida, {'avsandare': 'a', 'namn': 'x'} | krav, bas, las)), [])

        self.assertEqual(fel(egen, egna_betallankar=[egen]), [])
        self.assertEqual(fel(egen), ['länkens ägare'])
        self.assertEqual(fel(egen, egna_betallankar=[]), ['länkens ägare'])
        for frammande in ('https://buy.stripe.com/test_annan', egen + '2', egen + '?x=1', egen + '#x',
                          'https://buy.stripe.com.evil.se/betal/test_egen1', 'https://evil.se/betal'):
            with self.subTest(lank=frammande):
                self.assertEqual(fel(frammande, egna_betallankar=[egen]), ['länkens ägare'])
        # En sparad rad räcker inte för andra slag av länkar.
        for lank in ('https://checkout.stripe.com/c/x', 'https://evil.se/betal', bas + '/avregistrera'):
            with self.subTest(sparad=lank):
                self.assertEqual(fel(lank, egna_betallankar=[lank]), ['länkens ägare'])
        self.assertEqual(fel(egen, lankar={egen: 'a'}), [])  # ägarens lista gäller som förut

    def test_prisraden_godtas_bara_nar_den_ar_det_sparade_priset(self):
        # 509: priset måste synas för ett intäktsprojekt, men raden kan inte stå i ägarens löfteslista i förväg.
        from scripts import publiceringsgrind as k1
        bas = 'https://zeus-x.vercel.app'

        def fel(rad, priser=('7.00', '1249.50'), markt=False, **krav):
            sida = {'html': '', 'text': 'Rubrik\n' + rad, 'avsandare': 'a', 'epost': False, 'integritet': True,
                    'meta': ['t', 'd', bas + '/', bas + '/f.png', 'i', bas + '/b.png'], 'h1': 'Rubrik',
                    'formular': [], 'loften': [('pengar', rad)] if markt else [], 'lankar': []}
            las = lambda url: (200, b'', {'content-type': 'image/png'})
            return k1.innehall(sida, {'avsandare': 'a', 'namn': 'x', 'egna_priser': list(priser)} | krav, bas, las)

        for rad in ('7 kr inkl. moms per månad', '7 kr/mån inkl. moms', '7 kr per månad, inklusive moms',
                    'Pris: 7,00 kr inkl. moms', '1 249,50 kr inkl. moms', '7 SEK inkl moms.'):
            with self.subTest(rad=rad):
                self.assertEqual(fel(rad), set())
                self.assertEqual(fel(rad, markt=True), set())
                self.assertEqual(fel(rad, priser=()), {'strategi pengar'})
        for rad in ('8 kr inkl. moms per månad', '7,50 kr inkl. moms', '17 kr inkl. moms', '7 kr',
                    '7 kr per månad', '7 kr exkl. moms', '7 kr inkl. moms per år', 'Gratis i en månad, sedan 7 kr inkl. moms',
                    'Du sparar 7 kr inkl. moms', '7 kr inkl. moms per månad, gratis första veckan',
                    'Från 7 kr inkl. moms', '7 kr inkl. moms 8 kr inkl. moms'):
            with self.subTest(rad=rad):
                self.assertEqual(fel(rad), {'strategi pengar'})
        self.assertEqual(fel('7 kr', loften={'pengar': ['7 kr']}), set())  # ägarens lista gäller som förut

    def test_rader_som_agaren_godkant_galler_ordagrant_och_bara_for_projektet(self):
        # Pant plan 12 (2026-12-26): prisraderna behövde ägarens godkännande, och hemligheten ZEUS_STRATEGIER_JSON kan
        # inte läsas och ändras utan att andra projekts rader riskerar att försvinna.
        from scripts import publiceringsgrind as k1
        rad = 'Provet är gratis. Laget betalar 5 kr.'
        bas = 'https://zeus-x.vercel.app'

        def fel(text, slug='x', innehall=None, amne='pengar'):
            with tempfile.TemporaryDirectory() as tmp, mock.patch.dict('os.environ', {'ZEUS_AVSANDARE': 'a'}, clear=True):
                fil = Path(tmp) / 'loften.json'
                fil.write_text(json.dumps(innehall or {'x': {'pengar': [k1.lofteskvitto(rad)]}}))
                with mock.patch.object(k1, 'GODKANDA_LOFTEN', fil):
                    krav = json.loads(json.dumps(k1.strategi(slug)))  # projektslutet skickar kraven som JSON
            sida = {'html': '', 'text': 'Rubrik\n  ' + text + ' ', 'avsandare': 'a', 'epost': False, 'integritet': True,
                    'meta': ['t', 'd', bas + '/', bas + '/f.png', 'i', bas + '/b.png'], 'h1': 'Rubrik',
                    'formular': [], 'loften': [(amne, text)], 'lankar': []}
            return k1.innehall(sida, krav, bas, lambda url: (200, b'', {'content-type': 'image/png'}))

        self.assertEqual(fel(rad), set())
        for text, slug in ((rad[:-1], 'x'), (rad.replace('5', '50'), 'x'), (rad + ' Extra.', 'x'), (rad, 'y')):
            with self.subTest(text=text, slug=slug):
                self.assertEqual(fel(text, slug), {'strategi pengar'})
        self.assertEqual(fel(rad, amne='data'), {'strategi data'})  # godkänd bara under sitt eget ämne
        for trasig in ({'x': {'pengar': [rad]}}, {'x': {'annat': []}}, {'x': {'pengar': 'a' * 64}},
                       {'x': {'pengar': [7]}}, {'x': [k1.lofteskvitto(rad)]}):
            with self.subTest(trasig), self.assertRaises(ValueError):
                fel(rad, innehall=trasig)
        for slug in json.loads(k1.GODKANDA_LOFTEN.read_text(encoding='utf-8')):
            self.assertIsInstance(k1.godkanda_loften(slug), dict)

    def test_byggaren_far_veta_att_prisraderna_ar_godkanda(self):
        from cloud import projektbygge as pb
        with mock.patch.dict('os.environ', {}, clear=True):
            self.assertIn('godkända prisrader', pb.k1_md('lokal-pantinsamling'))
            self.assertNotIn('godkända prisrader', pb.k1_md('nagot-annat'))

    def test_bara_projektets_registrerade_kallank_godtas(self):
        # Elpriskollen (2026-12-22): källans villkor ber om en länk, men K1 fällde den vid projektslutet.
        from scripts import publiceringsgrind as k1
        bas = 'https://zeus-elpriskollen.vercel.app'
        kalla = 'https://www.elprisetjustnu.se/'
        namn = 'Elpriset just nu.se'
        kallor = [{'kalla': namn, 'licens': 'fri'}]
        with mock.patch.dict('os.environ', {'ZEUS_AVSANDARE': 'a'}, clear=True):
            krav = k1.strategi('elpriskollen')
            annat = k1.strategi('vatten')
        with mock.patch.dict('os.environ', {'ZEUS_AVSANDARE': 'a', 'ZEUS_STRATEGIER_JSON': json.dumps(
                {'vatten': {'kallankar': {'https://evil.se/': namn}}})}, clear=True):
            self.assertEqual(k1.strategi('vatten')['kallankar'], {})  # listan finns bara i koden

        def fel(lank, register=kallor, regler=krav, svar=200):
            sida = {'html': '', 'text': '', 'avsandare': 'a', 'epost': False, 'integritet': True,
                    'meta': ['t', 'd', bas + '/', bas + '/f.png', 'i', bas + '/b.png'], 'h1': 'Rubrik',
                    'formular': [], 'loften': [], 'lankar': [lank]}
            las = lambda url: (200 if url.startswith(bas) else svar, b'', {'content-type': 'image/png'})
            return k1.innehall(sida, regler, bas, las, register)

        self.assertEqual(fel(kalla), set())
        self.assertEqual(fel(kalla, svar=500), {'extern länk'})
        # Byggaren skriver datakallor.json, så en rad där räcker aldrig för en annan adress.
        for lank in ('https://evil.se/', kalla + 'x', kalla + '?x=1', kalla + '#x', 'https://elprisetjustnu.se/',
                     'https://www.elprisetjustnu.se.evil.se/', 'https://www.elprisetjustnu.se@evil.se/'):
            with self.subTest(lank=lank):
                self.assertEqual(fel(lank, kallor + [{'kalla': lank, 'lank': lank}, {'kalla': None}]), {'extern länk'})
        self.assertEqual(fel('http://www.elprisetjustnu.se/'), {'osäker länk'})
        self.assertEqual(fel(kalla + 'betala'), {'länkens ägare'})
        # Länken gäller bara när källan är registrerad, och bara i det egna projektet.
        self.assertEqual(fel(kalla, []), {'extern länk'})
        self.assertEqual(fel(kalla, [{'kalla': 'Annan'}, {'kalla': None}, {'kalla': [namn]}, {}]), {'extern länk'})
        self.assertEqual(fel(kalla, regler=annat), {'extern länk'})
        # Står länken i ägarens lista gäller den regeln, med rätt ägare.
        self.assertEqual(fel(kalla, regler=krav | {'lankar': {kalla: 'annan'}}), {'länkens ägare eller svar'})

    def test_egna_erbjudanden_lases_bara_for_projektet(self):
        fragor = []

        class Fraga:
            def __init__(self, rader):
                self.rader = rader

            def select(self, kol):
                return self

            def eq(self, kol, varde):
                fragor.append((kol, varde))
                return Fraga([r for r in self.rader if r[kol] == varde])

            def execute(self):
                return mock.Mock(data=self.rader)

        client = mock.Mock()
        client.table.side_effect = lambda namn: Fraga({'zeus_projekt_erbjudanden': [
            {'project_id': 'p1', 'betallank': 'https://buy.stripe.com/a', 'pris_sek': 7.0},
            {'project_id': 'p2', 'betallank': 'https://buy.stripe.com/b', 'pris_sek': 8.0}]}[namn])
        db = pp.Databas(client, 'w')
        svar = {'projektklass': 'intakt', 'projekt': 'p1'}
        with mock.patch.object(db, 'rpc', side_effect=lambda *_: dict(svar)), \
                mock.patch.object(pp.k1, 'strategi', return_value={'egna_betallankar': ['https://buy.stripe.com/x'],
                                                                         'egna_priser': ['9']}):
            krav = pp.k1_krav(db, 'x', {'order_id': 'o'})
            self.assertEqual((krav['egna_betallankar'], krav['egna_priser']), (['https://buy.stripe.com/a'], ['7.0']))
            self.assertEqual(fragor, [('project_id', 'p1')])
            svar.pop('projekt')
            krav = pp.k1_krav(db, 'x', {'order_id': 'o'})
            self.assertEqual((krav['egna_betallankar'], krav['egna_priser']), ([], []))

    def test_okant_fore_lage_ger_alla_fel(self):
        self.assertEqual(pp.k1_nya_fel(['b', 'a'], None), ['a', 'b'])

    def test_bara_kvar_kraver_alla_villkor(self):
        pub = {'utfall': 'ofullstandig', 'kvitto': {'saknas': ['publiceringsgrind']}}
        self.assertTrue(pp.k1_bara_kvar({'_k1_oforsamrad': True}, pub))
        self.assertFalse(pp.k1_bara_kvar({}, pub))
        self.assertFalse(pp.k1_bara_kvar({'_k1_oforsamrad': True},
                                         {'utfall': 'ofullstandig', 'kvitto': {'saknas': ['publiceringsgrind', 'besoksrad']}}))
        self.assertFalse(pp.k1_bara_kvar({'_k1_oforsamrad': True},
                                         {'utfall': 'publiceringsgrind', 'kvitto': {'saknas': ['publiceringsgrind']}}))


class Leveranskvittot(unittest.TestCase):
    def kor(self, publik, fore):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = K1Db()
        db.besok = True
        o = order() | {'_last_commit': 'b' * 40, '_k1_byggd': resultat(PAKET) | {'sha': 'a' * 40, 'fore': fore}}
        with mock.patch.object(pp.k1, 'strategi', return_value={}), \
                mock.patch.object(pp.k1, 'granska', return_value=resultat(publik)), \
                mock.patch.object(pp.k1, 'kvittomapp', return_value='/tmp'):
            res = pp.registrera_publicering(o, db, pp.GitHub('zeus-projekt/polymorphic', 'tok-1', gh), MERGE_SHA,
                                            sleep=lambda s: None, prov=pris_prov(), besok_vanta_s=0)
        return o, res, db

    def test_samma_brister_som_fore_stoppar_inte_delen(self):
        o, res, db = self.kor(PAKET, PAKET)
        self.assertEqual(res['utfall'], 'ofullstandig')  # kvittot är ärligt: K1 saknas fortfarande
        self.assertEqual(res['kvitto']['saknas'], ['publiceringsgrind'])
        self.assertTrue(pp.k1_bara_kvar(o, res))
        self.assertEqual([n for n, _ in db.rpcs].count('zeus_publiceringskvitto_466'), 1)

    def test_nytt_fel_stoppar_leveransen(self):
        o, res, _ = self.kor(PAKET + ['säkerhetsheaders'], PAKET)
        self.assertEqual(res['utfall'], 'publiceringsgrind')
        self.assertEqual(res['text'], 'K1 stoppar leveransen. säkerhetsheaders')
        self.assertFalse(pp.k1_bara_kvar(o, res))

    def test_sidan_battre_an_bygget_stoppar_inte_delen(self):
        o, res, _ = self.kor([], PAKET)  # bygget hade paketbrister, den publika sidan klarar hela K1
        self.assertEqual(res['kvitto']['saknas'], ['publiceringsgrind'])
        self.assertTrue(pp.k1_bara_kvar(o, res))

    def test_okant_fore_lage_stoppar_som_forut(self):
        o, res, _ = self.kor(PAKET, None)
        self.assertEqual(res['utfall'], 'publiceringsgrind')
        self.assertFalse(pp.k1_bara_kvar(o, res))


if __name__ == '__main__':
    unittest.main()


from cloud.test_projektpr import FakeVaxel, tool, journal_anrop  # noqa: E402
from cloud import test_projektpr as tp  # noqa: E402  (inte Flodet direkt: dess prov skulle köras här igen)


class FöreMerge(unittest.TestCase):
    """Hela vägen: run_order med 466:s publicering. K1 mockas; byggd (rot satt) och publik sida (före merge)."""

    setUp, tearDown, run_git, token = tp.Flodet.setUp, tp.Flodet.tearDown, tp.Flodet.run_git, tp.Flodet.token

    def anrop(self, db, namn):
        return [a for n, a in db.rpcs if n == namn]

    def kor_k1(self, byggd, publik):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = K1Db()
        db.besok = True
        self.prov = pris_prov()
        anrop = []
        self.krav = []

        def granska(bas, krav, katalog, *, rot=None, get=None):
            self.krav.append(krav)
            anrop.append('byggd' if rot else 'publik')
            return resultat(byggd if rot else publik)
        granskare = FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                 'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.',
                                           'kriterier': []}}]])
        granskare.modeller = {'anthropic/x'}
        byggare = FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                             [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]])
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        with mock.patch.object(pp.k1, 'strategi', return_value={}), \
                mock.patch.object(pp.k1, 'granska', side_effect=granska), \
                mock.patch.object(pp.k1, 'kvittomapp', return_value='/tmp'), \
                mock.patch.dict(pp.registrera_publicering.__kwdefaults__, {'prov': self.prov, 'besok_vanta_s': 0}):
            res = pp.run_order(order(), db=db, tokens=self.token, vaxel_factory=lambda klass, pv: fabrik[klass],
                               workroot=self.work / 'r', run_id=123, request=gh,
                               sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git, sleep=lambda s: None,
                               publicering=pp.registrera_publicering)
        return res, db, anrop

    def test_del_utan_nya_k1_fel_mergas(self):
        res, db, anrop = self.kor_k1(PAKET, PAKET)
        self.assertTrue(res['ok'], res.get('motivering'))
        self.assertEqual(anrop, ['byggd', 'publik', 'publik'])  # byggd, sidan före merge, sidan efter merge
        self.assertEqual([a['p_godkand'] for a in self.anrop(db, 'zeus_byggorder_granskad')], [True])
        self.assertEqual(res['publicering']['kvitto']['saknas'], ['publiceringsgrind'])
        kv = self.anrop(db, 'zeus_publiceringskvitto_466')[0]['p_kvitto']
        self.assertEqual(kv['byggd']['fore'], sorted(PAKET))

    def test_projektets_egna_erbjudanden_nar_varje_provning(self):
        # Både före merge och på den publika sidan efteråt; annars stoppas projektets egen betallänk.
        _, _, anrop = self.kor_k1(PAKET, PAKET)
        self.assertEqual([(k.get('egna_betallankar'), k.get('egna_priser')) for k in self.krav],
                         [(['https://buy.stripe.com/p1'], ['7'])] * len(anrop))

    def test_del_med_nytt_k1_fel_stoppas_fore_merge(self):
        res, db, anrop = self.kor_k1(PAKET + ['säkerhetsheaders'], PAKET)
        self.assertFalse(res['ok'])
        self.assertEqual(res['motivering'], 'K1 stoppar publicering. säkerhetsheaders')
        self.assertEqual([a['p_godkand'] for a in self.anrop(db, 'zeus_byggorder_granskad')], [False])
        self.assertEqual(anrop, ['byggd', 'publik'])

    def test_godkant_bygge_laser_inte_sidan_fore(self):
        res, _, anrop = self.kor_k1([], [])
        self.assertTrue(res['ok'], res.get('motivering'))
        self.assertEqual(anrop, ['byggd', 'publik'])  # bara efter merge

