"""408: ett ägarkort per projekt (Tobias 2026-12-04, ordagrant: "kör borttagning 1–4"; punkt 1: Proceed och
avsiktsfrågan är inte egna kort, ett enda kort per projekt, "bygg X för högst Y kr").

Beteendet prövas i databasen (tests/db/agarkort_408.sh och .sql, slutprov 408 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: bara zeus_agarens_session ersätts och bara med en rad, kontrollen överst, att inga nya
spärrar läggs på producenterna, att pengar, nycklar och konton aldrig svaras automatiskt, rättigheterna, triggrarnas
plats, återställningen, idékortets text och listorna (STATUS, SLUTPROV, CI.md, reservationen).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "408_ett_agarkort.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/agarkort_408.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/agarkort_408.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/408.json").read_text(encoding="utf-8"))
UI = (ROOT / "sites-admin/v3/src/js/50c-ideer-skriv.js").read_text(encoding="utf-8")

NYA = re.findall(r"(?m)^create function public\.(\w+)\(", SQL)
ERSATTA = re.findall(r"(?m)^create or replace function public\.(\w+)\(", SQL)
SESSION_237 = ("create or replace function public.zeus_agarens_session()\n"
               "returns boolean language sql stable set search_path = public as $$\n"
               "  select session_user::text = 'authenticator' and zeus_request_role() = 'authenticated' and public.is_admin()\n"
               "$$;")


def kropp(namn):
    m = re.search(r"(?ms)^create function public\." + namn + r"\(.*?^end \$\$;", SQL)
    return m.group(0) if m else ""


class Migration408(unittest.TestCase):
    def test_bara_zeus_agarens_session_ersatts_med_en_rad(self):
        self.assertEqual(ERSATTA, ["zeus_agarens_session"])
        m = re.search(r"(?ms)^create or replace function public\.zeus_agarens_session\(\)\n(.*?)^\$\$;", SQL)
        self.assertIsNotNone(m)
        self.assertIn("returns boolean language sql stable set search_path = public as $$\n"
                      "  select (session_user::text = 'authenticator' and zeus_request_role() = 'authenticated' and public.is_admin())\n"
                      "      or zeus_agarkort_ram_408()\n", m.group(1))
        # Inga andra befintliga objekt: alla nya funktioner har 408 i namnet.
        for f in NYA:
            self.assertTrue(f.endswith("_408"), f)
        self.assertEqual(len(NYA), 16)

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        forsta = min(SQL.index("create function"), SQL.index("create trigger"), SQL.index("create or replace"))
        kontroll = SQL[:forsta]
        self.assertIn("raise exception '408: redan installerad'", kontroll)
        for f, md5 in (("zeus_agarens_session()", "8c0d04b64dd7f474d4349fc112beb4bd"),
                       ("zeus_baslinje_svar()", "bb43c5f1bbe572e94cba7fb717f59a46"),
                       ("zeus_forstaelse_guard()", "f9302710c50b239fa2ac0008b8198761"),
                       ("zeus_avsikt_fraga(uuid,text[])", "de6401a360f1bcad3ec1688fc80a9e74"),
                       ("zeus_byggplan_fran_beslutsko()", "f78b7a5b5fd827e739af1f9b290e6a2e"),
                       ("zeus_agarbeslut_svar_spara()", "4a54a209e3af2d74113d332362fa8448"),
                       ("zeus_agarbeslut_frys_317()", "01dc8c40d848d38dac8c77b80e4ad54d"),
                       ("zeus_projekt_budget_400(uuid)", "2abb877e06007cdb0056cfd40c07db06"),
                       ("zeus_agarko_sparr_404()", "1665f3fb03d84c12043f498edb0e1c06")):
            self.assertIn(f"('public.{f}', '{md5}')", kontroll)
        self.assertNotRegex(kontroll, r"(?i)\b(insert|update|delete)\s+(into\s+)?(public\.)?zeus_")

    def test_inga_rader_skrivs_vid_installationen(self):
        # Självtestet skriver och rullar tillbaka; det körs inte vid installationen (som 405).
        efter = SQL[SQL.index("do $efter408$"):]
        self.assertNotIn("zeus_selftest_agarkort_408()", efter)
        self.assertNotRegex(efter, r"(?i)\b(insert|update|delete)\b")

    def test_inga_nya_sparrar_pa_producenterna(self):
        # Triggrarna på avsikten och planen kastar aldrig: kortet går in som förut eller blir besvarat. Proceed fångar
        # sitt eget fel och lämnar kortet till ägaren.
        self.assertNotIn("raise", kropp("zeus_agarkort_avsikt_408"))
        # Planens två vägar kastar bara inne i sin egen felfångst, efter svaret, när planen inte godkändes; kortet
        # väntar då på ägaren.
        for f in ("zeus_agarkort_plan_408", "zeus_agarkort_efter_proceed_408"):
            k = kropp(f)
            self.assertIn("exception when others then", k, f)
            self.assertEqual(k.count("raise exception"), 1, f)
            self.assertLess(k.index("perform zeus_agarkort_svara_408"), k.index("raise exception"), f)
            self.assertLess(k.index("raise exception"), k.index("exception when others then"), f)
        p = kropp("zeus_agarkort_proceed_408")
        self.assertIn("exception when others then", p)
        self.assertEqual(p.count("raise exception"), 1)
        self.assertLess(p.index("begin\n    perform zeus_agarkort_svara_408"), p.index("raise exception"))

    def test_pengar_nycklar_och_konton_aldrig_automatiskt(self):
        plan = kropp("zeus_agarkort_plan_hinder_408")
        self.assertIn("coalesce(b.kategori, 'riktning') <> 'riktning'", plan)
        self.assertIn("b.fragat_av <> 'zeus'", plan)
        self.assertIn("zeus_budget_undantag_400", plan)
        self.assertIn("zeus_projekt_budget_400(pl.project_id) - zeus_projekt_atagande_400(pl.project_id)", plan)
        self.assertIn("x.status in ('godkand', 'klar')", plan)
        self.assertIn("y.status = 'avslagen'", plan)
        self.assertIn("x.svar = 'nej'", plan)
        self.assertIn("if v_kvar is null or pl.total_sek > v_kvar then", plan)
        self.assertIn("coalesce(zeus_budget_undantag_400(pl.project_id), true)", plan)
        # Planen kräver en godkänd baslinje.
        self.assertIn("m.status = 'gallande'", plan)
        self.assertIn("a.status in ('vantar_svar', 'justeras')", plan)
        bas = kropp("zeus_agarkort_baslinje_hinder_408")
        for krav in ("<> 'bygg'", "<> 'A'", "zeus_malprofil", "x.svar = 'nej'", "annan målkund",
                     "coalesce(b.kategori, 'riktning') = 'riktning'", "zeus_byggplan_kvar(a.project_id)), 0) <= 0"):
            self.assertIn(krav, bas)
        ide = re.search(r"(?ms)^create function public\.zeus_agarkort_ide_408\(.*?^\$\$;", SQL).group(0)
        for krav in ("i.status = 'godkand'", "b.status = 'aktiv'", "m.kalla = 'ide'", "nodstopp"):
            self.assertIn(krav, ide)
        # Bara de tre korttyperna: avsikten (bunt), planen (byggplan_id) och baslinjen (bunt).
        self.assertIn("new.bunt is distinct from 'agarens_avsikt'", kropp("zeus_agarkort_avsikt_408"))
        self.assertIn("coalesce(new.kategori, 'riktning') <> 'riktning'", kropp("zeus_agarkort_avsikt_408"))
        self.assertRegex(SQL, r"create function public\.zeus_agarkort_kalla_408\(p_ide jsonb\)\nreturns text language sql stable ")
        self.assertIn("b.bunt = 'baslinje'", kropp("zeus_agarkort_proceed_408"))

    def test_ramen_ar_smal(self):
        ram = kropp("zeus_agarkort_ram_408")
        self.assertIn("f[2] = 'zeus_agarens_session'", ram)
        self.assertIn("(f[3] = 'zeus_baslinje_svar' or (f[3] = 'zeus_forstaelse_guard' and f[4] = 'zeus_baslinje_svar'))", ram)
        self.assertIn("'zeus_agarkort_proceed_408' = any(f)", ram)
        self.assertNotIn("current_setting", ram)
        self.assertIn("f := zeus_agarkort_ramar_408(v_kontext);", ram)
        ramar = kropp("zeus_agarkort_ramar_408")
        self.assertIn("if nm is null then\n      return null;", ramar)
        self.assertIn("split_part(nm, '.', 1) = 'public'", ramar)
        self.assertIn("p.pronamespace <> 'public'::regnamespace", ramar)
        # DO-blockets ram (driftflödets torrkörning) går att tolka, exakt den formen, och blir '-'
        self.assertIn("case when rad ~ '^PL/pgSQL function inline_code_block line [0-9]+ at .+$' then '-' end", ramar)
        self.assertIn("inline_code_block line 2 at SQL statement')\n      = array['zeus_x', '-']", PROV_SQL)
        self.assertIn("from zeus_selftest_agarkort_408();\n  if r <> '5/5'", PROV_SH)

    def test_triggrarnas_plats(self):
        self.assertIn("create trigger zeus_agarbeslut_s_agarkort_408 before insert on public.zeus_agarbeslut", SQL)
        self.assertIn("create trigger zeus_agarbeslut_agarkort_plan_408 after update of byggplan_id on public.zeus_agarbeslut", SQL)
        self.assertIn("create trigger zeus_projektanalys_agarkort_408 after update of agarbeslut_id on public.zeus_projektanalys", SQL)
        self.assertIn("create trigger zeus_projektanalys_agarkort_plan_408 after update of status on public.zeus_projektanalys\n"
                      "  for each row when (new.status = 'godkand' and old.status is distinct from 'godkand')", SQL)
        ordning = sorted(["zeus_agarbeslut_routning", "zeus_agarbeslut_s_agarko_404", "zeus_agarbeslut_s_agarkort_408",
                          "zeus_agarbeslut_svar_spara"])
        self.assertEqual(ordning, ["zeus_agarbeslut_routning", "zeus_agarbeslut_s_agarko_404",
                                   "zeus_agarbeslut_s_agarkort_408", "zeus_agarbeslut_svar_spara"])

    def test_inget_for_anon_authenticated_eller_service_role(self):
        for f in NYA:
            rad = re.search(r"(?m)^revoke all on function public\." + f + r"\([^)]*\) from public, anon, authenticated(, service_role)?;", SQL)
            self.assertIsNotNone(rad, f)
            if f != "zeus_selftest_agarkort_408":
                self.assertTrue(rad.group(1), f)
                self.assertNotRegex(SQL, r"grant execute on function public\." + f + r"\(")
        self.assertIn("grant execute on function public.zeus_selftest_agarkort_408() to service_role;", SQL)

    def test_alla_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"(?ms)^create (?:or replace )?function public\.(\w+)\(.*?(?:as \$|\$\$|\$test)", SQL):
            self.assertIn("set search_path", m.group(0), m.group(1))

    def test_aterstallningen(self):
        self.assertIn(SESSION_237, ROLLBACK)
        self.assertLess(ROLLBACK.index("create or replace function public.zeus_agarens_session()"),
                        ROLLBACK.index("drop function if exists public.zeus_agarkort_ram_408()"))
        for f in NYA:
            self.assertRegex(ROLLBACK, r"drop function if exists public\." + f + r"\(", f)
        for t in ("zeus_projektanalys_agarkort_plan_408", "zeus_projektanalys_agarkort_408", "zeus_agarbeslut_agarkort_plan_408", "zeus_agarbeslut_s_agarkort_408"):
            self.assertIn("drop trigger if exists " + t, ROLLBACK)

    def test_idekortets_text(self):
        self.assertIn("'Bygg '+row.titel+' för högst '+kr(total)", UI)
        self.assertIn("'Bygg ' || i.titel || ' för högst '", SQL)

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b408:1\b')
        self.assertIn('if [ "$(basename "$f")" = "408_ett_agarkort.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/agarkort_408.sh" "$DB"', KEDJA)
        self.assertIn("377, 408, 399, 400 |", CI)
        self.assertIn("agarkort_408.sql", PROV_SH)
        self.assertIn("= 16", PROV_SH)
        self.assertIn("= 5/5", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov408 select \d+,", PROV_SQL)), 16)

    def test_status(self):
        # 408 är i drift sedan 2026-12-04 (zeus-drift-godkand run 47371022637, version 20261204160118).
        self.assertNotIn("408", STATUS["ej_i_drift"])
        self.assertIn("408", STATUS["i_drift"])
        text = STATUS["driftordning"]["408"]
        self.assertNotIn("Ej i drift.", text)
        self.assertIn("\"kör borttagning 1–4\"", text)
        self.assertIn("Advisors väntas bli 26/0/165/1 från 26/0/165/1.", text)
        self.assertIn("Kräver 237, 253, 265, 317, 332, 400 och 404 i drift", text)
        self.assertIn(hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn("select count(*) filter (where ok is true), count(*) from public.zeus_selftest_agarkort_408()", text)
        ordning = list(STATUS["driftordning"])
        self.assertLess(ordning.index("404"), ordning.index("408"))

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 408)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/ett-agarkort-408")


if __name__ == "__main__":
    unittest.main()
