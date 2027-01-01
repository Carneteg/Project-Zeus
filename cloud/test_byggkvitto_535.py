"""Lokal växel. Ingen egen modell, loggning av fri text eller nättrafik."""
import contextlib
import hashlib
import io
import tempfile
import unittest
from unittest.mock import Mock

from cloud import projektbygge as pb
from cloud.byggkvitto_535 import Byggkvitto
from cloud.test_projektbygge import FakeVaxel, order


class Avbrott(Exception):
    pass


class ByggkvittoTest(unittest.TestCase):
    def setUp(self):
        self.db = Mock()
        self.o = order(mal='Privat mål med ö, å och ä.', forsok=2)
        self.svar = [{'type': 'text', 'text': 'Prov'}]
        self.klient = FakeVaxel([self.svar, self.svar])
        self.byggare = Byggkvitto(self.klient, self.o, None, 123, self.db, Avbrott, brief=None)
        self.msg = pb.cachad_forfragan([{'role': 'user', 'content': pb.order_md(self.o)}])[1]

    def test_oforandrad_forfragan_och_ett_kvitto(self):
        with tempfile.TemporaryDirectory() as mapp:
            ws = pb.Arbetskatalog(mapp, ['index.html'])
            kontroll = FakeVaxel([self.svar, self.svar])
            for v in (kontroll, self.byggare):
                pb.bygg(self.o, v, ws, tidigare='Tidigare privat svar', max_varv=2, sandbox=None)
        self.assertEqual(self.klient.anrop, kontroll.anrop)
        self.assertEqual(len(self.klient.anrop), 2)
        self.assertEqual(self.byggare.total_sek, kontroll.total_sek)
        self.db.rpc.assert_called_once_with('zeus_byggkvitto_535', {
            'p_korning': self.o['korning_id'], 'p_run': 123, 'p_order': self.o['order_id'],
            'p_task': self.o['task_id'], 'p_forsok': 2,
            'p_mal_sha': hashlib.sha256(self.o['mal'].encode()).hexdigest()})

    def test_separat_brief_och_import(self):
        brief = {'produkt': 'Privat produkt'}
        imp = {'las_forst': ['index.html']}
        self.o.pop('brief', None)
        v = Byggkvitto(self.klient, self.o, imp, 123, self.db, Avbrott, brief=brief)
        with tempfile.TemporaryDirectory() as mapp:
            ws = pb.Arbetskatalog(mapp, ['index.html'])
            pb.bygg(self.o, v, ws, brief=brief, importkontext=imp, max_varv=1, sandbox=None)
        self.db.rpc.assert_called_once()
        self.assertNotIn('Privat produkt', str(self.db.rpc.call_args))

    def test_historik_eller_senare_varv_racker_inte(self):
        self.byggare.create(messages=pb.cachad_forfragan([{
            'role': 'user', 'content': 'Tidigare försök ' + pb.order_md(self.o)}])[1])
        self.byggare.create(messages=self.msg)
        self.db.rpc.assert_not_called()

    def test_inget_svar(self):
        self.klient.svar = []
        self.byggare.create(messages=self.msg)
        self.db.rpc.assert_not_called()

    def test_avbrott_i_vaxeln(self):
        self.klient.create = Mock(side_effect=Avbrott)
        with self.assertRaises(Avbrott):
            self.byggare.create(messages=self.msg)
        self.db.rpc.assert_not_called()

    def test_fel_i_kvittot_far_inte_upprepa_anropet(self):
        self.db.rpc.side_effect = RuntimeError('hemligt')
        with contextlib.redirect_stderr(io.StringIO()) as log:
            svar = self.byggare.create(messages=self.msg)
        self.assertEqual(svar['content'], self.svar)
        self.assertEqual(len(self.klient.anrop), 1)
        self.assertNotIn('hemligt', log.getvalue())

    def test_avbrott_i_kvittot(self):
        self.db.rpc.side_effect = Avbrott
        with self.assertRaises(Avbrott):
            self.byggare.create(messages=self.msg)
