"""401: projektpulsen och tjänsteregistret per projekt (scenario C, Tobias 2026-12-03 "Allt på en gång").

Beteendet prövas i databasen (tests/db/projektpuls_401.sh och .sql, slutprov 401 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger och inget mer: inga ersatta funktioner, kontrollen överst, rättigheterna, att registret aldrig
bär en hemlighet, granskningens rättningar (kvoten, projektfiltret, negationerna, projektbundna nycklar, avstämningens
tak, leasen, cron), återställningen, listorna (STATUS, SLUTPROV, CI.md, reservationen) och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMN = "401_projekt_tjanster_puls.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/projektpuls_401.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/projektpuls_401.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/401.json").read_text(encoding="utf-8"))

FUNKTIONER = re.findall(r"(?m)^create function public\.(\w+)\(", SQL)
SERVICE = {"zeus_projekt_tjanst_begar_401", "zeus_projekt_tjanst_ta_401", "zeus_projekt_tjanst_nyckel_401",
           "zeus_projekt_tjanst_varde_401", "zeus_projekt_tjanst_resultat_401"}
AGARE = {"zeus_projekt_tjanst_koppla_401", "zeus_avstamning_agare_401"}


def utan_kommentarer(sql):
    return re.sub(r"(?m)--.*$", "", sql)


def kropp(namn):
    start = SQL.index("create function public.%s(" % namn)
    slut = [i for i in (SQL.find("end $$;", start), SQL.find("\n$$;", start)) if i >= 0]
    return SQL[start:min(slut)]


class Kallor(unittest.TestCase):
    def test_ingen_befintlig_funktion_ersatts(self):
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)create\s+or\s+replace\s+function")
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)\b(drop|alter)\s+function")
        self.assertEqual(len(FUNKTIONER), 29)
        for namn in FUNKTIONER:
            self.assertTrue(namn.endswith("_401"), namn)
        self.assertNotIn("_398", SQL)

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll401$"):SQL.index("$kontroll401$;")]
        self.assertLess(SQL.index("$kontroll401$;"), SQL.index("create table public.zeus_projekt_tjanst"))
        self.assertIn("401: redan installerad", kontroll)
        for krav in ("zeus_arende_oppna(jsonb)", "zeus_vaxel_avstam(uuid,numeric)", "zeus_modellanslutning_avstamd(uuid)",
                     "zeus_edge_read_secret(text,text)", "public.zeus_byggorder", "public.agent_events",
                     "zeus_projekt_infra.sjalv", "agent_tasks.i_felko", "board_projects.closed_at",
                     "zeus_projekt_leveranskvitton", "vault.decrypted_secrets", "zeus_stoppvakt"):
            self.assertIn(krav, kontroll)

    def test_inga_rader_skrivs_vid_installationen(self):
        toppniva = re.sub(r"(?s)\$\$.*?\$\$|\$(\w+)\$.*?\$\1\$", "", utan_kommentarer(SQL))
        self.assertNotRegex(toppniva, r"(?i)^\s*(insert|update|delete)\b")


class Hemligheter(unittest.TestCase):
    def test_registret_bar_bara_vault_referensen(self):
        start = SQL.index("create table public.zeus_projekt_tjanst")
        tabell = SQL[start:SQL.index(");", start)]
        self.assertIn("secret_id uuid references public.zeus_secrets(id)", tabell)
        self.assertNotRegex(tabell, r"\b(varde|value|hemlighet|token)\b")

    def test_hemligheten_och_vercelnyckeln_lamnas_med_lease_och_granskas(self):
        for namn in ("zeus_projekt_tjanst_varde_401", "zeus_projekt_tjanst_nyckel_401"):
            k = kropp(namn)
            self.assertIn("zeus_projekt_tjanst_lease_401(p_tjanst, p_lease, p_run_id)", k, namn)
            self.assertIn("insert into zeus_secret_audit", k, namn)
        self.assertIn("zeus_request_role() <> 'service_role'", kropp("zeus_projekt_tjanst_lease_401"))

    def test_felkoden_ar_ett_fast_ord(self):
        self.assertIn("v_kod !~ '^[a-z_]{1,40}$'", SQL)
        self.assertIn("vercel_fel ~ '^[a-z_]{1,40}$'", SQL)


class Granskningen(unittest.TestCase):
    def test_1_kvoten_raknar_bara_nya_och_varje_del_har_egen(self):
        puls = kropp("zeus_projektpuls_401")
        self.assertEqual(puls.count("v_kvot := 0;"), 5)
        self.assertIn("return not v_fanns;", kropp("zeus_projektpuls_oppna_401"))
        # Delarna körs i ordningen felkö, infrastruktur, avstämning, kvitto och sist projekten.
        ordning = [puls.index(m) for m in ("-- a. Felkö", "-- b. Infrastrukturrad", "-- c. Osäker reservation",
                                            "-- d. Senaste leveranskvittot", "-- e. Varje aktivt projekt")]
        self.assertEqual(ordning, sorted(ordning))
        self.assertIn("a.signatur = 'projektpuls:infra:' || i.project_id", puls)
        self.assertIn("a.signatur = 'projektpuls:kvitto:' || s.project_id", puls)
        self.assertIn("25 stillastående projekt", PROV_SQL)

    def test_2_samma_projektfilter_i_alla_delar(self):
        puls = kropp("zeus_projektpuls_401")
        self.assertEqual(puls.count("continue when not zeus_projektpuls_aktivt_401("), 3)
        self.assertIn("where zeus_projektpuls_aktivt_401(b.id)", puls)
        aktivt = kropp("zeus_projektpuls_aktivt_401")
        for villkor in ("b.status = 'aktiv'", "b.closed_at is null", "zeus_projekt_pausar(p)", "i.sjalv"):
            self.assertIn(villkor, aktivt)

    def test_3_negationer_godkand_plan_varden_och_samlad_fraga(self):
        krav = kropp("zeus_projekt_tjanst_krav_401")
        self.assertIn("b.status in ('godkand', 'klar')", krav)
        self.assertNotIn("'forslag'", krav)
        self.assertIn("'lax $.**.tjanster'", krav)
        self.assertLess(krav.index("tjanster"), krav.index("zeus_projekt_tjanst_traff_401"))
        traff = kropp("zeus_projekt_tjanst_traff_401")
        self.assertIn("(ingen|inget|inga|utan|inte|ej|saknar|no|not|without|don''t|dont|nobody|never)", traff)
        self.assertIn("\\m(men|och|but|and|utan\\s+också)\\M", traff)
        self.assertIn("\\minte\\s+bara\\M.*\\mutan\\M", traff)
        self.assertIn("Känd falsk träff", krav)
        # Efterföljande kontext läses ur sista gruppen, och kravens mönster har inga fångande grupper.
        self.assertIn("m[array_length(m, 1)]", traff)
        self.assertNotIn("m[3]", traff)
        for monster in re.findall(r"traff_401\(v_text,\s*'([^']*)'", krav):
            self.assertNotRegex(monster, r"\((?!\?)", monster)
        self.assertIn("databasen behövs ej", PROV_SQL)
        self.assertIn("kräver inte inloggning och databas behövs ej", PROV_SQL)
        self.assertIn("strpos(lower(coalesce(p_goal, '')), p.id::text)", kropp("zeus_projektpuls_projekt_401"))
        self.assertIn("{0,6})(\\m(?:' || p_monster || ')\\M)", traff)
        self.assertIn("[^\\s.,;:!?]", traff)
        self.assertIn("(behövs|krävs)\\s+(ej|inte)|(is\\s+)?not\\s+required", traff)
        self.assertNotIn("'betalning|", krav)
        for engelska in ("payment links?", "e-?mails?", "login", "databases?", "custom domain", "api[- ]?keys?"):
            self.assertIn(engelska, krav)
        for mening in ("inte bara en landningssida utan också inloggning för kunder",
                       "sidan ska inte vara långsam och ha ett kontaktformulär",
                       "ingen reklam på sidan men ett nyhetsbrev", "kunden kan inte logga in men får nyhetsbrev",
                       "dont need login", "betalning via swish", "betalningsvillkor", "kassaflöde", "utan några som helst krav på inloggning",
                       "nobody needs login", "don''t need login", "e-postadress visas för kontakt", "notifications by email",
                       "behöver ej databas", "saknar databas", "inloggning behövs ej", "no login", "login required",
                       "ingen betalning, men e-post till ägaren", "ingen inloggning. kontaktformulär finns"):
            self.assertIn(mening, PROV_SQL)
        self.assertIn("jsonb_typeof(v) = 'string'", SQL)
        self.assertIn("'projektpuls:tjanster:' || p_project", kropp("zeus_projekt_tjanster_fraga_401"))
        for mening in ("kräver ingen inloggning och ingen databas", "Ingen e-post samlas in",
                       "Använd inte någon API-nyckel", "Ingen egen domän behövs"):
            self.assertIn(mening, PROV_SQL)

    def test_4_bara_projektbundna_nycklar(self):
        k = kropp("zeus_projekt_tjanst_koppla_401")
        self.assertIn("s.slug = 'zeus' or s.zeus or s.label is distinct from", k)
        self.assertIn("Zeus egen nyckel och ett annat projekts nyckel kan inte kopplas", PROV_SQL)

    def test_4b_automatisk_koppling_efter_agarens_ja(self):
        auto = kropp("zeus_projekt_tjanst_auto_401")
        self.assertIn("x.status = 'vantar_agare'", auto)
        self.assertIn("z.label = t.etikett and w.slug <> 'zeus'", auto)
        self.assertIn("not zeus_projekt_tjanst_zeusnyckel_401(z.id)", auto)
        self.assertIn("(zeus_projekt_tjanst_json_401(detaljer) -> 'kandidater') = to_jsonb(v_kand)", auto)
        self.assertNotIn("detaljer::jsonb", SQL)
        self.assertIn("exception when others then\n  return null;", kropp("zeus_projekt_tjanst_json_401"))
        self.assertIn("set local enable_indexscan = off;", PROV_SQL)
        etikett = kropp("zeus_projekt_tjanst_etikett_401")
        self.assertIn("'projekt:' || p_project || ':api'", etikett)
        self.assertIn("'projekt:' || p_project || ':' || p_typ", etikett)
        self.assertIn("s.label is distinct from zeus_projekt_tjanst_etikett_401(t.project_id, t.typ, t.namn)",
                      kropp("zeus_projekt_tjanst_koppla_401"))
        self.assertIn("namn ~ '^[a-z0-9_-]{0,30}$'", SQL)
        self.assertIn("= 1 then\n      perform zeus_projekt_tjanst_koppla_401(t.id, v_kand[1]);", auto)
        self.assertIn("'projektpuls:nyckelval:' || t.id", auto)
        self.assertIn("v_kvot := v_kvot + zeus_projekt_tjanst_auto_401(p.id);", kropp("zeus_projektpuls_401"))
        fraga = kropp("zeus_projekt_tjanster_fraga_401")
        for bit in ("och etiketten ' || zeus_projekt_tjanst_etikett_401(t.project_id, t.typ, t.namn)", "slaget",
                    "Zeus kopplar nyckeln själv inom en timme", "Ingen SQL behövs"):
            self.assertIn(bit, fraga)
        self.assertNotIn("och kopplar den (zeus_projekt_tjanst_koppla_401)", fraga)
        for namn in ("en kandidat: pulsen kopplar", "två kandidater: ingen koppling men en fråga",
                     "en nyckel i Zeus arbetsyta kopplas aldrig",
                     "e-postnyckeln kopplas bara till e-post och kartnyckeln bara till den externa tjänsten",
                     "en nyckelgrupp med en aktiv rad i Zeus arbetsyta kopplas aldrig",
                     "efter ett svar ställs nyckelfrågan inte om med samma kandidater"):
            self.assertIn(namn, PROV_SQL)

    def test_5_avstamningens_tak(self):
        k = kropp("zeus_avstamning_agare_401")
        self.assertIn("p_over_reservation boolean default false", k)
        self.assertIn("v_kostnad > l.kostnad_sek and coalesce(p_over_reservation, false) is not true", k)

    def test_6_leasen_ar_bunden_till_nyckeln(self):
        self.assertIn("lease_secret = r.secret_id", kropp("zeus_projekt_tjanst_ta_401"))
        self.assertIn("t.secret_id is distinct from t.lease_secret", kropp("zeus_projekt_tjanst_lease_401"))
        self.assertIn("lease_secret = null", kropp("zeus_projekt_tjanst_koppla_401"))

    def test_8_cron_ledig_minut_och_inte_03_svensk_tid(self):
        self.assertIn("cron.schedule('zeus-projektpuls', '13 0,3-23 * * *'", SQL)
        self.assertNotIn("'41 * * * *'", SQL)
        self.assertIn("set_config('request.jwt.claims', '', false); select zeus_projektpuls_401()", SQL)

    def test_10_fragad_bara_med_fraga(self):
        k = kropp("zeus_projekt_tjanster_fraga_401")
        self.assertLess(k.index("if v_id is not null then"), k.index("set status = 'fragad'"))


class Rattigheter(unittest.TestCase):
    def test_varje_funktion_stangs_och_bara_de_avsedda_oppnas(self):
        for namn in FUNKTIONER:
            self.assertRegex(SQL, r"revoke all on function public\.%s\(" % namn, namn)
        grants = re.findall(r"(?m)^grant execute on function public\.(\w+)\([^)]*\) to (\w+);", SQL)
        self.assertEqual({g for g, r in grants if r == "service_role"}, SERVICE)
        self.assertEqual({g for g, r in grants if r == "authenticated"}, AGARE)
        self.assertNotIn(" to anon", SQL)

    def test_tabellen_har_rls_och_agarens_laspolicy(self):
        self.assertIn("alter table public.zeus_projekt_tjanst enable row level security;", SQL)
        self.assertIn("for select to authenticated using (public.is_admin());", SQL)
        self.assertIn("revoke all on public.zeus_projekt_tjanst from public, anon, authenticated, service_role;", SQL)

    def test_agarens_funktioner_provar_agaren(self):
        for namn in AGARE:
            self.assertIn("zeus_is_owner_or_sql()", kropp(namn), namn)

    def test_sjalvtestet_provar_grants_och_cron(self):
        test = SQL[SQL.index("create function public.zeus_selftest_projektpuls_401"):]
        for f in ("zeus_projekt_tjanst_ta_401(bigint)", "zeus_projekt_tjanst_resultat_401(uuid,uuid,bigint,jsonb)",
                  "zeus_projekt_tjanst_nyckel_401(uuid,uuid,bigint)", "cron.job"):
            self.assertIn(f, test)

    def test_alla_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"(?s)create function public\.(\w+)\(.*?\bas \$\$", SQL):
            self.assertIn("set search_path = public", m.group(0), m.group(1))


class AterstallningOchListor(unittest.TestCase):
    def test_aterstallningen_tar_bort_allt_401_lade(self):
        for namn in FUNKTIONER:
            self.assertRegex(ROLLBACK, r"drop function if exists public\.%s\(" % namn, namn)
        self.assertIn("drop table if exists public.zeus_projekt_tjanst;", ROLLBACK)
        self.assertIn("drop trigger if exists zeus_projektpuls_svar_401 on public.zeus_agarbeslut;", ROLLBACK)
        self.assertIn("cron.unschedule('zeus-projektpuls')", ROLLBACK)
        self.assertLess(ROLLBACK.index("zeus_projekt_tjanst_lease_401"), ROLLBACK.index("drop table if exists"))

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b401:[1-4]"')
        self.assertIn('if [ "$(basename "$f")" = "401_projekt_tjanster_puls.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/projektpuls_401.sh" "$DB"', KEDJA)
        self.assertIn("384, 401 |", CI)
        self.assertIn("projektpuls_401.sql", PROV_SH)
        self.assertIn("= 42", PROV_SH)

    def test_status_och_sha256(self):
        self.assertNotIn("401", STATUS["ej_i_drift"])
        # 398 tillhör C7:s granskarbevis. Bara projektpulsens gamla identitet är förbjuden.
        self.assertNotRegex(STATUS["driftordning"].get("398", "").lower(),
                            r"projektpuls|projekt_tjanster_puls|tjänsteregistr")
        self.assertIn("401", STATUS["i_drift"])
        text = STATUS["driftordning"]["401"]
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 401)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/projekt-tjanster-puls")
        gammal = ROOT / "docs/zeus/reservationer/migrationer/398.json"
        if gammal.exists():
            annan = json.loads(gammal.read_text(encoding="utf-8"))
            self.assertNotEqual(annan["gren"], RESERVATION["gren"])

    def test_omnumreringen_lamnar_inga_gamla_projektpulsfiler(self):
        for katalog in ("supabase/migrations", "supabase/rollback"):
            self.assertFalse((ROOT / katalog / "398_projekt_tjanster_puls.sql").exists())


if __name__ == "__main__":
    unittest.main()
