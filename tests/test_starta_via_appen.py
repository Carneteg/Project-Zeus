"""240: databasen startar workflows via edge-funktionen zeus-starta-workflow och GitHub-appen, aldrig med Tobias token.

Beteendet prövas i zeus_selftest_starta_via_appen() (tests/db/selftest.sh, med mutationsprov) och i
supabase/functions/zeus-starta-workflow/starta_test.ts. Här: att migrationen, funktionen och registren hänger ihop."""
import json
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
MIG = REPO / "supabase" / "migrations"
FN = REPO / "supabase" / "functions" / "zeus-starta-workflow"
SQL = (MIG / "240_starta_via_appen.sql").read_text(encoding="utf-8")
CORE = (FN / "core.ts").read_text(encoding="utf-8")
INDEX = (FN / "index.ts").read_text(encoding="utf-8")


def funktion(namn, text=SQL):
    m = re.search(r"create or replace function " + namn + r"\(.*?\$\$(.*?)\$\$", text, re.S)
    assert m, namn
    return m.group(1)


class StartaViaAppen(unittest.TestCase):
    def test_vitlistan_ar_densamma_i_databasen_och_funktionen(self):
        ts = set(re.findall(r'"(zeus-[a-z-]+\.yml)": \[', CORE))
        sql = set(re.findall(r"'(zeus-[a-z-]+\.yml)'", funktion("zeus_starta_workflow")))
        self.assertEqual(ts, {"zeus-cloud-run.yml", "zeus-project-build.yml", "zeus-sjalvbygge.yml",
                              "zeus-agarbeslut.yml", "zeus-aterstall.yml"})
        self.assertEqual(sql, ts)
        # Exakt de workflows som 188/211 och 214 startar i dag.
        dagens = set(re.findall(r"'(zeus-[a-z-]+\.yml)'", funktion("zeus_moln_workflow",
                                                                  (MIG / "211_sjalvbygge.sql").read_text(encoding="utf-8"))))
        dagens |= set(re.findall(r"'(zeus-[a-z-]+\.yml)'", funktion("zeus_workflow_dispatch",
                                                                   (MIG / "214_start_utan_schema.sql").read_text(encoding="utf-8"))))
        self.assertEqual(dagens, ts)

    def test_adressen_pekar_pa_funktionen(self):
        self.assertIn("https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/" + FN.name, funktion("zeus_starta_workflow_url"))

    def test_ingen_ersatt_funktion_laser_nyckeln_eller_anropar_github(self):
        for namn in ("zeus_moln_dispatch", "zeus_agarbeslut_dispatch", "zeus_workflow_dispatch", "zeus_start_reserv",
                     "zeus_starta_workflow"):
            kropp = funktion(namn)
            with self.subTest(namn=namn):
                self.assertNotIn("zeus_github_dispatch", kropp)
                self.assertNotIn("decrypted_secret", kropp)
                self.assertNotIn("api.github.com", kropp)
                self.assertNotIn("Authorization", kropp)
                self.assertIn("-- 240:", kropp)
        for namn in ("zeus_moln_dispatch", "zeus_agarbeslut_dispatch", "zeus_workflow_dispatch"):
            self.assertIn("zeus_starta_workflow(", funktion(namn), namn)

    def test_vault_hemligheten_tas_inte_bort_och_inga_data_raderas(self):
        utan_test = SQL.split("-- ================================================================ 3. självtest")[0]
        self.assertNotRegex(utan_test.lower(), r"\b(drop table|truncate|delete from|vault\.secrets)\b")

    def test_miljon_ar_registrerad_och_bara_den(self):
        reg = json.loads((REPO / "contracts" / "installningar.json").read_text(encoding="utf-8"))
        tillatna = set(reg["infrastruktur_env"]["supabase/functions/" + FN.name])
        for f in FN.glob("*.ts"):
            if f.name.endswith("_test.ts"):
                continue
            used = set(re.findall(r'Deno\.env\.get\("([A-Z_]+)"\)', f.read_text(encoding="utf-8")))
            self.assertEqual(sorted(used - tillatna), [], f.name)
        self.assertEqual(tillatna, {"SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "ZEUS_BYGGARE_APP_ID", "ZEUS_BYGGARE_APP_KEY"})

    def test_ingen_webbsida_anropar_funktionen(self):
        access = json.loads((REPO / "contracts" / "sites-access.json").read_text(encoding="utf-8"))
        self.assertNotIn(FN.name, access.get("functions", {}))
        for sida in (REPO / "sites-admin").rglob("*"):
            if sida.is_file() and sida.suffix in (".js", ".mjs", ".html", ".ts"):
                self.assertNotIn(FN.name, sida.read_text(encoding="utf-8", errors="ignore"), str(sida))

    def test_funktionen_loser_biljetten_fore_github_och_ber_bara_om_actions(self):
        self.assertLess(CORE.index("losBiljett(d, start)"), CORE.index("installationstoken(d)"))
        self.assertIn('RATTIGHETER = Object.freeze({ actions: "write", metadata: "read" })', CORE)
        self.assertIn("repositories: [REPO_NAME]", CORE)
        self.assertIn("rpc/zeus_start_biljett_losa", CORE)
        self.assertIn("grant execute on function zeus_start_biljett_losa(uuid, text) to service_role;", SQL)
        self.assertNotIn("console.log(token", CORE)
        self.assertIn("verify_jwt = false", INDEX)

    def test_status(self):
        status = json.loads((MIG / "STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("240", status["ej_i_drift"])
        text = status["driftordning"]["240"]
        for del_ in ("zeus-starta-workflow", "ZEUS_BYGGARE_APP_ID", "ZEUS_BYGGARE_APP_KEY", "Actions: write",
                     "zeus_selftest_starta_via_appen", "återkallar"):
            self.assertIn(del_, text)
        self.assertLess(text.index("deployas"), text.index("migrationen"))


if __name__ == "__main__":
    unittest.main()
