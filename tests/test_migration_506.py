"""506: felutredningens svep stannar inte på en rad, och nattens röda självtester prövar rätt sak igen."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '506_felutredning_och_nattprov.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
KALLOR = {fn: (fore, efter, kalla) for fn, fore, efter, kalla in
          re.findall(r"\('([\w]+\([\w,]*\))', '(\w{32})', '(\w{32})', \$kalla506\$(.*?)\$kalla506\$\)", ATER, re.S)}
BYTEN = re.findall(r"\('(\w+\([\w,]*\))', '(\w{32})', '(\w{32})',\s*array\[([\d, ]+)\],\s*array\[(\$a506\$.*?\$a506\$)\],"
                   r"\s*array\[(\$b506\$.*?\$b506\$)\]\)", MIG, re.S)


def md5(text):
    return hashlib.md5(text.encode()).hexdigest()


class Migration506(unittest.TestCase):
    def test_byten_kallsummor_och_aterstallning_hanger_ihop(self):
        self.assertEqual(len(BYTEN), 17)
        self.assertEqual({b[0] for b in BYTEN}, set(KALLOR))
        for fn, fore, efter, antal, a, b in BYTEN:
            nuvarande, tidigare, kalla = KALLOR[fn]
            self.assertEqual((tidigare, nuvarande, md5(kalla)), (fore, efter, fore), fn)
            gamla = re.findall(r'\$a506\$(.*?)\$a506\$', a, re.S)
            nya = re.findall(r'\$b506\$(.*?)\$b506\$', b, re.S)
            self.assertEqual(len(gamla), len(nya), fn)
            self.assertEqual(len(gamla), len(antal.split(',')), fn)
            for n, x, y in zip(antal.split(','), gamla, nya):
                self.assertEqual(kalla.count(x), int(n), fn)
                kalla = kalla.replace(x, y)
            self.assertEqual(md5(kalla), efter, fn)

    def test_installationen_ror_inga_rader_tabeller_eller_triggrar(self):
        kod = re.sub(r'\$b506\$.*?\$b506\$|\$a506\$.*?\$a506\$|\$prov506\$.*?\$prov506\$', '', re.sub(r'--[^\n]*', '', MIG), flags=re.S).lower()
        self.assertNotRegex(kod, r'\b(create table|create trigger|create policy|alter table|drop|truncate|cron\.|delete from)\b')
        # Enda skrivningarna ligger i loggfunktionen och i provens mandat, som bara tre självtester får köra.
        self.assertEqual(sorted(re.findall(r'insert into (\w+)', kod)), ['agent_events', 'board_projects', 'zeus_projektmandat'])
        self.assertIn("v_kontext !~ 'zeus_selftest_(forsaljning|stripe_rattelser|projektbygge)\\(\\)'", MIG)

    def test_rattigheter(self):
        for f in ('zeus_utredning_fel_506(text, uuid, text, text)', 'zeus_selftest_natt_506()'):
            self.assertIn(f'revoke all on function public.{f} from public, anon, authenticated, service_role;', MIG)
        self.assertRegex(MIG, r'revoke all on function public\.zeus_prov_mandat_506\([^)]*\)\s+from public, anon, authenticated, service_role;')
        self.assertIn('revoke all on function public.zeus_extern_kostnader_506() from public, anon;', MIG)
        self.assertIn("(is_admin() or zeus_request_role() in ('service_role', ''))", MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/506.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (506, 'claude'))
        status = migrationsstatus.las()
        text = status['driftordning']['506']
        self.assertIn('506', status['i_drift'])
        self.assertIn('Driftsatt 2026-12-24', text)
        for fil in ('supabase/migrations/', 'supabase/rollback/'):
            self.assertIn(hashlib.sha256((ROOT / fil / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertLess(kedja.index('tekniskt_hos_zeus_497.sql'), kedja.index('natt_506.sql'))


if __name__ == '__main__':
    unittest.main()
