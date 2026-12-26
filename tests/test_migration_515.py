"""515: ägarens ja startar ett nytt försök också med en del som publiceringskontrollen (K1) har stoppat."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(ROOT))
import migrationsstatus  # noqa: E402

NAMN = '515_omstart_efter_k1.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
BYTTA = ['zeus_sakfel_kvar_508', 'zeus_sakfel_till_agaren_508', 'zeus_omstart_hinder_513', 'zeus_omstart_mal_513',
         'zeus_omstart_senast_513', 'zeus_omstart_text_513']
NYA = {'zeus_stoppinstallning_515', 'zeus_stoppkalla_515', 'zeus_stoppfel_515', 'zeus_selftest_omstart_k1_515'}


def kalla(sql, namn):
    """Funktionens källa utan 'or replace', från signaturen till slutet av kroppen."""
    return re.search(rf'create (?:or replace )?(function public\.{namn}\(.*?\$fn\$.*?\$fn\$)', sql, re.S)[1]


class Migration515(unittest.TestCase):
    def test_aterstallningen_lagger_tillbaka_508_och_513_ordagrant(self):
        original = ''.join((ROOT / 'supabase/migrations' / f).read_text(encoding='utf-8')
                           for f in ('508_granskningens_utfall.sql', '513_omstart_av_stoppad_del.sql'))
        self.assertEqual(re.findall(r'create or replace function public\.(\w+)', MIG), BYTTA)
        self.assertEqual(re.findall(r'create or replace function public\.(\w+)', ATER), BYTTA)
        for fn in BYTTA:
            self.assertEqual(kalla(ATER, fn), kalla(original, fn))
            self.assertNotEqual(kalla(MIG, fn), kalla(original, fn))
        # Migrationen kontrollerar före och efter, återställningen tvärtom.
        summor = re.findall(r"'(\w{32})'", MIG)
        self.assertEqual(len(summor), 12)
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), summor[6:] + summor[:6])

    def test_ingen_api_roll_och_allt_nytt_tas_bort(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function public\.(\w+)', ATER)), NYA)
        for fn in NYA | set(BYTTA):
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\b|disable trigger|create trigger|\bdelete\b|\btruncate\b|zeus\.byggorder_fn')

    def test_uppdraget_ger_byggaren_k1s_matt(self):
        # Ordertexten visar måtten när målet innehåller "K1 stoppar" (cloud/projektbygge.py), så felet får inte skrivas om där.
        from cloud import projektbygge
        self.assertIn("'Publiceringskontrollens fel: '", kalla(MIG, 'zeus_omstart_mal_513'))
        self.assertNotIn('zeus_stoppfel_515', kalla(MIG, 'zeus_omstart_mal_513'))
        self.assertIn("'K1 stoppar' in order['mal']", Path(projektbygge.__file__).read_text(encoding='utf-8'))

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/515.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (515, 'claude'))
        text = migrationsstatus.las()['driftordning']['515']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertIn('omstart_k1_515.sql', kedja)


if __name__ == '__main__':
    unittest.main()
