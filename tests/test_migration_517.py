"""517: planens sista release bär leveransen; tidigare delar är ersatta av den."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '517_slutrelease.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
G390 = (ROOT / 'supabase/migrations/390_projektledare_verkstall.sql').read_text(encoding='utf-8')
# Beviset som ett senare fullt kvitto kan ersätta: bara prov av den publicerade sidan.
SIDPROV = {'publiceringsgrind', 'webblasarprov', 'besoksrad', 'vercel_status'}


def kalla(sql):
    return re.search(r'create (?:or replace )?(function public\.zeus_projektslut_kvitton_390\(.*?\n\$\$;)', sql, re.S)[1]


class Migration517(unittest.TestCase):
    def test_aterstallningen_lagger_tillbaka_390_ordagrant(self):
        self.assertEqual(kalla(ATER), kalla(G390))
        self.assertNotEqual(kalla(MIG), kalla(G390))
        summor = re.findall(r"'(\w{32})'", MIG)
        self.assertEqual(len(set(summor)), 2)
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), summor[::-1])

    def test_bara_prov_av_den_publicerade_sidan_kan_ersattas(self):
        lista = re.search(r'c\.saknas <@ array\[(.*?)\]', kalla(MIG))[1]
        self.assertEqual(set(re.findall(r"'(\w+)'", lista)), SIDPROV)

    def test_bara_en_funktion_byts_och_ingen_api_roll(self):
        self.assertEqual(re.findall(r'create or replace function public\.(\w+)', MIG), ['zeus_projektslut_kvitton_390'])
        self.assertEqual(re.findall(r'create function public\.(\w+)', MIG), ['zeus_selftest_slutrelease_517'])
        self.assertEqual(re.findall(r'drop function public\.(\w+)', ATER), ['zeus_selftest_slutrelease_517'])
        self.assertEqual(len(re.findall(r'revoke all on function .*? from public, anon, authenticated, service_role;', MIG)), 2)
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\b|trigger|\binsert\b|\bupdate\b|\bdelete\b|\btruncate\b')

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/517.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (517, 'claude'))
        text = migrationsstatus.las()['driftordning']['517']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertIn('slutrelease_517.sql', kedja)


if __name__ == '__main__':
    unittest.main()
