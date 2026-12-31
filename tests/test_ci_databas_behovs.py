"""Databaskedjans regel i CI (scripts/ci_databas_behovs.py och jobbet databas i kontrakt.yml)."""
from __future__ import annotations

import pathlib
import subprocess
import sys
import unittest
from unittest import mock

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
                 "sites-admin/test-v3-puls.cjs", "admin/index.html", "projektmall/index.html", "projektmallar/supabase-app/app.js", "projektmallar/mallar.json",
                 "README.md", "AGENTS.md",
                 ".gitignore", "sites-admin/.gitignore"]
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

    def test_vantande_driftordning_hoppar_over_men_migrationen_kor(self):
        """supabase/migrations/vantar/NNN.json (scripts/migrationsstatus.py) läses inte av kedjan, som STATUS.json;
        en migration bredvid kör kedjan som förut."""
        self.assertFalse(cdb.beslut("pull_request", ["supabase/migrations/vantar/437.json"])[0])
        self.assertTrue(cdb.beslut("pull_request", ["supabase/migrations/vantar/437.json",
                                                    "supabase/migrations/437_x.sql"])[0])
        self.assertTrue(cdb.kategori("supabase/migrations/vantarx.json")[0])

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
                  "docsx/a.md", "Docs/a.md", ".gitattributes", ".gitignore.bak", "x/.gitignore", ".gitignorex"):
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
                if not isinstance(n, ast.ImportFrom):
                    continue
                module = n.module or ""
                if module == "cloud":
                    modules = [f"cloud.{alias.name}" for alias in n.names]
                elif module.startswith("cloud."):
                    modules = [module]
                else:
                    continue
                for imported in modules:
                    f = imported.replace(".", "/") + ".py"
                    with self.subTest(fil=p.name, modul=f):
                        self.assertTrue(cdb.kategori(f)[0], f)


NAMN = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
SELFTEST = REPO / "tests" / "db" / "selftest.sh"


def _slutprov(text):
    """SLUTPROV i tests/db/selftest.sh som [(prov, del)]."""
    import re
    rad = re.search(r'^SLUTPROV="([^"]*)"$', text, re.M).group(1)
    return [tuple(p.split(":")) for p in rad.split()]


def _underdel(text):
    """UNDERDEL i tests/db/selftest.sh som [(prov, bokstav)]."""
    import re
    rad = re.search(r'^UNDERDEL="([^"]*)"$', text, re.M).group(1)
    return [tuple(p.split(":")) for p in rad.split()]


TRAD = "a" * 40


def _kor_steg(steg, vag, behovs, delar, trad=TRAD, bevis="", korning="4711"):
    """Kör det samlande jobbets steg som i Actions (bash -e) med givna utfall."""
    import os
    env = dict(os.environ, VAG=vag, BEHOVS=behovs, DELAR=delar, TRAD=trad, BEVIS=bevis, KORNING=korning)
    return subprocess.run(["bash", "-e", "-c", steg["run"]], env=env, capture_output=True, text=True)


def _utfall(steg, vag, behovs, delar, **kw):
    return _kor_steg(steg, vag, behovs, delar, **kw).returncode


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
        """Invarianten (Z0 punkt 2): grönt bara när alla delar kördes och är gröna, när kedjan inte behövdes, eller när
        samma träd redan var grönt (redan med ett körnings-id). vantar, avbrutet och allt annat är rött."""
        (steg,) = self.jobb["databas"]["steps"]
        self.assertEqual(steg["env"], {"VAG": "${{ needs.databasvag.result }}",
                                       "BEHOVS": "${{ needs.databasvag.outputs.databas }}",
                                       "TRAD": "${{ needs.databasvag.outputs.trad }}",
                                       "BEVIS": "${{ needs.databasvag.outputs.bevis }}",
                                       "DELAR": "${{ needs.databasdel.result }}",
                                       "KORNING": "${{ github.run_id }}"})
        self.assertNotIn("if", steg)
        self.assertNotIn("continue-on-error", steg)
        self.assertEqual(_utfall(steg, "success", "true", "success"), 0)
        self.assertEqual(_utfall(steg, "success", "false", "skipped"), 0)
        self.assertEqual(_utfall(steg, "success", "redan", "skipped", bevis="123"), 0)
        utfall = ("success", "failure", "cancelled", "skipped", "")
        for vag in utfall:
            for behovs in ("true", "false", "redan", "vantar", "", "TRUE", "Redan"):
                for delar in utfall:
                    for bevis in ("123", "", "12a", "1\n2"):
                        gron = (vag, behovs, delar) in (("success", "true", "success"), ("success", "false", "skipped")) \
                            or ((vag, behovs, delar) == ("success", "redan", "skipped") and bevis == "123")
                        with self.subTest(vag=vag, behovs=behovs, delar=delar, bevis=bevis):
                            self.assertEqual(_utfall(steg, vag, behovs, delar, bevis=bevis), 0 if gron else 1)

    def test_vantar_och_avbrutet_ar_roda_med_lasbar_orsak(self):
        (steg,) = self.jobb["databas"]["steps"]
        r = _kor_steg(steg, "success", "vantar", "skipped")
        self.assertEqual(r.returncode, 1)
        self.assertIn("::error title=Databaskedjan väntar på klar-for-merge::", r.stdout)
        self.assertIn("Inget prov har körts eller fallit", r.stdout)
        for vag, delar in (("success", "cancelled"), ("cancelled", "skipped"), ("cancelled", "cancelled")):
            r = _kor_steg(steg, vag, "true", delar)
            self.assertEqual(r.returncode, 1)
            self.assertIn("::error title=Databaskedjan avbruten::", r.stdout)
            self.assertIn("nyare push", r.stdout)
        r = _kor_steg(steg, "success", "true", "failure")
        self.assertEqual(r.returncode, 1)
        self.assertIn("::error title=Databaskedjan::Grunden eller en del av databaskedjan är röd", r.stdout)

    def test_gron_notis_bara_nar_delarna_kordes(self):
        """Notisen är beviset som en senare körning läser; den får bara finnas när alla delar kördes gröna."""
        (steg,) = self.jobb["databas"]["steps"]
        r = _kor_steg(steg, "success", "true", "success")
        self.assertEqual(r.returncode, 0)
        rader = [x for x in r.stdout.splitlines() if x.startswith("::notice title=Databaskedjan grön::")]
        self.assertEqual(rader, ["::notice title=Databaskedjan grön::träd %s, körning 4711" % TRAD])
        m = cdb.GRON_TEXT.fullmatch(rader[0].split("::", 2)[2])
        self.assertEqual(m.groups(), (TRAD, "4711"))
        for args, kw in ((("success", "false", "skipped"), {}), (("success", "redan", "skipped"), {"bevis": "9"}),
                         (("success", "vantar", "skipped"), {}), (("success", "true", "failure"), {}),
                         (("success", "true", "cancelled"), {})):
            with self.subTest(args=args):
                self.assertNotIn("Databaskedjan grön", _kor_steg(steg, *args, **kw).stdout)
        for trad in ("", "A" * 40, "a" * 39, TRAD + "\n::notice title=Databaskedjan grön::träd " + "b" * 40):
            with self.subTest(trad=trad):
                r = _kor_steg(steg, "success", "true", "success", trad=trad)
                self.assertEqual(r.returncode, 0)
                self.assertNotIn("Databaskedjan grön", r.stdout)

    def test_snabbsparet_avgor_om_delarna_kors(self):
        vag = self.jobb["databasvag"]
        self.assertNotIn("if", vag)
        self.assertNotIn("needs", vag)
        self.assertEqual(vag["outputs"], {"databas": "${{ steps.vag.outputs.databas }}",
                                          "trad": "${{ steps.vag.outputs.trad }}",
                                          "bevis": "${{ steps.vag.outputs.bevis }}"})
        self.assertEqual(vag["steps"][0]["with"]["fetch-depth"], 2)
        self.assertIs(vag["steps"][0]["with"]["persist-credentials"], False)
        (steg,) = [s for s in vag["steps"] if s.get("id") == "vag"]
        self.assertIn("ci_databas_behovs.py", steg["run"])
        self.assertEqual(steg["env"], {"BEFORE": "${{ github.event.before }}",
                                       "PR_HEAD": "${{ github.event.pull_request.head.sha }}",
                                       "SATT_ETIKETT": "${{ github.event.action == 'labeled' && "
                                                       "github.event.label.name || '' }}",
                                       "PR_NR": "${{ github.event.pull_request.number }}",
                                       "PR_REF": "${{ github.event.pull_request.head.ref }}",
                                       "GH_TOKEN": "${{ github.token }}"})
        # pull-requests (2026-12-08): utan den hittar push till main aldrig PR:en och därmed aldrig beviset.
        self.assertEqual(vag["permissions"], {"contents": "read", "actions": "read", "checks": "read",
                                              "pull-requests": "read"})
        self.assertEqual(set(vag["outputs"]), {"databas", "trad", "bevis"})
        delar = self.jobb["databasdel"]
        self.assertEqual(delar["needs"], ["databasvag", "databasgrund"])
        # Basbilden (Tobias 2026-12-08): grunden byggs från tom databas i samma körning och återställs i delarna.
        grund = self.jobb["databasgrund"]
        self.assertEqual((grund["name"], grund["needs"], grund["if"]),
                         ("Databaskedjan, grund", "databasvag", "needs.databasvag.outputs.databas == 'true'"))
        (bygg,) = [s for s in grund["steps"] if s.get("run") == "sh tests/db/selftest.sh"]
        self.assertEqual(bygg["env"]["SELFTEST_DEL"], "grund")
        (upp,) = [s for s in grund["steps"] if "upload-artifact" in s.get("uses", "")]
        (ned,) = [s for s in delar["steps"] if "download-artifact" in s.get("uses", "")]
        self.assertEqual(upp["with"]["name"], ned["with"]["name"])
        self.assertEqual(upp["with"]["path"], bygg["env"]["SELFTEST_BASBILD"])
        (kor,) = [s for s in delar["steps"] if s.get("run") == "sh tests/db/selftest.sh"]
        self.assertEqual(kor["env"]["SELFTEST_BASBILD"], ned["with"]["path"])
        for s in (upp, ned):
            self.assertRegex(s["uses"], r"@[0-9a-f]{40}$")
        self.assertEqual(delar["if"], "needs.databasvag.outputs.databas == 'true'")

    def test_varje_del_kor_selftest_med_sin_del_och_inget_steg_far_falla_tyst(self):
        delar = self.jobb["databasdel"]
        self.assertIs(delar["strategy"]["fail-fast"], False)
        self.assertLessEqual(delar["timeout-minutes"], 180)
        self.assertNotIn("continue-on-error", delar)
        korningar = [(s["run"], s.get("if")) for s in delar["steps"] if s.get("run", "").startswith("sh ")]
        self.assertEqual(korningar, [("sh tests/db/selftest.sh", None),
                                     ("sh tests/db/samtidighet_099.sh", "matrix.del == 'bas'"),
                                     ("sh tests/db/larande_kontroll.sh", "matrix.del == 'bas'"),
                                     ("sh tests/db/budget_5000_parallel.sh", "matrix.del == 'bas'")])
        (selftest,) = [s for s in delar["steps"] if s.get("run") == "sh tests/db/selftest.sh"]
        self.assertEqual(selftest["env"]["SELFTEST_DEL"], "${{ matrix.del }}")
        (g0_mandat,) = [s for s in delar["steps"] if s.get("run") == "bash scripts/g0_mandat.sh"]
        self.assertEqual(g0_mandat.get("if"), "matrix.del == 'slut-1a'")
        self.assertLess(delar["steps"].index(g0_mandat), delar["steps"].index(selftest))
        for s in delar["steps"]:
            self.assertNotIn("continue-on-error", s, s.get("name"))
            if s is not g0_mandat:
                self.assertIn(s.get("if"), (None, "matrix.del == 'bas'"), s.get("name"))
        checkout = [s for s in delar["steps"] if s.get("uses", "").startswith("actions/checkout@")]
        self.assertEqual(len(checkout), 1)
        self.assertIs(checkout[0]["with"]["persist-credentials"], False)

    def test_namnen_i_skriptet_ar_workflowens(self):
        self.assertEqual(cdb.NAMN, self.jobb["databas"]["name"])
        self.assertEqual(cdb.NAMN, NAMN)
        self.assertEqual(list(cdb.DELAR), self.jobb["databasdel"]["strategy"]["matrix"]["del"])
        self.assertEqual(cdb.DELNAMN.replace("%s", "${{ matrix.del }}"), self.jobb["databasdel"]["name"])
        self.assertTrue((REPO / cdb.WORKFLOW).is_file())
        self.assertIn("title=%s::" % cdb.GRON_TITEL, self.jobb["databas"]["steps"][0]["run"])

    def test_pull_request_med_labeled_och_ko_for_andra_etiketter(self):
        wf = yaml.safe_load((REPO / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8"))
        on = wf[True]  # PyYAML läser nyckeln on som True
        self.assertEqual(on["pull_request"], {"types": ["opened", "synchronize", "reopened", "labeled"]})
        self.assertEqual(on["push"], {"branches": ["main"]})
        self.assertEqual(wf["concurrency"]["cancel-in-progress"],
                         "${{ github.event_name == 'pull_request' && (github.event.action != 'labeled' || "
                         "github.event.label.name == 'klar-for-merge') }}")
        self.assertEqual(cdb.ETIKETT, "klar-for-merge")
        # Bara databasvag får mer än läsrätt till innehållet, och bara läsrätt.
        self.assertEqual(wf["permissions"], {"contents": "read"})
        for namn, j in wf["jobs"].items():
            if namn != "databasvag":
                self.assertNotIn("permissions", j, namn)
        text = (REPO / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8")
        self.assertEqual(text.count("github.token"), 1)
        self.assertNotIn("secrets.", text)

    def test_m1_provet_star_i_klientlistan(self):
        """Det enda provet som renderar Roadmap-fliken med uppdragsrader (Z0 punkt 5)."""
        (steg,) = [s for s in self.jobb["sites"]["steps"] if s.get("name") == "Kommandobryggans klienttester"]
        self.assertIn("node sites-admin/test-v3-omradesflikar-m1.cjs\n", steg["run"])
        self.assertTrue((REPO / "sites-admin/test-v3-omradesflikar-m1.cjs").is_file())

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
        self.assertEqual(matris["del"], ["bas"] + ["slut-" + d + b for d in delar for b in "ab"])
        # Beviset (cdb.DELAR) kräver var och en av de nio delarna grön; ingen del får stå två gånger.
        self.assertEqual(len(set(cdb.DELAR)), 9)
        self.assertEqual(list(cdb.DELAR), matris["del"])

    def test_underdel_har_samma_prov_som_slutprov_en_gang_var(self):
        under = _underdel(self.text)
        self.assertEqual([n for n, _ in under], [n for n, _ in _slutprov(self.text)])
        self.assertEqual({b for _, b in under}, set("ab"))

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
        # Lägeskontrollens 17 fall har en egen tom databas och körs en gång i matrisen.
        lage = 'sh "$DIR/baslinje_lageskontroll.sh"'
        self.assertEqual(self.text.count(lage), 1)
        self.assertIn(f'if [ "$DEL" = alla ] || [ "$DEL" = bas ] || [ "$DEL" = grund ]; then\n  {lage}\nfi', self.text)
        # DEL läses i huvudet, vid basbilden (4: alla bygger alltid själv, grund kräver en katalog, återställning utom
        # i grund, sparande i grund), vid lägeskontrollen, vid 271:s kopia, kring blocken och i slutet.
        rader = [r for r in self.text.split("\n") if "$DEL" in r and not r.lstrip().startswith("#")]
        self.assertEqual(len(rader), 14, rader)

    def test_okand_del_och_dubbelt_prov_stoppar_fore_databasen(self):
        import os
        import re
        import tempfile
        env = {k: v for k, v in os.environ.items() if not k.startswith("PG")}
        env["PGHOST"] = "/finns-inte"
        for d in ("slut-9", "slut-9a", "slut-", "slut-a", "slut-1x", "slut-1c", "slut-1d", "slut-1ab", "slut-11", "slut-1A", "allt",
                  "Bas", "slut-0", "slut-*", "slut-?a"):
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
        # UNDERDEL: ett prov som saknas, står två gånger, är okänt eller har fel bokstav stoppar i varje del.
        forsta = re.search(r'^UNDERDEL="(332:[ab]) ', self.text, re.M).group(1)
        for ny, fel in (("", "en gång var: 332"), (forsta + " " + forsta + " ", "en gång var: 332"),
                        (forsta + " 999:a ", "en gång var: 999"),
                        (forsta + " 999:a 999:a ", "en gång var: 999"), ("332:c ", "prov:b: 332:c"), ("332: ", "prov:b: 332:")):
            for d in ("alla", "bas", "slut-1", "slut-1a"):
                with self.subTest(ny=ny, d=d), tempfile.TemporaryDirectory() as tmp:
                    kopia = pathlib.Path(tmp, "selftest.sh")
                    kopia.write_text(self.text.replace('UNDERDEL="%s ' % forsta, 'UNDERDEL="' + ny, 1), encoding="utf-8")
                    r = subprocess.run(["sh", str(kopia)], env=dict(env, SELFTEST_DEL=d), capture_output=True, text=True)
                    self.assertEqual(r.returncode, 2, r.stderr)
                    self.assertIn(fel, r.stderr)
        # Basbilden: grund utan katalog stoppar före databasen, och en del med en ofullständig basbild stoppar innan
        # något återställs (aldrig en tyst egen bas i stället).
        r = subprocess.run(["sh", str(SELFTEST)], env=dict(env, SELFTEST_DEL="grund"), capture_output=True, text=True)
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertIn("kräver SELFTEST_BASBILD", r.stderr)
        with tempfile.TemporaryDirectory() as tmp:
            pathlib.Path(tmp, "kluster.sql").write_text("select 1;\n", encoding="utf-8")
            for d in ("bas", "slut-1", "slut-1a", "slut-4b"):
                r = subprocess.run(["sh", str(SELFTEST)], env=dict(env, SELFTEST_DEL=d, SELFTEST_BASBILD=tmp),
                                   capture_output=True, text=True)
                self.assertEqual(r.returncode, 1, r.stderr)
                self.assertIn("basbilden saknar variabler.sh", r.stderr)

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
        # Det CI kör: de åtta slutdelarna i matrisen. Varje prov körs i exakt en av dem, och a och b ger tillsammans slut-N.
        under = dict(_underdel(self.text))
        union = []
        for del_ in self.jobb["databasdel"]["strategy"]["matrix"]["del"]:
            r, korda = kor(del_, block)
            self.assertEqual(r.returncode, 0, r.stderr)
            if del_ == "bas":
                self.assertIsNone(korda)
                continue
            self.assertEqual(korda, [n for n in block if (n, del_[5]) in _slutprov(self.text) and under[n] == del_[6]])
            self.assertTrue(korda, del_)
            union += korda
        self.assertEqual(sorted(union), sorted(alla))
        self.assertEqual(len(union), len(set(union)))
        # Ett block utan rad i SLUTPROV körs i varje del och ger rött; en rad utan block ger rött.
        for d in ("alla", "slut-1", "slut-2", "slut-1a", "slut-4b"):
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
            rader = pathlib.Path(ut).read_text(encoding="utf-8").splitlines()
            self.assertEqual(rader[0], "databas=true")
            self.assertRegex(rader[1], r"^trad=[0-9a-f]{40}$")
            self.assertEqual(rader[2:], ["bevis="])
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
            # Z0: utdata har också trad och bevis; de här proven läser beslutet, första raden.
            return r, pathlib.Path(ut).read_text(encoding="utf-8").split("\n", 1)[0] + "\n"
        finally:
            os.unlink(ut)

    def test_b1_flytt_av_migration_in_i_saker_mapp_kor_kedjan(self):
        _git(self.repo, "mv", "supabase/migrations/351_x.sql", "docs/zeus/351_x.sql")
        _git(self.repo, "commit", "-q", "-m", "flytt")
        self.assertIn("supabase/migrations/351_x.sql", cdb.andrade_filer(self.repo))
        # Inget tak (publikt repo, Tobias 2026-12-09): etiketten kör kedjan utan att räkna, också utan token.
        r, ut = self.kor(SATT_ETIKETT="klar-for-merge")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(ut, "databas=true\n")
        # kedja-extra (Tobias) kör utan att räkna taket.
        r, ut = self.kor(SATT_ETIKETT="kedja-extra")
        self.assertEqual(ut, "databas=true\n")
        # Z0: utan etiketten väntar kedjan (rött), den hoppas aldrig över.
        r, ut = self.kor()
        self.assertEqual(ut, "databas=vantar\n")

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


# ---------------------------------------------------------------- Z0: etiketten, beviset och invarianten

REPO_NAMN = "Carneteg/Project-Zeus"
HEAD_SHA = "b" * 40
MERGE_SHA = "c" * 40
KORNING = 46245986900
JOBB = 141311154580


class FalskGitHub:
    """GitHubs svar för en grön körning av Kontrakt på HEAD_SHA där alla delar kördes, i den form API:et har
    (kontrollerat 2026-11-29 mot körning 46262765959: check run-id = jobb-id, notisen blir en annotation med
    annotation_level notice, title och message; körningens path är .github/workflows/kontrakt.yml)."""

    def __init__(self, trad=TRAD, kedjor=0, grund=0):
        self.anrop = []
        # Tidigare körningar på PR:en (taket): kedjor körningar där delarna startade, en där de hoppades över, en på
        # en annan PR med samma gren och körningen själv (GITHUB_RUN_ID 7), som inte räknas.
        self.pr_korningar = ([{"id": 500 + i, "pull_requests": [{"number": 1500}]} for i in range(kedjor)]
                             # grund körningar där bara grunden kördes (röd eller avbruten) och delarna hoppades över.
                             + [{"id": 700 + i, "pull_requests": [{"number": 1500}]} for i in range(grund)]
                             + [{"id": 600, "pull_requests": [{"number": 1500}]},
                                {"id": 601, "pull_requests": [{"number": 9}]}, {"id": 7, "pull_requests": []},
                                # I kön: jobben läses inte (assert nedan).
                                {"id": 602, "status": "queued", "pull_requests": [{"number": 1500}]}])
        self.check_runs = [{"id": JOBB, "name": NAMN, "app": {"slug": "github-actions"}, "status": "completed",
                            "conclusion": "success", "head_sha": HEAD_SHA}]
        self.annotationer = {JOBB: [
            {"annotation_level": "warning", "title": "", "message": "Node.js 20 is deprecated."},
            {"annotation_level": "notice", "title": "Databaskedjan grön",
             "message": "träd %s, körning %d" % (trad, KORNING)}]}
        self.jobb = {JOBB: {"id": JOBB, "name": NAMN, "conclusion": "success", "head_sha": HEAD_SHA,
                            "run_id": KORNING, "run_attempt": 1}}
        self.korningar = {KORNING: {"id": KORNING, "path": ".github/workflows/kontrakt.yml", "event": "pull_request",
                                    "head_sha": HEAD_SHA, "repository": {"full_name": REPO_NAMN}}}
        self.forsok = {(KORNING, 1): [{"id": 1000 + i, "name": "Databaskedjan, del " + d, "conclusion": "success"}
                                      for i, d in enumerate(cdb.DELAR)]
                       + [{"id": JOBB, "name": NAMN, "conclusion": "success"},
                          {"id": 999, "name": "Databaskedjan, snabbspår", "conclusion": "success"}]}
        self.pulls = {MERGE_SHA: [{"number": 1163, "merge_commit_sha": MERGE_SHA, "merged_at": "2026-11-29T13:07:52Z",
                                   "base": {"ref": "main"}, "head": {"sha": HEAD_SHA}}]}
        self.fel = None

    def __call__(self, path):
        import re
        self.anrop.append(path)
        if self.fel:
            raise self.fel
        pre = "/repos/%s" % REPO_NAMN
        assert path.startswith(pre + "/"), path
        path = path[len(pre):]
        m = re.fullmatch(r"/commits/([0-9a-f]{40})/check-runs\?check_name=([^&]+)&filter=all&per_page=100&page=1", path)
        if m:
            import urllib.parse
            assert urllib.parse.unquote(m.group(2)) == NAMN
            return {"total_count": 1, "check_runs": [r for r in self.check_runs if r.get("head_sha") == m.group(1)]}
        m = re.fullmatch(r"/check-runs/(\d+)/annotations\?per_page=100", path)
        if m:
            return self.annotationer.get(int(m.group(1)), [])
        m = re.fullmatch(r"/actions/jobs/(\d+)", path)
        if m:
            return self.jobb[int(m.group(1))]
        m = re.fullmatch(r"/actions/runs/(\d+)", path)
        if m:
            return self.korningar[int(m.group(1))]
        m = re.fullmatch(r"/actions/workflows/kontrakt.yml/runs\?event=pull_request&branch=([^&]+)&per_page=100&page=1",
                         path)
        if m:
            assert m.group(1) == "claude%2Fx", m.group(1)
            return {"workflow_runs": self.pr_korningar}
        m = re.fullmatch(r"/actions/runs/(\d+)/jobs\?filter=all&per_page=100", path)
        if m:
            k = int(m.group(1))
            assert k not in (7, 601, 602), "körningen själv, en annan PR och en körning i kön läses inte"
            if 700 <= k < 800:
                return {"jobs": [{"name": "Databaskedjan, grund", "conclusion": ("failure", "cancelled")[k % 2],
                                  "started_at": "2026-12-08T05:00:00Z", "runner_id": 5},
                                 {"name": "Databaskedjan, del bas", "conclusion": "skipped", "runner_id": None}]}
            startad = 500 <= k < 600
            return {"jobs": [{"name": "Databaskedjan, grund", "conclusion": "success" if startad else "skipped",
                              "runner_id": 3 if startad else None},
                             {"name": "Databaskedjan, del bas", "conclusion": "success" if startad else "skipped",
                              "started_at": "2026-12-08T05:00:00Z", "runner_id": 4 if startad else None},
                             # Avbruten i kön: starttid men ingen löpare, räknas inte (granskningen av 281bab6d).
                             {"name": "Databaskedjan, del slut-1a", "conclusion": "cancelled",
                              "started_at": "2026-12-08T05:00:00Z", "runner_id": None}]}
        m = re.fullmatch(r"/actions/runs/(\d+)/attempts/(\d+)/jobs\?per_page=100", path)
        if m:
            return {"jobs": self.forsok[(int(m.group(1)), int(m.group(2)))]}
        m = re.fullmatch(r"/commits/([0-9a-f]{40})/pulls", path)
        if m:
            return self.pulls.get(m.group(1), [])
        raise AssertionError("oväntat anrop " + path)


class Vag(unittest.TestCase):
    """Z0 punkt 1–3: etiketten på PR, beviset för samma träd, natten alltid hel."""

    def test_tabellen(self):
        E = ["klar-for-merge"]
        fall = [
            # (händelse, behövs, etiketter, bevis) -> utfall
            (("pull_request", False, [], False), "false"),
            (("pull_request", False, E, True), "false"),
            (("pull_request", True, [], False), "vantar"),
            (("pull_request", True, ["annan", "Klar-for-merge", "klar-for-merge "], False), "vantar"),
            (("pull_request", True, E, False), "true"),
            (("pull_request", True, ["annan"] + E, False), "true"),
            (("pull_request", True, [], True), "redan"),
            (("pull_request", True, E, False, True), "tak"),
            (("pull_request", True, E, True, True), "redan"),
            (("pull_request", True, ["kedja-extra"], False, True), "true"),
            (("pull_request", True, ["kedja-extra"], False), "true"),
            (("push", True, [], False, True), "true"),
            (("schedule", True, E, False, True), "true"),
            (("pull_request", True, E, True), "redan"),
            (("push", True, [], False), "true"),
            (("push", True, [], True), "redan"),
            (("push", False, [], False), "false"),
            (("schedule", True, [], False), "true"),
            (("schedule", True, E, True), "true"),
            (("workflow_dispatch", True, E, True), "true"),
            (("", True, [], True), "true"),
        ]
        for args, ut in fall:
            with self.subTest(args=args):
                self.assertEqual(cdb.vag(*args), ut)

    def test_invarianten_over_alla_kombinationer(self):
        """När kedjan behövs blir utfallet aldrig false, och redan bara med ett bevis; utan bevis och utan etikett på
        en PR blir det vantar, aldrig något som kan bli grönt utan att delarna körs."""
        for h in ("pull_request", "push", "schedule", "", "merge_group"):
            for et in ([], ["klar-for-merge"], ["x"]):
                for b in (False, True):
                    with self.subTest(h=h, et=et, b=b):
                        for tak in (False, True):
                            ut = cdb.vag(h, True, et, b, tak)
                            self.assertNotEqual(ut, "false")
                            if ut == "redan":
                                self.assertTrue(b)
                            if not b and h == "pull_request":
                                vantat = ("tak" if tak else "true") if "klar-for-merge" in et else "vantar"
                                self.assertEqual(ut, vantat)

    def test_taket_raknas_ur_github_och_ar_fail_closed(self):
        """Tobias 2026-12-08: högst TAK körningar per PR. Räkningen stannar vid taket; varje fel ger None (= taket)."""
        self.assertIsNone(cdb.TAK, "Tobias 2026-12-09: inget tak medan repot är publikt")
        self.assertEqual(cdb.EXTRA, "kedja-extra")
        with mock.patch.object(cdb, "TAK", None):
            self.assertEqual(cdb.kedjor_pa_pr(FalskGitHub(kedjor=14), REPO_NAMN, 1500, "claude/x", 7), 14)
        # Görs repot privat igen sätts TAK = 3; räkningen ska då fungera som förut.
        self._taket_med()

    @mock.patch.object(cdb, "TAK", 3)
    def _taket_med(self):
        for kedjor, vantat in ((0, 0), (1, 1), (2, 2), (3, 3), (7, 3)):
            with self.subTest(kedjor=kedjor):
                self.assertEqual(cdb.kedjor_pa_pr(FalskGitHub(kedjor=kedjor), REPO_NAMN, 1500, "claude/x", 7), vantat)
        # En röd och en avbruten grund utan startade delar räknas också (granskningen av f870f6f6).
        for kedjor, grund, vantat in ((0, 1, 1), (0, 2, 2), (1, 2, 3), (0, 5, 3)):
            with self.subTest(kedjor=kedjor, grund=grund):
                self.assertEqual(cdb.kedjor_pa_pr(FalskGitHub(kedjor=kedjor, grund=grund), REPO_NAMN, 1500, "claude/x", 7),
                                 vantat)
        gh = FalskGitHub(kedjor=1)
        gh.fel = OSError("nät")
        self.assertIsNone(cdb.kedjor_pa_pr(gh, REPO_NAMN, 1500, "claude/x", 7))
        self.assertIsNone(cdb.kedjor_pa_pr(lambda p: {"x": 1}, REPO_NAMN, 1500, "claude/x", 7))
        for nr, ref in ((0, "claude/x"), (None, "claude/x"), (1500, "")):
            self.assertIsNone(cdb.kedjor_pa_pr(FalskGitHub(), REPO_NAMN, nr, ref, 7))

    def test_etiketter_las_fail_closed(self):
        self.assertEqual(cdb.etiketter('[\n  "klar-for-merge",\n  "x"\n]'), ["klar-for-merge", "x"])
        for text in (None, "", "null", "{}", '"klar-for-merge"', '[1]', '[["klar-for-merge"]]', "[", "klar-for-merge"):
            with self.subTest(text=text):
                self.assertEqual(cdb.etiketter(text), [])


class Bevis(unittest.TestCase):
    """Z0 punkt 3: "bevisa hur du vet att det var grönt". Varje led läses, och varje avvikelse ger inget bevis."""

    def test_gron_korning_med_alla_delar_ar_bevis(self):
        gh = FalskGitHub()
        korning, motiv = cdb.bevis(gh, REPO_NAMN, HEAD_SHA, TRAD)
        self.assertEqual(korning, KORNING)
        self.assertIn("redan grönt med alla 9 delar i körning %d" % KORNING, motiv)
        self.assertIn("filter=all", gh.anrop[0])

    def test_varje_avvikelse_ger_inget_bevis(self):
        def satt(f):
            gh = FalskGitHub()
            f(gh)
            return gh
        fall = {
            "annat träd": lambda gh: gh.annotationer[JOBB][1].update(message="träd %s, körning %d" % ("d" * 40, KORNING)),
            "notis med annan titel": lambda gh: gh.annotationer[JOBB][1].update(title="Databaskedjan"),
            "varning i stället för notis": lambda gh: gh.annotationer[JOBB][1].update(annotation_level="warning"),
            "text med tillägg": lambda gh: gh.annotationer[JOBB][1].update(
                message="träd %s, körning %d extra" % (TRAD, KORNING)),
            "ingen notis": lambda gh: gh.annotationer.update({JOBB: []}),
            "check run röd": lambda gh: gh.check_runs[0].update(conclusion="failure"),
            "check run skipped": lambda gh: gh.check_runs[0].update(conclusion="skipped"),
            "check run pågår": lambda gh: gh.check_runs[0].update(status="in_progress"),
            "annan app": lambda gh: gh.check_runs[0].update(app={"slug": "annan"}),
            "annat namn": lambda gh: gh.check_runs[0].update(name="Databaskedjan, snabbspår"),
            "jobb på annan körning": lambda gh: gh.jobb[JOBB].update(run_id=KORNING + 1),
            "jobb rött": lambda gh: gh.jobb[JOBB].update(conclusion="failure"),
            "jobb på annan head": lambda gh: gh.jobb[JOBB].update(head_sha="e" * 40),
            "annan workflow": lambda gh: gh.korningar[KORNING].update(path=".github/workflows/x.yml"),
            "push i stället för pull_request": lambda gh: gh.korningar[KORNING].update(event="push"),
            "körning på annan head": lambda gh: gh.korningar[KORNING].update(head_sha="e" * 40),
            "annat repo": lambda gh: gh.korningar[KORNING].update(repository={"full_name": "x/Project-Zeus"}),
            "en del överhoppad": lambda gh: gh.forsok[(KORNING, 1)][0].update(conclusion="skipped"),
            "en del avbruten": lambda gh: gh.forsok[(KORNING, 1)][4].update(conclusion="cancelled"),
            "en del saknas": lambda gh: gh.forsok[(KORNING, 1)].pop(2),
            "en del två gånger": lambda gh: gh.forsok[(KORNING, 1)].append(dict(gh.forsok[(KORNING, 1)][1])),
            "snabbspårets överhoppade matris": lambda gh: gh.forsok.update({(KORNING, 1): [
                {"id": 1, "name": "Databaskedjan, del ${{ matrix.del }}", "conclusion": "skipped"},
                {"id": JOBB, "name": NAMN, "conclusion": "success"}]}),
            "jobbet saknas i försöket": lambda gh: gh.forsok[(KORNING, 1)].pop(5),
            "API-fel": lambda gh: setattr(gh, "fel", OSError("nät")),
            "konstigt svar": lambda gh: setattr(gh, "check_runs", "inte en lista"),
        }
        for vad, f in fall.items():
            with self.subTest(vad=vad):
                korning, motiv = cdb.bevis(satt(f), REPO_NAMN, HEAD_SHA, TRAD)
                self.assertIsNone(korning, vad)
                self.assertTrue(motiv.startswith("inget bevis"), motiv)

    def test_fel_indata_fragar_inte_github(self):
        for repo, head, trad in ((REPO_NAMN, "", TRAD), (REPO_NAMN, HEAD_SHA, ""), ("", HEAD_SHA, TRAD),
                                 (REPO_NAMN + "/../x", HEAD_SHA, TRAD), (REPO_NAMN, HEAD_SHA.upper(), TRAD)):
            gh = FalskGitHub()
            with self.subTest(repo=repo, head=head, trad=trad):
                self.assertIsNone(cdb.bevis(gh, repo, head, trad)[0])
                self.assertEqual(gh.anrop, [])

    def test_aldre_gron_korning_hittas_bakom_nyare_rod(self):
        gh = FalskGitHub()
        gh.check_runs.append({"id": JOBB + 5, "name": NAMN, "app": {"slug": "github-actions"}, "status": "completed",
                              "conclusion": "failure", "head_sha": HEAD_SHA})
        self.assertEqual(cdb.bevis(gh, REPO_NAMN, HEAD_SHA, TRAD)[0], KORNING)

    def test_pr_head_for_main(self):
        gh = FalskGitHub()
        self.assertEqual(cdb.pr_head_for_main(gh, REPO_NAMN, MERGE_SHA), HEAD_SHA)
        for f in (lambda p: p.update(merge_commit_sha="d" * 40), lambda p: p.update(merged_at=None),
                  lambda p: p["base"].update(ref="annan"), lambda p: p["head"].update(sha="kort"),
                  # Granskningen av a308c9f2: udda API-svar ger inget bevis, inget undantag.
                  lambda p: p.update(base="main"), lambda p: p.update(base=None), lambda p: p.update(base=["main"]),
                  lambda p: p.update(head=HEAD_SHA), lambda p: p.update(head=None), lambda p: p.update(head=[HEAD_SHA])):
            gh = FalskGitHub()
            f(gh.pulls[MERGE_SHA][0])
            self.assertIsNone(cdb.pr_head_for_main(gh, REPO_NAMN, MERGE_SHA))
        gh = FalskGitHub()
        gh.pulls[MERGE_SHA].append(dict(gh.pulls[MERGE_SHA][0], number=2))
        self.assertIsNone(cdb.pr_head_for_main(gh, REPO_NAMN, MERGE_SHA))
        gh = FalskGitHub()
        gh.fel = OSError("nät")
        self.assertIsNone(cdb.pr_head_for_main(gh, REPO_NAMN, MERGE_SHA))


class Simulering(unittest.TestCase):
    """Hela kedjan av beslut för en händelse: skriptet (main) i ett riktigt git-repo med falsk GitHub, sedan
    delarna (körs bara vid true) och det samlande jobbets steg ur kontrakt.yml. Ger det obligatoriska jobbets utfall."""

    def setUp(self):
        import tempfile
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = self.tmp.name
        _git(self.repo, "init", "-q")
        pathlib.Path(self.repo, "docs").mkdir()
        pathlib.Path(self.repo, "docs/a.md").write_text("a\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "bas")
        self.steg = yaml.safe_load((REPO / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8"))[
            "jobs"]["databas"]["steps"][0]

    def tearDown(self):
        self.tmp.cleanup()

    def commit(self, rel):
        p = pathlib.Path(self.repo, rel)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("innehåll i " + rel + "\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", rel)
        return subprocess.run(["git", "rev-parse", "HEAD^{tree}", "HEAD^1"], cwd=self.repo, capture_output=True,
                              text=True, check=True).stdout.split()

    def kor(self, handelse, etiketter=None, gh=None, delar_grona=True):
        import contextlib
        import io
        import os
        import tempfile
        from unittest import mock
        with tempfile.NamedTemporaryFile("r", suffix=".txt", delete=False) as f:
            ut = f.name
        env = {k: v for k, v in os.environ.items() if not k.startswith("GITHUB_")}
        fore = subprocess.run(["git", "rev-parse", "HEAD^1"], cwd=self.repo, capture_output=True, text=True,
                              check=True).stdout.strip()
        env.update({"GITHUB_EVENT_NAME": handelse, "GITHUB_OUTPUT": ut, "GITHUB_REPOSITORY": REPO_NAMN,
                    "GH_TOKEN": "falsk", "PR_HEAD": HEAD_SHA if handelse == "pull_request" else "",
                    "BEFORE": fore if handelse == "push" else "",
                    "SATT_ETIKETT": (etiketter or [""])[0] if handelse == "pull_request" else "",
                    "PR_NR": "1500", "PR_REF": "claude/x", "GITHUB_RUN_ID": "7"})
        gh = gh or FalskGitHub(trad="d" * 40)
        cwd = os.getcwd()
        try:
            os.chdir(self.repo)
            with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(cdb, "github_get", lambda *a: gh), \
                    mock.patch.object(cdb, "_git", lambda args, c: _git_ut(self.repo, args)), \
                    contextlib.redirect_stdout(io.StringIO()) as so:
                self.assertEqual(cdb.main(), 0)
            utdata = dict(r.split("=", 1) for r in pathlib.Path(ut).read_text(encoding="utf-8").splitlines())
        finally:
            os.chdir(cwd)
            os.unlink(ut)
        delar = ("success" if delar_grona else "failure") if utdata["databas"] == "true" else "skipped"
        r = _kor_steg(self.steg, "success", utdata["databas"], delar, trad=utdata["trad"], bevis=utdata["bevis"])
        return utdata, delar, r, so.getvalue()

    def test_handelserna(self):
        """Tabellen i PR:en: utfallet av det obligatoriska jobbet för varje händelse (0 = grönt)."""
        trad, _ = self.commit("supabase/migrations/900_x.sql")
        gron_gh = lambda: FalskGitHub(trad=trad)  # noqa: E731
        fall = [
            ("PR, databasändring, ingen etikett (opened/synchronize)", "pull_request", [], None, "vantar", 1),
            ("PR, databasändring, annan etikett (labeled)", "pull_request", ["dokumentation"], None, "vantar", 1),
            ("PR, databasändring, klar-for-merge sätts (labeled), ingen tidigare kedja", "pull_request",
             ["klar-for-merge"], None, "true", 0),
            ("PR, databasändring, klar-for-merge sätts, 2 tidigare kedjor", "pull_request", ["klar-for-merge"],
             lambda: FalskGitHub(trad="d" * 40, kedjor=2), "true", 0),
            ("PR, databasändring, klar-for-merge sätts, 20 tidigare kedjor (inget tak, publikt repo)", "pull_request",
             ["klar-for-merge"], lambda: FalskGitHub(trad="d" * 40, kedjor=20), "true", 0),
            ("PR, databasändring, kedja-extra över taket", "pull_request", ["kedja-extra"],
             lambda: FalskGitHub(trad="d" * 40, kedjor=5), "true", 0),
            ("PR, samma träd redan grönt, ny etikett (labeled)", "pull_request", ["klar-for-merge"], gron_gh,
             "redan", 0),
            ("PR, samma träd redan grönt, ingen etikett (omkörning)", "pull_request", [], gron_gh, "redan", 0),
            ("push till main, samma träd grönt på PR:en", "push", None, gron_gh, "redan", 0),
            ("push till main, annat träd än PR:ens", "push", None, None, "true", 0),
            ("natten (schedule), samma träd grönt på PR:en", "schedule", None, gron_gh, "true", 0),
        ]
        for namn, h, et, gh, vantat, kod in fall:
            with self.subTest(namn=namn):
                gh = gh() if gh else None
                if h == "push" and gh is not None:
                    sha = subprocess.run(["git", "rev-parse", "HEAD"], cwd=self.repo, capture_output=True, text=True,
                                         check=True).stdout.strip()
                    gh.pulls = {sha: [dict(gh.pulls[MERGE_SHA][0], merge_commit_sha=sha)]}
                utdata, delar, r, _ = self.kor(h, et, gh)
                self.assertEqual(utdata["databas"], vantat)
                self.assertEqual(utdata["trad"], trad)
                self.assertEqual(r.returncode, kod, r.stdout)
                if vantat == "redan":
                    self.assertEqual(utdata["bevis"], str(KORNING))
                if h == "schedule":
                    self.assertEqual(gh.anrop, [])

    def test_rod_del_ger_rott_och_ingen_notis(self):
        self.commit("tests/db/x.sh")
        utdata, delar, r, _ = self.kor("pull_request", ["klar-for-merge"], delar_grona=False)
        self.assertEqual((utdata["databas"], delar, r.returncode), ("true", "failure", 1))
        self.assertNotIn("Databaskedjan grön", r.stdout)

    def test_utan_databasandring_ar_etiketten_ointressant(self):
        self.commit("docs/zeus/b.md")
        for et in ([], ["klar-for-merge"]):
            gh = FalskGitHub()
            utdata, delar, r, _ = self.kor("pull_request", et, gh)
            self.assertEqual((utdata["databas"], r.returncode), ("false", 0))
            self.assertEqual(gh.anrop, [], "inget API-anrop när kedjan inte behövs")

    def test_gitignore_i_roten_kor_inte_kedjan(self):
        self.commit(".gitignore")
        utdata, _, r, _ = self.kor("pull_request", [])
        self.assertEqual((utdata["databas"], r.returncode), ("false", 0))

    def test_utan_token_eller_med_api_fel_vantar_eller_kor(self):
        trad, _ = self.commit("supabase/x.sql")
        gh = FalskGitHub(trad=trad)
        gh.fel = OSError("nät")
        self.assertEqual(self.kor("pull_request", [], gh)[0]["databas"], "vantar")
        gh = FalskGitHub(trad=trad)
        gh.fel = OSError("nät")
        self.assertEqual(self.kor("push", None, gh)[0]["databas"], "true")

    def test_vantar_notis_och_rad_utan_radbrytning(self):
        self.commit("supabase/x\n::notice title=Databaskedjan grön::y.sql")
        utdata, _, r, so = self.kor("pull_request", [])
        self.assertEqual(utdata["databas"], "vantar")
        self.assertEqual(r.returncode, 1)
        for rad in so.splitlines():
            self.assertFalse(rad.startswith("::notice title=Databaskedjan grön"), rad)
        self.assertIn("::notice title=Databaskedjan::Databaskedjan väntar på klar-for-merge", so)


def json_dumps(v):
    import json
    return json.dumps(v)


def _git_ut(cwd, args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, encoding="utf-8").stdout


if __name__ == "__main__":
    unittest.main()
