"""494: produktförslagets underlag och rollpaket (utredningen av Elpriskollen Pro, 21/12, åtgärd 3–5)."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/494_forslag_underlag.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/494_forslag_underlag.sql').read_text(encoding='utf-8')
SOURCES = json.loads((ROOT / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))
UNDERLAG = json.loads((ROOT / 'tests/fixtures/underlag_494.json').read_text(encoding='utf-8'))['466']
M486 = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
M493 = (ROOT / 'supabase/migrations/493_forslag_estimat.sql').read_text(encoding='utf-8')


def ersatt(migration, tagg, kalla):
    fore, efter = re.search(r'replace\(ursprung, \$fore%s\$(.*?)\$fore%s\$, \$efter%s\$(.*?)\$efter%s\$' % ((tagg,) * 4),
                            migration, re.S).groups()
    return kalla.replace(fore, efter)


def rollpaket():
    k485 = SOURCES['485']
    return {'493': ersatt(M493, '493', k485), '486+493': ersatt(M493, '493', ersatt(M486, '486', k485))}


def byten():
    """(nr, funktion, före, efter) ur 494:s lista med textbyten."""
    return re.findall(r"\((\d), '([a-z_0-9]+\([a-z]*\))',\s*\$a\$(.*?)\$a\$,\s*\$b\$(.*?)\$b\$\)", MIG, re.S)


class ForslagUnderlag494(unittest.TestCase):
    def test_kallorna_godtas_och_varje_byte_traffar_en_gang(self):
        lista = byten()
        self.assertEqual([b[0] for b in lista], ['1', '2', '3', '4', '5', '6', '7'])
        for version, kalla in rollpaket().items():
            with self.subTest(version=version):
                self.assertIn(hashlib.md5(kalla.encode()).hexdigest(), MIG)
                ny = kalla
                for _, fn, fore, efter in lista:
                    if fn.startswith('zeus_produktforslag_rollpaket_433'):
                        self.assertEqual(ny.count(fore), 1, fore)
                        ny = ny.replace(fore, efter)
                # JSON-exemplet är oförändrat och inga apostrofer kommer in i SQL-strängen.
                self.assertEqual(ny.split('{"forslag":')[1], kalla.split('{"forslag":')[1])
                self.assertNotIn('Svara med en mening', ny)
                self.assertNotIn('maxålder jämfört med löftet', ny)
                self.assertIn('En uppskattning är ingen gissning', ny)
        self.assertEqual(hashlib.md5(UNDERLAG.encode()).hexdigest(), '69b1ad9b934825882c4f76b14a841b65')
        self.assertIn('69b1ad9b934825882c4f76b14a841b65', MIG)
        for _, fn, fore, _ in lista:
            if fn.startswith('zeus_produktforslag_underlag_433'):
                self.assertEqual(UNDERLAG.count(fore), 1, fore)

    def test_rollpaketets_nya_text_har_inga_apostrofer_och_rubbar_inte_486(self):
        for _, fn, fore, efter in byten():
            if fn.startswith('zeus_produktforslag_rollpaket_433'):
                self.assertNotIn("'", efter)
                self.assertNotIn('antaget. ', efter)
                self.assertNotIn('Kraven ska gå att mäta:', efter)

    def test_underlaget_skickar_hela_forslaget_och_alla_kommentarer(self):
        self.assertIn("'vad', s.vad, 'for_vem', s.for_vem, 'funktioner', s.funktioner", MIG)
        self.assertIn("'kostnad_sek', s.kostnad_sek, 'tid_dagar', s.tid_dagar", MIG)
        self.assertIn('order by f.version', MIG)
        self.assertIn("pl.created_at <= s.skapad_at", MIG)

    def test_fornyelsen_ror_bara_vantande_forslagsuppdrag(self):
        fornya = MIG.split('create function public.zeus_produktforslag_fornya_494()')[1].split('$fornya494$;')[0]
        self.assertIn("a.status = 'pending' and a.claimed_by is null", fornya)
        self.assertIn("e.data -> 'ref' ->> 'typ' = 'produktforslag_433'", fornya)
        self.assertIn('continue when t.pid is null or t.gammal is null or t.gammal = v_sha;', fornya)
        self.assertIn("if coalesce((x ->> 'lagt')::boolean, false) is not true then", fornya)
        self.assertIn("where id = t.id and status = 'pending';", fornya)
        self.assertIn("zeus_produktforslag_bestall_433(t.pid, 'fornyat_494')", fornya)
        self.assertNotRegex(fornya.lower(), r'\b(delete|truncate|drop)\b')
        # Aldrig 03:00–03:45 svensk tid: timme 01 och 02 UTC hoppas över.
        self.assertIn("'39 0,3-23 * * *'", MIG)

    def test_installationen_andrar_inga_rader_och_ger_inga_api_rattigheter(self):
        utanfor = MIG.split('create function public.zeus_produktforslag_fornya_494()')[0] \
            + MIG.split('$fornya494$;')[1]
        kod = re.sub(r'--[^\n]*', '', utanfor).lower()
        self.assertNotRegex(kod, r'\b(grant|delete|update agent_tasks|truncate)\b')
        for fn in ('zeus_forslag_helhet_494(public.zeus_produktforslag)', 'zeus_forslag_kommentarer_494(uuid)',
                   'zeus_produktforslag_fornya_494()', 'zeus_selftest_forslag_underlag_494()'):
            self.assertIn(f'revoke all on function public.{fn} from public, anon, authenticated, service_role;', MIG)
            self.assertIn(f'drop function if exists public.{fn};', ATER)
        self.assertIn("cron.unschedule('zeus-produktforslag-fornya-494')", ATER)
        self.assertIn('drop table if exists public.zeus_kalla_494;', ATER)

    def test_registrerad_och_provad_i_kedjan(self):
        vantar = json.loads((ROOT / 'supabase/migrations/vantar/494.json').read_text(encoding='utf-8'))
        self.assertTrue(vantar['driftordning'].startswith('Ej i drift.'))
        self.assertIn('493', vantar['driftordning'])
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/494.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (494, 'claude'))
        self.assertIn('forslag_underlag_494.py', (ROOT / 'tests/db/rolltexter_452.sh').read_text(encoding='utf-8'))
        self.assertIn('494_forslag_underlag.sql', (ROOT / 'tests/db/selftest.sh').read_text(encoding='utf-8'))
        self.assertIn('EFTER["494"] = "493"', (ROOT / 'tests/db/x7_lage.py').read_text(encoding='utf-8'))
        k1 = (ROOT / 'tests/db/k1_overifierad_485.sql').read_text(encoding='utf-8')
        self.assertLess(k1.index('rollback/494_forslag_underlag.sql'), k1.index('rollback/493_forslag_estimat.sql'))
        self.assertLess(k1.index('migrations/493_forslag_estimat.sql'), k1.index('migrations/494_forslag_underlag.sql'))


if __name__ == '__main__':
    unittest.main()
