"""531: det privata supportprovet för ett pausat projekt, med edge-funktionen support-prov."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '531_support_privat_prov.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
API = {'zeus_support_prov_lamna_531', 'zeus_support_prov_svar_531', 'zeus_support_prov_kvittera_531'}


class Migration531(unittest.TestCase):
    def test_bara_tre_funktioner_nas_av_service_role(self):
        nya = set(re.findall(r'create function public\.(\w+)', MIG))
        self.assertEqual(len(nya), 9)
        self.assertEqual(nya, set(re.findall(r'drop function public\.(\w+)', ATER)))
        for fn in nya:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertEqual(set(re.findall(r'grant execute on function public\.(\w+)\([^)]*\) to service_role;', MIG)), API)
        self.assertEqual(MIG.count('grant execute'), 3)

    def test_en_andra_installation_och_en_okand_kalla_stoppas(self):
        self.assertIn("raise exception '531: redan installerad'", MIG)
        for text in (MIG, ATER):
            self.assertEqual(set(re.findall(r"'([0-9a-f]{32})'", text)),
                             {'aa368645acdfd453d4d2469a45b8f2b5', '6f15ff969d364340a944a7ef46c828d2'})

    def test_inget_tillstand_utfardas_vid_installationen(self):
        self.assertEqual(MIG.count('insert into zeus_support_prov_531'), 1)
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(), r'\bcron\.|disable trigger|\btruncate\b|\bnet\.http')

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/531.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (531, 'claude'))
        text = migrationsstatus.las()['driftordning']['531']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('support_privat_prov_531.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))

    def test_edge_funktionen(self):
        self.assertIn('[functions.support-prov]\nverify_jwt = false', (ROOT / 'supabase/config.toml').read_text(encoding='utf-8'))
        subprocess.run(['node', '--test', 'tests/support-prov-edge.test.mjs'], cwd=ROOT, check=True, capture_output=True, text=True)


if __name__ == '__main__':
    unittest.main()
