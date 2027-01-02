"""541: QA:s instruktion förklarar markören zeus-bevis-k<n> som cloud/kravbevis.py skriver i kvittot."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '541_qa_kravbevis.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
KALLA = (ROOT / 'supabase/migrations/452_rolltexter.sql').read_text(encoding='utf-8')
MENING = ('Markören zeus-bevis-k<n> i kvittot skrivs av Zeus, aldrig av sidan: ett prov som visar hela kravet K<n> har körts '
          'grönt på den mergade versionen. Det är en mätning av just det kravet. Finns markören är kravet uppfyllt om inget '
          'annat i underlaget talar emot det; saknas den gäller reglerna ovan.')


def funktion(text):
    start = text.index('create or replace function public.zeus_qa_rollpaket_415()')
    return text[start:text.index('$$;', start)]


def paket(text):
    return ''.join(re.findall(r"'([^']*)'", funktion(text)))


class Migration541(unittest.TestCase):
    def test_bara_den_godkanda_meningen_laggs_till(self):
        self.assertEqual(paket(MIG), paket(KALLA).replace('rollpaket v0.2', 'rollpaket v0.3') + ' ' + MENING)
        self.assertEqual(funktion(ATER), funktion(KALLA))

    def test_en_funktion_byts_med_kontroll_fore_och_efter(self):
        fram, bak = (re.findall(r"<> '([0-9a-f]{32})'", t) for t in (MIG, ATER))
        self.assertEqual(len(fram), 2)
        self.assertEqual(fram, bak[::-1])
        self.assertEqual(re.findall(r'create (?:or replace )?function public\.(\w+)', MIG),
                         ['zeus_qa_rollpaket_415', 'zeus_selftest_qa_bevis_541'])
        for text in (MIG, ATER):
            kod = re.sub(r'--[^\n]*', '', text).lower()
            self.assertNotRegex(kod, r'\b(grant|insert|update|delete|truncate|alter)\b|\bcron\.|\bnet\.http|\bdrop (?!function if exists public\.zeus_selftest_qa_bevis_541)')

    def test_markoren_heter_som_i_koden(self):
        self.assertIn("f'zeus-bevis-k{", (ROOT / 'cloud/kravbevis.py').read_text(encoding='utf-8'))

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/541.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (541, 'claude'))
        text = migrationsstatus.las(ROOT)['driftordning']['541']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('qa_kravbevis_541.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
