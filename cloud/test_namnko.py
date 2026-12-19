"""K1:s behörighetsgräns. Bara syntetiska roller och lokala svar."""
import base64
import json
import unittest
from unittest.mock import Mock

from cloud.namnko import anropa
from cloud.rpc_http import METHODS
from scripts.namnkontroll import nasta


def miljo(roll):
    data = base64.urlsafe_b64encode(json.dumps({'role': roll}).encode()).decode().rstrip('=')
    return {'ZEUS_NAMN_JWT': 'prov.' + data + '.prov', 'ZEUS_PUBLISHABLE_KEY': 'sb_publishable_prov'}


class Namnko(unittest.TestCase):
    def test_rollbyte_och_tjanstenyckel_nekas_fore_anrop(self):
        for lage, felroll in [('las', 'zeus_namn_spara_466'), ('spara', 'zeus_namn_las_466')]:
            for env in ({}, miljo('service_role'), miljo(felroll),
                        dict(miljo('zeus_namn_' + lage + '_466'), ZEUS_PUBLISHABLE_KEY='sb_secret_prov')):
                req = Mock()
                with self.assertRaises(ValueError):
                    anropa(lage, env, request=req)
                req.assert_not_called()
        self.assertNotIn('zeus_namnko_466', METHODS)
        self.assertNotIn('zeus_namnresultat_466', METHODS)

    def test_las_uppslag_och_spara(self):
        rad = dict(namn='Prov', adress='prov.se', forslag='id', version=3)
        las = Mock(return_value=(200, json.dumps(dict(rad, internt='dolt')).encode()))
        underlag = anropa('las', miljo('zeus_namn_las_466'), request=las)
        self.assertEqual(underlag, rad)
        self.assertEqual(las.call_args.args[1], '/rest/v1/rpc/zeus_namnko_466')
        self.assertEqual(las.call_args.kwargs['body'], b'{}')
        prov = Mock(return_value=dict(namn='Prov', adress='prov.se', prv=[], krockar=[], domän='ledig'))
        kvitto = nasta(underlag, 'prv', prova=prov)
        prov.assert_called_once_with('Prov', 'prov.se', 'prv')
        spara = Mock(return_value=(200, b'true'))
        anropa('spara', miljo('zeus_namn_spara_466'), kvitto, request=spara)
        self.assertEqual(spara.call_args.args[1], '/rest/v1/rpc/zeus_namnresultat_466')
        self.assertEqual(json.loads(spara.call_args.kwargs['body']),
                         {'p_forslag': 'id', 'p_resultat': prov.return_value | {'forslag': 'id', 'version': 3}})

    def test_tom_ko_och_nekad_atkomst(self):
        prov = Mock()
        self.assertIsNone(nasta(None, 'prv', prova=prov))
        prov.assert_not_called()
        with self.assertRaises(ValueError):
            anropa('las', miljo('zeus_namn_las_466'), request=Mock(return_value=(403, b'{}')))
