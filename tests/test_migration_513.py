"""513: ägarens ja startar ett nytt försök med en del som granskarens sakfel har stoppat."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '513_omstart_av_stoppad_del.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
FUNKTIONER = {'zeus_omstart_hinder_513', 'zeus_omstart_mal_513', 'zeus_omstart_kort_513', 'zeus_omstart_erbjud_513',
              'zeus_omstart_svar_513', 'zeus_omstart_senast_513', 'zeus_omstart_text_513', 'zeus_omstart_kortsvar_513',
              'zeus_omstart_svep_513', 'zeus_omstart_bunt_513', 'zeus_selftest_omstart_513'}


def byte(sql):
    (gammal, ny), = re.findall(r'\$a1\$(.*?)\$a1\$,\s*\$b1\$(.*?)\$b1\$', sql, re.S)
    return gammal, ny


class Migration513(unittest.TestCase):
    def test_aterstallningen_ar_bytets_spegel(self):
        gammal, ny = byte(MIG)
        self.assertEqual(byte(ATER), (ny, gammal))
        self.assertTrue(ny.startswith(gammal))
        self.assertIn('zeus_omstart_svar_513(new.id, o.id)', ny)
        # Svepets anrop läggs till i 513 och tas bort ordagrant i återställningen.
        (svep_fore, svep_efter), = re.findall(r'\$a2\$(.*?)\$a2\$, \$b2\$(.*?)\$b2\$', MIG, re.S)
        self.assertEqual(svep_efter, svep_fore + re.search(r"\$a2\$(.*?)\$a2\$, ''", ATER, re.S)[1])
        # Sist byter båda svepets md5 i 367:s självtest.
        svar, svar_ny, svep, svep_ny, *sjalvtest = re.findall(r"'(\w{32})'", MIG)
        self.assertEqual(sjalvtest, [svep, svep, svep_ny])
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), [svar_ny, svar, svep_ny, svep, svep_ny, svep])

    def test_ingen_api_roll_och_allt_tas_bort_av_aterstallningen(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), FUNKTIONER)
        self.assertEqual(set(re.findall(r'drop function if exists public\.(\w+)', ATER)), FUNKTIONER)
        for fn in FUNKTIONER:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(), r'\bgrant\b|\bcron\b|disable trigger|\bdelete\b|\btruncate\b')

    def test_sparren_oppnas_bara_i_agarens_svar(self):
        svar = MIG.split('create function public.zeus_omstart_svar_513')[1].split('$fn$;')[0]
        self.assertEqual(MIG.count("set_config('zeus.byggorder_fn', '1', true)"), 1)
        self.assertLess(svar.index("b.svar is distinct from 'ja'"), svar.index("set_config('zeus.byggorder_fn', '1', true)"))
        self.assertIn("set_config('zeus.byggorder_fn', '', true)", svar)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/513.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (513, 'claude'))
        text = migrationsstatus.las()['driftordning']['513']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertIn('omstart_513.sql', kedja)


if __name__ == '__main__':
    unittest.main()
