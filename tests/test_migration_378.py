"""378: QA-rollen (BYGGPLAN C13). Statiska prov av migrationen, återställningen, kedjan, driftordningen och
reservationen; databasprovet är tests/db/qa_roll_378.sh (slutprov i tests/db/selftest.sh, del 2).

QA mäter inte om det som leveranskvittot (376) mäter: den läser kvittot och skriver godkänt eller ett fel som går att
återskapa i roll-loggen (375). Uppdraget ligger i den befintliga kön (agent_tasks, projekt_typ qa) och föds klart."""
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
import drift_klassa as klassa  # noqa: E402
import isolerat_prov as ip  # noqa: E402
import reservationer as res  # noqa: E402

MIG_NAMN = "378_qa_roll.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/qa_roll_378.sh").read_text(encoding="utf-8")
DRIFTLIK = (ROOT / "tests/db/qa_roll_378_driftlik.sql").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i PG16. 378 ersätter ingen funktion. 377:s rollmandat, som 378 förutsätter:
ROLLMANDAT_377 = {"zeus_rollmandat_tillater(text,text)": "38fa66ba235d9b9d14e3ba26805a7825",
                  "zeus_rollmandat_guard()": "e3c4be85ca5a9103dba2094e02e844e6"}
NYA = {"zeus_uppdrag_qa_guard()": "a9bb165d1293219691eb2102690e5625",
       "zeus_qa_bedom(uuid)": "609f3f12f97b8683573ad1e298af9eae",
       "zeus_qa_efter_kvitto()": "031f647693ed354f0aafe516ab14ce98",
       "zeus_qa_prova(uuid)": "318bc6ed0232200360493679d2acee68",
       "zeus_selftest_qa_378()": "56136ed36a672f2890a9e7abc849dfb9"}


def funktion(namn):
    i = MIG.index("create or replace function public." + namn + "(")
    return MIG[i:MIG.index("end $$;", i) + 7]


class Migration378(unittest.TestCase):
    def test_kontroll_fore_allt_och_efterat(self):
        forsta = MIG.index("do $kalla378$")
        self.assertLess(forsta, MIG.index("alter table"))
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla378$;")]
        efter = MIG[MIG.index("do $efter378$"):MIG.index("end $efter378$;")]
        for namn, md5 in NYA.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), kalla)
            self.assertIn("('public.%s', '%s'," % (namn, md5), efter)
        for krav in ("zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)", "zeus_projekt_leveranskvitto_bedom(uuid)"):
            self.assertIn("to_regprocedure('public.%s') is null" % krav, kalla)
        self.assertIn("agent_tasks_projekt_typ_check har en okänd form", kalla)
        for namn, md5 in ROLLMANDAT_377.items():
            self.assertIn("md5(pg_get_functiondef('public.%s'::regprocedure)) <> '%s'" % (namn, md5), kalla)
        self.assertIn("to_regclass('public.zeus_rollmandat') is null", kalla)
        self.assertIn("projektledaren saknar bedom_leverans", kalla)
        self.assertIn("st.alla <> 8 or st.gron <> 8", efter)

    def test_uppdragstypen_i_kon(self):
        self.assertIn("check (projekt_typ is null or projekt_typ in ('bygg', 'marknad', 'komponent', 'qa'));", MIG)
        vakt = funktion("zeus_uppdrag_qa_guard")
        self.assertIn("current_setting('zeus.qa_fn', true), '') <> '1'", vakt)
        self.assertIn("if new.status <> 'completed' or new.claimed_by is not null", vakt)
        self.assertIn("ett QA-uppdrag och dess utfall ändras aldrig", vakt)
        self.assertIn("for each row when (new.projekt_typ = 'qa')", MIG)
        self.assertIn("for each row when (old.projekt_typ = 'qa')", MIG)
        bedom = funktion("zeus_qa_bedom")
        # Föds klart, utan budget och utan modellanrop; aldrig pending.
        self.assertIn("v_ws, 'projekt', 0, k.project_id, 'qa', 'completed', now(), now(), v_result::text)", bedom)
        self.assertNotIn("'pending'", bedom)
        self.assertNotRegex(MIG, r"zeus_vaxel|net\.http|http_post")

    def test_mandat(self):
        # 377 äger tabellen, mandatprovet och spärren; 378 lägger bara till QA:s rad.
        self.assertNotIn("create table", MIG)
        self.assertNotIn("create or replace function public.zeus_rollmandat", MIG)
        self.assertNotIn("create policy", MIG)
        self.assertEqual(re.findall(r"insert into public\.zeus_rollmandat[^;]*;", MIG),
                         ["insert into public.zeus_rollmandat (roll, handling) values ('qa', 'bedom_leverans') on conflict do nothing;"])
        for gammalt in ("bestall_bygge'", "planera_om", "bestall_specialist"):
            self.assertNotIn(gammalt, MIG + ATER)
        bedom = funktion("zeus_qa_bedom")
        self.assertIn("if not zeus_rollmandat_tillater('qa', 'bedom_leverans') then", bedom)
        self.assertIn("if v_task is null or v_task = o.task_id then", bedom)

    def test_bygger_pa_kvittot(self):
        bedom = funktion("zeus_qa_bedom")
        self.assertIn("from zeus_projekt_leveranskvitton where order_id = p_order", bedom)
        self.assertIn("if k.status = 'klar' then", bedom)
        self.assertIn("now() > k.webblasarprov_at + interval '2 minutes' then k.saknas", bedom)
        self.assertIn("v_rad := zeus_rollhandelse_skriv(k.project_id, 'qa',", bedom)
        self.assertIn("'/?utm_source=zeus-leveranskvitto&utm_content=' || k.nyckel", bedom)
        # QA skriver aldrig i kvittot.
        self.assertNotRegex(bedom, r"(update|insert into) zeus_projekt_leveranskvitton")
        self.assertIn("after update of status, korning, saknas on public.zeus_projekt_leveranskvitton", MIG)
        trig = funktion("zeus_qa_efter_kvitto")
        self.assertIn("exception when others then", trig)

    def test_rattigheter_och_klass(self):
        for namn in NYA:
            sig = namn.replace(",", ", ")
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % sig, MIG)
        grants = re.findall(r"(?m)^grant .*$", MIG)
        self.assertEqual(grants, ["grant execute on function public.zeus_qa_prova(uuid) to service_role;"])
        self.assertEqual(MIG.count("security definer set search_path = public, pg_temp as $$"), 5)
        self.assertEqual(klassa.klassa_text(MIG, MIG_NAMN).klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_qa_378"])
        self.assertNotIn("decrypted_secrets", MIG)

    def test_aterstallningen(self):
        for md5 in NYA.values():
            self.assertIn(md5, ATER)
        self.assertLess(ATER.index("do $kalla378r$"), ATER.index("drop "))
        for namn in NYA:
            self.assertIn("drop function if exists public.%s;" % namn.replace(",", ", "), ATER)
        self.assertNotIn("drop table", ATER)
        self.assertIn("delete from public.zeus_rollmandat where roll = 'qa' and handling = 'bedom_leverans';", ATER)
        self.assertEqual(ATER.count("delete from public.zeus_rollmandat"), 1)
        self.assertIn("delete from public.agent_tasks where projekt_typ = 'qa';", ATER)
        self.assertIn("check (projekt_typ is null or projekt_typ in ('bygg', 'marknad', 'komponent'));", ATER)
        self.assertNotIn("zeus_rollhandelse", ATER.split("-- ================================================================ bort")[1])

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "378_qa_roll.sql" ]; then m378="$f"; continue; fi', KEDJA)
        self.assertIn("378_qa_roll.sql", ip.SELFTEST_UPPSKJUTNA)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]*\b378:2\b')
        self.assertIn('elif ! sh "$DIR/qa_roll_378.sh" "$DB"; then echo "prov 378 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 378) if f]
        for n in ("375_rollhandelse.sql", "376_leveranskvitto.sql", "377_projektledare.sql"):
            self.assertIn("supabase/migrations/" + n, bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        self.assertIn("ip.bas_ordning('.', 378)", PROV)
        self.assertIn("mutationsprov 378: $n/$v", PROV)
        self.assertEqual(len(re.findall(r"(?m)^mutera [a-z_]+ ", PROV)), 10)
        self.assertIn("rollback;", DRIFTLIK.splitlines()[-1])
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            text = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            self.assertRegex(text, r"375, ?378[)}]")

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("378", status["ej_i_drift"])
        self.assertNotIn("378", status["i_drift"])
        text = status["driftordning"]["378"]
        for ord_ in ("Kräver 375, 376 och 377", "tests/db/qa_roll_378.sh", "supabase/rollback/378_qa_roll.sql",
                     "zeus_selftest_qa_378 8/8", "Kontroll-SELECT före drift-ja",
                     "Advisors väntas bli 26/0/163/1 från 26/0/163/1."):
            self.assertIn(ord_, text)
        for md5 in NYA.values():
            self.assertIn(md5, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertEqual(sorted(z.forutsattningar("378", MIG, status)), ["375", "376", "377"])
        self.assertEqual(z.forvantat_fore("378", status), (26, 0, 163, 1))
        rad = [r for r in res.ladda()["migrationer"] if r["nummer"] == 378]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/qa-roll-378"))


if __name__ == "__main__":
    unittest.main()
