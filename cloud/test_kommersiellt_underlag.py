"""H7 utan modell, frysta källor och negativa gränsfall. Inga nätanrop."""
import unittest
from datetime import timedelta
from pathlib import Path
import hashlib

import cloud_runtime as rt
from cloud.kommersiellt_underlag import (
    KONTROLL, PILOT, ROLLER, REVISION, efterfragan, kontrollera_dokument, underlag,
)


class KommersielltProv(unittest.TestCase):
    def test_rollpaket_genom_molnadaptern(self):
        for roll in sorted(ROLLER - {'pm'}):
            klass = 'granska' if roll.endswith('chef') else 'skriva'
            paket = (Path(__file__).parents[1] / 'docs/zeus/roller' / (roll + '.md')).read_bytes()
            self.assertTrue(10 <= len(paket.decode()) <= 6000)
            goal = (f'[TEXTLÄGE] [KLASS:{klass}] [ROLL:{roll} {PILOT}] Rollpaket '
                    f'(styrkontrakt, sha256 {hashlib.sha256(paket).hexdigest()}):\n{paket.decode()}')
            meddelande = rt.zeus_kontext(goal, 'FRÄMMANDE_TESTKONTEXT', 'text')
            for krav in ('finish_task', 'Skriv inga filer', 'KOMMERSIELLT UNDERLAG', 'extern exponering', PILOT):
                self.assertIn(krav, meddelande)
            self.assertNotIn('FRÄMMANDE_TESTKONTEXT', meddelande)

    def test_kallor_avgransade_och_tidsbundna(self):
        for roll in ROLLER | {'projektledare'}:
            self.assertIn(REVISION, underlag(PILOT, roll, KONTROLL))
            for dagar in [-1, 7, 90]:
                self.assertNotIn(REVISION, underlag(PILOT, roll, KONTROLL + timedelta(days=dagar)))
            self.assertNotIn(REVISION, underlag('annat', roll, KONTROLL))
        self.assertFalse(kontrollera_dokument('tibber', b'kopierad text'))
        self.assertEqual(underlag(PILOT, 'qa', KONTROLL), '')

    def test_fritext_kan_inte_valja_roll(self):
        for huvud in (f'[ROLL:qa {PILOT}]', f'[BYGGPLAN {PILOT}]', '[UTSKICK]'):
            goal = f'[TEXTLÄGE] {huvud} [ROLL:saljare {PILOT}]'
            self.assertNotIn('KOMMERSIELLT UNDERLAG', rt.zeus_kontext(goal, '', 'text'))

    def test_projekt_vd(self):
        msg = rt.zeus_kontext(f'[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE {PILOT}]', '', 'text')
        self.assertIn('eskalera tekniska hinder till Zeus', msg)
        self.assertIn('omprovstid', msg)

    def test_underlag_och_stopp(self):
        grund = dict(aktivering=True, exponeringar=50, minsta_urval=50, period_klar=True,
                     matning_ok=True, kundinitiativ=0)
        for avvikelse, svar in [
            ({'aktivering': False}, 'utebliven_aktivering'),
            ({'aktivering': None}, 'aktivering_okand'),
            ({'exponeringar': 0}, 'ingen_verifierad_rackvidd'),
            ({'exponeringar': 49}, 'underlag_otillrackligt'),
            ({'period_klar': False}, 'underlag_otillrackligt'),
            ({'matning_ok': False}, 'underlag_saknas'),
            ({'minsta_urval': 0}, 'underlag_saknas'),
            ({'kundinitiativ': True}, 'underlag_saknas'),
            ({'kundinitiativ': 51}, 'underlag_saknas'),
            ({'kundinitiativ': 1}, 'kundinitiativ_observerat'),
            ({}, 'ingen_respons_i_provet'),
        ]:
            with self.subTest(avvikelse):
                self.assertEqual(efterfragan(**(grund | avvikelse)), svar)
