"""353: fler modellfamiljer i klassen skriva (Tobias 2026-11-24, "ja, bygg båda rättningarna").
Statiska prov av migrationen, återställningen, listorna och reservationen; databasprovet är
tests/db/routning_skriva_353.sh.

xiaomi_mimo/mimo-v2.6-pro läggs i skriva direkt före gpt-6-luna; utredningarnas val (279) fördelas mellan familjerna i
stället för att alltid ta den billigaste; 335:s startväg provar den väg först som provades för längst sedan. Inga tak
ändras, och Växelns kod rörs inte."""
import difflib
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "353_routning_skriva_fordelning.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/routning_skriva_353.sh").read_text(encoding="utf-8")
M348 = (ROOT / "supabase/migrations/348_nattprov_fixturer_335_261.sql").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); före-värdena är
# lika med drift (SELECT 2026-11-24).
FORE = {"zeus_utredning_valj_modell": "2002c322a7577c6372dd71b0d6f410a5",
        "zeus_kvitto_startvag_skriva_335": "8c267b62e7eb8c80936852d1848b1770",
        "zeus_selftest_nya_leverantorer_225": "bba5ed7c425043ad5693cd8a874e6a36",
        "zeus_selftest_utan_sparr_241": "4553b1388d5e32aa406a69ee4cdb2d91",
        "zeus_selftest_kontrollprov_335": "0d16e12c09235f71d305d3a69e3fc724"}
EFTER = {"zeus_utredning_valj_modell": "40edda47aa8c62bde1ebf27d6b9f80d1",
         "zeus_kvitto_startvag_skriva_335": "18557923ecb9db444a2f3c91138119ec",
         "zeus_selftest_nya_leverantorer_225": "927abb06a85a37671c1af67f0b9e968a",
         "zeus_selftest_utan_sparr_241": "e058f0f56c4d45bc7dc337c37102b61e",
         "zeus_selftest_kontrollprov_335": "06858e51697032f215462d19206498f5"}
ST = "zeus_selftest_routning_skriva_353"


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def utan_kroppar(sql):
    sql = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$;\n", "", sql)
    return re.sub(r"(?ms)^create or replace function .*? as \$\$\n.*?^end \$\$;\n", "", sql)


def diff(namn):
    rader = list(difflib.ndiff(block(ATER, namn).splitlines(), block(MIG, namn).splitlines()))
    return [r[2:] for r in rader if r.startswith("- ")], [r[2:] for r in rader if r.startswith("+ ")]


class Migration353(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function", "insert into zeus_routing"))
        self.assertLess(MIG.index("do $kalla353$"), forsta)
        kalla = MIG[MIG.index("do $kalla353$"):MIG.index("end $kalla353$;")]
        for namn in FORE:
            self.assertIn("'%s', '%s'" % (FORE[namn], EFTER[namn]), kalla)
            self.assertIn("'%s', '%s'" % (FORE[namn], EFTER[namn]), ATER)
        self.assertIn("p.proacl::text = '{postgres=X/postgres}' and p.prosecdef = f.definer", kalla)
        self.assertIn("gpt-6-luna står inte sist i skriva exakt en gång", kalla)
        self.assertIn("mimos kontrollprov ryms inte i 335:s tak 0,05 kr", kalla)
        efter = MIG[MIG.index("do $efter353$"):]
        for d in EFTER.values():
            self.assertIn("'%s'" % d, efter)
        efter_a = ATER[ATER.index("do $efter353a$"):]
        for d in FORE.values():
            self.assertIn("'%s'" % d, efter_a)

    def test_bara_mimo_laggs_i_skriva(self):
        r = MIG[MIG.index("do $routning353$"):MIG.index("end $routning353$;")]
        self.assertEqual(re.findall(r"(?m)^\s*(?:insert into|update|delete from) zeus_routing.*$", r), [
            "    update zeus_routing set ordning = v_luna + 1 where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna';",
            "    insert into zeus_routing (klass, ordning, provider, model) values ('skriva', v_luna, 'xiaomi_mimo', 'mimo-v2.6-pro');"])
        self.assertIn("if not exists (select 1 from zeus_routing where klass = 'skriva' and provider = 'xiaomi_mimo'", r)
        # Inga dyra familjer: Gemini, Vertex och Kimi läggs inte i skriva (kontrollprovet ryms inte i taket).
        for f in ("gemini_aistudio", "gemini_vertex_eu", "moonshot", "gpt-6.1-sol"):
            self.assertNotIn(f, kod(utan_kroppar(MIG)), f)

    def test_varje_ersatt_funktion_har_bara_sin_andring(self):
        borta, nya = diff("zeus_kvitto_startvag_skriva_335")
        self.assertEqual(borta, ["            where k.behov = 'prov' and k.tyst order by k.ordning, k.provider, k.model loop"])
        self.assertIn("            order by (select max(x.skapad_at) from zeus_sjalvandring x", nya)
        self.assertIn("                     k.ordning, k.provider, k.model loop", nya)
        # Taken är 335:s: dygnstaket och 0,05 kr står kvar ordagrant.
        st = block(MIG, "zeus_kvitto_startvag_skriva_335")
        self.assertIn("continue when v_kr + r.varsta_kr > 0.05;", st)
        self.assertIn("v_tak int := least(greatest(coalesce((zeus_installning('kvitto.startvag_335_per_dygn') #>> '{}')::int, 2), 0), 6);", st)
        borta, nya = diff("zeus_selftest_utan_sparr_241")
        self.assertEqual(len(borta), 2)
        self.assertIn("    if n <> 7 then msg := n || ' av 7 routningsrader'; end if;", nya)
        borta, nya = diff("zeus_selftest_nya_leverantorer_225")
        self.assertLessEqual(len(borta), 6)
        self.assertIn("              or (r.provider = 'xiaomi_mimo' and r.klass in ('koda-stor', 'granska', 'skriva'))) then", nya)
        borta, nya = diff("zeus_selftest_kontrollprov_335")
        self.assertEqual(len(borta), 1)
        self.assertIn("'20ebcdae546f1f882ed4d678313f0d92'", borta[0])
        self.assertTrue(any("not in ('20ebcdae546f1f882ed4d678313f0d92', '" in x for x in nya))
        # Före-versionen av 335:s självtest i återställningen är 348:s.
        self.assertEqual(block(ATER, "zeus_selftest_kontrollprov_335"), block(M348, "zeus_selftest_kontrollprov_335"))

    def test_valet(self):
        v = block(MIG, "zeus_utredning_valj_modell")
        fore = block(ATER, "zeus_utredning_valj_modell")
        # Samma kandidatkällor och krav som 279: rankningen i fyra klasser, färskt skriva-kvitto i zeus under gällande
        # nyckel, anropbarhet och inga inblandade modeller.
        for t in ("cross join lateral zeus_modell_ranking('zeus',k,true) r",
                  "where w.slug='zeus' and v.provider=r.provider and v.model=r.model and v.klass='skriva' and v.status='klar'",
                  "and v.created_at>now()-interval '24 hours' and v.created_at<=now()",
                  "where r.eligible and zeus_utredning_anropbar(r.provider,r.model)",
                  "and not(r.provider||'/'||r.model)=any(v_mod)",
                  "'version','objective-db-routing-1','source','utredning'"):
            self.assertIn(t, v)
            self.assertIn(t, fore)
        self.assertIn("and v.created_at>=key_now.nyckel_satt_den", v)
        self.assertIn("where senaste.status='fel')", v)
        self.assertIn("and not(v.status='fel' and coalesce(v.fel,'') ~ '_before_transport$')", v)
        self.assertIn("f.expected_cost_sek<=3*first_value(f.expected_cost_sek) over w", v)
        self.assertIn("and f.acceptance_probability>=first_value(f.acceptance_probability) over w as fordelning", v)
        self.assertIn("order by g.relaxed,not g.fordelning,\n      case when g.fordelning then g.utredningar_7d end,g.expected_cost_sek,g.active,g.avgorare", v)
        self.assertIn("return jsonb_build_object('leverantor',chosen->>'provider','modell',chosen->>'model',\n    'avslappad',(chosen->>'relaxed')::boolean);", v)
        self.assertIn(" SECURITY DEFINER\n SET search_path TO 'public'\n", v)

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), sorted(list(FORE) + [ST]))
        k = kod(utan_kroppar(MIG)).lower()
        for ord_ in ("create table", "alter table", "alter function", "create trigger", "drop ", "grant ", "delete from",
                     "truncate", "cron.", "create index", "update zeus_installningar", "update zeus_model_prices",
                     "insert into zeus_secrets", "update zeus_secrets", "insert into zeus_modellanslutningar"):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG),
                         ["revoke all on function zeus_selftest_routning_skriva_353() from public, anon, authenticated, service_role;"])
        self.assertNotRegex(kod(MIG).lower(), r"\bexecute\b")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_aterstallningen(self):
        k = kod(utan_kroppar(ATER)).lower()
        for ord_ in ("truncate", "insert into", "drop table", "alter ", "execute ", "grant "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?m)^\s*delete from .*$", utan_kroppar(ATER)),
                         ["    delete from zeus_routing where klass = 'skriva' and provider = 'xiaomi_mimo' and model = 'mimo-v2.6-pro';"])
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER), ["drop function if exists zeus_selftest_routning_skriva_353();"])
        self.assertLess(ATER.index("do $kalla353a$"), ATER.index("delete from zeus_routing"))
        for namn in FORE:
            self.assertIn("CREATE OR REPLACE FUNCTION public.%s(" % namn, ATER)

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function zeus_selftest_routning_skriva_353()"):MIG.index("do $efter353$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertEqual(len(re.findall(r"return next;", st)), 5)  # del 4-6 i en slinga
        self.assertIn("for del in 4..6 loop", st)
        self.assertIn("raise exception 'zeus_selftest_rollback';", st)
        self.assertNotIn("net.", st)
        self.assertNotIn("vault.", st)
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_nya_leverantorer_225", "zeus_selftest_utan_sparr_241",
                                              "zeus_selftest_kontrollprov_335", ST])

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertEqual(u[u.index(MIG_NAMN) - 1], "352_underlag_godkand_ide.sql")
        self.assertIn('if [ "$(basename "$f")" = "353_routning_skriva_fordelning.sql" ]; then m353="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/routning_skriva_353.sh" "$DB"; then echo "prov 353 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/rokprov_baslinje_350.sh" "$DB"'), KEDJA.index('sh "$DIR/routning_skriva_353.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                numren = re.findall(r"\d{3}", lista)
                self.assertEqual(numren[numren.index("353") - 1], "352", (f, lista))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertEqual(bas[bas.index("supabase/migrations/" + MIG_NAMN) - 1],
                         "supabase/migrations/352_underlag_godkand_ide.sql")
        bas353 = [f for f in ip.bas_ordning(str(ROOT), 353) if f]
        self.assertIn("supabase/migrations/348_nattprov_fixturer_335_261.sql", bas353)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas353)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("353" in status["ej_i_drift"], "353" in status["i_drift"])
        text = status["driftordning"]["353"]
        for ord_ in ("C-listad", "Tobias 2026-11-24", "tests/db/routning_skriva_353.sh",
                     "supabase/rollback/353_routning_skriva_fordelning.sql", "Kontroll efter drift: select",
                     "zeus_selftest_routning_skriva_353()"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d[:8], text)
        krav = z.forutsattningar("353", MIG, status)
        self.assertEqual(krav, ["225", "241", "266", "273", "279", "295", "335", "336", "348"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        # Drift-ja ges av Tobias och binds till exakt fil; finns det ska det gälla just dessa filer.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "353" in ja:
            self.assertEqual(ja["353"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["353"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        else:
            self.assertNotIn("353", status["i_drift"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 353]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/routning-skriva-353"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 11)
        self.assertEqual(len(re.findall(r"^  stopp |^stopp ", PROV, re.M)), 7)
        for t in ("FORE_K='%s'" % " ".join(FORE.values()), "EFTER_K='%s'" % " ".join(EFTER.values()),
                  "echo 'prov 353: ok'", '$Q -1 -d "$DB" -f "$A353"', "ip.bas_ordning('.', 353)",
                  'test "$n" = 9', 'test "$n" = 11', 'test "$R1" = "$R0"'):
            self.assertIn(t, PROV)


if __name__ == "__main__":
    unittest.main()
