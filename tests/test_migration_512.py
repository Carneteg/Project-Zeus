"""512: planeraren ser hela gapet även när målprofilen är lång."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '512_hela_gapet.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
FORE, EFTER = '34a5ae06fc3d5cec0dbe9dc13251b07b', '699338de31a76e79ecd12746ba3db20a'


def kalla_332():
    text = (ROOT / 'supabase/migrations/332_kort_startunderlag.sql').read_text(encoding='utf-8')
    return re.search(r'CREATE OR REPLACE FUNCTION public\.zeus_projekt_kontext_text\(p uuid.*?\$function\$.*?\$function\$',
                     text, re.S)[0] + '\n'


def byten(sql):
    return [m[1:] for m in re.findall(r'\$a(\d)\$(.*?)\$a\1\$,\s*\$b\1\$(.*?)\$b\1\$', sql, re.S)]


def md5(text):
    return hashlib.md5(text.encode()).hexdigest()


class Migration512(unittest.TestCase):
    def test_bytena_och_kallsummorna_stammer_med_332(self):
        kalla = kalla_332()
        self.assertEqual(md5(kalla), FORE)
        par = byten(MIG)
        self.assertEqual(len(par), 3)
        ny = kalla
        for gammal, nytt in par:
            self.assertEqual(ny.count(gammal), 1)
            ny = ny.replace(gammal, nytt)
        self.assertEqual(md5(ny), EFTER)
        self.assertEqual(byten(ATER), [(b, a) for a, b in par])
        for nytt, gammal in byten(ATER):
            self.assertEqual(ny.count(nytt), 1)
            ny = ny.replace(nytt, gammal)
        self.assertEqual(ny, kalla)
        self.assertEqual(re.findall(r"'(\w{32})'", MIG), [FORE, EFTER])
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), [EFTER, FORE])

    def test_installationen_ror_inga_rader_eller_rattigheter(self):
        kod = re.sub(r'\$prov512\$.*?\$prov512\$', '', re.sub(r'--[^\n]*', '', MIG), flags=re.S).lower()
        self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate|drop|cron)\b')
        for fn in ('zeus_kontext_klipp_512(text, text, integer)', 'zeus_selftest_hela_gapet_512()'):
            self.assertIn(f'revoke all on function public.{fn} from public, anon, authenticated, service_role;', MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/512.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (512, 'claude'))
        text = migrationsstatus.las()['driftordning']['512']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertIn('hela_gapet_512.sql', kedja)


if __name__ == '__main__':
    unittest.main()
