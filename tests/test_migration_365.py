"""365: rökprovets inlämning binder PR och SHA, och ett tekniskt granskningshinder stoppar ordern med ett ärende.
Statiska prov av migrationen, återställningen, listorna, reservationen och molnets anrop; databasprovet är
tests/db/rokprov_inlamning_365.sh.

Rotorsaken (Codex, ärende #1096 och PR #1104): 273:s kandidatgrind för granskning kräver orderns head_sha, men 249:s
zeus_byggorder_inlamnad(uuid, numeric) sparar bara status och kostnad; head_sha sätts först när försöket loggas, efter
granskningen. Rökprovet stannade därför i granskas utan granskare och slutade på sluttid 23-26/11."""
import hashlib
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402

NR = "365"
MIG_NAMN = "365_rokprov_inlamning_sha.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rokprov_inlamning_365.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning).
KALLOR = {"zeus_byggorder_inlamnad(uuid,numeric)": "c50088dfa5c6fd089043f77869633fc0",
          "zeus_arende_oppna(jsonb)": "edc154d151da430068e777f26ea865f9",
          "zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)": "7709f06b2742c69a8803afca9792adbc",
          "zeus_byggorder_forsok_kostnad(uuid)": "3f085f4869eb7225e8013a135dd036b1",
          "zeus_request_role()": "4d2dcb5228d8caa4dfe88777e03a882f"}
NYA = {"zeus_byggorder_inlamnad(uuid,numeric,integer,text)": "f37084478774a6481c58af242cbe2476",
       "zeus_byggorder_granskningshinder(uuid,text,text)": "2561f3286244aff7bc1347442402f745",
       "zeus_selftest_rokprov_inlamning_365()": "3aefc038355724a2e0ea471130e1b4f1"}


def kropp(sql, namn):
    start = sql.index("create or replace function public.%s(" % namn)
    return sql[start:sql.index("\nend $$;\n", start) + 9]


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % namn, p.read_text(encoding="utf-8"))]


def molnet():
    """cloud/projektpr.py på main, eller Codex gren codex/1096-rokprov när den finns lokalt (PR #1104)."""
    for ref in ("origin/codex/1096-rokprov", "origin/codex-1096"):
        r = subprocess.run(["git", "show", ref + ":cloud/projektpr.py"], cwd=ROOT, capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout
    return (ROOT / "cloud/projektpr.py").read_text(encoding="utf-8")


class Migration365(unittest.TestCase):
    def test_den_gamla_inlamningen_ar_orord(self):
        # 249 är senaste källan för två-parameterversionen; 365 skapar bara överlagringen.
        defs = [p for p in senaste("zeus_byggorder_inlamnad")]
        self.assertEqual(defs[-1], MIG_NAMN)
        self.assertNotRegex(MIG, r"(?i)create\s+or\s+replace\s+function\s+(public\.)?zeus_byggorder_inlamnad\s*\(\s*p_order\s+uuid\s*,\s*p_kostnad_sek\s+numeric\s*\)")
        self.assertIn("create or replace function public.zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)", MIG)
        for p in defs[:-1]:
            self.assertLessEqual(p, "249_kostnad_och_miljofel.sql")
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), ["zeus_byggorder_granskningshinder", "zeus_byggorder_inlamnad",
                                           "zeus_selftest_rokprov_inlamning_365"])
        self.assertNotRegex(kod(MIG).lower(), r"\b(create table|alter table|create index|create trigger|cron\.schedule|drop )")
        self.assertNotIn("insert into zeus_installningar", kod(MIG[:MIG.index("create or replace function public.zeus_selftest_rokprov_inlamning_365()")]).lower())

    def test_kallkontroll_fore_och_efter(self):
        forsta = MIG.index("create or replace function")
        self.assertLess(MIG.index("do $kalla365$"), forsta)
        kalla = MIG[MIG.index("do $kalla365$"):MIG.index("end $kalla365$;")]
        efter = MIG[MIG.index("do $efter365$"):]
        for fn, d in KALLOR.items():
            self.assertIn("('public.%s', '%s'" % (fn, d), kalla, fn)
        for fn, d in NYA.items():
            self.assertIn("('public.%s', '%s')" % (fn, d), kalla, fn)
            self.assertIn("('public.%s', '%s'" % (fn, d), efter, fn)
            self.assertIn("('public.%s', '%s')" % (fn, d), ATER, fn)
        self.assertIn("('public.zeus_byggorder_inlamnad(uuid,numeric)', 'c50088dfa5c6fd089043f77869633fc0', '{postgres=X/postgres,service_role=X/postgres}')", efter)
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", efter)
        self.assertIn("'365 kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343. Ingenting ändrat.'", kalla)

    def test_rattigheterna(self):
        for sig in ("uuid, numeric, integer, text", "uuid, text, text"):
            fn = "zeus_byggorder_inlamnad" if "numeric" in sig else "zeus_byggorder_granskningshinder"
            self.assertIn("revoke all on function public.%s(%s) from public, anon, authenticated;" % (fn, sig), MIG)
            self.assertIn("grant execute on function public.%s(%s) to service_role;" % (fn, sig), MIG)
        self.assertIn("revoke all on function public.zeus_selftest_rokprov_inlamning_365() from public, anon, authenticated, service_role;", MIG)
        self.assertEqual(re.findall(r"(?im)^grant .*$", MIG),
                         ["grant execute on function public.zeus_byggorder_inlamnad(uuid, numeric, integer, text) to service_role;",
                          "grant execute on function public.zeus_byggorder_granskningshinder(uuid, text, text) to service_role;"])
        for namn in ("zeus_byggorder_inlamnad", "zeus_byggorder_granskningshinder"):
            k = kropp(MIG[MIG.index("-- ================================================================ 1."):], namn)
            self.assertIn("security definer set search_path = public", k)
            self.assertIn("if zeus_request_role() not in ('service_role', '') then", k)

    def test_inlamningen(self):
        k = kropp(MIG, "zeus_byggorder_inlamnad")
        # 249:s krav och kostnadsregel ordagrant.
        for rad in ("    raise exception 'zeus_spärr: bara Zeus lämnar in en byggorder';",
                    "  if p_kostnad_sek is null or p_kostnad_sek < 0 then",
                    "    raise exception 'zeus_spärr: kostnaden ska anges';",
                    "         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),",
                    "    raise exception 'zeus_spärr: ordern byggs inte';"):
            self.assertIn(rad, k)
        self.assertIn(rad, (ROOT / "supabase/migrations/249_kostnad_och_miljofel.sql").read_text(encoding="utf-8"))
        self.assertIn("  if p_pr is null or p_pr <= 0 then", k)
        self.assertIn("  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then", k)
        self.assertIn("  select * into o from zeus_byggorder where id = p_order for update;", k)
        # PR och SHA i samma sats som övergången.
        self.assertIn("  update zeus_byggorder set status = 'granskas',\n"
                      "         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),\n"
                      "         pr_nummer = p_pr, head_sha = p_head,\n"
                      "         uppdaterad_at = now()\n"
                      "   where id = o.id and status = 'byggs';", k)
        self.assertIn("    if o.pr_nummer is not distinct from p_pr and o.head_sha is not distinct from p_head then\n"
                      "      return;  -- samma inlämning igen: ingenting ändras", k)
        self.assertIn("returns void language plpgsql", k)

    def test_hindret(self):
        k = kropp(MIG, "zeus_byggorder_granskningshinder")
        for rad in ("returns jsonb language plpgsql", "  if length(v_motiv) not between 10 and 2000 then",
                    "  if o.status <> 'granskas' then", "  if o.head_sha <> p_head then",
                    "v_sig := 'granskningshinder365:' || o.id::text || ':' || p_head;",
                    "'klass', 'arbete', 'kalla', 'granskningshinder', 'signatur', v_sig, 'ansvarig', 'codex',",
                    "update zeus_byggorder set status = 'stoppad', utfall = left('Granskningshinder (365): ' || v_motiv, 2000),",
                    "     set avslut = 'hinder', avslutad_at = now(),",
                    "   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;",
                    "zeus_arende_oppna(jsonb_build_object("):
            self.assertIn(rad, k)
        # Inget underkänt bygge, ingen rättning, ingen ägarfråga.
        for ord_ in ("underkand", "zeus_byggorder_granskad", "insert into zeus_byggorder", "zeus_agarbeslut",
                     "zeus_forsok", "zeus_nasta_atgard", "godkand"):
            self.assertNotIn(ord_, kod(k), ord_)

    def test_molnets_anrop_stammer(self):
        """Parameternamnen är exakt de som molnet skickar i PR #1104, och molnet läser inget svar."""
        py = molnet()
        if "zeus_byggorder_granskningshinder" not in py:
            self.skipTest("molnet på main anropar ännu inte 365 (PR #1104 är inte mergad och grenen finns inte lokalt)")
        self.assertIn("inlamning = {'p_order': order['order_id'], 'p_kostnad_sek': kostnad}", py)
        self.assertIn("inlamning.update({'p_pr': pr, 'p_head': head})", py)
        self.assertIn("db.rpc('zeus_byggorder_inlamnad', inlamning)\n", py)
        self.assertIn("db.rpc('zeus_byggorder_granskningshinder', {\n"
                      "                    'p_order': order['order_id'], 'p_head': head, 'p_motivering': mot})\n", py)
        self.assertIn("(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)", MIG)
        self.assertIn("(p_order uuid, p_head text, p_motivering text)", MIG)

    def test_aterstallningen(self):
        self.assertEqual(re.findall(r"(?m)^drop .*$", ATER),
                         ["drop function if exists public.zeus_selftest_rokprov_inlamning_365();",
                          "drop function if exists public.zeus_byggorder_granskningshinder(uuid, text, text);",
                          "drop function if exists public.zeus_byggorder_inlamnad(uuid, numeric, integer, text);"])
        self.assertLess(ATER.index("do $kalla365r$"), ATER.index("drop function"))
        self.assertIn("do $efter365r$", ATER)
        k = kod(ATER).lower()
        for ord_ in ("delete from", "truncate", "insert into", "update ", "drop table", "create or replace"):
            self.assertNotIn(ord_, k, ord_)
        self.assertNotRegex(ATER, r"drop function if exists public\.zeus_byggorder_inlamnad\(uuid, numeric\);")
        for fn, d in NYA.items():
            self.assertRegex(ATER, r"(?m)^--   %s\s+%s -> finns inte$" % (re.escape(fn), d))

    def test_sjalvtestet(self):
        st = kropp(MIG, "zeus_selftest_rokprov_inlamning_365")
        self.assertEqual(len(re.findall(r"^    '[0-9]\. ", st, re.M)), 7)
        self.assertIn("raise exception 'zeus_selftest_365';", st)
        for t in ("zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk)", "perform zeus_byggorder_inlamnad(o1, 1.5);",
                  "perform zeus_stopp_svep_339();", "r := zeus_rokprov_svep(t_in);", "zeus_rokprov_starta(t_in)",
                  "perform set_config('zeus.rokprov_prov_projekt', pid::text, true);",
                  "e.event_type = 'byggorder_aterkoppling'", "x.foregaende = o1",
                  "zeus_byggorder_granskad(o1, true,", "'mergad', 'klar'"):
            self.assertIn(t, st)
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)
        self.assertNotIn("c0a80343-7f3b-4d2e-9b1a-343000000001", st)  # aldrig den riktiga sandlådan

    def test_huvudet_kraver_bara_det_som_ar_i_drift(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        for text in (MIG, ATER, status["driftordning"][NR]):
            krav = z.forutsattningar(NR, text, status)
            for nr in krav:
                self.assertIn(nr, status["i_drift"], nr)
        self.assertEqual(z.forutsattningar(NR, MIG, status),
                         ["185", "188", "209", "249", "253", "261", "273", "276", "339", "343"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rokprov_inlamning_365"])
        self.assertFalse(MIG.startswith("-- körs efter:"))

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < NR for x in u[:i]), u)
        self.assertTrue(all(x[:3] > NR for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "365_rokprov_inlamning_sha.sql" ]; then m365="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/rokprov_inlamning_365.sh" "$DB"; then echo "prov 365 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= NR][-1], NR, (f, lista))
        self.assertIn("if number == 365:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 366) if f]
        self.assertLess(bas.index("supabase/migrations/343_rokprov_natt.sql"), bas.index("supabase/migrations/" + MIG_NAMN))
        bas365 = [f for f in ip.bas_ordning(str(ROOT), 365) if f]
        for f in ("343_rokprov_natt.sql", "339_stopp_aldrig_tyst.sql", "273_modellanslutning_aterprov.sql"):
            self.assertIn("supabase/migrations/" + f, bas365)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas365)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Numret står i exakt en av listorna (tål att det senare flyttas till i_drift).
        self.assertEqual([NR in status["ej_i_drift"], NR in status["i_drift"]].count(True), 1)
        text = status["driftordning"][NR]
        sql_sha = hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest()
        ater_sha = hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest()
        for ord_ in ("Kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343", "tests/db/rokprov_inlamning_365.sh",
                     "supabase/rollback/365_rokprov_inlamning_sha.sql", "zeus_selftest_rokprov_inlamning_365 7/7",
                     "Kontroll före drift-ja", "Väntat efter drift", "#1104", sql_sha, ater_sha):
            self.assertIn(ord_, text)
        for d in list(KALLOR.values()) + list(NYA.values()):
            self.assertIn(d, text)
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if NR in ja:
            self.assertEqual(ja[NR]["sql_sha256"], sql_sha)
            self.assertEqual(ja[NR]["rollback_sha256"], ater_sha)
        else:
            self.assertNotIn(NR, status["i_drift"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == int(NR)]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/rokprov-inlamning-sha"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 10)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 22)
        self.assertGreaterEqual(len(re.findall(r"^mutera .* (repro|hinder) '", PROV, re.M)), 4)
        for t in ("KALLOR_K='%s'" % " ".join(KALLOR.values()), "NYA_K='%s'" % " ".join(NYA.values()),
                  "echo 'prov 365: ok'", '$Q -1 -d "$DB" -f "$A365"', 'test "$t" = " 7/7 7/7"', "REPRO=6", "HINDER=8",
                  "ip.bas_ordning('.', 365)", 'r=$(monster "$DB"); test "$r" = 1111111',
                  "zeus_selftest_rokprov_inlamning_365' and r.status = 'passed' and r.ok = 7 and r.totalt = 7",
                  "'pr:sluttid'", "'mergad:klar'", "felko_avfarda"):
            self.assertIn(t, PROV)


if __name__ == "__main__":
    unittest.main()
