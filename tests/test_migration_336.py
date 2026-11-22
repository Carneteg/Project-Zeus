"""336: routningsdata i klassen skriva (M1). openai/gpt-6.1-sol ut ur skriva (tar inte verktyg i Chat Completions),
openai/gpt-6-luna sist. Bara routningsraderna och självtester; Växeln, 266:s lista, priser, kort och nycklar rörs inte."""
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

MIG_NAMN = "336_routning_skriva_luna.sql"
MIG_FIL = ROOT / "supabase/migrations" / MIG_NAMN
ATER_FIL = ROOT / "supabase/rollback" / MIG_NAMN
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/routning_skriva_336.sh").read_text(encoding="utf-8")
CORE = (ROOT / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
M266 = (ROOT / "supabase/migrations/266_incidentverktyg.sql").read_text(encoding="utf-8")

MD5_303 = "c75db63e6d1c349f0f4abd1838519775"   # 303:s zeus_selftest_nya_leverantorer_225, i drift 2026-11-20
MD5_336 = "bba5ed7c425043ad5693cd8a874e6a36"   # 336:s 225, uppmätt med pg_get_functiondef på PG16
MD5_244 = "8d0cea0b8d0fa5d673aaeb3fc6545b94"   # zeus_selftest_openai_aistudio_244, i drift 2026-11-20
MD5_244_336 = "7a71a81a73b0e0dd15ce9d442e13d211"   # 336:s 244
MD5_241 = "3901606676b8c8d1a8ef20a5cc3e3efd"   # zeus_selftest_utan_sparr_241, i drift 2026-11-20
MD5_241_336 = "4553b1388d5e32aa406a69ee4cdb2d91"   # 336:s 241
SOL = "gpt-6.1-sol"
LUNA = "gpt-6-luna"


def definitioner(sql):
    ut = {}
    for m in re.finditer(r"^CREATE OR REPLACE FUNCTION public\.(\w+)\(.*?^AS \$function\$\n.*?\$function\$\n(?=;\n)", sql, re.S | re.M):
        ut[m.group(1)] = m.group(0)
    return ut


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


def kod(sql):
    """SQL utan kommentarsrader och stränginnehåll."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)^\s*--.*$", "", sql))


class Migration336(unittest.TestCase):
    def test_241_ar_driftens_utom_villkoret_sist(self):
        ny = definitioner(MIG)["zeus_selftest_utan_sparr_241"]
        gammal = definitioner(ATER)["zeus_selftest_utan_sparr_241"]
        self.assertEqual(md5(ny), MD5_241_336)
        self.assertEqual(md5(gammal), MD5_241, "återställningen ger driftens ordagrant")
        a, b = gammal.splitlines(), ny.splitlines()
        borta = [r for r in a if r not in b]
        self.assertEqual(len(borta), 1, borta)
        self.assertIn("y.provider not in ('deepseek', 'xiaomi_mimo')) as ovriga", borta[0])
        tillagda = [r for r in b if r not in a]
        self.assertEqual(len(tillagda), 3, tillagda)
        self.assertIn("and not (y.klass = 'skriva' and y.provider = 'openai' and y.model = 'gpt-6-luna')) as ovriga", tillagda[2])

    def test_244_ar_driftens_utom_villkoret_sist(self):
        ny = definitioner(MIG)["zeus_selftest_openai_aistudio_244"]
        gammal = definitioner(ATER)["zeus_selftest_openai_aistudio_244"]
        self.assertEqual(md5(ny), MD5_244_336)
        self.assertEqual(md5(gammal), MD5_244, "återställningen ger driftens ordagrant")
        a, b = gammal.splitlines(), ny.splitlines()
        borta = [r for r in a if r not in b]
        self.assertEqual(len(borta), 1, borta)
        self.assertIn("y.provider not in ('deepseek', 'xiaomi_mimo')) loop", borta[0])
        tillagda = [r for r in b if r not in a]
        self.assertEqual(len(tillagda), 3, tillagda)
        self.assertIn("and not (y.klass = 'skriva' and y.provider = 'openai' and y.model = 'gpt-6-luna')) loop", tillagda[2])

    def test_225_ar_303_utom_villkoret_sist(self):
        ny = definitioner(MIG)["zeus_selftest_nya_leverantorer_225"]
        gammal = definitioner(ATER)["zeus_selftest_nya_leverantorer_225"]
        self.assertEqual(md5(ny), MD5_336)
        self.assertEqual(md5(gammal), MD5_303, "återställningen ger 303:s ordagrant")
        self.assertEqual(definitioner(MIG).keys(), {"zeus_selftest_nya_leverantorer_225", "zeus_selftest_openai_aistudio_244",
                                                    "zeus_selftest_utan_sparr_241"})
        self.assertEqual(definitioner(ATER).keys(), definitioner(MIG).keys())
        # Bara en rad skiljer: villkoret att deepseek och xiaomi_mimo står sist.
        a, b = gammal.splitlines(), ny.splitlines()
        andrade = [r for r in b if r not in a]
        borta = [r for r in a if r not in b]
        self.assertEqual(len(borta), 1, borta)
        self.assertIn("' är inte sist i '", borta[0])
        self.assertTrue(all("sist" in r or r.strip().startswith("--") or "gpt-6-luna" in r for r in andrade), andrade)
        self.assertIn("y.model = 'gpt-6-luna'", ny)
        self.assertIn("r.klass = 'skriva'", "\n".join(andrade))

    def test_kallkontroll_fore_allt(self):
        fore = MIG[:MIG.index("create table if not exists zeus_routning_skriva_336")]
        self.assertTrue(fore.split("\ndo $kalla336$", 1)[0].lstrip().startswith("--"))
        self.assertIsNone(re.search(r"\b(delete|update|insert|create|alter|drop)\b", kod(fore.split("do $kalla336$", 1)[1]), re.I))
        for text in ("if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_303, MD5_336),
                     "if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_244, MD5_244_336),
                     "if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_241, MD5_241_336),
                     "p.proacl::text = '{postgres=X/postgres}'",
                     "and not p.prosecdef and p.proconfig = array['search_path=public']",
                     "gpt-6-luna saknar aktivt pris", "303 ska vara installerad",
                     "zeus_utredning_verktygskompatibel('openai', 'gpt-6-luna')",
                     "skriva ska ha sol en gång och luna inte alls före 336", "självtestet finns men inte kopian"):
            self.assertIn(text, fore)
        for rad in re.findall(r"raise exception '([^']*)'", fore):
            self.assertTrue(rad.startswith("zeus_spärr: 336"), rad)
            self.assertTrue(rad.endswith("ingenting ändrat"), rad)
        efter = MIG.split("do $efter336$", 1)[1]
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_336, efter)
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_244_336, efter)
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_241_336, efter)
        for text in ("skrivas övriga rader har inte kvar sin ordning", "en annan klass än skriva ändrades",
                     "skriva är inte tät", "sol står kvar i skriva", "luna står inte sist i skriva exakt en gång"):
            self.assertIn(text, efter)

    def test_bara_sol_tas_bort_och_luna_laggs_till_i_skriva(self):
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(MIG)], [
            "drop policy if exists zeus_routning_skriva_336_owner_read on zeus_routning_skriva_336;",
            "delete from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6.1-sol';",
            # 241:s självtest ordagrant som i drift; raden står i dess återrullade block (raise 'zeus_selftest_rollback').
            "delete from zeus_modell_budget;"])
        toppniva = re.findall(r"(?m)^(update|delete from|insert into) (\w+)", MIG)
        self.assertEqual(toppniva, [("delete from", "zeus_routing"), ("update", "zeus_routing"), ("update", "zeus_routing"),
                                    ("insert into", "zeus_routing")])
        self.assertIn("update zeus_routing set ordning = ordning + 10000\n where klass = 'skriva'", MIG)
        self.assertIn("update zeus_routing r set ordning = n.ny from n where r.id = n.id and r.ordning is distinct from n.ny;", MIG)
        self.assertIn("insert into zeus_routing (klass, ordning, provider, model)\n"
                      "select 'skriva', coalesce(max(q.ordning), 0) + 1, 'openai', 'gpt-6-luna' from zeus_routing q where q.klass = 'skriva'\n"
                      "having not exists", MIG)
        kopia = MIG.split("do $kopia336$", 1)[1].split("end $kopia336$;", 1)[0]
        self.assertEqual(set(re.findall(r"insert into (\w+)", kopia)), {"zeus_routning_skriva_336"})
        # Ändringsdelen (avsnitt 3) nämner bara klassen skriva.
        del3 = MIG.split("-- ================================================================ 3.", 1)[1].split("-- ====", 1)[0]
        self.assertEqual(set(re.findall(r"klass = '([^']+)'", del3)), {"skriva"})
        self.assertEqual(set(re.findall(r"klass <> '([^']+)'", MIG)), {"skriva"})

    def test_inget_utanfor_beslutet(self):
        # Ingen ny dynamisk SQL: bara 244:s befintliga självtest har EXECUTE, lika många som i driftens källa.
        utan = MIG
        for d in definitioner(MIG).values():
            utan = utan.replace(d, "")
        self.assertIsNone(re.search(r"\bexecute\b", kod(utan), re.I))
        for namn, d in definitioner(MIG).items():
            self.assertEqual(len(re.findall(r"(?m)^\s+execute\b", d)), len(re.findall(r"(?m)^\s+execute\b", definitioner(ATER)[namn])), namn)
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        for namn in ("zeus_modellanslutning_gate", "zeus_modell_ranking", "zeus_modell_valbar", "zeus_utredning_verktygskompatibel",
                     "zeus_kvitto_startvag_kandidater_335", "zeus_kvitto_startvag_skriva_335"):
            self.assertNotRegex(MIG, r"(?i)create (or replace )?function (public\.)?%s\(" % namn)
        topp = MIG
        for d in definitioner(MIG).values():
            topp = topp.replace(d, "")
        topp = re.sub(r"(?s)create or replace function zeus_selftest_routning_skriva_336\(\).*?end \$\$;", "", topp)
        self.assertEqual(set(re.findall(r"(?i)(?<!do )\b(?:update|insert into|delete from)\s+(\w+)", kod(topp))),
                         {"zeus_routing", "zeus_routning_skriva_336"})
        self.assertNotRegex(MIG, r"(?i)\bgrant\b")
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG), [
            "revoke all on zeus_routning_skriva_336 from public, anon, authenticated, service_role;",
            "revoke all on function zeus_selftest_routning_skriva_336() from public, anon, authenticated, service_role;"])

    def test_paritet_med_vaxeln_och_266(self):
        # Växeln: luna är den enda modellen som tar verktyg i Chat Completions; sol står inte i listan.
        m = re.search(r"OPENAI_CHAT_VERKTYG[^=]*=\s*(\{[^}]*\})", CORE)
        self.assertIsNotNone(m)
        self.assertEqual(re.findall(r'"([^"]+)"\s*:', m.group(1)), [LUNA])
        self.assertIn("array['gpt-6-luna']", M266)
        self.assertNotIn(SOL + "'", M266.split("create or replace function", 1)[1].split("$$;", 1)[0])
        # Utan raden i skriva skulle Växeln hoppa över sol: orsaken finns kvar i koden, och 336 ändrar ingen Edge-kod.
        self.assertIn("tar inte verktyg i Chat Completions", CORE)

    def test_sjalvtestet(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_nya_leverantorer_225", "zeus_selftest_openai_aistudio_244",
                                              "zeus_selftest_utan_sparr_241", "zeus_selftest_routning_skriva_336"])
        s = MIG.split("create or replace function zeus_selftest_routning_skriva_336()", 1)[1].split("end $$;", 1)[0]
        self.assertEqual(s.count("return next;"), 6)
        self.assertEqual(s.count("raise exception 'zeus_selftest_rollback';"), 1)
        for text in ("zeus_modell_ranking('zeus', 'skriva', true)", "zeus_kvitto_startvag_kandidater_335(v_slug)",
                     "k.varsta_kr <= 0.05", "'tools_incompatible'", "zeus_utredning_verktygskompatibel('openai', luna)",
                     "is_test"):
            self.assertIn(text, s)
        rull = s.split("  begin\n", 1)[1].split("raise exception 'zeus_selftest_rollback';", 1)[0]
        utanfor = s.replace(rull, "")
        self.assertIsNone(re.search(r"\b(update|insert|delete)\b", kod(utanfor), re.I))
        self.assertNotIn("security definer", s.split("$$", 1)[0].lower())

    def test_aterstallningen(self):
        self.assertLess(ATER.index("do $ater336$"), ATER.index("delete from zeus_routing"))
        fore = ATER.split("do $ater336$", 1)[1].split("end $ater336$;", 1)[0]
        self.assertIn("if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_336, MD5_303), fore)
        self.assertIn("if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_244_336, MD5_244), fore)
        self.assertIn("if d is distinct from '%s' and d is distinct from '%s' then" % (MD5_241_336, MD5_241), fore)
        self.assertIsNone(re.search(r"\b(delete|update|insert|create|alter|drop)\b", kod(fore), re.I))
        self.assertIn("jsonb_populate_recordset(null::zeus_routing,\n    (select rader from zeus_routning_skriva_336 where tabell = 'zeus_routing'))\non conflict (id) do nothing;", ATER)
        self.assertIn("set ordning = (e.value ->> 'ordning')::int, updated_at = (e.value ->> 'updated_at')::timestamptz", ATER)
        self.assertIn("drop function if exists public.zeus_selftest_routning_skriva_336();", ATER)
        self.assertNotIn("drop table", ATER.lower())
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)], [
            "delete from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna';",
            "delete from zeus_modell_budget;",   # 241:s självtest ordagrant, i dess återrullade block
            "drop function if exists public.zeus_selftest_routning_skriva_336();"])
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_303, ATER.split("do $efterater336$", 1)[1])
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_244, ATER.split("do $efterater336$", 1)[1])
        self.assertIn("md5(pg_get_functiondef(p.oid)) = '%s'" % MD5_241, ATER.split("do $efterater336$", 1)[1])

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "%s" ]; then m336="$f"; continue; fi' % MIG_NAMN, KEDJA)
        self.assertIn('elif ! sh "$DIR/routning_skriva_336.sh" "$DB" "$m303" "$m335"; then', KEDJA)
        u = list(ip.SELFTEST_UPPSKJUTNA)
        self.assertEqual(u[u.index("335_kontrollprov_skriva.sql") + 1], MIG_NAMN)
        # Nummerordning bland de sena: 336 efter 335 och före alla högre nummer.
        efter = u[u.index("335_kontrollprov_skriva.sql"):]
        # 337 ändrar projektläget från 339 och måste därför ligga efter 339.
        baslinjehinder = "337_baslinjehinder_arende.sql"
        if baslinjehinder in efter:
            self.assertLess(efter.index("339_stopp_aldrig_tyst.sql"), efter.index(baslinjehinder))
            efter.remove(baslinjehinder)
        self.assertEqual(efter, sorted(efter))
        bas = [f for f in ip.bas_ordning(str(ROOT), 336, MIG_NAMN) if f]
        self.assertIn("supabase/migrations/335_kontrollprov_skriva.sql", bas)
        self.assertIn("supabase/migrations/303_leverantorsborttag_516.sql", bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        for p in ("docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py",
                  "docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py"):
            text = (ROOT / p).read_text(encoding="utf-8")
            for lista in re.findall(r"[({]276, ?279,[0-9, ]*[)}]", text):
                nr = re.findall(r"\d{3}", lista)
                self.assertIn("336", nr, (p, lista))
                if "337" in nr:
                    self.assertLess(nr.index("339"), nr.index("337"), (p, lista))
                    nr.remove("337")
                self.assertEqual(nr, sorted(nr), (p, lista))
        for text in ("supabase/migrations/" + MIG_NAMN, "supabase/rollback/" + MIG_NAMN, MD5_303, MD5_244, MD5_244_336, MD5_241, MD5_241_336,
                     "001011 'sol tillbaka i skriva'", "101001 'luna borta ur skriva'", "111001 'lunas pris inaktivt'",
                     'test "$m" = false/false/false',
                     "test \"$(sjalv \"$DB\")\" = 111111", "echo 'antal 7'",
                     "'336 kräver 225, 241, 244, 266, 273, 279, 303 och 335; ingenting ändrat'"):
            self.assertIn(text, PROV)
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 9)
        self.assertEqual(len(re.findall(r"^mut ", PROV, re.M)), 3)

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("336" in status["ej_i_drift"], "336" in status["i_drift"])
        ordning = status["driftordning"]["336"]
        self.assertTrue(ordning.startswith("Kräver 225, 241, 244, 266, 273, 279, 303 och 335 (i drift)."))
        for text in ("Återställning: supabase/rollback/336_routning_skriva_luna.sql", "64f73e3f-6bed-425c-a3a9-ebd7a52726a6",
                     "tests/db/routning_skriva_336.sh", "DRIFT_JA.json"):
            self.assertIn(text, ordning)
        krav = ["225", "241", "244", "266", "273", "279", "303", "335"]
        self.assertEqual(z.forutsattningar("336", MIG, status), krav)
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 336]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/routning-skriva-336"))
        # Kvittot efter drift sätter i_drift (som 335 och 339).
        self.assertIn(rad[0]["status"], ("oppen", "i_drift"))
        self.assertEqual(rad[0]["status"] == "i_drift", "336" in status["i_drift"])
        self.assertTrue([u for u in res["uppdrag"] if u["id"] == "mig-336" and u["gren"] == "claude/routning-skriva-336"])
        # Tobias drift-ja 2026-11-20 12:21, bundet till filernas sha256.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        self.assertEqual(ja["336"]["citat"], "ja 336 c9b498e2")
        self.assertEqual(ja["336"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations/336_routning_skriva_luna.sql").read_bytes()).hexdigest())
        self.assertEqual(ja["336"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback/336_routning_skriva_luna.sql").read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
