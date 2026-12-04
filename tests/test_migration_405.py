"""405: databasen startar provisioneringen för ett nytt projekt vars infrastruktur väntar (Tobias 2026-12-04, "bygg
rättningen").

Beteendet prövas i databasen (tests/db/infra_start_405.sh och .sql, slutprov 405 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: inga ersatta funktioner, kontrollen överst, samma predikat och ordning som
zeus_projekt_infra_ta:s icke-importerade gren, strypningen, taket, rättigheterna, cron-jobbet, självtestets isolering,
återställningen och listorna (STATUS, SLUTPROV, CI.md, reservationen) och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "405_infra_start.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/infra_start_405.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/infra_start_405.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/405.json").read_text(encoding="utf-8"))

FUNKTIONER = re.findall(r"(?m)^create function public\.(\w+)\(", SQL)


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def kropp(namn):
    start = SQL.index("create function public.%s(" % namn)
    tagg = re.search(r"\bas (\$\w*\$)", SQL[start:])
    forsta = start + tagg.end()
    return SQL[forsta:SQL.index(tagg.group(1), forsta)]


class Kallor(unittest.TestCase):
    def test_ingen_befintlig_funktion_ersatts(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace")
        self.assertNotRegex(ren, r"(?i)\b(drop|alter)\s+(function|trigger|view)")
        self.assertEqual(sorted(FUNKTIONER), sorted([
            "zeus_infra_start_vantar_405", "zeus_infra_start_405", "zeus_selftest_infra_start_405"]))

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll405$"):SQL.index("$kontroll405$;")]
        self.assertLess(SQL.index("$kontroll405$;"), SQL.index("alter table public.zeus_start_logg"))
        self.assertIn("405: redan installerad; ingenting ändrat", kontroll)
        self.assertIn("'63c7e5c596259cf73fe745e004f91acc'", kontroll)  # zeus_workflow_dispatch (262)
        self.assertIn("'3ecfb39309fad4763477c7cb78591621'", kontroll)  # zeus_projekt_infra_ta (332)
        self.assertIn("'76969530552bfdca8846fd3af2d2e343'", kontroll)  # zeus_arende_oppna (253)
        for f in ("zeus_projekt_bygg_tillatet(uuid)", "zeus_startklar_332(uuid)", "zeus_projekt_fore_plan(uuid)",
                  "zeus_arende_oppna(jsonb)"):
            self.assertIn("'public.%s'" % f, kontroll)
        for f in ("zeus_infra_start_vantar_405()", "zeus_infra_start_405(text)", "zeus_selftest_infra_start_405()"):
            self.assertIn("to_regprocedure('public.%s') is not null" % f, kontroll)
        self.assertIn("jobname = 'zeus-infra-start-405'", kontroll)
        self.assertIn("zeus_start_logg_orsak_check", kontroll)
        self.assertEqual(len(re.findall(r"raise exception '405: [^']*ingenting ändrat'", kontroll)), 7)

    def test_inga_befintliga_rader_skrivs_vid_installationen(self):
        toppniva = re.sub(r"(?s)\$\$.*?\$\$|\$(\w+)\$.*?\$\1\$", "", utan_kommentarer(SQL))
        self.assertEqual(re.findall(r"(?im)^\s*(insert\s+into\s+\S+|update\s+\S+|delete\b)", toppniva), [])
        # Bara villkoret för orsak vidgas; ingen annan tabell ändras.
        self.assertEqual(re.findall(r"(?im)^alter table (\S+)", toppniva), ["public.zeus_start_logg"] * 2)
        self.assertIn("'underlag', 'infra_405'));", SQL)
        self.assertNotRegex(toppniva, r"(?i)select\s+public\.zeus_selftest_infra_start_405")

    def test_valet_ar_infra_tas_icke_importerade_gren(self):
        k = re.sub(r"\s+", " ", kropp("zeus_infra_start_vantar_405"))
        for villkor in ("q.status <> 'klar'", "q.retry_at <= now()", "q.repo <> ''",
                        "(q.lease_until is null or q.lease_until <= clock_timestamp())", "not q.importerad",
                        "zeus_projekt_bygg_tillatet(q.project_id)",
                        "(zeus_startklar_332(q.project_id) or zeus_projekt_fore_plan(q.project_id) is not null)",
                        "order by q.checked_at nulls first, q.created_at, q.project_id", "limit 1"):
            self.assertIn(villkor, k)
        self.assertRegex(SQL, r"create function public\.zeus_infra_start_vantar_405\(\)\nreturns uuid language sql "
                              r"stable security definer set search_path = public, pg_temp")

    def test_starten(self):
        k = kropp("zeus_infra_start_405")
        self.assertRegex(SQL, r"create function public\.zeus_infra_start_405\(p_orsak text default 'cron'\)\n"
                              r"returns jsonb language plpgsql security definer set search_path = public, pg_temp")
        # Ordningen: nödstopp, tom kö, taket, strypningen, starten.
        steg = ["'nodstopp'", "'tom_ko'", "'tak'", "'nyligen'", "zeus_workflow_dispatch("]
        self.assertEqual([k.index(s) for s in steg], sorted(k.index(s) for s in steg))
        self.assertIn("zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'infra_405', v_p::text)", k)
        self.assertIn("jsonb_build_object('start', true, 'skickad', v_skickad, 'project_id', v_p)", k)
        # Strypningen: alla orsaker för arbetsflödet, inställningen med standard 15 och minst 5, provets flagga.
        self.assertIn("greatest(coalesce((zeus_installning('infra.start_intervall_min') #>> '{}')::int, 15), 5)", k)
        strypning = k[k.index("if exists (select 1 from zeus_start_logg l"):k.index("'nyligen'")]
        self.assertIn("l.workflow = 'zeus-project-infrastructure.yml'", strypning)
        self.assertNotIn("l.orsak", strypning)
        self.assertIn("(not v_prov or l.ref = v_p::text)", strypning)
        self.assertIn("current_setting('zeus.infra_start_prov_405', true)", k)
        # Taket: standard 6, ett ärende hos claude en gång, via 253:s zeus_arende_oppna.
        self.assertIn("greatest(coalesce((zeus_installning('infra.start_max_forsok') #>> '{}')::int, 6), 1)", k)
        self.assertIn("if v_forsok >= v_max then", k)
        self.assertIn("if not exists (select 1 from zeus_arende a where a.kalla = 'infra_start' and a.signatur = v_sig)", k)
        self.assertIn("'ansvarig', 'claude'", k)
        self.assertIn("perform zeus_arende_oppna(jsonb_build_object(", k)

    def test_cron(self):
        self.assertIn("perform cron.schedule('zeus-infra-start-405', '*/5 * * * *', "
                      "$c$select public.zeus_infra_start_405('cron')$c$);", SQL)


class Sjalvtest(unittest.TestCase):
    def test_sjalvtestet_isoleras_och_gor_inga_starter(self):
        k = kropp("zeus_selftest_infra_start_405")
        self.assertRegex(SQL, r"create function public\.zeus_selftest_infra_start_405\(\)\n"
                              r"returns table\(test text, ok boolean, detalj text\)")
        # Varje del som skriver slutar med raise och fångas: allt rullas tillbaka.
        self.assertEqual(k.count("raise exception 'zeus_delprov_rollback';"), 2)
        self.assertEqual(k.count("if sqlerrm <> 'zeus_delprov_rollback' then"), 2)
        self.assertEqual(k.count("perform set_config('zeus.moln_dispatch_av', '1', true);"), 2)
        self.assertEqual(k.count("perform set_config('zeus.infra_start_prov_405', '1', true);"), 2)
        delar = k.split("raise exception 'zeus_delprov_rollback';")
        efter = delar[-1]
        self.assertNotRegex(efter, r"(?i)\b(insert|update|delete)\b|[ (:=]zeus_infra_start_405\(|zeus_workflow_dispatch\('")
        self.assertEqual(len(re.findall(r"(?m)^  test := '\d+\. ", k)), 9)

    def test_sjalvtestet_tacker(self):
        k = kropp("zeus_selftest_infra_start_405")
        for s in ("set importerad = true", "status = 'klar'", "lease_until = clock_timestamp() + interval '5 minutes'",
                  "retry_at = now() + interval '1 hour'", "repo = ''", "'nyligen'", "nyckel = 'nodstopp'",
                  "attempts = 6", "'tak'", "has_function_privilege('service_role', 'public.zeus_infra_start_405(text)'",
                  "jobname = 'zeus-infra-start-405'", "'underlag', p::text"):
            self.assertIn(s, k)


class Rattigheter(unittest.TestCase):
    def test_ingen_api_roll(self):
        for namn in FUNKTIONER:
            self.assertRegex(SQL, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated, "
                                  r"service_role;" % namn, namn)
        self.assertNotRegex(utan_kommentarer(SQL), r"(?im)^\s*grant\b")

    def test_alla_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"(?s)create function public\.(\w+)\(.*?\bas \$(\w*)\$", SQL):
            self.assertIn("set search_path = public, pg_temp", m.group(0), m.group(1))


class AterstallningOchListor(unittest.TestCase):
    def test_aterstallningen(self):
        for namn in FUNKTIONER:
            self.assertRegex(ROLLBACK, r"drop function if exists public\.%s\(" % namn, namn)
        self.assertIn("cron.unschedule('zeus-infra-start-405')", ROLLBACK)
        self.assertIn("'okand', 'underlag'))", ROLLBACK)
        self.assertNotIn("infra_405'))", ROLLBACK)
        # Ärenden och loggrader bevaras.
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(update|delete|insert|truncate)\b")

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b405:\d ')
        self.assertIn('if [ "$(basename "$f")" = "405_infra_start.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 405; then :; elif ! sh "$DIR/infra_start_405.sh" "$DB"', KEDJA)
        self.assertIn("392, 405, 395, 403 |", CI)
        for lasta in ("395, 403 |", "353, 375", "384, 401 |", "388, 404 |"):
            self.assertIn(lasta, CI)
        self.assertIn("infra_start_405.sql", PROV_SH)
        self.assertIn("= 11", PROV_SH)
        self.assertIn("= 9/9", PROV_SH)
        self.assertIn("6d8f06ac-8bd8-49dc-9570-92fe20ff4474", PROV_SQL)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov405 select \d+,", PROV_SQL)), 11)

    def test_status(self):
        # 405 är i drift sedan 2026-12-04 (zeus-drift-godkand run 47330930840, version 20261204120542).
        self.assertNotIn("405", STATUS["ej_i_drift"])
        self.assertIn("405", STATUS["i_drift"])
        text = STATUS["driftordning"]["405"]
        self.assertIn('Tobias 2026-12-04, ordagrant: "bygg rättningen"', text)
        self.assertIn("Kräver 214, 253, 262 och 332 i drift", text)
        self.assertIn("Advisors väntas bli 26/0/165/1 från 26/0/165/1.", text)
        self.assertIn("select count(*) filter (where ok is true), count(*) from public.zeus_selftest_infra_start_405()",
                      text)
        self.assertIn("väntat 9/9", text)
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)
        self.assertIn("supabase/rollback/405_infra_start.sql", text)
        ordning = list(STATUS["driftordning"])
        self.assertLess(ordning.index("404"), ordning.index("405"))

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 405)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/infra-start-405")


if __name__ == "__main__":
    unittest.main()
