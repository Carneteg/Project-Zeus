"""Steg 2 (migration 081) in the worker: a project task builds in its own
folder of zeus-produkter, is checked, committed and pushed to main, and the
tools go through the database and the Edge Functions."""
import io
import json
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import projekt  # noqa: E402


def git(*args, cwd):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


# Som CI-maskinen och molnexekveraren: ingen global git-identitet. Workerns
# egen miljö måste räcka för commit och rebase (CI röd på 4130576).
_TOM_GITCONFIG = tempfile.NamedTemporaryFile(prefix="tom-gitconfig-", delete=False)
_TOM_GITCONFIG.close()
_patch_gitconfig = mock.patch.dict("os.environ", {"GIT_CONFIG_GLOBAL": _TOM_GITCONFIG.name,
                                                   "GIT_CONFIG_SYSTEM": _TOM_GITCONFIG.name})


def setUpModule():
    _patch_gitconfig.start()


def tearDownModule():
    _patch_gitconfig.stop()
    Path(_TOM_GITCONFIG.name).unlink(missing_ok=True)



TESTKOD = ('import unittest\nfrom pathlib import Path\n'
           'class Sida(unittest.TestCase):\n'
           '    def test_rubrik(self):\n'
           '        self.assertIn("Bokning", Path("frisor/index.html").read_text(encoding="utf-8"))\n')


def skriv_testfil(lev, namn="test_sida.py", text=TESTKOD):
    """#104/#105: projektets test i zeus_tests/<slug>/, som agenten skriver det."""
    lev.testmapp.mkdir(parents=True, exist_ok=True)
    (lev.testmapp / namn).write_text(text, encoding="utf-8")
    return lev.testmapp / namn


class Repo(unittest.TestCase):
    """A bare origin with main, and a clone as ZEUS_PRODUKTER_REPO."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.origin = root / "origin.git"
        git("init", "-q", "--bare", "-b", "main", str(self.origin), cwd=root)
        # Ingen bakgrunds-gc i origin efter push: den kan skriva i mappen medan testet städar.
        git("config", "receive.autogc", "false", cwd=self.origin)
        git("config", "gc.auto", "0", cwd=self.origin)
        git("config", "maintenance.auto", "false", cwd=self.origin)
        seed = root / "seed"
        git("clone", "-q", str(self.origin), str(seed), cwd=root)
        (seed / "annat").mkdir()
        (seed / "annat" / "index.html").write_text("<p>annat</p>", encoding="utf-8")
        git("add", "-A", cwd=seed)
        git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "start", cwd=seed)
        git("push", "-q", "origin", "HEAD:main", cwd=seed)
        self.clone = root / "zeus-produkter"
        git("clone", "-q", str(self.origin), str(self.clone), cwd=root)

    def tearDown(self):
        self.tmp.cleanup()

    def lev(self):
        lev = projekt.ProjektLeverans(self.clone, "12345678-aaaa-bbbb-cccc-000000000000", "frisor")
        lev.prepare()
        return lev

    def test_writes_only_inside_the_project_folder(self):
        lev = self.lev()
        policy = lev.build_policy()
        self.assertIsNone(policy("write_file", {"path": "frisor/index.html"}))
        self.assertIsNone(policy("write_file", {"path": str(lev.mapp / "css" / "s.css")}))
        for bad in ("annat/index.html", "index.html", "frisor/../annat/x.html", ".git/config"):
            self.assertFalse(policy("write_file", {"path": bad})["success"], bad)
        self.assertIsNone(policy("read_file", {"path": "annat/index.html"}))
        lev.cleanup()

    def test_check_requires_index_and_refuses_secrets(self):
        lev = self.lev()
        self.assertFalse(lev.kontroll()["ok"])
        (lev.mapp / "index.html").write_text("<h1>Bokning</h1>", encoding="utf-8")
        skriv_testfil(lev)
        self.assertTrue(lev.kontroll()["ok"])
        (lev.mapp / "app.js").write_text("const k = 'sk_live_abc';", encoding="utf-8")
        res = lev.kontroll()
        self.assertFalse(res["ok"])
        self.assertIn("liknar en nyckel", res["fel"][0])
        lev.cleanup()

    # #104/#105: projektets egna tester i zeus_tests/<slug>/, aldrig i mappen och aldrig i en annans.
    def test_the_agent_may_write_test_files_only_directly_in_its_own_test_folder(self):
        lev = self.lev()
        policy = lev.build_policy()
        self.assertEqual(lev.testkatalog, "zeus_tests/frisor")
        self.assertIsNone(policy("write_file", {"path": "zeus_tests/frisor/test_sida.py"}))
        for bad in ("zeus_tests/frisor/hjalp.py", "zeus_tests/frisor/__init__.py", "zeus_tests/frisor/data.json",
                    "zeus_tests/frisor/sub/test_x.py", "zeus_tests/annat/test_x.py", "tests/test_x.py",
                    "zeus_tests/test_x.py", "zeus_tests/frisor/../annat/test_x.py", "zeus_tests/frisor/Test_X.py"):
            self.assertFalse(policy("write_file", {"path": bad})["success"], bad)
        lev.cleanup()

    def test_check_requires_a_test_and_nothing_else_in_the_test_folder(self):
        lev = self.lev()
        (lev.mapp / "index.html").write_text("<h1>Bokning</h1>", encoding="utf-8")
        res = lev.kontroll()
        self.assertFalse(res["ok"])
        self.assertIn("inga tester i zeus_tests/frisor/", res["fel"][0])
        lev.testmapp.mkdir(parents=True, exist_ok=True)
        (lev.testmapp / "README.md").write_text("inte ett test", encoding="utf-8")
        self.assertFalse(lev.kontroll()["ok"], "a file that is not a test does not count")
        skriv_testfil(lev)
        self.assertIn("hör inte hemma i testmappen", " ".join(lev.kontroll()["fel"]))
        (lev.testmapp / "README.md").unlink()
        self.assertTrue(lev.kontroll()["ok"])
        (lev.testmapp / "under").mkdir()
        self.assertIn("inga undermappar", " ".join(lev.kontroll()["fel"]))
        (lev.testmapp / "under").rmdir()
        skriv_testfil(lev, "test_nyckel.py", "K = 'sk_live_abc'\n")
        self.assertIn("liknar en nyckel", " ".join(lev.kontroll()["fel"]))
        lev.cleanup()

    def test_commit_review_diff_and_head_cover_both_folders_and_nothing_else(self):
        lev = self.lev()
        (lev.mapp / "index.html").write_text("<h1>Bokning</h1>", encoding="utf-8")
        skriv_testfil(lev)
        sha, files = lev.commit()
        self.assertEqual(sorted(files), ["frisor/index.html", "zeus_tests/frisor/test_sida.py"])
        self.assertEqual(sorted(lev.huvud()[1]), ["frisor/index.html", "zeus_tests/frisor/test_sida.py"])
        diff, _ = lev.diff(sha, lev.mappar)
        self.assertIn("zeus_tests/frisor/test_sida.py", diff)
        self.assertIn("frisor/index.html", diff)
        self.assertNotIn("annat/", lev.diff(sha, lev.mappar)[0])
        # Ett hjälpskript i testmappen (skrivet förbi verktygen) följer aldrig med.
        (lev.testmapp / "hjalp.py").write_text("x = 1\n", encoding="utf-8")
        with self.assertRaisesRegex(RuntimeError, "utanför sin mapp och sin testmapp"):
            lev.commit()
        lev.cleanup()

    def test_a_product_without_tests_still_commits_only_its_folder(self):
        # Utan testmapp (äldre arbetskopia) fungerar commit som förut.
        lev = self.lev()
        lev.testmapp.rmdir()
        (lev.mapp / "index.html").write_text("<h1>Bokning</h1>", encoding="utf-8")
        _, files = lev.commit()
        self.assertEqual(files, ["frisor/index.html"])
        lev.cleanup()

    def test_commit_and_push_only_the_folder_to_main(self):
        lev = self.lev()
        (lev.mapp / "index.html").write_text("<h1>Bokning</h1>", encoding="utf-8")
        sha, files = lev.commit()
        self.assertEqual(files, ["frisor/index.html"])
        # Another project pushes meanwhile; the rebase keeps both.
        other = Path(self.tmp.name) / "other"
        git("clone", "-q", str(self.origin), str(other), cwd=self.tmp.name)
        (other / "annat" / "ny.html").write_text("<p>ny</p>", encoding="utf-8")
        git("add", "-A", cwd=other)
        git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "annat", cwd=other)
        git("push", "-q", "origin", "HEAD:main", cwd=other)
        pushed = lev.push()
        tree = git("ls-tree", "-r", "--name-only", "main", cwd=self.origin)
        self.assertIn("frisor/index.html", tree)
        self.assertIn("annat/ny.html", tree)
        self.assertEqual(git("rev-parse", "main", cwd=self.origin), pushed)
        lev.cleanup()

    def test_nothing_changed_is_no_commit(self):
        lev = self.lev()
        self.assertIsNone(lev.commit())
        lev.cleanup()

    def test_the_visit_counter_goes_into_every_page_once(self):
        lev = self.lev()
        (lev.mapp / "index.html").write_text("<html><body><h1>Bokning</h1></body></html>", encoding="utf-8")
        (lev.mapp / "om").mkdir()
        (lev.mapp / "om" / "index.html").write_text("<html><body>Om</body></html>", encoding="utf-8")
        self.assertEqual(lev.lagg_in_besoksraknare("http://inte-https"), 0)
        self.assertEqual(lev.lagg_in_besoksraknare("https://abc.supabase.co/"), 2)
        self.assertEqual(lev.lagg_in_besoksraknare("https://abc.supabase.co/"), 0)
        om = (lev.mapp / "om" / "index.html").read_text(encoding="utf-8")
        self.assertIn('<script src="../zeus-besok.js" data-projekt="frisor" '
                      'data-url="https://abc.supabase.co/functions/v1/besok" defer></script>\n</body>', om)
        js = (lev.mapp / projekt.BESOK_FIL).read_text(encoding="utf-8")
        self.assertIn('navigator.doNotTrack === "1"', js)
        self.assertNotIn("document.cookie", js)
        self.assertNotIn("localStorage", js)
        self.assertIsNone(projekt.SECRET.search(js))
        skriv_testfil(lev)
        self.assertTrue(lev.kontroll()["ok"])
        lev.cleanup()

    def test_invalid_slug_is_refused(self):
        with self.assertRaises(ValueError):
            projekt.ProjektLeverans(self.clone, "t1", "../x")


class GitIdentitet(unittest.TestCase):
    def test_the_worker_env_carries_its_own_git_identity(self):
        lev = projekt.ProjektLeverans(REPO, "8e8e8e8e-0000-4000-8000-000000000001", "frisor")
        for k in ("GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL", "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL"):
            self.assertTrue(lev.env.get(k), k)


class Ops(unittest.TestCase):
    def setUp(self):
        self.saved = worker.idempotent
        worker.idempotent = lambda client, task_id, name, fn, **kw: fn

    def tearDown(self):
        worker.idempotent = self.saved

    def test_tools_go_to_the_database_with_the_task(self):
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                return types.SimpleNamespace(execute=lambda: Res({"slug": "frisor"} if name == "zeus_projekt_lage" else {"kvar_sek": 40}))
        klar = {}
        ops = worker.make_projekt_ops(DB(), "t1", klar=klar)
        self.assertEqual(ops["projekt_lage"]({})["projekt"]["slug"], "frisor")
        self.assertFalse(ops["projekt_klar"]({"sammanfattning": "kort"})["success"])
        self.assertTrue(ops["projekt_klar"]({"sammanfattning": "En färdig bokningssida med pris."})["success"])
        self.assertEqual(ops["projekt_annons"]({"plattform": "google", "belopp_sek": 60, "beskrivning": "x" * 12})["kvar_sek"], 40)
        # 143: klart verkställs först efter leveransen, med den frysta tupeln; verktyget noterar bara.
        self.assertEqual([c[0] for c in calls], ["zeus_projekt_lage", "zeus_projekt_annons_boka"])
        self.assertEqual(klar, {"sammanfattning": "En färdig bokningssida med pris."})
        self.assertTrue(all(c[1]["p_task"] == "t1" for c in calls))

    def test_lage_is_a_checkpoint_for_new_requirements(self):
        # 143 (7.2): med en exekverare läser projekt_lage versionen och kör kravkontrollen först.
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                return types.SimpleNamespace(execute=lambda: Res(
                    {"slug": "frisor", "uppdragets_kravversion": 3} if name == "zeus_projekt_lage"
                    else {"ombunden": True, "kravversion": 4}))
        ops = worker.make_projekt_ops(DB(), "t1", worker_id="w1")
        ops["projekt_lage"]({})
        self.assertEqual([c[0] for c in calls], ["zeus_projekt_lage", "zeus_projekt_kravkontroll", "zeus_projekt_lage"])
        self.assertEqual(calls[1][1], {"p_task": "t1", "p_worker": "w1", "p_kravversion": 3})

    def test_klar_after_delivery_needs_the_frozen_tuple(self):
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                return types.SimpleNamespace(execute=lambda: Res({"status": "klar"}))
        rad = worker.projekt_klar_efter_leverans(DB(), "t1", "w1", "En färdig bokningssida med pris.", None)
        self.assertIn("inte klart", rad)
        self.assertEqual(calls, [])
        rad = worker.projekt_klar_efter_leverans(DB(), "t1", "w1", "En färdig bokningssida med pris.", 7)
        self.assertIn("markerat klart", rad)
        self.assertEqual(calls, [("zeus_projekt_klar", {"p_task": "t1", "p_worker": "w1",
                                                        "p_sammanfattning": "En färdig bokningssida med pris.",
                                                        "p_kravbindning": 7})])

    def test_delivery_step_tools_list_and_link_with_the_task(self):
        # 130: the agent lists the project's steps and links this task to one.
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                return types.SimpleNamespace(execute=lambda: Res([{"steg_id": "s1"}] if name == "zeus_leveranssteg_for_uppdrag" else {"steg_id": "s1"}))
        ops = worker.make_projekt_ops(DB(), "t1")
        self.assertEqual(ops["projekt_steg_lista"]({})["steg"], [{"steg_id": "s1"}])
        self.assertTrue(ops["projekt_steg_koppla"]({"steg_id": "s1"})["success"])
        self.assertEqual(calls, [("zeus_leveranssteg_for_uppdrag", {"p_task": "t1"}),
                                 ("zeus_leveranssteg_koppla_uppdrag", {"p_steg": "s1", "p_task": "t1"})])

    def test_a_refused_link_is_reported_not_raised(self):
        class DB(FakeDB):
            def rpc(self, name, args):
                raise RuntimeError("steget är manuellt")
        out = worker.make_projekt_ops(DB(), "t1")["projekt_steg_koppla"]({"steg_id": "s1"})
        self.assertFalse(out["success"])
        self.assertIn("manuellt", out["message"])

    def test_a_completed_project_task_verifies_its_steps_and_never_fails_on_it(self):
        # 130: the database verifies through zeus_leveranssteg_verifiera and stores
        # every attempt; a failure here is retried by the sweep, never raised.
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                return types.SimpleNamespace(execute=lambda: Res({"verifierade": ["s1"], "vantar": []}))
        self.assertEqual(worker.leveranssteg_verifiera_vantande(DB(), "t1")["verifierade"], ["s1"])
        worker.leveranssteg_verifiera_vantande(DB())
        self.assertEqual(calls, [("zeus_leveranssteg_verifiera_vantande", {"p_task": "t1"}),
                                 ("zeus_leveranssteg_verifiera_vantande", {"p_task": None})])

        class Broken(FakeDB):
            def rpc(self, name, args):
                raise RuntimeError("nere")
        with mock.patch("builtins.print"):
            self.assertIsNone(worker.leveranssteg_verifiera_vantande(Broken(), "t1"))
        src = Path(worker.__file__).read_text(encoding="utf-8")
        self.assertIn('if final_status == "completed" and task.get("projekt_id") and not task.get("rad_id"):\n'
                      '            leveranssteg_verifiera_vantande(client, task_id)', src)
        # The idle sweep runs on its own interval before each claim, so a refused
        # or failed verification is retried even if no task ever completes again.
        self.assertIn('if time.time() - senaste_stegsvep >= LEVERANSSTEG_SVEP_SECONDS:\n'
                      '                senaste_stegsvep = time.time()\n'
                      '                leveranssteg_verifiera_vantande(client)', src)
        self.assertLessEqual(worker.LEVERANSSTEG_SVEP_SECONDS, 600)

    def test_payment_link_is_the_edge_function_with_the_service_key(self):
        sent = {}

        def urlopen(req, timeout=None):
            sent.update(url=req.full_url, auth=req.headers.get("Authorization"), body=json.loads(req.data))
            return io.BytesIO(json.dumps({"betallank": "https://buy.stripe.com/x"}).encode())
        ops = worker.make_projekt_ops(FakeDB(), "t1")
        with mock.patch.dict("os.environ", {"SUPABASE_URL": "https://abc.supabase.co", "SUPABASE_SERVICE_ROLE_KEY": "KEY"}), \
                mock.patch.object(worker.urllib.request, "urlopen", urlopen):
            out = ops["projekt_saljlank"]({"namn": "Start", "pris_sek": 490, "beskrivning": "Bokningssida"})
        self.assertEqual(out["betallank"], "https://buy.stripe.com/x")
        self.assertEqual(sent["url"], "https://abc.supabase.co/functions/v1/stripe")
        self.assertEqual(sent["auth"], "Bearer KEY")
        self.assertEqual(sent["body"]["task_id"], "t1")
        self.assertNotIn("intervall", sent["body"])  # utan intervall: engångsköp som före 453
        with mock.patch.dict("os.environ", {"SUPABASE_URL": "https://abc.supabase.co", "SUPABASE_SERVICE_ROLE_KEY": "KEY"}), \
                mock.patch.object(worker.urllib.request, "urlopen", urlopen):
            ops["projekt_saljlank"]({"namn": "Pro", "pris_sek": 19, "beskrivning": "Prislarm", "intervall": "manad"})
        self.assertEqual(sent["body"]["intervall"], "manad")  # 453: månadsabonnemang

    def test_the_agent_has_the_tools_and_the_worker_claims_project_tasks(self):
        names = [t["name"] for t in agent.TOOLS]
        self.assertEqual({n for n in names if n.startswith("projekt_")}, set(worker.make_projekt_ops(FakeDB(), "t1")))
        self.assertEqual(worker.CLAIM_WORKSPACES, ["zeus", "projekt"])
        src = Path(worker.__file__).read_text(encoding="utf-8")
        self.assertIn('"claim_next_task_ws"', src)
        self.assertIn('if task.get("projekt_id") and not task.get("rad_id") else None', src)

    def test_a_project_task_without_the_repo_fails_before_any_model_call(self):
        statuses = []
        task = {"id": "t1", "goal": "[TEXTLÄGE] [PROJEKT] Bygg vidare", "projekt_id": "p1"}
        with mock.patch.dict("os.environ", {"ZEUS_PRODUKTER_REPO": ""}), \
                mock.patch.object(worker, "set_task_status", lambda c, tid, f, owner=None: statuses.append(f)), \
                mock.patch.object(worker, "log_db_event", lambda *a, **k: None):
            worker.run_task(FakeDB(), "w1", task, 10, runner=lambda *a, **k: self.fail("modellen anropades"))
        self.assertEqual(statuses[0]["status"], "failed")
        self.assertIn("ZEUS_PRODUKTER_REPO", statuses[0]["error"])


if __name__ == "__main__":
    unittest.main()


class QaForkontroll(unittest.TestCase):
    """131: project tasks wait for a worker with zeus-produkter, and a failed
    run says why (QA-granskningen 2026-10-19)."""

    def test_the_worker_offers_projekt_only_with_the_repo_checked_out(self):
        with tempfile.TemporaryDirectory() as d:
            with mock.patch.dict("os.environ", {"ZEUS_PRODUKTER_REPO": ""}):
                self.assertFalse(worker.projekt_repo_finns())
            with mock.patch.dict("os.environ", {"ZEUS_PRODUKTER_REPO": d}):
                self.assertFalse(worker.projekt_repo_finns())
                (Path(d) / ".git").mkdir()
                self.assertTrue(worker.projekt_repo_finns())
        src = Path(worker.__file__).read_text(encoding="utf-8")
        self.assertIn('if projekt_repo_finns():\n        capabilities.append("projekt")', src)

    def test_a_failed_run_gets_a_readable_reason(self):
        orsak = worker.agent_fel_orsak
        self.assertIn("modellen gav inget svar", orsak({"status": "stopped", "summary": "No executable action returned."}))
        text = orsak({"status": "stopped", "summary": "Komponenter: A, B" + "x" * 500})
        self.assertIn("med text i stället för att anropa ett verktyg", text)
        self.assertIn("Komponenter: A, B", text)
        self.assertLess(len(text), 400)
        self.assertIn("stegtaket", orsak({"status": "max_steps"}))
        self.assertIn("verifieringen", orsak({"status": "verification_failed", "summary": "saknar källa"}))
        self.assertIn("status konstigt", orsak({"status": "konstigt"}))
        src = Path(worker.__file__).read_text(encoding="utf-8")
        self.assertIn('**({"error": agent_fel_orsak(outcome)[:500]} if final_status == "failed" else {}),', src)
