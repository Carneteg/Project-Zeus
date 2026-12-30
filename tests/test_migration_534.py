"""Omplanering med bekräftade råd. Kontrollera exakt och reversibel ändring."""
import hashlib
import re
import unittest
from pathlib import Path

from scripts import migrationsstatus
from scripts.zeus_drift_godkand import sjalvtester, transaktionskontroll

ROOT = Path(__file__).resolve().parents[1]
SQL = ROOT / 'supabase' / 'migrations'


class Omplanering534(unittest.TestCase):
    def test_versionsbindning(self):
        up, down = [(ROOT / 'supabase' / d / '534_omplanering_rad.sql').read_text()
                    for d in ('migrations', 'rollback')]
        self.assertEqual(sjalvtester(up), ['zeus_selftest_omplanering_rad_534'])
        self.assertEqual(transaktionskontroll(up), [])
        byt, nytt = up.split('\ncreate function public.zeus_selftest_omplanering_rad_534()')
        retur, slut = down.split('\ndrop function public.zeus_selftest_omplanering_rad_534();')
        self.assertTrue(nytt.strip())
        self.assertFalse(slut.strip())
        self.assertEqual(byt.replace('bakat constant boolean := false',
                                     'bakat constant boolean := true'), retur)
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

    def test_532_inbaddade_summor_och_rollback(self):
        src = next(SQL.glob('532_*.sql')).read_text()
        steg = next(SQL.glob('534_*.sql')).read_text()
        # pg_get_functiondef på PG16. Kedjan ska även pröva serverns faktiska text.
        fore = ("CREATE OR REPLACE FUNCTION public.zeus_selftest_farre_fragor_532()\n"
                " RETURNS TABLE(test text, ok boolean, detalj text)\n"
                " LANGUAGE plpgsql\n STABLE\n SET search_path TO 'public', 'pg_temp'\n"
                "AS $function$" + src.split('$prov532$')[1] + "$function$\n")
        summor = re.findall(r"'public\.(zeus_selftest_\w+\(\))', '(\w{32})', '(\w{32})'", steg)
        self.assertEqual(len(summor), 5)
        byten = [(a, b) for namn, a, b in summor if namn.endswith(('_427()', '_496()', '_519()'))]
        self.assertEqual(len(byten), 3)
        block = steg.split("('public.zeus_selftest_farre_fragor_532()',")[1]
        self.assertEqual(re.findall(r'\$s\$(\w{32})\$s\$', block),
                         [x for sida in zip(*byten) for x in sida])
        efter = fore
        for a, b in byten:
            self.assertEqual(efter.count(a), 1)
            efter = efter.replace(a, b)
        self.assertEqual(tuple(hashlib.md5(x.encode()).hexdigest() for x in (fore, efter)),
                         summor[-1][1:])
        for a, b in byten:
            efter = efter.replace(b, a)
        self.assertEqual(efter, fore)
