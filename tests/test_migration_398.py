"""398: projektpulsen och tjänsteregistret per projekt (scenario C, Tobias 2026-12-03 "Allt på en gång").

Beteendet prövas i databasen (tests/db/projektpuls_398.sh och .sql, slutprov 398 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger och inget mer: inga ersatta funktioner, rättigheterna, att registret aldrig bär en hemlighet,
cron-jobbet, återställningen, listorna (STATUS, SLUTPROV, reservationen) och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMN = "398_projekt_tjanster_puls.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/projektpuls_398.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/projektpuls_398.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/398.json").read_text(encoding="utf-8"))

FUNKTIONER = re.findall(r"(?m)^create function public\.(\w+)\(([^)]*)\)", SQL)
SERVICE = {"zeus_projekt_tjanst_begar_398", "zeus_projekt_tjanst_ta_398", "zeus_projekt_tjanst_nyckel_398",
           "zeus_projekt_tjanst_varde_398", "zeus_projekt_tjanst_resultat_398"}
AGARE = {"zeus_projekt_tjanst_koppla_398", "zeus_avstamning_agare_398"}


def utan_kommentarer(sql):
    return re.sub(r"(?m)--.*$", "", sql)


class Kallor(unittest.TestCase):
    def test_ingen_befintlig_funktion_ersatts(self):
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)create\s+or\s+replace\s+function")
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)\b(drop|alter)\s+function")
        self.assertEqual(len(FUNKTIONER), 20)
        for namn, _ in FUNKTIONER:
            self.assertTrue(namn.endswith("_398"), namn)

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll398$"):SQL.index("$kontroll398$;")]
        self.assertLess(SQL.index("$kontroll398$;"), SQL.index("create table public.zeus_projekt_tjanst"))
        self.assertIn("398: redan installerad", kontroll)
        for krav in ("zeus_arende_oppna(jsonb)", "zeus_vaxel_avstam(uuid,numeric)", "zeus_modellanslutning_avstamd(uuid)",
                     "zeus_projekt_leveranskvitton", "vault.decrypted_secrets", "zeus_stoppvakt"):
            self.assertIn(krav, kontroll)

    def test_inga_rader_skrivs_vid_installationen(self):
        toppniva = re.sub(r"(?s)\$\$.*?\$\$|\$(\w+)\$.*?\$\1\$", "", utan_kommentarer(SQL))
        self.assertNotRegex(toppniva, r"(?i)^\s*(insert|update|delete)\b")


class Hemligheter(unittest.TestCase):
    def test_registret_bar_bara_vault_referensen(self):
        tabell = SQL[SQL.index("create table public.zeus_projekt_tjanst"):SQL.index(");", SQL.index("create table public.zeus_projekt_tjanst"))]
        self.assertIn("secret_id uuid references public.zeus_secrets(id)", tabell)
        self.assertNotRegex(tabell, r"\b(varde|value|hemlighet|token)\b")

    def test_hemligheten_lamnas_bara_till_service_role_med_lease_och_granskas(self):
        varde = SQL[SQL.index("create function public.zeus_projekt_tjanst_varde_398"):]
        varde = varde[:varde.index("end $$;")]
        self.assertIn("zeus_projekt_tjanst_lease_398(p_tjanst, p_lease, p_run_id)", varde)
        self.assertIn("insert into zeus_secret_audit", varde)
        self.assertNotIn("agent_events", varde)
        lease = SQL[SQL.index("create function public.zeus_projekt_tjanst_lease_398"):]
        self.assertIn("zeus_request_role() <> 'service_role'", lease[:lease.index("end $$;")])

    def test_felkoden_ar_ett_fast_ord(self):
        self.assertIn("v_kod !~ '^[a-z_]{1,40}$'", SQL)
        self.assertIn("vercel_fel ~ '^[a-z_]{1,40}$'", SQL)


class Rattigheter(unittest.TestCase):
    def test_varje_funktion_stangs_och_bara_de_avsedda_oppnas(self):
        for namn, args in FUNKTIONER:
            sig = ", ".join(a.split()[-1] if a.strip() else "" for a in args.split(",")) if args.strip() else ""
            self.assertRegex(SQL, r"revoke all on function public\.%s\(" % namn, namn)
        grants = re.findall(r"(?m)^grant execute on function public\.(\w+)\([^)]*\) to (\w+);", SQL)
        self.assertEqual({g for g, r in grants if r == "service_role"}, SERVICE)
        self.assertEqual({g for g, r in grants if r == "authenticated"}, AGARE)
        self.assertEqual({r for _, r in grants}, {"service_role", "authenticated"})
        self.assertNotIn(" to anon", SQL)

    def test_tabellen_har_rls_och_agarens_laspolicy(self):
        self.assertIn("alter table public.zeus_projekt_tjanst enable row level security;", SQL)
        self.assertIn("for select to authenticated using (public.is_admin());", SQL)
        self.assertIn("revoke all on public.zeus_projekt_tjanst from public, anon, authenticated, service_role;", SQL)
        self.assertIn("grant select on public.zeus_projekt_tjanst to authenticated;", SQL)

    def test_agarens_funktioner_provar_agaren(self):
        for namn in AGARE:
            kropp = SQL[SQL.index("create function public.%s" % namn):]
            self.assertIn("zeus_is_owner_or_sql()", kropp[:kropp.index("end $$;")], namn)

    def test_alla_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"(?s)create function public\.(\w+)\(.*?\bas \$\$", SQL):
            self.assertIn("set search_path = public", m.group(0), m.group(1))


class Pulsen(unittest.TestCase):
    def test_cron_varje_timme_och_utan_api_roll(self):
        self.assertIn("cron.schedule('zeus-projektpuls', '41 * * * *'", SQL)
        self.assertIn("set_config('request.jwt.claims', '', false); select zeus_projektpuls_398()", SQL)

    def test_signatur_per_orsak_och_tak_per_korning(self):
        for orsak in ("still", "felko", "infra", "kvitto", "vercelenv", "avbojd", "svarfel"):
            self.assertIn("'projektpuls:%s:'" % orsak, SQL, orsak)
        self.assertIn("'projektpuls:avst:' || r.id", SQL)
        self.assertIn("'projektpuls:tjanst:' || t.id", SQL)
        self.assertIn("projektpuls.max_nya", SQL)

    def test_andras_arenden_ateranvands(self):
        felko = SQL[SQL.index("-- c. Felkö utan ärende"):SQL.index("-- d. Infrastrukturrad")]
        self.assertIn("a.task_id = t.id and a.status in ('oppen', 'pagar')", felko)
        self.assertIn("zeus_stoppvakt s where s.task_id = t.id", felko)
        kvitto = SQL[SQL.index("-- f. Senaste leveranskvittot"):]
        self.assertIn("a.kalla in ('leveranskvitto', 'leveranskvitto_prov')", kvitto)

    def test_pengar_konto_och_nyckel_blir_agarfragor_med_belopp_och_val(self):
        self.assertIn("case when t.typ = 'extern_api_nyckel' then 'nyckel' else 'konto' end", SQL)
        self.assertIn("'projektpuls:avst:' || r.id, 'pengar_ut'", SQL)
        self.assertEqual(SQL.count("jsonb_build_array("), 2)
        self.assertIn("'salja' = any(m.mandat)", SQL)


class AterstallningOchListor(unittest.TestCase):
    def test_aterstallningen_tar_bort_allt_398_lade(self):
        for namn, _ in FUNKTIONER:
            self.assertRegex(ROLLBACK, r"drop function if exists public\.%s\(" % namn, namn)
        self.assertIn("drop table if exists public.zeus_projekt_tjanst;", ROLLBACK)
        self.assertIn("drop trigger if exists zeus_projektpuls_svar_398 on public.zeus_agarbeslut;", ROLLBACK)
        self.assertIn("cron.unschedule('zeus-projektpuls')", ROLLBACK)
        self.assertLess(ROLLBACK.index("zeus_projekt_tjanst_lease_398"), ROLLBACK.index("drop table if exists"))

    def test_slutprovet_och_kedjan(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b398:[1-4]\b')
        self.assertIn('if [ "$(basename "$f")" = "398_projekt_tjanster_puls.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/projektpuls_398.sh" "$DB"', KEDJA)
        self.assertIn("projektpuls_398.sql", PROV_SH)
        self.assertIn("rollback;", PROV_SQL)
        self.assertIn("<> 21", PROV_SQL)

    def test_status_och_sha256(self):
        self.assertIn("398", STATUS["ej_i_drift"])
        self.assertNotIn("398", STATUS["i_drift"])
        text = STATUS["driftordning"]["398"]
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 398)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/projekt-tjanster-puls")


if __name__ == "__main__":
    unittest.main()
