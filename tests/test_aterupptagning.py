"""101: återupptagning per verifierat steg. Ett uppdrag som dör mitt i
leveransen (fönstret stängs, datorn startas om) körs om från sitt senaste
verifierade steg, och ingen extern sidoeffekt görs två gånger: push,
betallänk, publicering och kvitto. Riktiga git-repon i en temporär mapp;
databasen, Stripe och Vercel är attrapper som räknar anropen."""
import io
import json
import os
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, FakeDB, Res = base.worker, base.FakeDB, base.Res
agent = worker.agent
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import leverans  # noqa: E402
import projekt  # noqa: E402
import stegkontroll  # noqa: E402

LEVERANS = leverans.Leverans
TASK = "8e8e8e8e-0000-4000-8000-000000000101"
OK_TEST = "import unittest\n\nclass T(unittest.TestCase):\n    def test_ok(self):\n        self.assertTrue(True)\n"
KOD = "c" * 40


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


class Krasch(BaseException):
    """Som när processen dör: ingen except Exception i run_task fångar den."""


class ResumeDB(FakeDB):
    """Det som migration 042, 087 och 101 gör, i minnet."""
    def __init__(self):
        super().__init__()
        self.steg, self.kvitton, self.calls = {}, {}, []
        self.nodstopp = False
        self.krasch_vid = set()

    def rpc(self, name, args):
        self.calls.append(name)
        if name in self.krasch_vid:
            self.krasch_vid.discard(name)
            raise Krasch(name)
        if name.startswith("zeus_stegkontroll_"):
            return types.SimpleNamespace(execute=lambda: Res(self.stegkontroll(name, args)))
        if name == "zeus_leverans_kvittera":
            return types.SimpleNamespace(execute=lambda: Res(self.kvittera(args)))
        if name in ("zeus_projekt_kvitto", "zeus_granskning_for", "zeus_projekt_klar"):
            return types.SimpleNamespace(execute=lambda: Res(None))
        return super().rpc(name, args)

    def stegkontroll(self, name, args):
        if self.nodstopp:
            raise RuntimeError("zeus_spärr: nödstoppet är på")
        key = (args["p_task"], args["p_steg"], args["p_kodversion"], args["p_input_hash"])
        if name == "zeus_stegkontroll_hamta":
            return self.steg.get(key)
        if key in self.steg:
            return {"sparad": False}
        self.steg[key] = args["p_resultat"]
        return {"sparad": True}

    def kvittera(self, args):
        k = self.kvitton.get(args["p_task_id"])
        if k:
            if k["commit"] != args["p_commit_sha"]:
                raise RuntimeError("zeus_spärr: uppdraget har redan ett kvitto för en annan commit")
            return {**k["svar"], "redan": True}
        svar = {"kvitto_id": f"k{len(self.kvitton) + 1}", "levererad": bool(args["p_tester"].get("ok"))}
        self.kvitton[args["p_task_id"]] = {"commit": args["p_commit_sha"], "svar": svar}
        return svar


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)  # en git-process kan skriva kvar i städningen (CI 2026-10-19)
        t = Path(self.tmp.name).resolve()
        self.origin = t / "origin.git"
        git(t, "init", "-q", "--bare", "-b", "main", str(self.origin))
        # Ingen bakgrunds-gc i origin efter push: den kan skriva i mappen medan testet städar.
        git(self.origin, "config", "receive.autogc", "false")
        git(self.origin, "config", "gc.auto", "0")
        git(self.origin, "config", "maintenance.auto", "false")
        self.repo = t / "project-zeus"
        git(t, "clone", "-q", str(self.origin), str(self.repo))
        git(self.repo, "checkout", "-q", "-B", "main")
        (self.repo / "tests").mkdir()
        (self.repo / "tests" / "test_ok.py").write_text(OK_TEST, encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "start")
        git(self.repo, "push", "-q", "origin", "main")
        self.cwd = os.getcwd()
        self.db = ResumeDB()
        self.db.rows["agent_workers"] = [{"id": "w1", "enabled": True}]
        self.agentkorningar = 0
        self.saved = (agent.run_agent, worker.sync_reports, worker.log_db_event, worker.leverans.Leverans,
                      worker.stegkontroll.kodversion, worker.publicera_projekt, worker.rokprov.kontrollera,
                      worker.urllib.request.urlopen, worker.visuell.granska, worker.efterkontroll.kontrollera,
                      dict(os.environ))
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None
        worker.stegkontroll.kodversion = lambda rot=None: KOD
        repo = self.repo
        worker.leverans.Leverans = lambda root, task_id: LEVERANS(repo, task_id)

    def tearDown(self):
        (agent.run_agent, worker.sync_reports, worker.log_db_event, worker.leverans.Leverans,
         worker.stegkontroll.kodversion, worker.publicera_projekt, worker.rokprov.kontrollera,
         worker.urllib.request.urlopen, worker.visuell.granska, worker.efterkontroll.kontrollera, env) = self.saved
        os.environ.clear()
        os.environ.update(env)
        os.chdir(self.cwd)
        self.tmp.cleanup()

    def omstart(self):
        """recover_interrupted_tasks lägger uppdraget i kön; samma exekverare tar det igen."""
        row = self.db.rows["agent_tasks"][0]
        row.update(status="claimed", claimed_by="w1")

    def kor(self, task, krasch=None):
        try:
            worker.run_task(self.db, "w1", task, 5)
        except Krasch as e:
            if krasch is None:
                raise
            self.assertEqual(str(e), krasch)
            return None
        if krasch is not None:
            self.fail(f"kraschade inte vid {krasch}")
        return self.db.rows["agent_tasks"][0]


class Bygge(Base):
    def setUp(self):
        super().setUp()
        self.db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]
        self.db.rows["zeus_bygggodkannanden"] = [{"id": "g1", "status": "giltig"}]
        self.task = {"id": TASK, "goal": "[BYGGE] Bygg summa.", "bygg_godkannande_id": "g1", "source": "bygge"}
        self.testkorningar = 0
        verklig = LEVERANS.run_tests

        def run_tests(lev):
            self.testkorningar += 1
            return verklig(lev)
        self.run_tests_saved = LEVERANS.run_tests
        LEVERANS.run_tests = run_tests

        def run_agent(goal, **kw):
            self.agentkorningar += 1
            Path("app.py").write_text(f"def summa(a, b):\n    return a + b  # körning {self.agentkorningar}\n", encoding="utf-8")
            return {"status": "completed", "summary": "Summa är byggd."}
        agent.run_agent = run_agent

    def tearDown(self):
        LEVERANS.run_tests = self.run_tests_saved
        super().tearDown()

    def pushar(self):
        return self.db.calls.count("zeus_sidoeffekt_klar")

    def test_a_crash_after_the_push_resumes_without_a_new_run_test_run_or_push(self):
        self.db.krasch_vid.add("zeus_leverans_kvittera")
        self.kor(self.task, krasch="zeus_leverans_kvittera")
        self.assertEqual((self.agentkorningar, self.testkorningar, self.pushar()), (1, 1, 1))
        sha = git(self.origin, "rev-parse", "refs/heads/zeus/b-8e8e8e8e")
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual((self.agentkorningar, self.testkorningar, self.pushar()), (1, 1, 1))
        self.assertEqual(git(self.origin, "rev-parse", "refs/heads/zeus/b-8e8e8e8e"), sha)
        self.assertEqual(len(self.db.kvitton), 1)
        self.assertEqual(self.db.kvitton[TASK]["commit"], sha)
        self.assertIn("Summa är byggd.", row["result"])

    def test_a_crash_after_the_receipt_gives_the_same_receipt_and_nothing_new(self):
        verklig, kraschat = self.db.kvittera, []

        def kvittera(args):
            svar = verklig(args)
            if not kraschat:
                kraschat.append(1)
                raise Krasch("efter kvittot")
            return svar
        self.db.kvittera = kvittera
        self.kor(self.task, krasch="efter kvittot")
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual((self.agentkorningar, self.testkorningar, self.pushar()), (1, 1, 1))
        self.assertEqual(len(self.db.kvitton), 1)
        self.assertIn("Kvitto k1", row["result"])

    def test_a_new_code_version_runs_every_step_again(self):
        self.db.krasch_vid.add("zeus_leverans_kvittera")
        self.kor(self.task, krasch="zeus_leverans_kvittera")
        worker.stegkontroll.kodversion = lambda rot=None: "d" * 40
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual((self.agentkorningar, self.testkorningar), (2, 2))
        # Ny commit (agenten skrev annorlunda), ny push av grenen; inget dubbelt kvitto.
        self.assertEqual(self.pushar(), 2)
        self.assertEqual(len(self.db.kvitton), 1)

    def test_the_emergency_stop_stops_a_resume_before_any_step(self):
        self.db.krasch_vid.add("zeus_leverans_kvittera")
        self.kor(self.task, krasch="zeus_leverans_kvittera")
        self.db.nodstopp = True
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "failed")
        self.assertIn("nödstoppet", row["error"])
        self.assertEqual((self.agentkorningar, self.testkorningar, self.pushar()), (1, 1, 1))
        self.assertEqual(self.db.kvitton, {})

    def test_a_cancelled_task_does_not_push_after_the_tests(self):
        def run_tests(lev):
            self.testkorningar += 1
            self.db.rows["agent_tasks"][0]["status"] = "cancelled"  # ägaren stoppar under testerna
            return {"ok": True, "kommando": "unittest", "antal": 1, "misslyckade": 0}
        LEVERANS.run_tests = run_tests
        row = self.kor(self.task)
        self.assertNotEqual(row["status"], "completed")
        self.assertEqual(self.pushar(), 0)
        self.assertEqual(self.db.kvitton, {})

    def test_a_verified_agent_step_is_kept_only_for_its_own_commit(self):
        self.db.krasch_vid.add("zeus_leverans_kvittera")
        self.kor(self.task, krasch="zeus_leverans_kvittera")
        # Commiten försvinner (t.ex. en ny klon på datorn): agenten körs igen.
        git(self.repo, "branch", "-D", "zeus/b-8e8e8e8e")
        git(self.repo, "update-ref", "-d", "refs/remotes/origin/zeus/b-8e8e8e8e")
        git(self.repo, "reflog", "expire", "--expire=now", "--all")
        git(self.repo, "gc", "-q", "--prune=now")
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual(self.agentkorningar, 2)


class Projekt(Base):
    def setUp(self):
        super().setUp()
        os.environ["ZEUS_PRODUKTER_REPO"] = str(self.repo)
        os.environ["SUPABASE_URL"] = "https://x.supabase.co"
        os.environ["SUPABASE_SERVICE_ROLE_KEY"] = "test"
        self.db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]
        self.db.rows["board_projects"] = [{"id": "p1", "slug": "frisor", "status": "aktiv"}]
        self.task = {"id": TASK, "goal": "[PROJEKT] Bygg sajten.", "projekt_id": "p1"}
        self.vercel = {"projekt": None, "skapade": 0, "anrop": 0}
        self.stripe = []

        def publicera(task_id):
            self.vercel["anrop"] += 1
            if self.vercel["projekt"] is None:  # zeus_projekt_publicera_lage
                self.vercel["skapade"] += 1
                self.vercel["projekt"] = "prj_1"
            return {"vercel_projekt": self.vercel["projekt"], "url": "https://frisor.example.se"}
        worker.publicera_projekt = publicera
        worker.rokprov.kontrollera = lambda mapp: {"ok": True, "fel": [], "varningar": []}
        self.visuella = []

        def granska(mapp, ut):
            self.visuella.append(str(ut))
            return {"ok": True, "fel": [], "varningar": [], "vyer": ["desktop", "mobil"], "skarmbilder": []}
        worker.visuell.granska = granska
        self.efterkontroller = []

        def efter(url, task_id, **kw):
            self.efterkontroller.append(url)
            return {"ok": True, "fel": [], "version": True, "forsok": 1, "url": url}
        worker.efterkontroll.kontrollera = efter

        def urlopen(req, timeout=None):
            body = json.loads(req.data.decode("utf-8"))
            self.stripe.append(body)
            return _Svar({"betallank": f"https://buy.stripe.com/test_{len(self.stripe)}"})
        worker.urllib.request.urlopen = urlopen

        def run_agent(goal, board_ops=None, **kw):
            self.agentkorningar += 1
            lank = board_ops["projekt_saljlank"]({"namn": f"Bokning {self.agentkorningar}", "pris_sek": 99 + self.agentkorningar})
            Path("frisor").mkdir(exist_ok=True)
            Path("frisor/index.html").write_text(
                f'<!doctype html><html lang="sv"><head><title>Frisör</title></head><body><main><h1>Boka</h1>'
                f'<a href="{lank["betallank"]}">Köp</a></main></body></html>', encoding="utf-8")
            # #104/#105: projektets egna tester bredvid mappen.
            Path("zeus_tests/frisor").mkdir(parents=True, exist_ok=True)
            Path("zeus_tests/frisor/test_sida.py").write_text(
                'import unittest\nfrom pathlib import Path\n'
                'class Sida(unittest.TestCase):\n'
                '    def test_boka(self):\n'
                '        self.assertIn("Boka", Path("frisor/index.html").read_text(encoding="utf-8"))\n',
                encoding="utf-8")
            return {"status": "completed", "summary": "Sajten är byggd."}
        agent.run_agent = run_agent

    def test_a_crash_after_the_push_does_not_charge_publish_or_push_twice(self):
        self.db.krasch_vid.add("zeus_projekt_kvitto")
        self.kor(self.task, krasch="zeus_projekt_kvitto")
        main = git(self.origin, "rev-parse", "refs/heads/main")
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual(self.agentkorningar, 1)
        self.assertEqual(len(self.stripe), 1)
        self.assertEqual(self.vercel["skapade"], 1)
        self.assertEqual(len(self.visuella), 1)  # samma commit: det verifierade steget används
        self.assertEqual(git(self.origin, "rev-parse", "refs/heads/main"), main)
        # start, agentens arbete och besöksräknaren; inget mer efter omstarten.
        self.assertEqual(git(self.origin, "rev-list", "--count", "main"), "3")
        self.assertIn("pushade", row["result"])

    def test_a_crash_before_the_agent_step_was_saved_gives_one_payment_link(self):
        # Agenten körs om (inget verifierat steg än) och väljer ett annat namn och pris.
        self.db.krasch_vid.add("zeus_stegkontroll_spara")
        self.kor(self.task, krasch="zeus_stegkontroll_spara")
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual(self.agentkorningar, 2)
        self.assertEqual(len(self.stripe), 1)
        self.assertIn("test_1", git(self.origin, "show", "main:frisor/index.html"))

    def test_a_paused_project_does_not_resume(self):
        self.db.krasch_vid.add("zeus_projekt_kvitto")
        self.kor(self.task, krasch="zeus_projekt_kvitto")
        verklig = self.db.stegkontroll

        def pausad(name, args):
            raise RuntimeError("zeus_spärr: projektet är inte aktivt eller saknar mandat")
        self.db.stegkontroll = pausad
        self.omstart()
        row = self.kor(self.task)
        self.db.stegkontroll = verklig
        self.assertEqual(row["status"], "failed")
        self.assertIn("mandat", row["error"])
        self.assertEqual((self.agentkorningar, len(self.stripe), self.vercel["anrop"]), (1, 1, 1))


class _Svar(io.BytesIO):
    def __init__(self, data):
        super().__init__(json.dumps(data).encode("utf-8"))

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class Modul(unittest.TestCase):
    def test_no_code_version_means_nothing_is_reused(self):
        db = ResumeDB()
        s = stegkontroll.Stegkontroll(db, TASK, None)
        self.assertFalse(s.spara("tester", {"sha": "a"}, {"ok": True}))
        self.assertIsNone(s.hamta("tester", {"sha": "a"}))
        self.assertEqual(db.calls, [])

    def test_a_network_error_runs_the_step_but_a_block_stops_it(self):
        class Trasig(ResumeDB):
            def rpc(self, name, args):
                raise RuntimeError("anslutningen bröts")
        self.assertIsNone(stegkontroll.Stegkontroll(Trasig(), TASK, KOD).hamta("tester", {}))
        db = ResumeDB()
        db.nodstopp = True
        with self.assertRaises(stegkontroll.StegSparr):
            stegkontroll.Stegkontroll(db, TASK, KOD).hamta("tester", {})

    def test_the_input_hash_ignores_key_order(self):
        self.assertEqual(stegkontroll.indata_hash({"a": 1, "b": 2}), stegkontroll.indata_hash({"b": 2, "a": 1}))
        self.assertNotEqual(stegkontroll.indata_hash({"a": 1}), stegkontroll.indata_hash({"a": 2}))


if __name__ == "__main__":
    unittest.main()
