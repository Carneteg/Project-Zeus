"""Återspela reservgranskningens PR-underlag i lokala Git-repon, utan anrop till en modell."""
import re
import unittest
from unittest import mock

from cloud import projektbygge as pb
from cloud import test_projektpr as fixture


class Reservgranskning(unittest.TestCase):
    def setUp(self):
        self.flode = fixture.Flodet()
        self.flode.setUp()
        self.addCleanup(self.flode.tearDown)
        order = fixture.order()
        self.orderfil = pb.order_path(order)
        self.journal = pb.journal_path(order)

    def kor(self, bygg, gh, *, prov=None, **orderfalt):
        return self.flode.kor(bygg, gh, granskare=None, typad=True, prov=prov,
                              familjer=lambda: ['anthropic', 'openai', 'xiaomi_mimo'],
                              granskarens_modell='openai/gpt-6.1-sol', **orderfalt)

    def test_endast_orderunika_bilagor_anges_och_hela_diffen_granskas(self):
        annan_order = 'docs/zeus/orders/11111111-2222-4333-8444-555555555555.md'
        bygg = [[fixture.tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>'),
                 fixture.tool('write_file', 2, sokvag=annan_order, innehall='Produktfil med liknande namn')],
                [fixture.journal_anrop(3), fixture.tool('klar', 12, sammanfattning='Sidan finns.')]]
        res, _, reviewer = self.kor(bygg, fixture.FakeGitHub(), sokvagar=['index.html', annan_order])

        self.assertEqual(res['granskning'], 'godkand')
        request, = reviewer.anrop
        self.assertEqual(request['las_familjer'], ['openai'])
        segment = request['system'].split('orderns tekniska PR-bilagor: ', 1)[1].split('. De hör', 1)[0]
        self.assertCountEqual(re.findall(r'`([^`]+)`', segment), [self.journal, self.orderfil])
        self.assertIn('Granska bilagornas innehåll och all kod som visas i diffen', request['system'])
        diff = request['messages'][0]['content']
        for path in (self.journal, self.orderfil, annan_order, 'index.html'):
            self.assertIn(f'diff --git a/{path} b/{path}', diff)
        self.assertIn('+## Del 1:', diff)
        self.assertIn('+Produktfil med liknande namn', diff)

    def test_orderfilens_exakta_blob_kravs(self):
        def andrat_radslut(wt, _):
            fil = wt / self.orderfil
            fil.write_bytes(fil.read_bytes().replace(b'\n', b'\r\n'))

        gh = fixture.FakeGitHub()
        res, _, reviewer = self.kor(self.flode.BYGG, gh, prov=andrat_radslut)

        self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
        self.assertIn(f'Orderbilagan {self.orderfil} kunde inte styrkas', res['motivering'])
        self.assertEqual(reviewer.anrop, [])
        self.assertEqual(self.flode.merges(gh), [])

    def test_journalen_maste_innehalla_orderdelens_rubrik_pa_slutrevisionen(self):
        def byt_ut_journal(wt, _):
            (wt / self.journal).write_text('# Byggjournal\n\n## Del 2: Annan del\n'
                                          'Hänvisning till ## Del 1: förra avsnittet.\n', encoding='utf-8')

        res, _, reviewer = self.kor(self.flode.BYGG, fixture.FakeGitHub(), prov=byt_ut_journal)

        self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
        self.assertIn(f'Orderbilagan {self.journal} kunde inte styrkas', res['motivering'])
        self.assertEqual(reviewer.anrop, [])


KRAVFIL = 'tests/krav/K1.krav.mjs'


class FakeKravprov:
    """Kravprov som Zeus skrev före bygget (435), utan modell och node."""
    ids, fore, kostnad_sek, omskrivna, dom_tid = ['K1'], {'K1': False}, 0.0, {}, 0

    def __init__(self, kp, wt, sandbox):
        self.wt, self.skrivna = wt, {KRAVFIL: "// krav å\nimport test from 'node:test';\n"}

    def forbered(self, *_):
        for path, text in self.skrivna.items():
            (self.wt / path).parent.mkdir(parents=True, exist_ok=True)
            (self.wt / path).write_text(text, encoding='utf-8')
        return self

    def arbetsvagar(self):
        return list(self.skrivna)

    def ordertext(self):
        return '## Låsta kravprov i tests/krav/\n\n- Prövas i denna del och ska vara gröna: K1\n'

    def forhand(self):
        return None

    def kontrollera(self, entries):
        return {'fore': self.fore, 'efter': {'K1': True}, 'skrivna': sorted(self.skrivna)}


class KravprovSomBilagor(unittest.TestCase):
    """Elpriskollen 2026-12-22: granskaren flaggade Zeus egna kravprov som filer utanför ordern."""

    setUp = Reservgranskning.setUp
    kor = Reservgranskning.kor

    def kor_med_kravprov(self, prov=None):
        with mock.patch.object(fixture.pp.kpm, 'hamta', return_value={'krav': [], 'i_ordern': ['K1']}), \
                mock.patch.object(fixture.pp.kpm, 'Kravprov', FakeKravprov):
            return self.kor(self.flode.BYGG, fixture.FakeGitHub(), prov=prov)

    def test_zeus_egna_kravprov_anges_som_orderns_bilagor(self):
        res, _, reviewer = self.kor_med_kravprov()

        self.assertEqual(res['granskning'], 'godkand')
        request, = reviewer.anrop
        segment = request['system'].split('orderns tekniska PR-bilagor: ', 1)[1].split('. De hör', 1)[0]
        self.assertCountEqual(re.findall(r'`([^`]+)`', segment), [self.journal, self.orderfil, KRAVFIL])
        self.assertIn(f'+++ b/{KRAVFIL}', request['messages'][0]['content'])
        # Pant 2026-12-25: granskaren ska veta att Zeus, inte byggaren, skrev eller bytte provet.
        self.assertIn(f'skrivna av Zeus själv före bygget, inte av byggaren: `{KRAVFIL}`.', request['system'])

    def test_andrat_kravprov_styrks_aldrig(self):
        def andra(wt, _):
            (wt / KRAVFIL).write_text('// tomt prov\n', encoding='utf-8')

        res, _, reviewer = self.kor_med_kravprov(prov=andra)

        self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
        self.assertIn(f'Orderbilagan {KRAVFIL} kunde inte styrkas', res['motivering'])
        self.assertEqual(reviewer.anrop, [])
