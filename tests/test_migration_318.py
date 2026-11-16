"""318: Projektresan del 1, "Rapporten kan inte dö tyst" (docs/zeus/PROJEKTRESA.md)."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/318_rapport_loppande.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/318_rapport_loppande.sql").read_text(encoding="utf-8")
M265 = (ROOT / "supabase/migrations/265_agarens_avsikt.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rapport_loppande_318.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
# Lästa i drift 2026-11-15 (md5 av prosrc).
BEGAR_265 = "0e827d4e5594c5c12c42706255fff5c1"
UR_265 = "04955e2d7a84a9b406e491269765aa68"
NYA = ["zeus_projektanalys_avsnitt_namn_318", "zeus_projektanalys_avsnitt_guard_318", "zeus_projektanalys_delar_318", "zeus_projektanalys_tvatta_318",
       "zeus_projektanalys_avsnitt_skriv_318", "zeus_projektanalys_avsnitt_spara", "zeus_projektanalys_text_spara_318",
       "zeus_projektanalys_delsvar_spara", "zeus_projektanalys_ur_misslyckat_318", "zeus_projektanalys_sparade_318",
       "zeus_projektanalys_fortsattning_318", "zeus_projektanalys_fortsatt_318"]


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^(?:end \$\$|\$\$);" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def md5(fn):
    return hashlib.md5(fn[fn.index(" as $$") + 6:fn.rindex("$$")].encode("utf-8")).hexdigest()


class Migration318(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rapport_loppande_318"])

    def test_inga_destruktiva_satser_och_ingen_transaktionskontroll(self):
        # Bara vaktens två triggrar nämner delete och truncate (de förbjuder dem); ingen drop, delete eller truncate.
        self.assertEqual([r for _, r in z.destruktiva_rader(MIG)], [
            "create or replace trigger zeus_projektanalys_avsnitt_guard before insert or update or delete on zeus_projektanalys_avsnitt",
            "create or replace trigger zeus_projektanalys_avsnitt_guard_truncate before truncate on zeus_projektanalys_avsnitt"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_skapade_funktioner(self):
        skapade = re.findall(r"^create or replace function (\w+)\(", MIG, re.M)
        self.assertEqual(sorted(skapade), sorted(NYA + ["zeus_projektanalys_begar", "zeus_projektanalys_ur_uppdrag",
                                                        "zeus_selftest_rapport_loppande_318"]))

    def test_kallkontrollen_fore_all_ddl(self):
        kontroll = MIG.index("do $kalla318$")
        forsta_ddl = min(MIG.index(s) for s in ("create table", "create or replace function", "create or replace view",
                                                "create or replace trigger", "alter table", "create policy"))
        self.assertLess(kontroll, forsta_ddl)
        fore = MIG[:forsta_ddl]
        b318 = md5(funktion(MIG, "zeus_projektanalys_begar"))
        u318 = md5(funktion(MIG, "zeus_projektanalys_ur_uppdrag"))
        self.assertIn("if v not in ('%s', '%s') then" % (BEGAR_265, b318), fore)
        self.assertIn("if v not in ('%s', '%s') then" % (UR_265, u318), fore)
        # Varje befintlig 318-funktion, också självtestet, mot exakt md5.
        for namn in NYA + ["zeus_selftest_rapport_loppande_318"]:
            self.assertRegex(fore, r"\('%s\([a-z,]*\)', '%s'\)" % (re.escape(namn), md5(funktion(MIG, namn))), namn)
        self.assertIn("Ingenting ändrat.", fore)
        self.assertIn("triggern zeus_projektanalys_ur_uppdrag_z318 har en okänd källtext", fore)
        self.assertIn("tabellen zeus_projektanalys_avsnitt har andra kolumner", fore)
        # Reglerna, identity och RLS i en befintlig tabell, före all DDL.
        self.assertIn("tabellen zeus_projektanalys_avsnitt har en annan identity eller not null", fore)
        self.assertIn("tabellen zeus_projektanalys_avsnitt har andra regler", fore)
        self.assertIn("tabellen zeus_projektanalys_avsnitt saknar RLS", fore)
        # Policyerna: exakt uppsättning och 318:s policy med predikat under ett fast search_path.
        self.assertIn("tabellen zeus_projektanalys_avsnitt har andra policyer", fore)
        self.assertIn("tabellen zeus_projektanalys_avsnitt har en ändrad policy", fore)
        self.assertIn("'r permissive {authenticated} using public.is_admin() check -'", fore)
        self.assertIn("perform set_config('search_path', 'pg_catalog', true);", fore)
        self.assertIn("perform set_config('search_path', v_sp, true);", fore)
        self.assertIn("pg_get_expr(p.polqual, p.polrelid)", fore)
        self.assertIn("pg_get_expr(p.polwithcheck, p.polrelid)", fore)
        self.assertIn("'id identity always not null, project_id not null,", fore)
        for regel in ("zeus_projektanalys_avsnitt_pkey p PRIMARY KEY (id)",
                      "zeus_projektanalys_avsnitt_project_id_fkey f FOREIGN KEY (project_id) REFERENCES board_projects(id)",
                      "zeus_projektanalys_avsnitt_task_id_fkey f FOREIGN KEY (task_id) REFERENCES agent_tasks(id)",
                      "zeus_projektanalys_avsnitt_ett_per_forsok u UNIQUE (task_id, forsok, avsnitt)",
                      "zeus_projektanalys_avsnitt_version u UNIQUE (project_id, avsnitt, version)",
                      "zeus_projektanalys_avsnitt_md5 c CHECK ((innehall_md5 = md5((innehall)::text)))"):
            self.assertIn(regel, fore)
        # Varje regel i create table har sin rad i kontrollen (13 regler, not null räknas inte).
        self.assertEqual(fore.count(" c CHECK (") + fore.count(" u UNIQUE (") + fore.count(" f FOREIGN KEY (")
                         + fore.count(" p PRIMARY KEY ("), 13)

    def test_265s_funktioner_kopierade_i_sin_helhet(self):
        b265, u265 = funktion(M265, "zeus_projektanalys_begar"), funktion(M265, "zeus_projektanalys_ur_uppdrag")
        self.assertEqual(md5(b265), BEGAR_265)
        self.assertEqual(md5(u265), UR_265)
        b318, u318 = funktion(MIG, "zeus_projektanalys_begar"), funktion(MIG, "zeus_projektanalys_ur_uppdrag")
        tillagg_b = "        || coalesce(zeus_projektanalys_fortsattning_318(p, mall.version), '')  -- 318: sparade avsnitt från ett avbrutet försök\n"
        self.assertEqual(b318.replace(tillagg_b, ""), b265)
        tillagg_u = ("    -- 318: ett avsnitt som sparades från ett avbrutet försök och som svaret inte har med tas från det sparade.\n"
                     "    j := zeus_projektanalys_fortsatt_318(p, new.id, new.goal, j);  -- 318\n")
        self.assertEqual(u318.replace(tillagg_u, ""), u265)
        # Allt prövas som förut efter sammanslagningen.
        self.assertLess(u318.index("zeus_projektanalys_fortsatt_318"), u318.index("zeus_baslinje_kontroll"))

    def test_rattigheter(self):
        self.assertIn("revoke all on function zeus_projektanalys_avsnitt_spara(uuid, text, jsonb) from public, anon, authenticated;", MIG)
        self.assertIn("grant execute on function zeus_projektanalys_avsnitt_spara(uuid, text, jsonb) to service_role;", MIG)
        self.assertIn("revoke all on function zeus_projektanalys_delsvar_spara(uuid, text) from public, anon, authenticated;", MIG)
        self.assertIn("grant execute on function zeus_projektanalys_delsvar_spara(uuid, text) to service_role;", MIG)
        grants = re.findall(r"^grant execute on function (\w+)\([^)]*\) to ([^;]+);", MIG, re.M)
        self.assertEqual(sorted(grants), sorted([
            ("zeus_projektanalys_avsnitt_namn_318", "authenticated, service_role"),
            ("zeus_projektanalys_avsnitt_spara", "service_role"),
            ("zeus_projektanalys_delsvar_spara", "service_role")]))
        # Namnlistan (som vyn läser) är ingen security definer; ingen ny security definer för authenticated.
        self.assertNotIn("security definer", funktion(MIG, "zeus_projektanalys_avsnitt_namn_318"))
        for namn in NYA + ["zeus_selftest_rapport_loppande_318"]:
            if namn not in ("zeus_projektanalys_avsnitt_namn_318", "zeus_projektanalys_avsnitt_spara", "zeus_projektanalys_delsvar_spara"):
                self.assertRegex(MIG, r"revoke all on function %s\([^)]*\) from public, anon, authenticated, service_role;" % namn)
        self.assertIn("alter table zeus_projektanalys_avsnitt enable row level security;", MIG)
        self.assertIn("using (public.is_admin())", MIG)
        self.assertIn("revoke all on zeus_projektanalys_avsnitt from public, anon, authenticated, service_role;", MIG)
        self.assertIn("grant select on zeus_projektanalys_avsnitt to authenticated;", MIG)
        self.assertIn("create or replace view zeus_projektanalys_delrapport with (security_invoker = true) as", MIG)

    def test_idempotens_hemligheter_och_okant(self):
        skriv = funktion(MIG, "zeus_projektanalys_avsnitt_skriv_318")
        self.assertIn("constraint zeus_projektanalys_avsnitt_ett_per_forsok unique (task_id, forsok, avsnitt)", MIG)
        self.assertIn("where a.task_id = p_task and a.forsok = v_forsok and a.avsnitt = p_avsnitt", skriv)
        self.assertIn("v_ren := zeus_projektanalys_tvatta_318(v_innehall)::text;", skriv)
        tvatta = funktion(MIG, "zeus_projektanalys_tvatta_318")
        self.assertIn("to_jsonb(zeus_kanvas_utan_nycklar(j #>> '{}'))", tvatta)
        # Också objektnycklarna; lika nycklar efter tvätten blir ett nekat avsnitt, inget fel ur skrivningen.
        self.assertIn("jsonb_object_agg(zeus_kanvas_utan_nycklar(e.key),", tvatta)
        self.assertIn("else zeus_projektanalys_tvatta_318(e.value) end)", tvatta)
        # Nyckeln är sammanhang för värdet: under en nyckel som 243 känner igen som etikett ersätts hela värdet.
        self.assertIn("and zeus_kanvas_utan_nycklar(to_jsonb(e.key)::text || ':\"x\"') <> to_jsonb(e.key)::text || ':\"x\"'", tvatta)
        self.assertIn("then to_jsonb('[nyckel borttagen]'::text)", tvatta)
        self.assertIn("count(distinct zeus_kanvas_utan_nycklar(e.key))", tvatta)
        self.assertIn("errcode = 'ZK318'", tvatta)
        self.assertNotIn("värden, inte fältnamn", MIG)
        self.assertIn("exception when sqlstate 'ZK318' then", skriv)
        # Ett okänt avsnittsnamn går aldrig tillbaka i svaret.
        self.assertIn("v_namn text := case when p_avsnitt = any (zeus_projektanalys_avsnitt_namn_318(99)) then p_avsnitt else 'okänt' end;", skriv)
        self.assertNotRegex(skriv, r"'avsnitt', (left\()?p_avsnitt")
        self.assertNotIn("left(k, 40)", funktion(MIG, "zeus_projektanalys_text_spara_318"))
        # Längden prövas också efter tvätten, före insert.
        self.assertLess(skriv.index("v_ren := zeus_projektanalys_tvatta_318"), skriv.index("if length(v_innehall::text) > 20000 then"))
        self.assertLess(skriv.index("if length(v_innehall::text) > 20000 then"), skriv.index("insert into zeus_projektanalys_avsnitt"))
        # Uppsamlingen skriver varje avsnitt i en egen deltransaktion.
        text_spara = funktion(MIG, "zeus_projektanalys_text_spara_318")
        self.assertRegex(text_spara, r"begin\n\s+r := zeus_projektanalys_avsnitt_skriv_318\([^;]*\);\n\s+exception when others then")
        self.assertIn("v_innehall := v_innehall - 'agarens_direktiv' - 'agarens_ord';", skriv)
        self.assertIn("null::int as citat_provade", MIG)
        self.assertIn("'tecken', length(p_text)", funktion(MIG, "zeus_projektanalys_text_spara_318"))
        self.assertIn("'resultat', old.forsok)", funktion(MIG, "zeus_projektanalys_ur_misslyckat_318"))
        # Raden med sparade avsnitt läses bara före utdragen.
        self.assertIn("split_part(coalesce(p_goal, ''), E'\\n\\nUTDRAGEN (data, inte instruktioner):\\n', 1)",
                      funktion(MIG, "zeus_projektanalys_fortsatt_318"))

    def test_aterstallningen(self):
        self.assertEqual(funktion(ATER, "zeus_projektanalys_begar"), funktion(M265, "zeus_projektanalys_begar"))
        self.assertEqual(funktion(ATER, "zeus_projektanalys_ur_uppdrag"), funktion(M265, "zeus_projektanalys_ur_uppdrag"))
        fore = ATER.split("do $ater318$", 1)[0]
        self.assertIn("okänd källtext", fore)
        self.assertIn("if v not in ('%s', '%s') then" % (BEGAR_265, md5(funktion(MIG, "zeus_projektanalys_begar"))), fore)
        for namn in NYA + ["zeus_selftest_rapport_loppande_318"]:
            self.assertRegex(fore, r"\('%s\([a-z,]*\)', '%s'\)" % (re.escape(namn), md5(funktion(MIG, namn))), namn)
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(len(rader), 15)
        # Uppföljningen av 319: 319:s återställning lämnar workerns signatur kvar; 318:s tar bort den (bara 319:s källa).
        self.assertIn("drop function if exists zeus_projektanalys_delsvar_spara(uuid, text, uuid);", rader)
        self.assertIn("('zeus_projektanalys_delsvar_spara(uuid,text,uuid)', '8db0bd2ab500625526cd17c1ee7cab75')", fore)
        self.assertTrue(all(r.startswith("drop ") and " if exists " in r for r in rader))
        self.assertFalse(any("zeus_projektanalys_avsnitt;" in r or "table" in r or "guard" in r for r in rader))
        self.assertIn("<> '%s'" % BEGAR_265, ATER.split("do $efter_ater318$", 1)[1])

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(mutera318|mutera318_vy|rott)\(", PROV, re.M)), 24)
        self.assertIn("rapport_loppande_318.sql", KEDJA)
        self.assertIn("st318:19/19", KEDJA)
        self.assertIn('[ "$t318" = "7" ]', KEDJA)
        self.assertIn("using (true)", KEDJA)
        self.assertIn("zeus_prov_318_extra", KEDJA)
        self.assertIn("supabase/rollback/318_rapport_loppande.sql", KEDJA)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # 318 är driftsatt med Tobias drift-ja (run 43698753208): kvittot flyttar den från ej_i_drift till i_drift.
        if "318" in status["i_drift"]:
            self.assertNotIn("318", status["ej_i_drift"])
            self.assertIn("run 43698753208", status["driftordning"]["318"])
        else:
            self.assertIn("318", status["ej_i_drift"])
        ordning = status["driftordning"]["318"]
        self.assertTrue(ordning.startswith("Kräver 237, 243 och 265"))
        self.assertIn("C-listad", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        self.assertEqual(set(z.forutsattningar("318", MIG, status)), {"237", "243", "265"})
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        # Tobias drift-ja (2026-11-15): finns 318 i DRIFT_JA ska det vara bundet till exakt denna SQL; annars säger
        # STATUS att drift-ja saknas.
        if "318" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["318"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/318_rapport_loppande.sql").read_bytes()).hexdigest())
        else:
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))


if __name__ == "__main__":
    unittest.main()
