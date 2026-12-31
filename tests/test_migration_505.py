"""505: ett färdigbyggt produktförslag spärrar inte nästa förslag när ägaren har satt en ny målbeskrivning."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
NAMN = '505_nytt_forslag_efter_byggt.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
KALLOR = json.loads((ROOT / 'tests/fixtures/nytt_forslag_505.json').read_text(encoding='utf-8'))
BYTEN = re.findall(r"\(\d, '(\w+)\([a-z,]*\)', '(\w{32})', '(\w{32})',\s*\$a\$(.*?)\$a\$,\s*\$b\$(.*?)\$b\$\)", MIG, re.S)


def md5(text):
    return hashlib.md5(text.encode()).hexdigest()


class Migration505(unittest.TestCase):
    def test_byten_och_kallsummor_stammer_med_driften(self):
        self.assertEqual(len(BYTEN), 4)
        nya = dict(KALLOR)
        for fn, fore, _, a, b in BYTEN:
            self.assertEqual(md5(KALLOR[fn]), fore, fn)
            self.assertEqual(nya[fn].count(a), 1, fn)
            nya[fn] = nya[fn].replace(a, b)
        for fn, fore, efter, _, _ in BYTEN:
            self.assertEqual(md5(nya[fn]), efter, fn)
            self.assertIn(efter, ATER)
            self.assertIn(fore, ATER)

    def test_aterstallningen_har_kallorna_ordagrant(self):
        self.assertEqual(sorted(re.findall(r'\$kalla505\$(.*?)\$kalla505\$', ATER, re.S)), sorted(KALLOR.values()))
        for f in ('zeus_selftest_nytt_forslag_505()', 'zeus_forslag_nytt_mal_505(uuid)'):
            self.assertIn(f'drop function if exists public.{f};', ATER)

    def test_installationen_ror_inga_rader_eller_rattigheter(self):
        kod = re.sub(r'\$b\$.*?\$b\$', '', re.sub(r'--[^\n]*', '', MIG), flags=re.S).lower()
        self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate|drop)\b')
        for f in ('zeus_forslag_nytt_mal_505(uuid)', 'zeus_selftest_nytt_forslag_505()'):
            self.assertIn(f'revoke all on function public.{f} from public, anon, authenticated, service_role;', MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/505.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (505, 'claude'))
        self.assertIn('nytt_forslag_505.py', (ROOT / 'tests/db/rolltexter_452.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
