"""517: planens sista release bär leveransen; tidigare delar är ersatta av den."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '517_slutrelease.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
G390 = (ROOT / 'supabase/migrations/390_projektledare_verkstall.sql').read_text(encoding='utf-8')
# Beviset som ett senare fullt kvitto kan ersätta: bara prov av den publicerade sidan.
SIDPROV = {'publiceringsgrind', 'webblasarprov', 'besoksrad', 'vercel_status', 'projekt_url'}


def kalla(sql):
    return re.search(r'create (?:or replace )?(function public\.zeus_projektslut_kvitton_390\(.*?\n\$\$;)', sql, re.S)[1]


class Migration517(unittest.TestCase):
    def test_aterstallningen_lagger_tillbaka_390_ordagrant(self):
        self.assertEqual(kalla(ATER), kalla(G390))
        self.assertNotEqual(kalla(MIG), kalla(G390))

    def test_kallor_kontrolleras_fore_och_efter_och_ater_i_omvand_riktning(self):
        def par(sql):
            return re.findall(r"<> '(\w{32})' then\n +raise exception '517: (oväntad|fick inte)[^']* av (\w+)'", sql)
        ut = {namn: summa for summa, typ, namn in par(MIG) if typ == 'fick inte'}
        in_ = {namn: summa for summa, typ, namn in par(MIG) if typ == 'oväntad'}
        self.assertEqual(set(ut), {'zeus_projektslut_kvitton_390', 'zeus_projektbygge_klar_388_trigger', 'zeus_produktbevis_410',
                                   'zeus_fasgrind_status'})
        self.assertEqual(set(ut), set(in_))
        self.assertEqual({n: s for s, t, n in par(ATER) if t == 'oväntad'}, ut)
        self.assertEqual({n: s for s, t, n in par(ATER) if t == 'fick inte'}, in_)

    def test_byten_i_kallorna_ar_spegelvanda_i_aterstallningen(self):
        byten = re.findall(r'array\[\$a\$(.*?)\$a\$,\s+\$b\$(.*?)\$b\$\]', MIG, re.S)
        self.assertEqual(len(byten), 6)
        self.assertEqual(re.findall(r'array\[\$a\$(.*?)\$a\$,\s+\$b\$(.*?)\$b\$\]', ATER, re.S), [(b, a) for a, b in byten])
        self.assertEqual(MIG.count('with (security_invoker = true)'), 1)
        self.assertEqual(ATER.count('with (security_invoker = true)'), 1)

    def test_bara_prov_av_den_publicerade_sidan_kan_ersattas(self):
        lista = re.search(r'c\.saknas <@ array\[(.*?)\]', kalla(MIG))[1]
        self.assertEqual(set(re.findall(r"'(\w+)'", lista)), SIDPROV)

    def test_inga_rader_eller_rattigheter_och_ingen_api_roll(self):
        self.assertEqual(re.findall(r'create or replace function public\.(\w+)', MIG), ['zeus_projektslut_kvitton_390'])
        self.assertEqual(re.findall(r'create function public\.(\w+)', MIG), ['zeus_projektbygge_slutrelease_517', 'zeus_selftest_slutrelease_517'])
        self.assertEqual(re.findall(r'drop function public\.(\w+)', ATER), ['zeus_projektbygge_slutrelease_517', 'zeus_selftest_slutrelease_517'])
        self.assertEqual(len(re.findall(r'revoke all on function .*? from public, anon, authenticated, service_role;', MIG)), 3)
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\b|create trigger|\bdelete\b|\btruncate\b|\bdrop\b')
        # Bara projektbygget och dess händelse skrivs, och bara av den nya funktionen.
        self.assertEqual(re.findall(r'(?:insert into|\n +update) (\w+)', MIG), ['zeus_projektbyggen', 'agent_events'])

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/517.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (517, 'claude'))
        text = migrationsstatus.las()['driftordning']['517']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertIn('slutrelease_517.sql', kedja)


if __name__ == '__main__':
    unittest.main()
