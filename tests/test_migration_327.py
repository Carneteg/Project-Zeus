"""327: planeringsmålet (BYGGPLAN) hämtar repot med zeus_projekt_kallrepo (250), så att prompten aldrig ber om en läsning
som bindningen inte ger. Statiska prov av migrationen, återställningen och listorna; databasprovet är
tests/db/byggplan_repo_327.sh."""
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

MIG_FIL = ROOT / "supabase/migrations/327_byggplan_repovillkor.sql"
ATER_FIL = ROOT / "supabase/rollback/327_byggplan_repovillkor.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
M230 = (ROOT / "supabase/migrations/230_nasta_steg.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")

MD5_DRIFT = "1b3666d86815e6f31a63d78d4e16c9a4"   # läst med SELECT i drift 2026-11-17 (= 230)
MD5_327 = "7d58d41e5f233302ccb7b3a6e96cdef2"     # uppmätt med pg_get_functiondef på PG16
MDU_DRIFT = "349be111eb156a98d5e7b5efaffe808a"   # zeus_byggplan_ur_uppdrag, läst med SELECT i drift 2026-11-17 (= 230)
MDU_327 = "ac7c51febdbd5e3c1392e09658250047"     # uppmätt med pg_get_functiondef på PG16


def definition(sql, namn="zeus_byggplan_planeringsmal"):
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?^end \$function\$\n(?=;\n)" % namn, sql, re.S | re.M)
    return m.group(0)


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)^\s*--.*$", "", sql))


class Migration327(unittest.TestCase):
    def test_kallorna_och_md5(self):
        self.assertEqual(md5(definition(ATER)), MD5_DRIFT, "återställningen ger driftens definition ordagrant")
        self.assertEqual(md5(definition(MIG)), MD5_327)
        for d in (MD5_DRIFT, MD5_327):
            self.assertEqual(MIG.count(d), MIG.count(d))
            self.assertIn("'%s'" % d, MIG)
            self.assertIn("'%s'" % d, ATER)
        self.assertIn("'f0fd69b549dac2f285f6e280f7dd8215'", MIG)  # zeus_projekt_kallrepo (250), läst i drift
        self.assertEqual(md5(definition(ATER, "zeus_byggplan_ur_uppdrag")), MDU_DRIFT, "ägarfrågans funktion ordagrant")
        self.assertEqual(md5(definition(MIG, "zeus_byggplan_ur_uppdrag")), MDU_327)
        for d in (MDU_DRIFT, MDU_327):
            self.assertIn("'%s'" % d, MIG)
            self.assertIn("'%s'" % d, ATER)

    def test_bara_repokallan_och_raden_utan_repo_andras(self):
        ny, gammal = definition(MIG), definition(ATER)
        # Signatur, ägare, security och search_path står i huvudet, som är detsamma.
        self.assertEqual(ny.split("AS $function$", 1)[0], gammal.split("AS $function$", 1)[0])
        self.assertIn(" STABLE SECURITY DEFINER\n SET search_path TO 'public'\n", ny)
        self.assertIn("  v_repo := zeus_projekt_kallrepo(p_projekt);\n", ny)
        self.assertNotIn("from zeus_projekt_infra i where i.project_id = p_projekt", ny)
        self.assertIn("from zeus_projekt_infra i where i.project_id = p_projekt", gammal)
        # Underlag-raden för ett läsbart repo är ordagrant 230:s.
        underlag = ("      || case when v_repo is not null then\n"
                    "           E'\\n\\nUnderlag: läs projektets underlag i repot ' || v_repo || ' innan du föreslår delarna: '\n"
                    "           || 'docs/*/UNDERLAG.md (för Polymorphic docs/poly/UNDERLAG.md) om filen finns, och README.md. '\n"
                    "           || 'Planen ska bygga vidare på det som redan finns i repot.'\n")
        self.assertIn(underlag, ny)
        self.assertIn(underlag, gammal)
        # Allt efter repoblocket är oförändrat.
        self.assertEqual(ny.split("      || coalesce(E'\\n\\nKrav (senaste versionen)", 1)[1],
                         gammal.split("      || coalesce(E'\\n\\nKrav (senaste versionen)", 1)[1])
        utan = ny.split("         else  -- 327", 1)[1].split("         end\n", 1)[0]
        for text in ('Repot kan inte läsas i det här uppdraget', '"repo_last": false, "repo_orsak": "',
                     'Ge varje del som bygger på befintlig kod "kraver_kod": true', 'Gissa inga sökvägar'):
            self.assertIn(text, utan)
        self.assertNotIn("Underlag: läs", utan)

    def test_agarfragan_far_bara_tillaggen(self):
        """M1: ägarfrågan (zeus_byggplan_ur_uppdrag) är 230:s ordagrant utom raderna märkta 327; med läst repo är
        rubriken och förklaringen som förut (raden är null och coalesce ger tom text)."""
        ny, gammal = definition(MIG, "zeus_byggplan_ur_uppdrag"), definition(ATER, "zeus_byggplan_ur_uppdrag")
        self.assertEqual(ny.split("AS $function$", 1)[0], gammal.split("AS $function$", 1)[0])
        tillagg = [r.strip() for r in ny.splitlines() if r not in gammal.splitlines()]
        borta = [r.strip() for r in gammal.splitlines() if r not in ny.splitlines()]
        self.assertEqual(borta, [
            "left('Godkänn byggplanen för ' || v_namn || ' (version ' || (r ->> 'version') || ')', 200),",
            "left('Zeus föreslår ' || jsonb_array_length(v_json -> 'delar') || ' delar för totalt ' || (r ->> 'total_sek')",
            "values (new.id, 'byggplan_foreslagen', jsonb_build_object('plan_id', r ->> 'plan_id', 'fraga', v_fraga));"])
        self.assertEqual(len(tillagg), 9, tillagg)
        # Utan repo_orsak blir rubriken och förklaringen exakt som förut: case ger '' och coalesce(null, '') ger ''.
        self.assertIn("|| case when v_repo_orsak is not null then ' – repot lästes inte' else '' end, 200),  -- 327", tillagg)
        self.assertIn("select pl.repo_orsak into v_repo_orsak from zeus_byggplaner pl where pl.id = (r ->> 'plan_id')::uuid;", ny)
        self.assertIn("left(coalesce(zeus_byggplan_repo_obs(v_repo_orsak, v_json -> 'delar'), '')", ny)
        self.assertIn("'OBS: repot lästes inte (orsak: ' || p_orsak || ')", MIG)
        # Planens markering kommer ur databasen (händelsen, kallrepo, läsningen), aldrig ur modellens svar.
        f = MIG.split("create or replace function zeus_byggplan_plan_repo_orsak", 1)[1].split("end $$;", 1)[0]
        self.assertNotIn("result", f)
        self.assertIn("zeus_repo_lasningar", f)
        self.assertIn("create or replace trigger zeus_byggplaner_repo_orsak before insert on zeus_byggplaner", MIG)
        self.assertIn("alter table zeus_byggplaner add column if not exists repo_orsak text;", MIG)

    def test_bara_byggplan_och_varfor(self):
        """L3: bara BYGGPLAN markeras; varför OMPLANERA inte omfattas står i huvudet."""
        huvud = MIG.split("-- ================================================================ 1.", 1)[0]
        self.assertIn("Bara BYGGPLAN:", huvud)
        self.assertIn("OMPLANERA-uppdrag (250) skapas bara för ett projekt med kallrepo", huvud)
        self.assertNotIn("[TEXTLÄGE] [OMPLANERA", kod(MIG))

    def test_230_i_repot_ar_driftens(self):
        """Driftens definition (läst med SELECT) är 230:s funktion; 230-filen och återställningen har samma kropp."""
        kropp230 = M230.split("create or replace function zeus_byggplan_planeringsmal(p_projekt uuid)\n", 1)[1]
        kropp230 = kropp230.split(" as $$\n", 1)[1].split("end $$;", 1)[0]
        kropp = definition(ATER).split("AS $function$\n", 1)[1].rsplit("end $function$", 1)[0]
        self.assertEqual(kropp, kropp230)
        u230 = M230.split("create or replace function zeus_byggplan_ur_uppdrag()\n", 1)[1].split(" as $$\n", 1)[1].split("end $$;", 1)[0]
        u = definition(ATER, "zeus_byggplan_ur_uppdrag").split("AS $function$\n", 1)[1].rsplit("end $function$", 1)[0]
        self.assertEqual(u, u230)

    def test_kallkontroll_fore_andring(self):
        fore = MIG.split("-- ================================================================ 2.", 1)[0]
        self.assertIn("do $kalla327$", fore)
        self.assertIn("raise exception 'zeus_spärr: 327: %; planeringsmålet och ägarfrågan är orörda', v;", fore)
        self.assertNotRegex(kod(fore.split("create or replace function zeus_byggplan_kalla_327", 1)[1]),
                            r"(?i)\b(update|insert|delete|alter|drop)\b")
        # Ingen senare migration har en spärr som läser planeringsmålets definition. Undantag: 330 ersätter 327:s egen
        # källkontroll (zeus_byggplan_kalla_327) ordagrant utom raden för kallrepo (tests/test_migration_330.py), och 333
        # ersätter ägarfrågan och källkontrollen igen med en egen källkontroll först (tests/test_migration_333.py).
        # 338 ersätter 333:s självtest ordagrant utom fixturen i test 8. Dess test 6 läser zeus_byggplan_ur_uppdrag i
        # självtestet, inte i en spärr före ändring (tests/db/nattprov_338.sql). Undantaget gäller bara den funktionen:
        # resten av 338 prövas som alla andra filer.
        # 363 ersätter 327:s källkontroll och 327:s självtest (333:s version) ordagrant utom att de godtar 363:s
        # planeringsmål (tests/test_migration_363.py); läsningen står i källkontrollen och självtestet, inte i en spärr.
        sjalvtest_338 = re.compile(r"(?s)CREATE OR REPLACE FUNCTION public\.zeus_selftest_l_stadning_333\(\)\n.*?\nend \$function\$;\n")
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if int(f.name[:3]) > 230 and f != MIG_FIL and f.name not in ("330_kallrepo_import_las.sql", "333_l_stadning.sql", "363_kritisk_planering.sql"):
                t = f.read_text(encoding="utf-8")
                if f.name == "338_nattprov_fixturer.sql":
                    t, n = sjalvtest_338.subn("", t)
                    self.assertEqual(n, 1, "338 ska ersätta 333:s självtest exakt en gång")
                if f.name == "359_byggplan_jsonblock.sql":
                    # 359 versions the parser and prompt. The existing source fingerprints may change only
                    # in the source helper and the 327 compatibility selftest. The migration checks the
                    # installed definition via regprocedure before any replacements.
                    for funktion in ("zeus_byggplan_kalla_327", "zeus_selftest_byggplan_repo_327"):
                        block = rf"(?ms)^CREATE OR REPLACE FUNCTION public\.{funktion}\(.*?^end \$function\$;"
                        t, n = re.subn(block, "", t)
                        self.assertEqual(n, 1, funktion)
                    self.assertLess(t.index("do $kalla353$"), t.index("CREATE OR REPLACE FUNCTION"))
                self.assertNotRegex(t, r"(?i)(pg_get_functiondef|prosrc)[^;]{0,200}zeus_byggplan_(planeringsmal|ur_uppdrag)", f.name)

    def test_inget_utanfor_uppdraget(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertNotRegex(kod(MIG), r"(?i)\bexecute\s+(?!function\b)")
        self.assertNotRegex(MIG, r"(?im)^\s*grant\b")
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG), [
            "revoke all on function zeus_byggplan_kalla_327(jsonb) from public, anon, authenticated, service_role;",
            "revoke all on function zeus_byggplan_repo_orsak(uuid) from public, anon, authenticated, service_role;",
            "revoke all on function zeus_byggplan_utan_repo_327() from public, anon, authenticated, service_role;",
            "revoke all on function zeus_byggplan_plan_repo_orsak(uuid, uuid) from public, anon, authenticated, service_role;",
            "revoke all on function zeus_byggplan_repo_orsak_satt_327() from public, anon, authenticated, service_role;",
            "revoke all on function zeus_byggplan_repo_obs(text, jsonb) from public, anon, authenticated, service_role;",
            "revoke all on function zeus_selftest_byggplan_repo_327() from public, anon, authenticated, service_role;"])
        # Utanför självtestet (vars fixturer rullas tillbaka) skrivs bara händelser och, som i 230, ägarfrågans plan-id.
        topp = re.sub(r"(?s)create or replace function zeus_selftest_byggplan_repo_327\(\).*?end \$\$;", "", MIG)
        self.assertEqual(set(re.findall(r"(?i)\b(?:update|insert into|delete from)\s+(\w+)", kod(topp))), {"agent_events", "zeus_agarbeslut"})
        self.assertIn("create or replace trigger zeus_byggplan_utan_repo after insert on agent_tasks", MIG)
        self.assertIn("when (new.goal like '[TEXTLÄGE] [BYGGPLAN %')", MIG)

    def test_sjalvtestet(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_byggplan_repo_327"])
        s = MIG.split("create or replace function zeus_selftest_byggplan_repo_327()", 1)[1].split("end $$;", 1)[0]
        self.assertEqual(s.count("return next;"), 4)
        self.assertEqual(s.count("raise exception 'zeus_selftest_rollback';"), 2)
        self.assertIn("language plpgsql set search_path = public as $$", s)  # invoker, ingen API-roll
        for text in ("'zeus_egen_cell'", "byggplan_utan_repo", "zeus_byggplan_kalla_327('{\"md5\": \"00000000000000000000000000000000\"}')"):
            self.assertIn(text, s)

    def test_aterstallningen(self):
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)], [
            "drop trigger if exists zeus_byggplan_utan_repo on agent_tasks;",
            "drop trigger if exists zeus_byggplaner_repo_orsak on zeus_byggplaner;",
            "drop function if exists zeus_byggplan_utan_repo_327();",
            "drop function if exists zeus_byggplan_repo_orsak_satt_327();",
            "drop function if exists zeus_selftest_byggplan_repo_327();",
            "drop function if exists zeus_byggplan_plan_repo_orsak(uuid, uuid);",
            "drop function if exists zeus_byggplan_repo_obs(text, jsonb);",
            "drop function if exists zeus_byggplan_repo_orsak(uuid);",
            "drop function if exists zeus_byggplan_kalla_327(jsonb);"])
        self.assertNotRegex(ATER, r"(?i)drop column")  # kolumnen repo_orsak står kvar som historik
        self.assertLess(ATER.index("do $kalla327r$"), ATER.index("CREATE OR REPLACE FUNCTION"))

    def test_ordningen_och_listorna(self):
        """327 kräver bara 230 och 250 (i drift) och körs i nummerordning: ingen uppskjuten lista nämner den."""
        self.assertNotIn("327_byggplan_repovillkor.sql", ip.SELFTEST_UPPSKJUTNA)
        self.assertNotIn("327_byggplan_repovillkor.sql", KEDJA)
        self.assertIn('sh "$DIR/byggplan_repo_327.sh" "$DB"', KEDJA)
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            self.assertNotIn("327", (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("327" in status["ej_i_drift"], "327" in status["i_drift"])
        self.assertEqual(sorted(z.forutsattningar("327", MIG, status)), ["230", "250"])

    def test_drift_ja_ar_bundet_till_filen(self):
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["327"]
        self.assertEqual(ja["citat"], "det ingår i ditt mandat")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
