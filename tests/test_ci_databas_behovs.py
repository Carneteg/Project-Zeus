"""Snabbspåret i CI (scripts/ci_databas_behovs.py och jobbet databas i kontrakt.yml)."""
from __future__ import annotations

import pathlib
import subprocess
import sys
import unittest

import yaml

REPO = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "scripts"))
import ci_databas_behovs as cdb  # noqa: E402


class Beslut(unittest.TestCase):
    def test_push_och_natt_kor_alltid_hela_kedjan(self):
        for h in ("push", "schedule", "", "workflow_dispatch"):
            with self.subTest(h=h):
                self.assertTrue(cdb.beslut(h, ["docs/zeus/AGARBESLUT.md"])[0])

    def test_oläsbar_eller_tom_diff_kor_hela_kedjan(self):
        self.assertTrue(cdb.beslut("pull_request", None)[0])
        self.assertTrue(cdb.beslut("pull_request", [])[0])

    def test_bara_sakra_filer_hoppar_over(self):
        filer = ["docs/zeus/RESERVATIONER.json", "docs/zeus/AGARBESLUT.md", "docs/zeus/overlamning/x.md",
                 "docs/LESSONS.md", "docs/reviews/MIGRATION-337-DRIFT-2026-11-23.md",
                 "supabase/migrations/STATUS.json", "supabase/migrations/DRIFT_JA.json",
                 "sites-admin/v3/src/js/50a-ideer.js", "sites-admin/v3/index.html", "admin/index.html",
                 "projektmall/index.html", "tests/vaxel-eval/cases.json"]
        kor, motiv = cdb.beslut("pull_request", filer)
        self.assertFalse(kor)
        self.assertIn("hoppas över", motiv)

    def test_en_fil_som_kedjan_laser_kor_hela_kedjan(self):
        for f in ("supabase/migrations/351_egen_repo_produktionsurl.sql", "supabase/rollback/351_x.sql",
                  "tests/db/selftest.sh", "scripts/isolerat_prov.py", "cloud/provision.py",
                  "docs/reviews/nightly-isolation-2026-11-15/a.sql", "docs/reviews/725-textlage-2026-11-13/candidate",
                  ".github/workflows/kontrakt.yml", "tests/test_contracts.py", "supabase/functions/vaxel/core.ts",
                  "scripts/ci_databas_behovs.py", "worker_v1_2.py", "docs/sql/x.sql"):
            with self.subTest(f=f):
                kor, motiv = cdb.beslut("pull_request", ["docs/zeus/AGARBESLUT.md", f])
                self.assertTrue(kor)
                self.assertIn(f, motiv)


class Workflow(unittest.TestCase):
    def setUp(self):
        self.jobb = yaml.safe_load((REPO / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8"))["jobs"]

    def test_databasjobbet_finns_kvar_med_samma_namn(self):
        """Kvalitetskvittot och auto-mergen kräver jobbet med exakt detta namn."""
        self.assertEqual(self.jobb["databas"]["name"], "Migrationer och självtester (Postgres 16 med Supabase-stubbar)")
        self.assertNotIn("if", self.jobb["databas"])

    def test_alla_dyra_steg_styrs_av_snabbsparet(self):
        steg = self.jobb["databas"]["steps"]
        idx = next(i for i, s in enumerate(steg) if s.get("id") == "vag")
        self.assertIn("ci_databas_behovs.py", steg[idx]["run"])
        self.assertEqual(steg[0]["with"]["fetch-depth"], 2)
        efter = [s for s in steg[idx + 1:]]
        self.assertTrue(any("selftest.sh" in s.get("run", "") for s in efter))
        for s in efter:
            self.assertEqual(s.get("if"), "steps.vag.outputs.databas == 'true'", s.get("name"))

    def test_ovriga_jobb_ar_orörda(self):
        for namn in ("python", "sites", "vaxel"):
            for s in self.jobb[namn]["steps"]:
                self.assertNotIn("vag", str(s.get("if", "")), (namn, s.get("name")))


class Skript(unittest.TestCase):
    def test_skriver_utdata_och_kor_hela_kedjan_utanfor_pull_request(self):
        import os
        import tempfile
        with tempfile.NamedTemporaryFile("r", suffix=".txt", delete=False) as f:
            ut = f.name
        try:
            env = dict(os.environ, GITHUB_EVENT_NAME="push", GITHUB_OUTPUT=ut)
            r = subprocess.run([sys.executable, "-I", str(REPO / "scripts/ci_databas_behovs.py")],
                               env=env, capture_output=True, text=True, check=True)
            self.assertIn("hela databaskedjan körs", r.stdout)
            self.assertEqual(pathlib.Path(ut).read_text(encoding="utf-8"), "databas=true\n")
        finally:
            os.unlink(ut)


if __name__ == "__main__":
    unittest.main()
