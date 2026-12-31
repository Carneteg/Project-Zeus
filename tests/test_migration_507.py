"""507: GitHub-vaktens larm går efter tolv timmar utan hjärtslag, inte två."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '507_githubvakt_tolv_timmar.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
FORE, EFTER = 'd96b60d55f01ae5d87a4e06bbaed576a', '57d1cbb26b53d1c63a8b53d597dc70fc'


def kalla_476():
    """Funktionen som pg_get_functiondef skriver den, byggd ur 476."""
    text = (ROOT / 'supabase/migrations/476_inget_fastnar.sql').read_text(encoding='utf-8')
    kropp = re.search(r'create function public\.zeus_morgonrapport_476\(\).*?as \$\$\n(.*?)\$\$;', text, re.S)[1]
    return ("CREATE OR REPLACE FUNCTION public.zeus_morgonrapport_476()\n RETURNS jsonb\n LANGUAGE sql\n"
            " STABLE SECURITY DEFINER\n SET search_path TO 'public', 'pg_temp'\nAS $function$\n" + kropp + '$function$\n')


def byte(sql):
    return re.search(r'\$a507\$(.*?)\$a507\$, \$b507\$(.*?)\$b507\$', sql, re.S).groups()


def md5(text):
    return hashlib.md5(text.encode()).hexdigest()


class Migration507(unittest.TestCase):
    def test_bytet_och_kallsummorna_stammer_med_476(self):
        kalla = kalla_476()
        self.assertEqual(md5(kalla), FORE)
        gammal, ny = byte(MIG)
        self.assertEqual(kalla.count(gammal), 1)
        self.assertEqual(md5(kalla.replace(gammal, ny)), EFTER)
        self.assertEqual(byte(ATER), (ny, gammal))
        self.assertEqual(re.findall(r"'(\w{32})'", MIG), [FORE, EFTER])
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), [EFTER, FORE])

    def test_installationen_ror_inga_rader_eller_rattigheter(self):
        kod = re.sub(r'\$prov507\$.*?\$prov507\$', '', re.sub(r'--[^\n]*', '', MIG), flags=re.S).lower()
        self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate|drop|cron)\b')
        self.assertIn('revoke all on function public.zeus_selftest_githubvakt_507() from public, anon, authenticated, '
                      'service_role;', MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/507.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (507, 'claude'))
        text = migrationsstatus.las()['driftordning']['507']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertLess(kedja.index('inget_fastnar_476.sql'), kedja.index('githubvakt_507.sql'))


if __name__ == '__main__':
    unittest.main()
