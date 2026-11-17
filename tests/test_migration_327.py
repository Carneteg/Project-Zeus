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


def definition(sql):
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.zeus_byggplan_planeringsmal\(.*?^end \$function\$\n(?=;\n)", sql, re.S | re.M)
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

    def test_230_i_repot_ar_driftens(self):
        """Driftens definition (läst med SELECT) är 230:s funktion; 230-filen och återställningen har samma kropp."""
        kropp230 = M230.split("create or replace function zeus_byggplan_planeringsmal(p_projekt uuid)\n", 1)[1]
        kropp230 = kropp230.split(" as $$\n", 1)[1].split("end $$;", 1)[0]
        kropp = definition(ATER).split("AS $function$\n", 1)[1].rsplit("end $function$", 1)[0]
        self.assertEqual(kropp, kropp230)

    def test_kallkontroll_fore_andring(self):
        fore = MIG.split("-- ================================================================ 2.", 1)[0]
        self.assertIn("do $kalla327$", fore)
        self.assertIn("raise exception 'zeus_spärr: 327: %; planeringsmålet är orört', v;", fore)
        self.assertNotRegex(kod(fore.split("create or replace function zeus_byggplan_kalla_327", 1)[1]),
                            r"(?i)\b(update|insert|delete|alter|drop)\b")
        # Ingen senare migration har en spärr som läser planeringsmålets definition.
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if int(f.name[:3]) > 230 and f != MIG_FIL:
                t = f.read_text(encoding="utf-8")
                self.assertNotRegex(t, r"(?i)(pg_get_functiondef|prosrc)[^;]{0,200}zeus_byggplan_planeringsmal", f.name)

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
            "revoke all on function zeus_selftest_byggplan_repo_327() from public, anon, authenticated, service_role;"])
        # Utanför självtestet (vars fixturer rullas tillbaka) skrivs bara händelsen i triggern.
        topp = re.sub(r"(?s)create or replace function zeus_selftest_byggplan_repo_327\(\).*?end \$\$;", "", MIG)
        self.assertEqual(set(re.findall(r"(?i)\b(?:update|insert into|delete from)\s+(\w+)", kod(topp))), {"agent_events"})
        self.assertIn("create or replace trigger zeus_byggplan_utan_repo after insert on agent_tasks", MIG)
        self.assertIn("when (new.goal like '[TEXTLÄGE] [BYGGPLAN %')", MIG)

    def test_sjalvtestet(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_byggplan_repo_327"])
        s = MIG.split("create or replace function zeus_selftest_byggplan_repo_327()", 1)[1].split("end $$;", 1)[0]
        self.assertEqual(s.count("return next;"), 3)
        self.assertEqual(s.count("raise exception 'zeus_selftest_rollback';"), 2)
        self.assertIn("language plpgsql set search_path = public as $$", s)  # invoker, ingen API-roll
        for text in ("'zeus_egen_cell'", "byggplan_utan_repo", "zeus_byggplan_kalla_327('{\"md5\": \"00000000000000000000000000000000\"}')"):
            self.assertIn(text, s)

    def test_aterstallningen(self):
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)], [
            "drop trigger if exists zeus_byggplan_utan_repo on agent_tasks;",
            "drop function if exists zeus_byggplan_utan_repo_327();",
            "drop function if exists zeus_selftest_byggplan_repo_327();",
            "drop function if exists zeus_byggplan_repo_orsak(uuid);",
            "drop function if exists zeus_byggplan_kalla_327(jsonb);"])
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
        self.assertIn("327", status["ej_i_drift"])
        self.assertEqual(sorted(z.forutsattningar("327", MIG, status)), ["230", "250"])

    def test_drift_ja_ar_bundet_till_filen(self):
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["327"]
        self.assertEqual(ja["citat"], "det ingår i ditt mandat")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
