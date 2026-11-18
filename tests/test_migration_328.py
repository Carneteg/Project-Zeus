"""328: nästa omgång får alltid förra nekandet, också utan sparade avsnitt (Qodo M3 på #864). Två av 319:s funktioner
ersätts med samma signatur, ägare, ACL, security och search_path; återställningen ger driftens definitioner ordagrant."""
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

MIG_FIL = ROOT / "supabase/migrations/328_fortsattning_nekad.sql"
ATER_FIL = ROOT / "supabase/rollback/328_fortsattning_nekad.sql"
MIG = MIG_FIL.read_text(encoding="utf-8")
ATER = ATER_FIL.read_text(encoding="utf-8")
M319 = (ROOT / "supabase/migrations/319_rapport_uppfoljning.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/fortsattning_nekad_328.sh").read_text(encoding="utf-8")

# md5(pg_get_functiondef): driftens (lästa med select 2026-11-17) och 328:s (uppmätta på PG16).
F319, B319 = "b581038185f971e8f2b1cefd0ab2e9cd", "a27fc7c8f39554426497a26d16b40de8"
F328, B328, S328 = "5fccaf352d51fe2b5f1e362c65d161b8", "21ccfd5339357469f2c2943e44116151", "84f544d992aa650c8c3764b7e9337cfa"
FORTS = "create or replace function zeus_projektanalys_fortsattning_319("
BEGAR = "create or replace function zeus_projektanalys_begar("


def funktion(sql, start):
    i = sql.index(start)
    return sql[i:sql.index("end $$;", i) + len("end $$;")]


def kod(sql):
    """SQL utan kommentarsrader och stränginnehåll."""
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)^\s*--.*$", "", sql))


class Migration328(unittest.TestCase):
    def test_bara_tillaggen_skiljer_fran_319(self):
        f319, f328 = funktion(M319, FORTS), funktion(MIG, FORTS)
        b319, b328 = funktion(M319, BEGAR), funktion(MIG, BEGAR)
        # Varje rad som 328 lägger till är märkt; 319:s rader står kvar utom de två return null och villkoret för
        # manifestet.
        ny = [r for r in f328.splitlines() if r not in f319.splitlines()]
        self.assertTrue(all("328" in r or r.strip().startswith(("||", "--", "if cardinality", "end if")) for r in ny), ny)
        borta = [r for r in f319.splitlines() if r not in f328.splitlines()]
        self.assertEqual(borta, ["  select e.data ->> 'orsak' into v_nekad", "        return null;"])
        self.assertEqual(f328.count("return null;"), 1)   # bara p_budget <= 0
        self.assertIn("if coalesce(p_budget, 0) <= 0 then\n    return null;", f328)
        # Urvalet av nekandet är 319:s (bara med kod, efter senaste baslinjen), nu före frågan om sparade avsnitt.
        self.assertIn("where e.event_type = 'projektanalys_nekad' and e.data ? 'kod'", f328)
        self.assertLess(f328.index("from agent_events e join agent_tasks t"), f328.index("if cardinality(v_namn) = 0 then"))
        self.assertIn("substring(e.data ->> 'kod' from '^[0-9A-Z]{5}$')", f328)
        self.assertIn("left(v_nekad, 300)", f328)
        # Med sparade avsnitt: 319:s rad om nekandet, oförändrad.
        self.assertIn("|| coalesce(E'\\nFörra försöket nekades av databasen: ' || left(v_nekad, 300), '')", f328)
        self.assertEqual([r for r in b328.splitlines() if r not in b319.splitlines()],
                         ["  if jsonb_typeof(v_fort -> 'avsnitt') = 'array' then  -- 319; 328: bara med sparade avsnitt, inte med bara nekandet"])
        self.assertEqual([r for r in b319.splitlines() if r not in b328.splitlines()], ["  if v_fort is not null then  -- 319"])
        for f in (f328, b328):
            self.assertIn("security definer set search_path = public as $$", f.split("\n", 2)[1])
        self.assertIn("returns jsonb language plpgsql stable security definer", f328)
        self.assertIn("revoke all on function zeus_projektanalys_fortsattning_319(uuid, int, int) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_projektanalys_begar(uuid, text) from public, anon, authenticated, service_role;", MIG)

    def test_ingen_execute_och_inga_destruktiva_ord(self):
        self.assertIsNone(re.search(r"(?i)execute", MIG))
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertIsNone(re.search(r"(?i)drop|delete|truncate|\bgrant\b", MIG))

    def test_kallkontroll_fore_allt(self):
        fore = MIG.split("do $kalla328$", 1)[0]
        self.assertTrue(all(r.startswith("--") or not r.strip() for r in fore.splitlines()))
        kalla = MIG.split("do $kalla328$", 1)[1].split("end $kalla328$;", 1)[0]
        self.assertIsNone(re.search(r"\b(update|insert|create|alter)\b", kod(kalla), re.I))
        self.assertLess(MIG.index("end $kalla328$;"), MIG.index(FORTS))
        for text in ("'%s', '%s', 's'" % (F319, F328), "'%s', '%s', 'v'" % (B319, B328), "if d is distinct from '%s' then" % S328,
                     "p.proacl::text = '{postgres=X/postgres}'", "p.prosecdef and p.provolatile = f.vol",
                     "p.proconfig = array['search_path=public']", "328 kräver 318 och 319; ingenting ändrat"):
            self.assertIn(text, kalla)
        efter = MIG.split("do $efter328$", 1)[1]
        for md5 in (F328, B328, S328):
            self.assertIn("is distinct from '%s'" % md5, efter)

    def test_sjalvtestet(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_fortsattning_nekad_328"])
        s = funktion(MIG, "create or replace function zeus_selftest_fortsattning_nekad_328()")
        self.assertEqual(s.count("return next;"), 1)
        self.assertIn("array_fill(null::text, array[3])", s)
        self.assertEqual(s.count("raise exception 'zeus_selftest_rollback';"), 1)
        self.assertIn("revoke all on function zeus_selftest_fortsattning_nekad_328() from public, anon, authenticated, service_role;", MIG)
        for text in ('{"rapport": inte json}', "```json\\n{}\\n```", "'22P02'", "sparade_avsnitt", "zeus_projektanalys_fortsattning where task_id",
                     "E'\\nFörra försöket nekades av databasen: ' || left(e.data ->> 'orsak', 300)"):
            self.assertIn(text, s)
        rull = s.split("  begin\n", 1)[1].split("raise exception 'zeus_selftest_rollback';", 1)[0]
        self.assertIsNone(re.search(r"\b(update|insert)\b", kod(s.replace(rull, "")), re.I))

    def test_aterstallningen(self):
        self.assertEqual(funktion(ATER, FORTS), funktion(M319, FORTS))
        self.assertEqual(funktion(ATER, BEGAR), funktion(M319, BEGAR))
        fore = ATER.split("do $ater328$", 1)[1].split("end $ater328$;", 1)[0]
        self.assertIsNone(re.search(r"\b(update|insert|create|alter|drop)\b", kod(fore), re.I))
        self.assertLess(ATER.index("end $ater328$;"), ATER.index(FORTS))
        for text in ("'%s', '%s', 's'" % (F319, F328), "'%s', '%s', 'v'" % (B319, B328), "if d is distinct from '%s' then" % S328):
            self.assertIn(text, fore)
        self.assertEqual([r.strip() for _, r in z.destruktiva_rader(ATER)],
                         ["drop function if exists public.zeus_selftest_fortsattning_nekad_328();"])
        efter = ATER.split("do $efterater328$", 1)[1]
        self.assertIn("is distinct from '%s'" % F319, efter)
        self.assertIn("is distinct from '%s'" % B319, efter)

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "328_fortsattning_nekad.sql" ]; then m328="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/fortsattning_nekad_328.sh" "$DB" "$m319"; then', KEDJA)
        # 328 kräver 319; 325 och 326 behåller sin inbördes ordning före senare kontrakt.
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertLess(u.index("319_rapport_uppfoljning.sql"), u.index("328_fortsattning_nekad.sql"))
        start = u.index("325_robusta_sjalvtester.sql")
        self.assertEqual(u[start:start + 2], ("325_robusta_sjalvtester.sql", "326_fable_bort_koda_stor.sql"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 328, "328_fortsattning_nekad.sql") if f]
        self.assertIn("supabase/migrations/319_rapport_uppfoljning.sql", bas)
        self.assertNotIn("supabase/migrations/328_fortsattning_nekad.sql", bas)
        senare = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertLess(senare.index("supabase/migrations/319_rapport_uppfoljning.sql"), senare.index("supabase/migrations/328_fortsattning_nekad.sql"))
        # Nattprobarna lägger 319 i nummerordning (inte uppskjuten); 328 behöver då ingen plats i deras listor.
        for p in ("docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py",
                  "docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py"):
            text = (ROOT / p).read_text(encoding="utf-8")
            self.assertNotRegex(text, r"\b319\b", p)
            self.assertNotRegex(text, r"\b328\b", p)
        for text in (F319, B319, F328, B328, S328, "stopp \"${DB}_x\" \"$A328\"", "test \"$(st \"$DB\")\" = ttt", "test \"$m\" = ftt",
                     "echo 'antal 7'"):
            self.assertIn(text, PROV)
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 4)

    def test_status_och_drift_ja(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("328" in status["ej_i_drift"], "328" in status["i_drift"])
        ordning = status["driftordning"]["328"]
        self.assertTrue(ordning.startswith("Kräver 318 och 319, som är i drift."))
        self.assertIn("Återställning: supabase/rollback/328_fortsattning_nekad.sql", ordning)
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]["328"]
        self.assertEqual(ja["citat"], "det ingår i ditt mandat")
        self.assertIn('"bra, fortsätt"', ja["kalla"])
        self.assertEqual(ja["sql_sha256"], hashlib.sha256(MIG_FIL.read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main()
