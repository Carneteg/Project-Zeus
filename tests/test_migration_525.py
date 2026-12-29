"""525: tre modellval som aldrig kan köras (claude-code, codex, jules) tas bort ur koda-stor (idékö 21)."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '525_routning_utan_agentrader.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')


class Migration525(unittest.TestCase):
    def test_bara_de_tre_raderna_tas_bort(self):
        self.assertEqual(re.findall(r"\((\d), '(\w+)', '([\w-]+)'\)", MIG),
                         [('1', 'anthropic', 'claude-code'), ('2', 'openai', 'codex'), ('3', 'gemini_aistudio', 'jules')])
        self.assertEqual(MIG.count('delete from'), 1)
        self.assertIn('n <> 3', MIG)
        for model in ('claude-code', 'codex', 'jules'):
            self.assertIn(f"'{model}', '{{}}', '2026-10-11 17:49:49.903323+00'", ATER)
        self.assertIn('(test text, ok boolean, detalj text)', MIG)

    def test_registrerad_och_provad(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/525.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (525, 'claude'))
        text = migrationsstatus.las()['driftordning']['525']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('routning_525.sql', (ROOT / 'tests/db/selftest.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
