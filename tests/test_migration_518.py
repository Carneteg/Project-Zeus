"""Versionsbindning och gränsen mellan 518 och 510."""
import hashlib
import re
from pathlib import Path
import unittest

from scripts import migrationsstatus

ROOT = Path(__file__).resolve().parents[1]


class Insamling518(unittest.TestCase):
    def test_filer(self):
        text = migrationsstatus.las()['driftordning']['518']
        if text.startswith('Ej i drift.'):
            for folder in ('migrations', 'rollback'):
                file = ROOT / 'supabase' / folder / '518_insamling.sql'
                self.assertIn(hashlib.sha256(file.read_bytes()).hexdigest(), text)

    def test_bank(self):
        sql = (ROOT / 'supabase/migrations/518_insamling.sql').read_text().lower()
        self.assertIn('public.zeus_lardom_registrera_510(new.id)', sql)
        self.assertIn('public.zeus_lardom_aterkalla_510(old.id)', sql)
        self.assertNotIn('zeus_lardom_belagg_510', sql.split('$samla$')[1])
        self.assertNotIn('security definer', sql)
        self.assertNotIn('sqlerrm', sql)
        self.assertNotRegex(sql, r'(insert\s+into|update|delete\s+from|truncate)\s+(public\.)?zeus_lardom_belagg_510')

    def test_510_tur_och_retur(self):
        base = (ROOT / 'supabase/migrations/510_gemensamma_lardomar.sql').read_text()
        up, down = [(ROOT / 'supabase' / d / '518_insamling.sql').read_text().split('$byt$')[1]
                    for d in ('migrations', 'rollback')]
        self.assertEqual(up.replace('boolean := false', 'boolean := true'), down)
        patches = re.findall(r"\('public\.(\w+)\([^']*\)', '(\w+)', '(\w+)',\s*"
                             r"\$s\$(.*?)\$s\$, \$s\$(.*?)\$s\$\)", up, re.S)
        self.assertEqual(len(patches), 4)
        for name, before, after, old, new in patches:
            with self.subTest(name=name):
                body = re.search(r'create function public\.' + name +
                                 r'\(.*? as (\$\w+\$)(.*?)\1;', base, re.S)[2]
                self.assertEqual(hashlib.md5(body.encode()).hexdigest(), before)
                patched = body.replace(old, new)
                self.assertNotEqual(body, patched)
                self.assertEqual(hashlib.md5(patched.encode()).hexdigest(), after)
                self.assertEqual(patched.replace(new, old), body)

    def test_k1_kalla(self):
        prefix = "'K1 stoppar publicering. '"
        self.assertIn("ok, mot = False, " + prefix, (ROOT / 'cloud/projektpr.py').read_text())
        sql = (ROOT / 'supabase/migrations/518_insamling.sql').read_text()
        self.assertIn("signatur='ovrigt'", sql)
        self.assertIn('starts_with(sammanfattning,' + prefix + ')', sql)
