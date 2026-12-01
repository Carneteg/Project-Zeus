"""Återspela reservgranskningens PR-underlag i lokala Git-repon, utan anrop till en modell."""
import re
import unittest
from unittest import mock

from cloud import projektbygge as pb
from cloud import projektpr as pp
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
        run_order = pp.run_order
        with mock.patch.object(pp, 'run_order', side_effect=lambda *a, **k: run_order(*a, **k, prov=prov)):
            return self.flode.kor(bygg, gh, granskare=None, rad=True,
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
        self.assertEqual(request['las_familjer'], ['openai', 'xiaomi_mimo'])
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

        self.assertEqual(res['granskning'], 'rad_ej_genomford')
        self.assertIn(f'Orderbilagan {self.orderfil} kunde inte styrkas', res['granskningsrad']['motivering'])
        self.assertEqual(reviewer.anrop, [])
        self.assertEqual(self.flode.merges(gh)[0]['sha'], res['head'])

    def test_journalen_maste_innehalla_orderdelens_rubrik_pa_slutrevisionen(self):
        def byt_ut_journal(wt, _):
            (wt / self.journal).write_text('# Byggjournal\n\n## Del 2: Annan del\n'
                                          'Hänvisning till ## Del 1: förra avsnittet.\n', encoding='utf-8')

        res, _, reviewer = self.kor(self.flode.BYGG, fixture.FakeGitHub(), prov=byt_ut_journal)

        self.assertEqual(res['granskning'], 'rad_ej_genomford')
        self.assertIn(f'Orderbilagan {self.journal} kunde inte styrkas', res['granskningsrad']['motivering'])
        self.assertEqual(reviewer.anrop, [])
