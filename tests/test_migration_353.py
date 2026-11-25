"""353: fler modellfamiljer i klassen skriva (Tobias 2026-11-24, "ja, bygg båda rättningarna").
Statiska prov av migrationen, återställningen, listorna och reservationen; databasprovet är
tests/db/routning_skriva_353.sh.

xiaomi_mimo/mimo-v2.6-pro läggs i skriva direkt före gpt-6-luna; utredningarnas val (279) fördelas mellan familjerna i
stället för att alltid ta den billigaste; 335:s startväg provar den väg först som provades för längst sedan. Tobias
2026-11-25 cirka 10:35 CET: "353, mimo skall få skriva och kontrollprov upp till 1 kr": 335:s kostnadstak för
kontrollprov höjs från 0,05 kr till 1,00 kr i värsta fall per arbetsyta och rullande dygn (samma enhet; antalet prov per
dygn oförändrat). Ingen annan familj läggs i skriva, och Växelns kod rörs inte."""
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
        "zeus_selftest_kontrollprov_335": "0d16e12c09235f71d305d3a69e3fc724",
        # 335:s källor (335:s efterkontroll gav samma md5 i drift).
        "zeus_kvitto_startvag_kandidater_335": "d4df3f2a2105385a74b9c3369fbfe79c",
        "zeus_utredning_kontrollprov_hinder_335": "676f13a02ec591f453559281286b1573"}
EFTER = {"zeus_utredning_valj_modell": "40edda47aa8c62bde1ebf27d6b9f80d1",
         "zeus_kvitto_startvag_skriva_335": "2751a54cfc286a9d91fbc9bcd0551f9d",
         "zeus_selftest_nya_leverantorer_225": "927abb06a85a37671c1af67f0b9e968a",
         "zeus_selftest_utan_sparr_241": "e058f0f56c4d45bc7dc337c37102b61e",
         "zeus_selftest_kontrollprov_335": "f2360777e7e864c24a3df4f3a4d88d5c",
         "zeus_kvitto_startvag_kandidater_335": "f2eb120a49d7db56046993c70e3fb841",
         "zeus_utredning_kontrollprov_hinder_335": "eb61004a2594eeeab8d9897b57439da5"}
M335 = (ROOT / "supabase/migrations/335_kontrollprov_skriva.sql").read_text(encoding="utf-8")
BESK_335 = ("Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). "
            "Oberoende av talet högst 0,05 kr i värsta fall per arbetsyta och dygn.")
BESK_353 = ("Startvägen 335: högst så många kontrollprov för skriva per arbetsyta och rullande dygn (0 stänger av). "
            "Oberoende av talet högst 1,00 kr i värsta fall per arbetsyta och dygn (353, Tobias 2026-11-25).")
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
        self.assertIn("mimos kontrollprov ryms inte i 335:s tak 1,00 kr", kalla)
        self.assertIn("and p.provolatile = f.vol", kalla)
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
        self.assertEqual(borta, ["            where k.behov = 'prov' and k.tyst order by k.ordning, k.provider, k.model loop",
                                 "    continue when v_kr + r.varsta_kr > 0.05;"])
        self.assertIn("            order by (select max(x.skapad_at) from zeus_sjalvandring x", nya)
        self.assertIn("                     k.ordning, k.provider, k.model loop", nya)
        # Tobias 2026-11-25: kostnadstaket 1,00 kr; dygnstaket (antalet prov) är 335:s.
        self.assertEqual(borta.count("    continue when v_kr + r.varsta_kr > 0.05;"), 1)
        self.assertIn("    continue when v_kr + r.varsta_kr > 1.00;", nya)
        st = block(MIG, "zeus_kvitto_startvag_skriva_335")
        self.assertNotIn("0.05", kod(st))
        self.assertIn("v_tak int := least(greatest(coalesce((zeus_installning('kvitto.startvag_335_per_dygn') #>> '{}')::int, 2), 0), 6);", st)
        borta, nya = diff("zeus_selftest_utan_sparr_241")
        self.assertEqual(len(borta), 2)
        self.assertIn("    if n <> 7 then msg := n || ' av 7 routningsrader'; end if;", nya)
        borta, nya = diff("zeus_selftest_nya_leverantorer_225")
        self.assertLessEqual(len(borta), 6)
        self.assertIn("              or (r.provider = 'xiaomi_mimo' and r.klass in ('koda-stor', 'granska', 'skriva'))) then", nya)
        borta, nya = diff("zeus_selftest_kontrollprov_335")
        self.assertTrue(any("'20ebcdae546f1f882ed4d678313f0d92'" in x for x in borta))
        self.assertTrue(any("not in ('20ebcdae546f1f882ed4d678313f0d92', '" in x for x in nya))
        # Övriga ändringar: taket 0,05 -> 1,00 och den dyra fixturvägen sonnet -> fable.
        for x in borta:
            if "20ebcdae" in x:
                continue
            self.assertTrue("0.05" in x or "0,05" in x or "claude-sonnet-5-5" in x or x.lstrip().startswith("--"), x)
        self.assertIn("                     (4, 'anthropic', 'claude-fable-5-1')) f(n, p, m)", nya)
        self.assertNotIn("0.05", kod(block(MIG, "zeus_selftest_kontrollprov_335")))
        # Urvalet och hindertexten: bara taket (och kommentaren om det) ändras.
        borta, nya = diff("zeus_kvitto_startvag_kandidater_335")
        self.assertEqual(borta, ["     and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 0.05"])
        self.assertEqual(nya, ["     -- 353 (Tobias 2026-11-25): en väg vars värsta fall ensamt är över 1,00 kr provas inte (335: 0,05 kr).",
                               "     and 3 * (1000 * mp.sek_per_mtok_in + 1000 * mp.sek_per_mtok_out) / 1000000 <= 1.00"])
        borta, nya = diff("zeus_utredning_kontrollprov_hinder_335")
        self.assertEqual([x.replace("0.05", "1.00").replace("0,05", "1,00") for x in borta], nya)
        self.assertEqual(len(nya), 3)
        # Återställningens före-versioner har 335:s kroppar ordagrant (taket 0,05 kr).
        for namn in ("zeus_kvitto_startvag_kandidater_335", "zeus_utredning_kontrollprov_hinder_335"):
            ater = block(ATER, namn)
            kropp = ater[ater.index("AS $function$\n") + len("AS $function$\n"):ater.rindex("$function$;")]
            m = re.search(r"(?ms)^create or replace function public\.%s\(.*? as \$\$\n(.*?)^\$\$;" % namn, M335)
            self.assertEqual(kropp, m.group(1), namn)
            self.assertNotIn("1.00", ater)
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
        # Den enda ändrade inställningsraden: beskrivningen av kvitto.startvag_335_per_dygn (335:s text -> 1,00 kr).
        self.assertIn(BESK_335, M335)
        self.assertEqual(re.findall(r"(?m)^update zeus_installningar.*$", MIG), ["update zeus_installningar"])
        upd = MIG[MIG.index("update zeus_installningar\n"):]
        upd = upd[:upd.index(";\n") + 2]
        self.assertEqual(upd, "update zeus_installningar\n   set beskrivning = '%s'\n where nyckel = 'kvitto.startvag_335_per_dygn'\n"
                              "   and beskrivning = '%s';\n" % (BESK_353, BESK_335))
        k = kod(utan_kroppar(MIG.replace(upd, ""))).lower()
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
        self.assertIn("update zeus_installningar\n   set beskrivning = '%s'\n where nyckel = 'kvitto.startvag_335_per_dygn'\n"
                      "   and beskrivning = '%s';\n" % (BESK_335, BESK_353), ATER)
        self.assertLess(ATER.index("do $kalla353a$"), ATER.index("delete from zeus_routing"))
        for namn in FORE:
            self.assertIn("CREATE OR REPLACE FUNCTION public.%s(" % namn, ATER)

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function zeus_selftest_routning_skriva_353()"):MIG.index("do $efter353$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertEqual(len(re.findall(r"return next;", st)), 6)  # del 4-6 i en slinga
        # Del 8: taket 1,00 kr (Tobias 2026-11-25): en väg som ryms provas, ett öre mer tar dygnet över taket.
        self.assertIn("jsonb_build_object('varsta_kr', 1.00 - kr + case when del = 2 then 0.01 else 0 end)", st)
        self.assertIn("(v ->> 'dygn_kr')::numeric <> 1.00", st)
        self.assertIn("e ->> 'text' like '%mer än taket 1,00 kr per dygn'", st)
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
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 17)
        self.assertEqual(len(re.findall(r"^  stopp |^stopp ", PROV, re.M)), 7)
        for t in ("'<= 1.00' '<= 0.05')\" 11111110", "'v_kr + r.varsta_kr > 1.00' 'v_kr + r.varsta_kr > 0.05')\" 11111110",
                  "'taket 1,00 kr per dygn' 'taket 0,05 kr per dygn')\" 11111110"):
            self.assertIn(t, PROV)
        for t in ("FORE_K='%s'" % " ".join(FORE.values()), "EFTER_K='%s'" % " ".join(EFTER.values()),
                  "echo 'prov 353: ok'", '$Q -1 -d "$DB" -f "$A353"', "ip.bas_ordning('.', 353)",
                  'test "$n" = 11', 'test "$n" = 17', 'test "$R1" = "$R0"'):
            self.assertIn(t, PROV)


if __name__ == "__main__":
    unittest.main()
