"""526: det dagliga utskicksuppdraget skapas bara när en kampanj väntar på arbete (idékö 19)."""
import hashlib
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '526_utskick_bara_med_kampanj.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')


class Migration526(unittest.TestCase):
    def test_bara_villkoret_skiljer_fran_den_gamla_funktionen(self):
        ny, gammal = MIG.split('$function$')[1], ATER.split('$function$')[1]
        villkor = "      and (position('[UTSKICK]' in goal) = 0 or zeus_utskick_har_arbete_526())\n"
        self.assertEqual(ny.replace(villkor, ''), gammal)
        self.assertIn(hashlib.md5(ny.encode()).hexdigest(), MIG)
        self.assertIn(hashlib.md5(gammal.encode()).hexdigest(), ATER)

    def test_registrerad_och_provad(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/526.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (526, 'claude'))
        text = migrationsstatus.las()['driftordning']['526']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('utskick_bara_med_kampanj_526.sql', (ROOT / 'tests/db/selftest.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
