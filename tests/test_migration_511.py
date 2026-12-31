"""511: morgonvaktens två stilleståndslarm blir akuta, så att de kan mejlas."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '511_stillestand_larmar.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
FORE, EFTER = 'f50770062426020eeff5831cad38651d', 'f5c2b5785cbf5d284f2c4a4d7cf11bab'
LARM_FORE, LARM_EFTER = '9b556e69e20be4ca1bd78c2c479dbbac', 'cf743217f4d8b2a3a3e40f318b3735a5'


def kalla_476():
    """Funktionen som pg_get_functiondef skriver den, byggd ur 476."""
    text = (ROOT / 'supabase/migrations/476_inget_fastnar.sql').read_text(encoding='utf-8')
    kropp = re.search(r'create function public\.zeus_morgonvakt_476\(\).*?as \$\$\n(.*?)\$\$;', text, re.S)[1]
    return ("CREATE OR REPLACE FUNCTION public.zeus_morgonvakt_476()\n RETURNS void\n LANGUAGE plpgsql\n"
            " SECURITY DEFINER\n SET search_path TO 'public', 'pg_temp'\nAS $function$\n" + kropp + '$function$\n')


def byte(sql):
    return re.search(r'\$a511\$(.*?)\$a511\$, \$b511\$(.*?)\$b511\$', sql, re.S).groups()


def larmbyte(sql):
    return re.search(r'\$c511\$(.*?)\$c511\$, \$d511\$(.*?)\$d511\$', sql, re.S).groups()


def md5(text):
    return hashlib.md5(text.encode()).hexdigest()


class Migration511(unittest.TestCase):
    def test_bytet_och_kallsummorna_stammer_med_476(self):
        kalla = kalla_476()
        self.assertEqual(md5(kalla), FORE)
        gammal, ny = byte(MIG)
        self.assertEqual(kalla.count(gammal), 2)
        self.assertEqual(md5(kalla.replace(gammal, ny)), EFTER)
        self.assertEqual(byte(ATER), (ny, gammal))
        self.assertEqual(re.findall(r"'(\w{32})'", MIG), [FORE, LARM_FORE, EFTER, LARM_EFTER])
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), [EFTER, LARM_EFTER, FORE, LARM_FORE])
        gammal, ny = larmbyte(MIG)
        text = (ROOT / 'supabase/migrations/476_inget_fastnar.sql').read_text(encoding='utf-8')
        self.assertEqual(text.count(gammal), 1)
        self.assertEqual(larmbyte(ATER), (ny, gammal))

    def test_installationen_ror_inga_rader_eller_rattigheter(self):
        kod = re.sub(r'\$prov511\$.*?\$prov511\$', '', re.sub(r'--[^\n]*', '', MIG), flags=re.S).lower()
        self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate|drop|cron)\b')
        self.assertIn('revoke all on function public.zeus_selftest_stillestand_511() from public, anon, authenticated, '
                      'service_role;', MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/511.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (511, 'claude'))
        text = migrationsstatus.las()['driftordning']['511']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertLess(kedja.index('inget_fastnar_476.sql'), kedja.index('stillestand_511.sql'))


if __name__ == '__main__':
    unittest.main()
