"""Förkontrollen rapporterar men ändrar aldrig bygget. Inga modeller, inget nät och ingen webbläsare."""
import contextlib
import io
from pathlib import Path
import tempfile
import unittest
from unittest import mock

from cloud import forkontroll as fk
from cloud import projektpr as pr

ORDER = {'order_id': 'o1', 'task_id': 't1', 'forsok': 1, 'slug': 'prov', 'mal': 'x\n\nLärdom: exakt commit-SHA'}


class Avbrott(Exception):
    pass


class Db:
    def __init__(self, **egen):
        self.sparat = []
        self.rad = {'plan_id': 'p1', 'del_nr': 2, 'titel': 'Del två', 'mal': 'Skriv filen.',
                    'klart_nar': ['README.md anger en 40-teckens commit-SHA'], 'sokvagar': ['README.md'], 'klara': [1],
                    'delar': [{'nr': 1, 'titel': 'Del ett', 'mal': 'a', 'klart_nar': ['b'], 'sokvagar': ['a.md']},
                              {'nr': 2, 'titel': 'Gammal', 'mal': 'Gammal', 'klart_nar': ['c'], 'sokvagar': ['c.md']}]} | egen

    def forkontroll_underlag(self, order_id):
        return self.rad

    def forkontroll_spara(self, task_id, data):
        self.sparat.append((task_id, data))


class ForkontrollTest(unittest.TestCase):
    def kor(self, db, k1=None, order=ORDER, filer=None):
        ut = io.StringIO()
        with tempfile.TemporaryDirectory() as mapp, contextlib.redirect_stderr(ut), \
                mock.patch.object(fk.pp, 'kor_k1', lambda *_: []):
            Path(mapp, 'README.md').write_text('Hej', encoding='utf-8')
            fk.rapportera(order, mapp, filer or (lambda: ['README.md', 'ORDER.md', '']), db, k1 or (lambda: {}), Avbrott)
        return ut.getvalue()

    def test_omojlig_order_rapporteras_med_orderns_egen_text(self):
        db = Db()
        logg = self.kor(db)
        (task, data), = db.sparat
        self.assertEqual((task, data['order'], data['forsok'], data['stopp']), ('t1', 'o1', 1, 1))
        self.assertIn('commit-SHA', next(f['text'] for f in data['fynd'] if f['niva'] == 'stopp'))
        self.assertIn('"stopp": 1', logg)
        self.assertNotIn('commit-SHA', logg)  # jobbloggen är publik

    def test_mojlig_order_far_inget_stopp_av_historiken_i_malet(self):
        db = Db(klart_nar=['README.md har en rubrik'], mal='Skriv filen.\n\nRättning 1 av 2. exakt commit-SHA' + 'x' * 4000)
        self.kor(db)
        self.assertEqual(db.sparat[0][1]['stopp'], 0)

    def test_fel_andrar_inget_och_avslojar_inget(self):
        def fel(*_):
            raise RuntimeError('hemlig projekttext')
        for byt in ({'k1': fel}, {'filer': fel}):
            db = Db()
            logg = self.kor(db, **byt)
            self.assertEqual(db.sparat, [])
            self.assertIn('RuntimeError', logg)
            self.assertNotIn('hemlig', logg)
        db = Db()
        db.forkontroll_spara = fel
        self.assertIn('RuntimeError', self.kor(db))

    def test_avbrott_svaljs_inte(self):
        def avbryt():
            raise Avbrott()
        with self.assertRaises(Avbrott):
            self.kor(Db(), k1=avbryt)

    def test_order_utan_plan_hoppas_over(self):
        db = Db()
        db.rad = None
        self.assertEqual(self.kor(db), '')
        self.assertEqual(db.sparat, [])

    def test_databasen_laser_ordern_och_skriver_en_handelse(self):
        klient = mock.MagicMock()
        klient.table.return_value.select.return_value.eq.return_value.execute.return_value.data = []
        db = pr.Databas(klient, 'w1')
        self.assertIsNone(db.forkontroll_underlag('o1'))
        db.forkontroll_spara('t1', {'antal': 0})
        klient.table.assert_called_with('agent_events')
        klient.table.return_value.insert.assert_called_once_with(
            {'task_id': 't1', 'worker_id': 'w1', 'event_type': 'forkontroll', 'data': {'antal': 0}})


if __name__ == '__main__':
    unittest.main()
