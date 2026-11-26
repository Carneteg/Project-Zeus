"""Databaskedjans regel i CI (scripts/ci_databas_behovs.py och jobbet databas i kontrakt.yml)."""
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
    """Regeln (Tobias 2026-11-26, punkt 1): kedjan körs på PR och push till main bara när ändringen rör det kedjan
    läser; natten kör alltid hela kedjan."""

    def test_natten_och_andra_handelser_kor_alltid_hela_kedjan(self):
        for h in ("schedule", "", "workflow_dispatch", "merge_group"):
            with self.subTest(h=h):
                self.assertTrue(cdb.beslut(h, ["docs/zeus/AGARBESLUT.md"])[0])

    def test_tom_eller_olasbar_andringslista_kor_hela_kedjan(self):
        for h in ("pull_request", "push"):
            with self.subTest(h=h):
                self.assertTrue(cdb.beslut(h, None)[0])
                self.assertTrue(cdb.beslut(h, [])[0])

    def test_databasfil_kor_pa_pr_och_push(self):
        for h in ("pull_request", "push"):
            for f in ("supabase/migrations/351_egen_repo_produktionsurl.sql", "supabase/rollback/351_x.sql",
                      "supabase/functions/vaxel/core.ts", "supabase/config.toml", "tests/db/selftest.sh",
                      "tests/db/725/probe.py", "tests/db/supabase_stubs.sql"):
                with self.subTest(h=h, f=f):
                    kor, motiv = cdb.beslut(h, ["docs/zeus/AGARBESLUT.md", f])
                    self.assertTrue(kor)
                    self.assertIn(f, motiv)

    def test_ren_webb_eller_dokumentandring_hoppar_over_pa_pr_och_push(self):
        filer = ["docs/zeus/RESERVATIONER.json", "docs/zeus/AGARBESLUT.md", "docs/zeus/overlamning/x.md",
                 "docs/LESSONS.md", "docs/reviews/MIGRATION-337-DRIFT-2026-11-23.md", "docs/plan/x.md",
                 "docs/reviews/annan-granskning.md", "supabase/migrations/STATUS.json",
                 "supabase/migrations/DRIFT_JA.json", "sites-admin/v3/src/js/50a-ideer.js", "sites-admin/v3/index.html",
                 "sites-admin/test-v3-puls.cjs", "admin/index.html", "projektmall/index.html", "README.md", "AGENTS.md"]
        for h in ("pull_request", "push"):
            with self.subTest(h=h):
                kor, motiv = cdb.beslut(h, filer)
                self.assertFalse(kor)
                self.assertIn("hoppas över", motiv)

    def test_moln_kontrakt_skript_och_python_prov_hoppar_over(self):
        for f in ("cloud/provision.py", "cloud/molnbygge.py", "cloud/test_workflow_secret_boundary.py",
                  "contracts/fordelning/agenter/x.json", "contracts/schema.json", "scripts/auto_merge.py",
                  "scripts/merge_vakt.py", "tests/test_contracts.py", "tests/test_auto_merge.py",
                  "tests/vaxel-eval/cases.json", "tests/uppdrag.test.mjs", "tests/fixtures/annan.json"):
            with self.subTest(f=f):
                self.assertFalse(cdb.beslut("pull_request", [f])[0], cdb.kategori(f))

    def test_verkliga_beroenden_utanfor_supabase_och_tests_db_kor(self):
        """Varje rad med fil:rad i DATABAS: det kedjan faktiskt läser."""
        for f in ("scripts/isolerat_prov.py", "scripts/zeus_drift_godkand.py", "scripts/ci_databas_behovs.py",
                  "tests/test_m3m4_scheduler_contract.py", "tests/fixtures/skyddade_sokvagar_237.json",
                  "tests/test_board_os.py", "cloud/project_context.py",
                  "docs/reviews/nightly-isolation-2026-11-15/midnight_probe.py",
                  "docs/reviews/nightly-isolation-2026-11-15/runner.sql",
                  "docs/reviews/725-textlage-2026-11-13/candidate",
                  "docs/reviews/COCKPIT-A-PLAN-GRINDAR-LASPROV-2026-11-12.sql", "docs/sql/x.sql",
                  "scripts/driftpaket/baslinjehinder_270.sql"):
            with self.subTest(f=f):
                kor, motiv = cdb.beslut("push", ["docs/zeus/AGARBESLUT.md", f])
                self.assertTrue(kor)
                self.assertIn(f, motiv)

    def test_andring_av_workflowen_sjalv_kor(self):
        for h in ("pull_request", "push"):
            with self.subTest(h=h):
                self.assertTrue(cdb.beslut(h, [".github/workflows/kontrakt.yml"])[0])

    def test_okand_eller_ny_toppnivamapp_och_rotfiler_kor(self):
        for f in ("nymapp/x.txt", "products/a.md", "vendor/axe/axe.min.js", ".github/workflows/zeus-quality.yml",
                  ".github/CODEOWNERS", "worker_v1_2.py", "safety_v2.py", "requirements-worker.txt", ".mcp.json",
                  "docsx/a.md", "Docs/a.md"):
            with self.subTest(f=f):
                kor, motiv = cdb.beslut("pull_request", ["docs/zeus/AGARBESLUT.md", f])
                self.assertTrue(kor)
                self.assertIn("okänd sökväg", motiv)


class Beroenden(unittest.TestCase):
    """Vakt mot en lista som glider: det tests/db pekar ut i repot ska köra kedjan."""

    def test_repo_sokvagar_i_tests_db_kor_kedjan(self):
        import re
        hittade = set()
        for p in (REPO / "tests" / "db").rglob("*"):
            if p.suffix not in (".sh", ".py") or not p.is_file():
                continue
            text = p.read_text(encoding="utf-8", errors="replace")
            hittade |= set(re.findall(r'\$REPO/([A-Za-z0-9_./-]+\.[a-z]+)', text))
            hittade |= {"scripts/%s.py" % m for m in re.findall(r"sys\.path\.insert\(0, 'scripts'\); import (\w+)", text)}
            hittade |= {"tests/%s.py" % m for m in re.findall(r"^\s*import (test_\w+)", text, re.M)}
            hittade |= set(re.findall(r"repo ?/ ?'(docs/[A-Za-z0-9_./-]+)'", text))
        self.assertIn("scripts/isolerat_prov.py", hittade)
        self.assertIn("tests/test_board_os.py", hittade)
        for f in sorted(hittade):
            with self.subTest(f=f):
                self.assertTrue(cdb.kategori(f)[0], f)

    def test_moduler_som_workern_laddar_kor_kedjan(self):
        """tests/test_board_os.py laddar worker_v1_2.py, som importerar rotmoduler och cloud.* på modulnivå."""
        import ast
        for p in sorted(REPO.glob("*.py")):
            self.assertTrue(cdb.kategori(p.name)[0], p.name)
            for n in ast.parse(p.read_text(encoding="utf-8")).body:
                if isinstance(n, ast.ImportFrom) and (n.module or "").startswith("cloud."):
                    f = n.module.replace(".", "/") + ".py"
                    with self.subTest(fil=p.name, modul=f):
                        self.assertTrue(cdb.kategori(f)[0], f)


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
            self.assertEqual(s.get("if"), "steps.vag.outputs.databas != 'false'", s.get("name"))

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
            self.assertIn("hela", r.stdout)
            self.assertEqual(pathlib.Path(ut).read_text(encoding="utf-8"), "databas=true\n")
        finally:
            os.unlink(ut)


def _git(cwd, *args):
    subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *args], cwd=cwd, check=True,
                   capture_output=True)


class RiktigDiff(unittest.TestCase):
    """Granskningen av 8e7e3805: B1 (omdöpning), M1 (saknad output), M2 (felväg) mot riktiga git-repon."""

    def setUp(self):
        import tempfile
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = self.tmp.name
        _git(self.repo, "init", "-q")
        for rel, text in (("supabase/migrations/351_x.sql", "select 1;\n" * 20), ("docs/zeus/a.md", "a\n")):
            p = pathlib.Path(self.repo, rel)
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text, encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "bas")

    def tearDown(self):
        self.tmp.cleanup()

    def kor(self, **env_extra):
        import os
        import tempfile
        with tempfile.NamedTemporaryFile("r", suffix=".txt", delete=False) as f:
            ut = f.name
        env = {k: v for k, v in os.environ.items() if not k.startswith("GITHUB_")}
        env.update({"GITHUB_EVENT_NAME": "pull_request", "GITHUB_OUTPUT": ut}, **env_extra)
        if env.get("GITHUB_OUTPUT") is None:
            env.pop("GITHUB_OUTPUT")
        r = subprocess.run([sys.executable, "-I", str(REPO / "scripts/ci_databas_behovs.py")], env=env, cwd=self.repo,
                           capture_output=True, text=True)
        try:
            return r, pathlib.Path(ut).read_text(encoding="utf-8")
        finally:
            os.unlink(ut)

    def test_b1_flytt_av_migration_in_i_saker_mapp_kor_kedjan(self):
        _git(self.repo, "mv", "supabase/migrations/351_x.sql", "docs/zeus/351_x.sql")
        _git(self.repo, "commit", "-q", "-m", "flytt")
        self.assertIn("supabase/migrations/351_x.sql", cdb.andrade_filer(self.repo))
        r, ut = self.kor()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(ut, "databas=true\n")

    def test_bara_sakra_filer_ger_false_och_en_notis(self):
        pathlib.Path(self.repo, "docs/zeus/ö.md").write_text("ö\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "doc")
        self.assertEqual(cdb.andrade_filer(self.repo), ["docs/zeus/ö.md"])
        r, ut = self.kor()
        self.assertEqual(ut, "databas=false\n")
        self.assertIn("::notice", r.stdout)

    def test_push_med_before_som_foralder_laser_diffen(self):
        pathlib.Path(self.repo, "docs/zeus/b.md").write_text("b\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "doc")
        fore = subprocess.run(["git", "rev-parse", "HEAD^1"], cwd=self.repo, capture_output=True, text=True,
                              check=True).stdout.strip()
        self.assertEqual(cdb.andrade_filer(self.repo, fore=fore), ["docs/zeus/b.md"])
        r, ut = self.kor(GITHUB_EVENT_NAME="push", BEFORE=fore)
        self.assertEqual(ut, "databas=false\n", r.stdout)

    def test_push_med_flera_commits_eller_okand_before_kor_kedjan(self):
        fore = subprocess.run(["git", "rev-parse", "HEAD"], cwd=self.repo, capture_output=True, text=True,
                              check=True).stdout.strip()
        for n in ("c", "d"):
            pathlib.Path(self.repo, f"docs/zeus/{n}.md").write_text(n, encoding="utf-8")
            _git(self.repo, "add", "-A")
            _git(self.repo, "commit", "-q", "-m", n)
        for before in (fore, "", "0" * 40, "inte-en-sha"):
            with self.subTest(before=before):
                self.assertIsNone(cdb.andrade_filer(self.repo, fore=before))
                r, ut = self.kor(GITHUB_EVENT_NAME="push", BEFORE=before)
                self.assertEqual(ut, "databas=true\n", r.stdout)

    def test_push_med_migration_kor_kedjan(self):
        pathlib.Path(self.repo, "supabase/migrations/352_y.sql").write_text("select 2;\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "mig")
        fore = subprocess.run(["git", "rev-parse", "HEAD^1"], cwd=self.repo, capture_output=True, text=True,
                              check=True).stdout.strip()
        r, ut = self.kor(GITHUB_EVENT_NAME="push", BEFORE=fore)
        self.assertEqual(ut, "databas=true\n", r.stdout)

    def test_m2_saknad_bas_kor_kedjan(self):
        import tempfile
        with tempfile.TemporaryDirectory() as ny:
            _git(ny, "init", "-q")
            pathlib.Path(ny, "docs").mkdir()
            pathlib.Path(ny, "docs/x.md").write_text("x\n", encoding="utf-8")
            _git(ny, "add", "-A")
            _git(ny, "commit", "-q", "-m", "ensam")
            self.assertIsNone(cdb.andrade_filer(ny))

    def test_m1_saknad_output_i_actions_faller_synligt(self):
        import os
        env = {k: v for k, v in os.environ.items() if not k.startswith("GITHUB_")}
        env.update({"GITHUB_EVENT_NAME": "push", "GITHUB_ACTIONS": "true"})
        r = subprocess.run([sys.executable, "-I", str(REPO / "scripts/ci_databas_behovs.py")], env=env, cwd=self.repo,
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)

    def test_m3_skriptet_ar_c_listat_i_mergevakten(self):
        import importlib.util
        spec = importlib.util.spec_from_file_location("merge_vakt", REPO / "scripts" / "merge_vakt.py")
        mv = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mv)
        self.assertIn("scripts/ci_databas_behovs.py", mv.C_FILER)
        self.assertIn("scripts/ci_databas_behovs.py", mv.EGEN_KOD_FILER)


if __name__ == "__main__":
    unittest.main()
