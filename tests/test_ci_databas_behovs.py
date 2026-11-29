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
        filer = ["docs/zeus/RESERVATIONER.json", "docs/zeus/reservationer/uppdrag/claude-x-20261129.json",
                 "docs/zeus/reservationer/migrationer/374.json", "docs/zeus/AGARBESLUT.md", "docs/zeus/overlamning/x.md",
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


NAMN = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
SELFTEST = REPO / "tests" / "db" / "selftest.sh"


def _slutprov(text):
    """SLUTPROV i tests/db/selftest.sh som [(prov, del)]."""
    import re
    rad = re.search(r'^SLUTPROV="([^"]*)"$', text, re.M).group(1)
    return [tuple(p.split(":")) for p in rad.split()]


def _utfall(steg, vag, behovs, delar):
    """Kör det samlande jobbets steg som i Actions (bash -e) med givna utfall; ger slutstatus."""
    import os
    env = dict(os.environ, VAG=vag, BEHOVS=behovs, DELAR=delar)
    return subprocess.run(["bash", "-e", "-c", steg["run"]], env=env, capture_output=True, text=True).returncode


class Workflow(unittest.TestCase):
    def setUp(self):
        self.jobb = yaml.safe_load((REPO / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8"))["jobs"]

    def test_databasjobbet_finns_kvar_med_samma_namn(self):
        """Kvalitetskvittot, auto-mergen och branch protection kräver jobbet med exakt detta namn. Det får aldrig
        hoppas över: always() gör att det körs också när en del är röd, avbruten eller överhoppad."""
        db = self.jobb["databas"]
        self.assertEqual(db["name"], NAMN)
        self.assertEqual(db["if"], "always()")
        self.assertEqual(db["needs"], ["databasvag", "databasdel"])
        self.assertNotIn("strategy", db)
        self.assertEqual([k for k, j in self.jobb.items() if j["name"] == NAMN], ["databas"])

    def test_samlande_jobbet_ar_gront_bara_nar_alla_delar_ar_grona_eller_kedjan_inte_behovs(self):
        (steg,) = self.jobb["databas"]["steps"]
        self.assertEqual(steg["env"], {"VAG": "${{ needs.databasvag.result }}",
                                       "BEHOVS": "${{ needs.databasvag.outputs.databas }}",
                                       "DELAR": "${{ needs.databasdel.result }}"})
        self.assertNotIn("if", steg)
        self.assertNotIn("continue-on-error", steg)
        self.assertEqual(_utfall(steg, "success", "true", "success"), 0)
        self.assertEqual(_utfall(steg, "success", "false", "skipped"), 0)
        utfall = ("success", "failure", "cancelled", "skipped", "")
        for vag in utfall:
            for behovs in ("true", "false", "", "TRUE"):
                for delar in utfall:
                    if (vag, behovs, delar) in (("success", "true", "success"), ("success", "false", "skipped")):
                        continue
                    with self.subTest(vag=vag, behovs=behovs, delar=delar):
                        self.assertEqual(_utfall(steg, vag, behovs, delar), 1)

    def test_snabbsparet_avgor_om_delarna_kors(self):
        vag = self.jobb["databasvag"]
        self.assertNotIn("if", vag)
        self.assertNotIn("needs", vag)
        self.assertEqual(vag["outputs"], {"databas": "${{ steps.vag.outputs.databas }}"})
        self.assertEqual(vag["steps"][0]["with"]["fetch-depth"], 2)
        self.assertIs(vag["steps"][0]["with"]["persist-credentials"], False)
        (steg,) = [s for s in vag["steps"] if s.get("id") == "vag"]
        self.assertIn("ci_databas_behovs.py", steg["run"])
        self.assertEqual(steg["env"], {"BEFORE": "${{ github.event.before }}"})
        delar = self.jobb["databasdel"]
        self.assertEqual(delar["needs"], "databasvag")
        self.assertEqual(delar["if"], "needs.databasvag.outputs.databas != 'false'")

    def test_varje_del_kor_selftest_med_sin_del_och_inget_steg_far_falla_tyst(self):
        delar = self.jobb["databasdel"]
        self.assertIs(delar["strategy"]["fail-fast"], False)
        self.assertLessEqual(delar["timeout-minutes"], 75)
        self.assertNotIn("continue-on-error", delar)
        korningar = [(s["run"], s.get("if")) for s in delar["steps"] if s.get("run", "").startswith("sh ")]
        self.assertEqual(korningar, [("sh tests/db/selftest.sh", None),
                                     ("sh tests/db/samtidighet_099.sh", "matrix.del == 'bas'"),
                                     ("sh tests/db/larande_kontroll.sh", "matrix.del == 'bas'"),
                                     ("sh tests/db/budget_5000_parallel.sh", "matrix.del == 'bas'")])
        (selftest,) = [s for s in delar["steps"] if s.get("run") == "sh tests/db/selftest.sh"]
        self.assertEqual(selftest["env"]["SELFTEST_DEL"], "${{ matrix.del }}")
        for s in delar["steps"]:
            self.assertNotIn("continue-on-error", s, s.get("name"))
            self.assertIn(s.get("if"), (None, "matrix.del == 'bas'"), s.get("name"))
        checkout = [s for s in delar["steps"] if s.get("uses", "").startswith("actions/checkout@")]
        self.assertEqual(len(checkout), 1)
        self.assertIs(checkout[0]["with"]["persist-credentials"], False)

    def test_ovriga_jobb_ar_orörda(self):
        for namn in ("python", "sites", "vaxel"):
            self.assertNotIn("needs", self.jobb[namn])
            for s in self.jobb[namn]["steps"]:
                self.assertNotIn("vag", str(s.get("if", "")), (namn, s.get("name")))


class Delning(unittest.TestCase):
    """Matrisen i kontrakt.yml och delningen i tests/db/selftest.sh täcker tillsammans exakt samma prov som en hel
    körning (SELFTEST_DEL osatt): basen och de parallella blocken i delen bas, varje slutprov i exakt en slutdel."""

    def setUp(self):
        self.text = SELFTEST.read_text(encoding="utf-8")
        self.jobb = yaml.safe_load((REPO / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8"))["jobs"]
        self.slut = self.text[self.text.index("\nparallella_klara\n"):]

    def test_matrisen_ar_bas_och_varje_slutdel_en_gang(self):
        prov = _slutprov(self.text)
        delar = sorted({d for _, d in prov})
        self.assertEqual(delar, [str(i) for i in range(1, len(delar) + 1)])
        matris = self.jobb["databasdel"]["strategy"]["matrix"]
        self.assertEqual(list(matris), ["del"])
        self.assertEqual(matris["del"], ["bas"] + ["slut-" + d for d in delar])

    def test_varje_slutprov_star_i_exakt_en_del(self):
        import re
        prov = _slutprov(self.text)
        namn = [n for n, _ in prov]
        self.assertEqual(len(namn), len(set(namn)))
        for n, d in prov:
            self.assertRegex(n, r"^\d{3}$")
            self.assertRegex(d, r"^[1-9]$")
        block = re.findall(r"^if hoppa (\d{3}); then :; elif ", self.slut, re.M)
        self.assertEqual(sorted(block), sorted(namn))
        self.assertEqual(len(block), len(set(block)))
        # hoppa används bara så, och aldrig före slutproven.
        self.assertEqual(len(re.findall(r"\bhoppa \d", self.text)), len(block))

    def test_varje_provskript_efter_de_parallella_blocken_hor_till_ett_slutprov(self):
        """Ett nytt prov som läggs sist utan "if hoppa NNN" skulle köras i alla slutdelar, eller i ingen om det läggs
        efter en exit. Varje sats som kör ett skript ska därför börja med hoppa, och numret ska vara skriptets."""
        import re
        satser = re.split(r"\n(?=if )", self.slut)
        skript = 0
        for s in satser:
            kod = "\n".join(r for r in s.split("\n") if not r.lstrip().startswith("#"))
            for fil in re.findall(r'sh "\$DIR/([A-Za-z0-9_]+)\.sh"', kod):
                skript += 1
                m = re.match(r"if hoppa (\d{3}); then :; elif ", kod)
                self.assertIsNotNone(m, fil)
                self.assertTrue(fil.endswith("_" + m.group(1)), fil)
                self.assertEqual(len(re.findall(r'sh "\$DIR/', kod)), 1, fil)
        self.assertEqual(skript, len(_slutprov(self.text)))
        for rad in self.slut.split("\n"):
            if not rad.lstrip().startswith("#"):
                self.assertNotRegex(rad, r"\b(psql|\$Q|python3)\b.*\$DIR", rad)

    def test_de_parallella_blocken_kors_i_alla_och_bas_och_bara_dar(self):
        villkor = 'if [ "$DEL" = alla ] || [ "$DEL" = bas ]; then\nPAR=$(mktemp -d)\n'
        self.assertEqual(self.text.count(villkor), 1)
        mellan = self.text[self.text.index(villkor):self.text.index("\nparallella_klara\n")]
        self.assertEqual(mellan.count(') >"$PAR/'), 5)
        self.assertEqual(self.text.count(') >"$PAR/'), 5)
        efter = self.slut.split("\n")[2:4]
        self.assertEqual(efter[0], "fi")
        self.assertTrue(efter[1].startswith('if [ "$DEL" = bas ]; then '), efter[1])
        self.assertIn("exit $fail; fi", efter[1])
        # Ingen annan kod väljs bort per del: DEL läses bara i huvudet, vid 271:s kopia, kring blocken och i slutet.
        rader = [r for r in self.text.split("\n") if "$DEL" in r and not r.lstrip().startswith("#")]
        self.assertEqual(len(rader), 10, rader)

    def test_okand_del_och_dubbelt_prov_stoppar_fore_databasen(self):
        import os
        import tempfile
        env = {k: v for k, v in os.environ.items() if not k.startswith("PG")}
        env["PGHOST"] = "/finns-inte"
        for d in ("slut-9", "slut-", "slut-1x", "allt", "Bas", "slut-0"):
            with self.subTest(d=d):
                r = subprocess.run(["sh", str(SELFTEST)], env=dict(env, SELFTEST_DEL=d), capture_output=True, text=True)
                self.assertEqual(r.returncode, 2, r.stderr)
                self.assertIn("okänd del", r.stderr)
        with tempfile.TemporaryDirectory() as tmp:
            kopia = pathlib.Path(tmp, "selftest.sh")
            kopia.write_text(self.text.replace('SLUTPROV="332:4 ', 'SLUTPROV="332:4 332:1 ', 1), encoding="utf-8")
            self.assertNotEqual(kopia.read_text(encoding="utf-8"), self.text)
            r = subprocess.run(["sh", str(kopia)], env=dict(env, SELFTEST_DEL="bas"), capture_output=True, text=True)
            self.assertEqual(r.returncode, 2, r.stderr)
            self.assertIn("står i mer än en del: 332", r.stderr)

    def test_hoppa_valjer_ratt_prov_per_del_och_faller_pa_okant_prov(self):
        """Funktionen hoppa och slutkontrollen, körda som de står i selftest.sh men utan databas: för varje del
        räknas vilka slutprov som skulle köras. Unionen över slutdelarna är alla prov, utan överlapp, och lika med alla."""
        import re
        huvud = self.text[self.text.index("SLUTPROV="):self.text.index('parallella=""')]
        slutkontroll = self.text[self.text.index("# Delning: varje slutprov i SLUTPROV ska ha ett block ovan"):]
        block = re.findall(r"^if hoppa (\d{3}); then :; elif ", self.slut, re.M)

        def kor(delnamn, hoppor, huvud=huvud):
            skript = "set -eu\nfail=0\n" + huvud + "".join("if hoppa %s; then :; fi\n" % n for n in hoppor) \
                + 'if [ "$DEL" = bas ]; then exit $fail; fi\n' + slutkontroll
            import os
            r = subprocess.run(["sh", "-c", skript], env=dict(os.environ, SELFTEST_DEL=delnamn), capture_output=True,
                               text=True)
            m = re.search(r"körde slutproven:((?: \d{3})*) \((\d+) av (\d+)\)", r.stdout)
            return r, (m.group(1).split() if m else None)

        alla = [n for n, _ in _slutprov(self.text)]
        r, korda = kor("alla", block)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(korda, block)
        union = []
        for d in sorted({d for _, d in _slutprov(self.text)}):
            r, korda = kor("slut-" + d, block)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(korda, [n for n in block if (n, d) in _slutprov(self.text)])
            self.assertTrue(korda)
            union += korda
        self.assertEqual(sorted(union), sorted(alla))
        self.assertEqual(len(union), len(set(union)))
        # Ett block utan rad i SLUTPROV körs i varje del och ger rött; en rad utan block ger rött.
        for d in ("alla", "slut-1", "slut-2"):
            r, korda = kor(d, block + ["999"])
            self.assertEqual(r.returncode, 1, d)
            self.assertIn("999", korda)
            self.assertIn("slutprov 999 står inte i SLUTPROV", r.stderr)
            r, _ = kor(d, block[1:])
            self.assertEqual(r.returncode, 1, d)
            self.assertIn("slutprov %s står i SLUTPROV men har inget block" % block[0], r.stderr)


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
