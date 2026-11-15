"""314: DDL-vakten godtar en körning från zeus-drift-godkand (Tobias 2026-11-14: "Stäng historiska + rätta vakten")."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/314_larmvakt_driftflode.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/314_larmvakt_driftflode.sql").read_text(encoding="utf-8")
M253 = (ROOT / "supabase/migrations/253_beslutsrouting.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/larmvakt_314.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
FORE_MD5 = "5799e0980585bc952648b25442762f36"
NY_MD5 = "909cff8e867a0ec8a318a84631e88409"
MARKOR_RE = r"^[0-9]{3} Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run [0-9]{1,20}$"


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(\).*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def kropp(fn):
    return fn.split(" as $$", 1)[1].rsplit("$$;", 1)[0]


MD5_314 = {n: hashlib.md5(kropp(re.search(r"^create or replace function %s\(.*?^end \$\$;" % n, MIG, re.S | re.M).group(0))
                          .encode()).hexdigest()
           for n in ("zeus_ddl_egen_rad_314", "zeus_ddl_drift_kvitto_314", "zeus_selftest_larmvakt_314")}
VAKT253 = funktion(M253, "zeus_ddl_vakt")
VAKT314 = MIG.split("$ny314$", 2)[1]
KONTROLL = funktion(MIG, "zeus_ddl_drift_kvitto_314")


class Migration314(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_larmvakt_314"])

    def test_inget_destruktivt_och_ingen_transaktionskontroll(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_skapade_funktioner(self):
        self.assertEqual(re.findall(r"^create or replace function (\w+)\(", MIG, re.M),
                         ["zeus_ddl_egen_rad_314", "zeus_ddl_drift_kvitto_314", "zeus_selftest_larmvakt_314"])
        self.assertTrue(VAKT314.startswith("create or replace function zeus_ddl_vakt()\n"))

    def test_vakten_ar_253_med_tillagget(self):
        self.assertEqual(hashlib.md5(kropp(VAKT253).encode()).hexdigest(), FORE_MD5)
        self.assertEqual(hashlib.md5(kropp(VAKT314).encode()).hexdigest(), NY_MD5)
        # Bara två ändringar: en ny variabel och villkoret före ärendet.
        utan = VAKT314.replace("  v_flode boolean;  -- 314\n", "")
        h0 = utan.index("    -- 314 (Codex på #814): bär transaktionen")
        h1 = utan.index("    begin\n      raise warning 'zeus_ddl_vakt: larmet kunde inte skrivas")
        self.assertIn("      raise;\n    end if;\n", utan[h0:h1])
        utan = utan[:h0] + utan[h1:]
        start = utan.index("    -- 314 (Tobias 2026-11-14")
        slut = utan.index("    if v_utanfor and not v_flode then  -- 314\n")
        utan = utan[:start] + "    if v_utanfor then\n" + utan[slut + len("    if v_utanfor and not v_flode then  -- 314\n"):]
        self.assertEqual(utan.rstrip("\n"), VAKT253.rstrip("\n"))
        self.assertIn("v_flode := coalesce(v_utanfor and v_app = 'mgmt-api' and v_session = 'postgres'", VAKT314)
        self.assertIn("and t.tgenabled in ('O', 'A') and t.tgdeferrable and t.tginitdeferred), false);", VAKT314)

    def test_kallan_kontrolleras_fore_ersattningen(self):
        self.assertIn("if v = '%s' then" % NY_MD5, MIG)
        self.assertIn("if v <> '%s' then" % FORE_MD5, MIG)
        self.assertIn("har en okänd källtext (md5 %). Ingenting ändrat.", MIG)
        self.assertIn("revoke all on function zeus_ddl_vakt() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_ddl_drift_kvitto_314() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_larmvakt_314() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("returns trigger language plpgsql security definer set search_path = public, pg_temp as $$", KONTROLL)

    def test_kallkontrollen_ligger_fore_allt(self):
        """Qodo på #814: ingenting skapas eller ersätts före kontrollen av installerad källa."""
        kontroll = MIG.index("do $kalla314$")
        forsta = min(MIG.find(s) for s in ("\ncreate ", "\nrevoke ", "execute ") if s in MIG)
        self.assertLess(kontroll, forsta)
        self.assertLess(MIG.index("do $ordning314$"), kontroll)
        huvud = MIG[kontroll:MIG.index("end $kalla314$;")]
        self.assertIn("if v not in ('%s', '%s') then" % (FORE_MD5, NY_MD5), huvud)
        for namn in ("zeus_ddl_egen_rad_314", "zeus_ddl_drift_kvitto_314", "zeus_selftest_larmvakt_314"):
            self.assertIn("is distinct from '%s'" % MD5_314[namn], huvud)
            self.assertIn("raise exception '314: %s har en okänd källtext (md5 %%) före ändringen" % namn, huvud)
        self.assertIn("triggern zeus_ddl_drift_kvitto_314 finns men har en annan definition före ändringen", huvud)
        self.assertIn("314: okänd vaktkälla stoppar migrationen före allt", KEDJA)
        self.assertIn("314: okänd källa i självtestet stoppar migrationen före allt", KEDJA)
        self.assertIn("sed \"s/raise exception '314: zeus_selftest_larmvakt_314 har en okänd källtext/raise notice", KEDJA)
        self.assertIn("raise exception '314: zeus_ddl_vakt har en okänd källtext (md5 %) före ändringen", MIG)

    def test_aterstallningen_kontrollerar_alla_314_objekt_fore_allt(self):
        """Qodo på #814: återställningen prövar varje befintligt 314-objekt innan vakten ändras eller något tas bort."""
        kontroll = ATER.index("do $kalla_ater314$")
        self.assertLess(kontroll, ATER.index("do $ater314$"))
        self.assertLess(kontroll, min(ATER.index(s) for s in ("\ndrop ", "\nrevoke ", "execute v_gammal")))
        huvud = ATER[kontroll:ATER.index("end $kalla_ater314$;")]
        for namn, sig in (("zeus_ddl_egen_rad_314", "xid"), ("zeus_ddl_drift_kvitto_314", ""),
                          ("zeus_selftest_larmvakt_314", "")):
            self.assertIn("select md5(prosrc) into v from pg_proc where oid = to_regprocedure('%s(%s)');" % (namn, sig), huvud)
            self.assertIn("if v is distinct from '%s' and to_regprocedure('%s(%s)') is not null then" % (MD5_314[namn], namn, sig),
                          huvud)
            self.assertIn("raise exception 'återställning 314: %s har en okänd källtext (md5 %%). Ingenting ändrat.'" % namn, huvud)
        # Triggerns väntade definition, som pg_get_triggerdef skriver den för 314:s create constraint trigger.
        self.assertIn("v_def := 'CREATE CONSTRAINT TRIGGER zeus_ddl_drift_kvitto_314 AFTER INSERT ON ' || v_def\n"
                      "             || ' DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN ((new.utanfor_flodet AND (new.arende_id IS NULL)'\n"
                      "             || ' AND (new.drift_marke IS NOT NULL))) EXECUTE FUNCTION '", huvud)
        self.assertIn("if v is distinct from v_def then", huvud)
        self.assertIn("raise exception 'återställning 314: triggern zeus_ddl_drift_kvitto_314 har en okänd källtext", huvud)
        self.assertIn('ater314_okand "ändrad kvittofunktion"', KEDJA)
        self.assertIn('ater314_okand "ändrad kontrolltrigger"', KEDJA)

    def test_markoren_ar_flodets(self):
        """Vaktens och kontrollens mönster stämmer med det som scripts/zeus_drift_godkand.py skriver."""
        self.assertEqual(VAKT314.count("'%s'" % MARKOR_RE), 2)  # villkoret och felvägen
        marke = z.marke("314", "43600000001")
        self.assertRegex(marke, MARKOR_RE)
        self.assertNotRegex(marke + " (prov)", MARKOR_RE)
        self.assertNotRegex("217 prov", MARKOR_RE)
        # Kontrollen: samma mönster, markörraden först i körtexten och flödets nyckel.
        self.assertIn("v_nr := substring(v_marke from '^([0-9]{3})" + MARKOR_RE[len("^[0-9]{3}"):] + "');", KONTROLL)
        self.assertIn("v_run := substring(v_marke from '" + MARKOR_RE.replace("[0-9]{1,20}$", "([0-9]{1,20})$") + "');",
                      KONTROLL)
        self.assertIn("v_rad := format('select set_config(''zeus.drift_ja'', %L, true);', v_marke) || E'\\n';", KONTROLL)
        self.assertEqual(z.MARKORRAD, "select set_config('zeus.drift_ja', '%s', true);")
        self.assertTrue(z.korttext("x\n", "314", "43600000001").startswith(z.MARKORRAD % marke + "\n"))
        self.assertIn('"zeus-drift-godkand-%s-%s" % (nr, self.run_id)',
                      (ROOT / "scripts/zeus_drift_godkand.py").read_text(encoding="utf-8"))
        self.assertIn("s.idempotency_key = 'zeus-drift-godkand-' || v_nr || '-' || v_run", KONTROLL)
        self.assertIn("and s.version = to_char(now(), 'YYYYMMDDHH24MISS')", KONTROLL)
        self.assertIn("and s.name ~ ('^' || v_nr || '_[a-z0-9_]+$')", KONTROLL)
        self.assertIn("new.app = 'mgmt-api' and new.session_roll = 'postgres'", KONTROLL)

    def test_posten_ar_transaktionens_egen(self):
        """Codex på #814, P1: xmin, inte bara sekunden."""
        self.assertIn("and zeus_ddl_egen_rad_314(s.xmin)", KONTROLL)
        hjalp = re.search(r"^create or replace function zeus_ddl_egen_rad_314\(p_xmin xid\).*?^end \$\$;", MIG, re.S | re.M).group(0)
        self.assertIn("v_top bigint := pg_current_xact_id_if_assigned()::text::bigint;", hjalp)
        self.assertNotIn("pg_current_xact_id()", hjalp)
        self.assertIn("if v_x = v_top % 4294967296 then", hjalp)
        self.assertIn("if v_full <= v_top then", hjalp)
        self.assertIn("return pg_xact_status(v_full::text::xid8) = 'in progress';", hjalp)
        self.assertIn("revoke all on function zeus_ddl_egen_rad_314(xid) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("lånad post ger ärende", PROV)
        self.assertIn("select pg_temp.rott_lanad('kontrollen prövar inte att posten är transaktionens egen');", PROV)

    def test_kontrollen_faller_stangt(self):
        """Codex på #814, P2: ett fel sväljs aldrig; utan ärende kastas felet och transaktionen avbryts."""
        self.assertNotIn("raise warning", KONTROLL)
        self.assertNotIn("then\n      null;", KONTROLL)
        self.assertIn("raise exception '314: kontrollen kunde inte öppna ärendet", KONTROLL)
        self.assertIn("ändringen committas inte", KONTROLL)
        self.assertIn("v_fel := sqlstate;", KONTROLL)
        self.assertIn("if v_fel is null and v_ratt = 1 and v_antal = 1 then", KONTROLL)
        self.assertIn("'12. kan kontrollen inte öppna ärendet avbryts transaktionen", MIG)

    def test_kontrolltriggern_ar_uppskjuten(self):
        self.assertIn("create constraint trigger zeus_ddl_drift_kvitto_314 after insert on zeus_ddl_logg\n"
                      "    deferrable initially deferred for each row\n"
                      "    when (new.utanfor_flodet and new.arende_id is null and new.drift_marke is not null)\n"
                      "    execute function zeus_ddl_drift_kvitto_314();", MIG)
        # Triggern och kontrollen skapas före vakten byts.
        self.assertLess(MIG.index("create constraint trigger"), MIG.index("$ny314$"))

    def test_aterstallningen(self):
        gammal = ATER.split("$gammal314$", 2)[1]
        self.assertEqual(gammal.strip("\n"), VAKT253.strip("\n"))
        self.assertIn("if v = '%s' then" % FORE_MD5, ATER)
        self.assertIn("if v is distinct from '%s' then" % NY_MD5, ATER)
        self.assertIn("<> '%s' then" % FORE_MD5, ATER)
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop trigger if exists zeus_ddl_drift_kvitto_314 on zeus_ddl_logg;",
                                 "drop function if exists zeus_ddl_drift_kvitto_314();",
                                 "drop function if exists zeus_ddl_egen_rad_314(xid);",
                                 "drop function if exists zeus_selftest_larmvakt_314();"])

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(?:mutera314|rott|rott_lanad)\(", PROV, re.M)), 16)
        self.assertIn("larmvakt_314.sql", KEDJA)
        self.assertIn("st314:15/15", KEDJA)
        self.assertIn("supabase/rollback/314_larmvakt_driftflode.sql", KEDJA)
        self.assertIn("efter_ater:%s:{postgres=X/postgres}:0:0" % FORE_MD5, KEDJA)
        self.assertIn("efter_om:%s:{postgres=X/postgres}:3:1" % NY_MD5, KEDJA)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("314", status["ej_i_drift"] + status["i_drift"])
        ordning = status["driftordning"]["314"]
        self.assertTrue(ordning.startswith("Kräver 217 och 253"))
        self.assertIn("C-listad", ordning)
        self.assertIn("Stäng historiska + rätta vakten", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        self.assertTrue({"217", "253"} <= set(z.forutsattningar("314", MIG, status)))
        self.assertTrue(set(z.forutsattningar("314", MIG, status)) <= set(status["i_drift"]))
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        # Tobias drift-ja (2026-11-14): finns 314 i DRIFT_JA ska det vara bundet till exakt denna SQL; annars säger
        # STATUS att drift-ja saknas.
        if "314" in drift_ja["migrationer"]:
            import hashlib
            self.assertEqual(drift_ja["migrationer"]["314"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/314_larmvakt_driftflode.sql").read_bytes()).hexdigest())
        else:
            self.assertIn("drift-ja saknas i DRIFT_JA.json", ordning)


if __name__ == "__main__":
    unittest.main()
