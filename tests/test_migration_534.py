"""Omplanering med bekräftade råd. Kontrollera exakt och reversibel ändring."""
import hashlib
import re
import unittest
from pathlib import Path

from scripts import migrationsstatus

ROOT = Path(__file__).resolve().parents[1]
SQL = ROOT / 'supabase' / 'migrations'


class Omplanering534(unittest.TestCase):
    def test_versionsbindning(self):
        up, down = [(ROOT / 'supabase' / d / '534_omplanering_rad.sql').read_text()
                    for d in ('migrations', 'rollback')]
        self.assertEqual(up.replace('bakat constant boolean := false',
                                    'bakat constant boolean := true'), down)
        status = migrationsstatus.las()['driftordning']['534']
        if status.startswith('Ej i drift.'):
            for source in (up, down):
                self.assertIn(hashlib.sha256(source.encode()).hexdigest(), status)

    def test_367_tur_och_retur(self):
        def read(n):
            return next(SQL.glob(f'{n}_*.sql')).read_text()

        start = 'create or replace function public.zeus_stopp_omplanera_367(p_order uuid)'
        original = start + read(367).split(start)[1].split('revoke all')[0]
        block = read(370).split("  v := pg_get_functiondef('public.zeus_stopp_omplanera_367")[1]
        pairs = re.findall(r'original := [$]anchor[$](.*?)[$]anchor[$];.*?'
                           r'v := replace[(]v, original, [$]anchor[$](.*?)[$]anchor[$][)];', block, re.S)
        for old, new in pairs[:2]:
            self.assertIn(old, original)
            original = original.replace(old, new)
        for i in range(1, 4):
            old, new = [read(427).split('$' + tag + str(i) + '$')[1] for tag in 'gn']
            self.assertIn(old, original)
            original = original.replace(old, new)
        original = original.replace('Lärdomar från tidigare byggordrar (alla projekt)',
                                    'Lärdomar från tidigare byggordrar (detta projekt)')
        original = original.replace('zeus_bygg_lardomar(null, 5)',
                                    'public.zeus_bygg_lardomar(o.project_id, 5)')
        patch = read(534).split("    ('public.zeus_selftest_")[0]
        parts = re.findall(r'[$]s[$](.*?)[$]s[$]', patch, re.S)
        self.assertEqual(len(parts), 6)
        changes = list(zip(parts[:3], parts[3:]))
        body = original
        for old, new in changes:
            self.assertEqual(body.count(old), 1)
            body = body.replace(old, new)
        self.assertLess(body.index('v_mal := left(v_mal, -length(v_rad534))'),
                        body.index('planeringsmålet har okänd text'))
        self.assertIn("v_not || v_svans || v_rad534 || (v_b427 ->> 'krav')", body)
        for old, new in changes:
            body = body.replace(new, old)
        self.assertEqual(body, original)
