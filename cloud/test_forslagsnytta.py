"""Lokal kontroll av uppdraget från 415/433. Inga modell- eller nätanrop."""
import hashlib
import json
from pathlib import Path
import re
import unittest

import cloud_runtime as rt
from cloud.kommersiellt_underlag import PILOT

PAKET = ('Rollpaket produktförslag (433, 452), version 2. '
         'Minst ett krav om användarnytta. Ange alternativ och antaganden.')


def mal(paket=PAKET, roll='pm', pid=PILOT):
    sha = hashlib.sha256(paket.encode()).hexdigest()
    return (f'[TEXTLÄGE] [KLASS:skriva] [ROLL:{roll} {pid}] '
            f'Rollpaket (styrkontrakt, sha256 {sha}):\n{paket}\n\nProjektunderlag')


class Forslagsnytta(unittest.TestCase):
    def test_matbar_nytta_i_befintligt_format(self):
        for pid in (PILOT, '00000000-0000-4000-8000-000000000001'):
            svar = rt.zeus_kontext(mal(pid=pid), 'FRÄMMANDE', 'text')
            for delkrav in ('Användarnytta', 'forslag.krav', 'text', 'matt', 'nämnare',
                            'tidsfönster', 'mätkälla', 'föreslagen', 'finish_task', 'Skriv inga filer'):
                self.assertIn(delkrav, svar)
            self.assertNotIn('FRÄMMANDE', svar)

    def test_485_i_drift_och_486_fran_main(self):
        rot = Path(__file__).resolve().parents[1]
        kallor = json.loads((rot / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))
        sql = (rot / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
        ny = sql.split('$efter486$')[1]
        for version in ('485', '486'):
            kod = kallor['485']
            if version == '486':
                kod = kod.replace('antaget. ', ny)
            paket = ''.join(re.findall(r"'([^']*)'", kod))
            if version == '485':
                # SHA-256 för det statiska rollpaketet i Zeus den 20 december.
                self.assertEqual(hashlib.sha256(paket.encode()).hexdigest(),
                                 '98c9bcfbdb62160060c311ea060144aa03c84f1a82e79f396692543637505a61')
            goal = mal(paket)
            svar = rt.zeus_kontext(goal, '', 'text')
            self.assertEqual(svar.count('forslag.krav'), 1)
            self.assertIn('overifierad', goal)
            self.assertEqual('Kommersiell analys före byggbeslut' in goal, version == '486')
            rubrik, innehall = svar.split('=== KOMMERSIELLT UNDERLAG ')[1].split(' ===\n', 1)
            self.assertEqual(rubrik, hashlib.sha256(innehall.split('\n\n=== AVGRÄNSNING')[0].encode()).hexdigest())

    def test_fritext_annan_roll_och_fel_hash_kan_inte_valja_tillagget(self):
        for goal in (mal(roll='qa'), mal('Annat uppdrag') + mal(), mal().replace('Minst', 'Högst'),
                     mal().replace('[KLASS:skriva]', '[KLASS:granska]'), mal('Annat uppdrag') + PAKET):
            self.assertNotIn('forslag.krav', rt.zeus_kontext(goal, '', 'text'))
