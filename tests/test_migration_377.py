"""377: projektledaren i skuggläge (BYGGPLAN C7, steg 1). Statiska prov av migrationen, återställningen, kedjan,
driftordningen, reservationen och åtgärdslistan mot facit (docs/zeus/skugglage/facit-elpriskollen.json); databasprovet
är tests/db/projektledare_377.sh (slutprov i tests/db/selftest.sh)."""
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
import reservationer as res  # noqa: E402

MIG_NAMN = "377_projektledare.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/projektledare_377.sh").read_text(encoding="utf-8")
DRIFTLIK = (ROOT / "tests/db/projektledare_377_driftlik.sql").read_text(encoding="utf-8")
FACIT = json.loads((ROOT / "docs/zeus/skugglage/facit-elpriskollen.json").read_text(encoding="utf-8"))

# md5 av pg_get_functiondef i en PG16-kedja (tests/db/selftest.sh). 377 ersätter ingen funktion.
NYA = {"zeus_projektledare_beslut_guard()": "ea96ff044438e592a9a079a4368108d1",
       "zeus_projektledare_kvar(uuid)": "167b9b1690b37572800e7489accb7e94",
       "zeus_projektledare_mal(uuid,text,jsonb)": "0b2b74cbfead97c58dff0faf6a18896f",
       "zeus_projektledare_vack(uuid,text,jsonb)": "8f0bc0b5a41bc9415b39889b1c76e01d",
       "zeus_projektledare_kontroll(uuid,jsonb,timestamptz)": "6f776002594708337ac52d7d7d1dcba8",
       "zeus_projektledare_ur_uppdrag()": "62ed8a55fa8e9a076ee0a3ea8244ad1c",
       "zeus_selftest_projektledare_377()": "05e877a8948968ca19de905b03898148",
       "zeus_rollmandat_guard()": "e3c4be85ca5a9103dba2094e02e844e6",
       "zeus_rollmandat_tillater(text,text)": "38fa66ba235d9b9d14e3ba26805a7825"}
HUVUD = "[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE "


def funktion(namn):
    i = MIG.index("create or replace function public." + namn + "(")
    return MIG[i:MIG.index("end $$;", i) + 7]


class Migration377(unittest.TestCase):
    def test_kontroll_fore_allt_och_efterat(self):
        forsta = MIG.index("do $kalla377$")
        self.assertLess(forsta, MIG.index("insert into zeus_installningar"))
        self.assertLess(forsta, MIG.index("create table"))
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla377$;")]
        for namn in NYA:
            self.assertIn("to_regprocedure('public.%s') is not null" % namn, kalla)
        self.assertIn("to_regclass('public.zeus_projekt_leveranskvitton') is null", kalla)  # 376 krävs
        efter = MIG[MIG.index("do $efter377$"):MIG.index("end $efter377$;")]
        for namn, md5 in NYA.items():
            self.assertIn("('public.%s', '%s'" % (namn, md5), efter)
        self.assertIn("st.alla <> 10 or st.gron <> 10", efter)
        self.assertNotRegex(MIG + ATER, r"EFTER_[A-Z]")

    def test_atgarderna_ar_facits(self):
        rader = re.findall(r"\('([a-z_]+)', '[^']+', '(bygga|publicera|ingen)', '([^']+)'\)", MIG)
        self.assertEqual([r[0] for r in rader], [a["id"] for a in FACIT["atgarder"]])
        self.assertEqual({r[0]: r[2] for r in rader}, {a["id"]: a["betyder"] for a in FACIT["atgarder"]})
        mandat = {r[0]: r[1] for r in rader}
        self.assertEqual({k for k, v in mandat.items() if v == "publicera"}, {"publicera", "aterstall"})
        self.assertEqual({k for k, v in mandat.items() if v == "ingen"}, {"kalla_in_specialist", "avvakta", "fraga_agaren"})
        self.assertEqual(FACIT["kostnadstak_sek_per_projekt_och_dygn"], 25)
        self.assertIn("('projektledare.kr_per_dygn', '25', '25', 'heltal', 0, 100, null, 'kr',", MIG)

    def test_rollmandatet(self):
        # En gemensam modell för rollerna (samordnaren 29/11); 378 lägger bara till QA:s rad.
        tabell = MIG[MIG.index("create table public.zeus_rollmandat ("):]
        tabell = tabell[:tabell.index(");") + 2]
        self.assertEqual(tabell, """create table public.zeus_rollmandat (
  roll text not null check (roll in ('projektledare', 'pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi')),
  handling text not null check (handling ~ '^[a-z][a-z_]{2,39}$'),
  primary key (roll, handling)
);""")
        guard = funktion("zeus_rollmandat_guard")
        for s in ("current_setting('zeus.rollmandat_fn', true)", "if new.roll = 'utvecklare' and new.handling = 'bedom_leverans' then",
                  "if new.roll <> 'projektledare' and not exists", "projektledaren behåller", "tg_op = 'TRUNCATE'"):
            self.assertIn(s, guard)
        self.assertIn("union all select 'projektledare', 'bedom_leverans';", MIG)
        self.assertNotIn("('qa',", MIG.split("create or replace function public.zeus_selftest_projektledare_377()")[0])
        kontroll = funktion("zeus_projektledare_kontroll")
        self.assertIn("zeus_rollmandat_tillater('projektledare', a.atgard)", kontroll)
        self.assertNotIn("bedom_leverans", MIG[MIG.index("insert into public.zeus_projektledare_atgarder"):
                                                MIG.index("-- ================================================================ 2b.")])

    def test_skugglage_inget_verkstalls(self):
        tabell = MIG[MIG.index("create table public.zeus_projektledare_beslut"):MIG.index("create index")]
        self.assertIn("lage text not null default 'skugga' check (lage = 'skugga')", tabell)
        self.assertIn("verkstalld boolean not null default false check (verkstalld = false)", tabell)
        self.assertIn("uppfoljning_at timestamptz", tabell)
        # Ingen funktion i 377 lägger en byggorder, skriver ett ärende, ändrar ett projekt eller ett mandat.
        fore_test = MIG.split("create or replace function public.zeus_selftest_projektledare_377()")[0]
        for s in ("insert into zeus_byggorder", "update zeus_byggorder", "insert into zeus_arende", "update zeus_arende",
                  "update board_projects", "zeus_projektmandat_tillagg_lagg", "zeus_byggorder_nasta", "update agent_tasks",
                  "drop ", "alter table zeus_", "decrypted_secrets"):
            self.assertNotIn(s, fore_test, s)
        self.assertNotRegex(fore_test, r"(?m)^\s*truncate ")
        # Ett enda insert i kön: väckningens.
        self.assertEqual(fore_test.count("insert into agent_tasks"), 1)
        self.assertIn("insert into agent_tasks", funktion("zeus_projektledare_vack"))

    def test_mandat_och_tak(self):
        kontroll = funktion("zeus_projektledare_kontroll")
        self.assertIn("zeus_projekt_mandat_tillater(p_project, 'publicera')", kontroll)
        self.assertIn("join zeus_projektmandat m on m.project_id = x.id", kontroll)
        self.assertIn("v_upp > p_nu + interval '7 days'", kontroll)
        self.assertIn("v_kost > v_tak", kontroll)
        vack = funktion("zeus_projektledare_vack")
        self.assertIn("if zeus_request_role() not in ('service_role', '') then", vack)
        self.assertIn("zeus_installning('nodstopp')", vack)
        self.assertIn("v_budget > (v_kvar ->> 'kvar')::numeric", vack)
        self.assertIn("pg_advisory_xact_lock(377, hashtext(p_project::text))", vack)
        self.assertIn("if v_nyckel not in ('id', 'tidpunkt', 'fraga', 'underlag') then", vack)
        kvar = funktion("zeus_projektledare_kvar")
        self.assertIn("date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm'", kvar)
        self.assertIn("l.status in ('reserverad', 'klar', 'fel', 'osaker')", kvar)
        mal = funktion("zeus_projektledare_mal")
        self.assertIn("'" + HUVUD + "' || p_project::text || '] [KRITISK] '", mal)
        self.assertIn("zeus_projekt_leveranskvitton", mal)
        self.assertNotIn("p_fall ->> 'id'", mal)
        self.assertNotIn("tidpunkt", mal)
        self.assertIn("new.goal like '" + HUVUD + "%'", MIG)

    def test_rattigheter_och_klass(self):
        for namn in NYA:
            sig = namn.replace(",", ", ")
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % sig, MIG)
        grants = re.findall(r"(?m)^grant .*$", MIG)
        self.assertEqual(sorted(grants), sorted([
            "grant select on public.zeus_projektledare_atgarder to authenticated;",
            "grant select on public.zeus_projektledare_beslut to authenticated;",
            "grant select on public.zeus_rollmandat to authenticated;",
            "grant execute on function public.zeus_projektledare_vack(uuid, text, jsonb) to service_role;"]))
        for t in ("zeus_projektledare_atgarder", "zeus_projektledare_beslut", "zeus_rollmandat"):
            self.assertIn("alter table public.%s enable row level security;" % t, MIG)
        self.assertEqual(MIG.count("for select to authenticated using (public.is_admin());"), 3)
        self.assertEqual(MIG.count("security definer set search_path = public, pg_temp as $$"), 8)
        self.assertEqual(klassa.klassa_text(MIG, MIG_NAMN).klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_projektledare_377"])

    def test_aterstallningen(self):
        for md5 in NYA.values():
            self.assertIn(md5, ATER)
        self.assertLess(ATER.index("do $kalla377r$"), ATER.index("drop "))
        for namn in NYA:
            self.assertIn("drop function if exists public.%s;" % namn.replace(",", ", "), ATER)
        for t in ("zeus_projektledare_beslut", "zeus_projektledare_atgarder", "zeus_rollmandat"):
            self.assertIn("drop table if exists public.%s;" % t, ATER)
        self.assertIn("drop trigger if exists zeus_projektledare_ur_uppdrag on public.agent_tasks;", ATER)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'projektledare.kr_per_dygn';", ATER)
        self.assertEqual(ATER.count("delete from"), 1)
        for s in ("update ", "insert into", "truncate", "create "):
            self.assertNotIn(s, ATER, s)

    def test_kedjan_och_provet(self):
        self.assertIn('if [ "$(basename "$f")" = "377_projektledare.sql" ]; then prov377_ater; fi', KEDJA)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]*\b377:1\b')
        self.assertIn('elif ! sh "$DIR/projektledare_377.sh" "$DB"; then echo "prov 377 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        self.assertIn('mutationsprov 377: $n/$v', PROV)
        self.assertEqual(len(re.findall(r"(?m)^mutera [a-z_]+ ", PROV)), 17)
        self.assertIn("facit-elpriskollen.json", PROV)
        self.assertIn("rollback;", DRIFTLIK.splitlines()[-1])

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift står 377 i ej_i_drift, efter drift i i_drift (kvittot flyttar raden).
        self.assertIn("377", status["ej_i_drift"] + status["i_drift"])
        text = status["driftordning"]["377"]
        for ord_ in ("Kräver 055, 073, 334 och 376", "tests/db/projektledare_377.sh",
                     "supabase/rollback/377_projektledare.sql", "zeus_selftest_projektledare_377 10/10", "zeus_rollmandat",
                     "Kontroll-SELECT före drift-ja", "Advisors väntas bli 26/0/163/1 från 26/0/163/1"):
            self.assertIn(ord_, text)
        for md5 in NYA.values():
            self.assertIn(md5, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertEqual(z.forutsattningar("377", MIG, status), ["055", "073", "334", "376"])
        self.assertEqual(z.forvantat_fore("377", status), (26, 0, 163, 1))
        self.assertEqual(z.forvantat_efter("377", (26, 0, 163, 1, 0), status), (26, 0, 163, 1, 0))
        rad = [r for r in res.ladda()["migrationer"] if r["nummer"] == 377]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/projektledare-377"))


if __name__ == "__main__":
    unittest.main()
