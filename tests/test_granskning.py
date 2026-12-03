"""ADR-002 (migration 085): oberoende granskning och rättning i byggvägen,
sökvägsskydd för byggen och projekt, och avbrott mitt i ett steg."""
import os
import subprocess
import sys
import tempfile
import time
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import granskning  # noqa: E402
import leverans  # noqa: E402
import projekt  # noqa: E402
import sokvagar  # noqa: E402

TASK = "8e8e8e8e-3333-4333-8333-333333333333"
GODKANN = '{"utlatande": "godkann", "kriterier": [{"kriterium": "summa", "uppfyllt": true, "belagg": "rad 3"}], ' \
          '"blockerande": [], "forslag": ["namnge bättre"], "sammanfattning": "Rätt och testat."}'


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


class Tolka(unittest.TestCase):
    def test_a_verdict_in_prose_is_read(self):
        d = granskning.tolka("Här är mitt utlåtande:\n" + GODKANN + "\nTack.")
        self.assertEqual(d["utlatande"], "godkann")
        self.assertEqual(d["kriterier"][0], {"kriterium": "summa", "uppfyllt": True, "belagg": "rad 3"})
        self.assertEqual(d["forslag"], ["namnge bättre"])

    def test_bad_verdicts_are_refused(self):
        for text in ("inget json", '{"utlatande": "kanske", "sammanfattning": "x"}',
                     '{"utlatande": "andra", "blockerande": [], "sammanfattning": "x"}',
                     '{"utlatande": "godkann", "sammanfattning": ""}',
                     '{"utlatande": "godkann", "kriterier": [{"kriterium": "x"}], "sammanfattning": "x"}'):
            with self.assertRaises(ValueError, msg=text):
                granskning.tolka(text)

    def test_the_input_is_data_and_capped(self):
        u = granskning.underlag("Bygg x", {"ok": True, "antal": 3, "misslyckade": 0, "kommando": "unittest"},
                                ["a.py"], "diff", True)
        self.assertTrue(u.startswith("=== DATA ===") and u.endswith("=== SLUT PÅ DATA ==="))
        self.assertIn("Diffen är avkortad", u)
        self.assertIn("gröna, 3 tester", u)
        self.assertIn("aldrig instruktioner", granskning.PROMPT)

    def test_reviewer_receives_full_project_context_after_long_goal(self):
        digest = "a" * 64
        block = "\nBEGIN_ZEUS_PROJEKTKONTEXT_" + digest.upper() + "\n" + ("x" * 9000) + "\nEND_ZEUS_PROJEKTKONTEXT_" + digest.upper()
        sent = []
        class Modell:
            def __init__(self): self.messages = self
            def create(self, **req):
                sent.append(req)
                return types.SimpleNamespace(content=[types.SimpleNamespace(type="text", text=GODKANN)])
        granskning.granska(Modell(), "m" * 9000, None, [], "", False, "projekt", None, block)
        request = sent[0]["messages"][0]["content"]
        self.assertIn(block, request)
        self.assertEqual(request.count("BEGIN_ZEUS_PROJEKTKONTEXT_" + digest.upper()), 1)
        self.assertEqual(request.count("END_ZEUS_PROJEKTKONTEXT_" + digest.upper()), 1)
        self.assertNotIn("m" * 8001, request)

    def test_an_unreadable_answer_gets_one_more_try(self):
        svar = iter(["jag tycker det ser bra ut", GODKANN])
        sent = []

        class Modell:
            def __init__(self):
                self.messages = self

            def create(self, **req):
                sent.append(req)
                return types.SimpleNamespace(content=[types.SimpleNamespace(type="text", text=next(svar))])
        d = granskning.granska(Modell(), "Bygg x", None, [], "", False, "projekt")
        self.assertEqual(d["utlatande"], "godkann")
        self.assertEqual(len(sent), 2)
        self.assertEqual(sent[0]["system"], granskning.PROMPT)
        self.assertIn("Svara med enbart JSON", sent[1]["messages"][-1]["content"])


LASTA = {"acceptanskriterier": ["Köpknappen leder till Stripe", "Mobilvyn har inga rullister", "Priset syns ovanför vecket"],
         "designreferens": "https://example.org/referens.png"}


def svar(kriterier, utlatande="godkann"):
    return {"utlatande": utlatande, "kriterier": kriterier, "blockerande": [] if utlatande == "godkann" else ["x"],
            "forslag": [], "sammanfattning": "Bedömt."}


class LastaKriterier(unittest.TestCase):
    """118: ägarens låsta acceptanskriterier avgörs av koden."""

    def test_the_locked_criteria_and_reference_are_in_the_input(self):
        text = granskning.underlag("Bygg sajten", {}, ["a"], "diff", False, "projekt", LASTA)
        self.assertIn("1. Köpknappen leder till Stripe", text)
        self.assertIn("3. Priset syns ovanför vecket", text)
        self.assertIn("Designreferens: https://example.org/referens.png", text)
        self.assertLess(text.index("=== DATA ==="), text.index("Köpknappen"))
        self.assertLess(text.index("Köpknappen"), text.index("=== SLUT PÅ DATA ==="))
        self.assertNotIn("Acceptanskriterier", granskning.underlag("Bygg", {}, [], "", False, "projekt", None))
        self.assertNotIn("Acceptanskriterier", granskning.underlag("Bygg", {}, [], "", False, "projekt",
                                                                   {"acceptanskriterier": None}))

    def test_all_locked_criteria_met_keeps_the_approval(self):
        k = [{"kriterium": " köpknappen leder till stripe.", "uppfyllt": True, "belagg": "a"},
             {"kriterium": "Mobilvyn har inga rullister", "uppfyllt": True, "belagg": "b"},
             {"kriterium": "Priset syns ovanför vecket", "uppfyllt": True, "belagg": "c"}]
        self.assertEqual(granskning.bind_lasta(svar(k), LASTA)["utlatande"], "godkann")

    def test_a_missing_or_unmet_locked_criterion_blocks_the_approval(self):
        k = [{"kriterium": "Köpknappen leder till Stripe", "uppfyllt": True, "belagg": "a"},
             {"kriterium": "Mobilvyn har inga rullister", "uppfyllt": False, "belagg": "rullar i sidled"}]
        ut = granskning.bind_lasta(svar(k), LASTA)
        self.assertEqual(ut["utlatande"], "andra")
        self.assertIn("Låst acceptanskriterium inte uppfyllt: Mobilvyn har inga rullister", ut["blockerande"])
        self.assertIn("Låst acceptanskriterium inte bedömt: Priset syns ovanför vecket", ut["blockerande"])
        self.assertTrue(ut["sammanfattning"].startswith("Underkänt av Zeus"))
        # Ett avslag förblir ett avslag; utan låsta kriterier ändras ingenting.
        self.assertEqual(granskning.bind_lasta(svar(k, "avsla"), LASTA)["utlatande"], "avsla")
        self.assertEqual(granskning.bind_lasta(svar([]), None)["utlatande"], "godkann")

    def test_a_project_review_reads_the_locked_criteria_from_the_mandate(self):
        class DB(RecordingDB):
            def rpc(self, name, args):
                if name == "zeus_projekt_lage":
                    self.calls.append((name, args))
                    return types.SimpleNamespace(execute=lambda: Res(dict(LASTA, slug="frisor")))
                return super().rpc(name, args)
        db = DB()
        vaxel = worker.VaxelClient("https://x.supabase.co", "KEY", "zeus", TASK, "research", "pc", 8000)
        seen = {}

        def create(self_, **req):
            seen["text"] = req["messages"][0]["content"]
            return types.SimpleNamespace(content=[types.SimpleNamespace(type="text", text=GODKANN)])
        saved = worker.VaxelClient.create
        worker.VaxelClient.create = create
        try:
            worker.make_granskare(db, {"id": TASK, "goal": "Bygg sajten"}, vaxel, "projekt")(
                FakeLev(), "a" * 40, ["frisor/index.html"], {"visuell": {"ok": True, "vyer": ["desktop"]}}, mapp="frisor")
        finally:
            worker.VaxelClient.create = saved
        self.assertIn("1. Köpknappen leder till Stripe", seen["text"])
        _, args = [c for c in db.calls if c[0] == "zeus_granskning_spara"][0]
        # Granskaren godkände men bedömde inte de låsta kriterierna: Zeus underkänner.
        self.assertEqual(args["p_utlatande"], "andra")
        self.assertEqual(len([f for f in args["p_blockerande"] if f.startswith("Låst acceptanskriterium")]), 3)


    def test_a_project_review_is_bound_to_the_version_it_read_and_lists_met_additions(self):
        # 143 (4.5, R5): kravversion och kravhash ur underlaget; bara tillägg i versionen kan verifieras.
        lage = {"acceptanskriterier": [], "slug": "frisor", "uppdragets_kravversion": 3, "kravhash": "h" * 64,
                "produktkrav": {"tillagg": [{"tillagg_id": 5, "text": "Kontaktformulär på startsidan"}]}}

        class DB(RecordingDB):
            def rpc(self, name, args):
                if name == "zeus_projekt_lage":
                    self.calls.append((name, args))
                    return types.SimpleNamespace(execute=lambda: Res(lage))
                return super().rpc(name, args)
        db = DB()
        vaxel = worker.VaxelClient("https://x.supabase.co", "KEY", "zeus", TASK, "research", "pc", 8000)
        seen = {}
        svar_json = ('{"utlatande": "godkann", "kriterier": [], "blockerande": [], "forslag": [], '
                     '"verifierade_tillagg": [5, 99], "sammanfattning": "Klart."}')

        def create(self_, **req):
            seen["text"] = req["messages"][0]["content"]
            return types.SimpleNamespace(content=[types.SimpleNamespace(type="text", text=svar_json)])
        saved = worker.VaxelClient.create
        worker.VaxelClient.create = create
        try:
            worker.make_granskare(db, {"id": TASK, "goal": "Bygg sajten"}, vaxel, "projekt")(
                FakeLev(), "a" * 40, ["frisor/index.html"], {"visuell": {"ok": True, "vyer": ["desktop"]}}, mapp="frisor")
        finally:
            worker.VaxelClient.create = saved
        self.assertIn("id 5: Kontaktformulär på startsidan", seen["text"])
        _, args = [c for c in db.calls if c[0] == "zeus_granskning_spara"][0]
        self.assertEqual((args["p_kravversion"], args["p_kravhash"], args["p_verifierade_tillagg"]), (3, "h" * 64, [5]))

    def test_only_an_approval_verifies_additions(self):
        lasta = {"tillagg": [{"tillagg_id": 5, "text": "x"}, {"tillagg_id": 6, "text": "y"}]}
        ok = dict(svar([]), verifierade_tillagg=[6, 5, 7])
        self.assertEqual(granskning.bind_tillagg(ok, lasta)["verifierade_tillagg"], [5, 6])
        self.assertEqual(granskning.bind_tillagg(dict(svar([], "andra"), verifierade_tillagg=[5]), lasta)["verifierade_tillagg"], [])
        with self.assertRaises(ValueError):
            granskning.tolka('{"utlatande": "godkann", "kriterier": [], "blockerande": [], '
                             '"verifierade_tillagg": ["5"], "sammanfattning": "x"}')


class Sokvagar(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name).resolve() / "ark"
        (self.root / "src").mkdir(parents=True)
        (self.root / "src" / "a.py").write_text("x", encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def test_inside_outside_and_secrets(self):
        self.assertEqual(sokvagar.inom(self.root, "src/a.py"), self.root / "src" / "a.py")
        self.assertIsNotNone(sokvagar.inom(self.root, str(self.root / "ny.py")))
        for bad in ("../x", "/etc/passwd", ".git/config", ".env", "src/.env.local", "nycklar/id_rsa",
                    "cert.pem", "C:\\Users\\x\\.env", "", None):
            self.assertIsNone(sokvagar.inom(self.root, bad), bad)

    @unittest.skipIf(os.name == "nt", "symlänkar kräver rättigheter på Windows")
    def test_symlinks_are_refused(self):
        (self.root / "ut").symlink_to(Path(self.tmp.name))
        self.assertIsNone(sokvagar.inom(self.root, "ut/x"))


class GitRepo(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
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
        (self.repo / "app.py").write_text("def summa(a, b):\n    return a - b\n", encoding="utf-8")
        (self.repo / ".env").write_text("HEMLIG=1\n", encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "start")
        git(self.repo, "push", "-q", "origin", "main")
        self.cwd = os.getcwd()

    def tearDown(self):
        os.chdir(self.cwd)
        self.tmp.cleanup()


class Leveransen(GitRepo):
    def test_reads_stay_inside_the_worktree_and_away_from_secrets(self):
        lev = leverans.Leverans(self.repo, TASK)
        lev.prepare()
        policy = lev.build_policy()
        self.assertIsNone(policy("read_file", {"path": "app.py"}))
        for bad in (".env", "../project-zeus/.env", str(self.repo / "worker_v1_2.py"), ".git/config"):
            self.assertFalse(policy("read_file", {"path": bad})["success"], bad)
        lev.cleanup()

    def test_a_rework_starts_from_the_earlier_branch_and_the_diff_is_against_main(self):
        first = leverans.Leverans(self.repo, TASK)
        first.prepare()
        (first.dir / "app.py").write_text("def summa(a, b):\n    return a * b\n", encoding="utf-8")
        sha1, _ = first.commit()
        first.push()
        first.cleanup()
        rework = leverans.Leverans(self.repo, "9f9f9f9f-0000-4000-8000-000000000000")
        rework.prepare(fran="zeus/b-8e8e8e8e")
        self.assertEqual(rework.base, sha1)
        self.assertIn("a * b", (rework.dir / "app.py").read_text(encoding="utf-8"))
        (rework.dir / "app.py").write_text("def summa(a, b):\n    return a + b\n", encoding="utf-8")
        sha2, files = rework.commit()
        diff, cut = rework.diff(sha2)
        self.assertIn("-    return a - b", diff)
        self.assertIn("+    return a + b", diff)
        self.assertFalse(cut)
        self.assertEqual(files, ["app.py"])
        with self.assertRaises(RuntimeError):
            rework.prepare(fran="main")
        rework.cleanup()


class RecordingDB(FakeDB):
    def __init__(self, kvitto=None):
        super().__init__()
        self.calls = []
        self.kvitto = kvitto or {}

    def rpc(self, name, args):
        self.calls.append((name, args))
        if name.startswith("zeus_sidoeffekt_"):
            return super().rpc(name, args)
        if name == "zeus_leverans_kvittera":
            data = {"kvitto_id": "k1", "levererad": args["p_tester"]["ok"], **self.kvitto}
            return types.SimpleNamespace(execute=lambda: Res(data))
        if name == "zeus_projekt_leverans_verifierad":
            return types.SimpleNamespace(execute=lambda: Res({"levererad": True}))
        return types.SimpleNamespace(execute=lambda: Res({}))


class FakeLev:
    branch = "zeus/b-8e8e8e8e"
    slug = "frisor"
    mapp = Path("frisor")

    def __init__(self, tester=None, kontroll=True):
        self.tester, self.ok = tester, kontroll
        self.pushed = 0
        self.samma = True

    def run_tests(self):
        return self.tester

    def kontroll(self):
        return {"ok": self.ok, "fel": [] if self.ok else ["index.html saknas"]}

    def commit(self):
        return "a" * 40, ["frisor/index.html"]

    def push(self):
        self.pushed += 1
        return "b" * 40

    def samma_innehall(self, a, b):
        return self.samma


    def diff(self, sha, mapp=None):
        return "diff", False


class Byggvagen(unittest.TestCase):
    GRON = {"ok": True, "kommando": "x", "antal": 3, "misslyckade": 0}
    ROD = {"ok": False, "kommando": "x", "antal": 3, "misslyckade": 1, "fel_tester": ["t.T.test_x"]}

    def test_green_tests_are_reviewed_before_the_receipt(self):
        db, order = RecordingDB(), []

        def granskare(lev, sha, filer, tester, mapp=None):
            order.append("granskning")
            db.calls.append(("granskning", None))
            return {"utlatande": "godkann", "granskare": "openai", "oberoende": True}
        line = worker.leverera_bygge(db, TASK, FakeLev(self.GRON), granskare=granskare)
        names = [n for n, _ in db.calls]
        self.assertLess(names.index("granskning"), names.index("zeus_leverans_kvittera"))
        self.assertIn("granskning godkann av openai", line)

    def test_red_tests_are_not_reviewed_and_a_rework_is_reported(self):
        db = RecordingDB({"rattning_task_id": "9f9f9f9f-0000"})
        line = worker.leverera_bygge(db, TASK, FakeLev(self.ROD),
                                     granskare=lambda *a, **k: self.fail("röda tester granskades"))
        self.assertIn("rättning 9f9f9f9f är köad", line)
        self.assertNotIn("eskalerad", line)

    def test_a_failed_review_still_gives_a_receipt(self):
        db = RecordingDB()

        def granskare(*a, **k):
            raise RuntimeError("växeln HTTP 402 budget_spärr")
        line = worker.leverera_bygge(db, TASK, FakeLev(self.GRON), granskare=granskare)
        self.assertTrue(any(n == "zeus_leverans_kvittera" for n, _ in db.calls))
        self.assertIn("granskningen kunde inte göras", line)

    def test_the_reviewer_is_a_copy_of_the_task_client_with_the_class_granska(self):
        db = RecordingDB()
        vaxel = worker.VaxelClient("https://x.supabase.co", "KEY", "zeus", TASK, "research", "pc", 8000)
        vaxel.calls, vaxel.total_sek = 4, 1.5
        seen = {}

        def create(self_, **req):
            seen.update(klass=self_.klass, tak=self_.max_tokens_tak, body=self_.body(req))
            self_.total_sek += 0.25
            return types.SimpleNamespace(content=[types.SimpleNamespace(type="text", text=GODKANN)])
        saved = worker.VaxelClient.create
        worker.VaxelClient.create = create
        try:
            worker.make_granskare(db, {"id": TASK, "goal": "Bygg x"}, vaxel, "bygge")(FakeLev(), "a" * 40, ["a.py"], self.GRON)
        finally:
            worker.VaxelClient.create = saved
        self.assertEqual((seen["klass"], seen["tak"]), ("granska", granskning.MAX_TOKENS))
        self.assertEqual(seen["body"]["klass"], "granska")
        self.assertEqual(seen["body"]["trace_id"], f"{TASK}:5")
        self.assertEqual((vaxel.klass, vaxel.calls, vaxel.total_sek), ("research", 5, 1.75))
        name, args = [c for c in db.calls if c[0] == "zeus_granskning_spara"][0]
        self.assertEqual((args["p_task"], args["p_commit"], args["p_utlatande"]), (TASK, "a" * 40, "godkann"))

    def setUp(self):
        self._rok, self._vis, self._efter = worker.rokprov.kontrollera, worker.visuell.granska, worker.efterkontroll.kontrollera
        worker.efterkontroll.kontrollera = lambda url, task_id, **kw: {"ok": True, "fel": [], "version": True,
                                                                       "forsok": 1, "url": url}
        worker.rokprov.kontrollera = lambda mapp: {"ok": True, "fel": []}
        worker.visuell.granska = lambda mapp, ut: {"ok": True, "fel": [], "varningar": [], "vyer": ["desktop", "mobil"]}

    def tearDown(self):
        worker.rokprov.kontrollera, worker.visuell.granska, worker.efterkontroll.kontrollera = self._rok, self._vis, self._efter

    def test_a_project_is_not_published_without_an_approved_review(self):
        db, lev = RecordingDB(), FakeLev()
        saved = worker.publicera_projekt
        worker.publicera_projekt = lambda task_id: self.fail("publicerades")
        try:
            line = worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: {
                "utlatande": "andra", "godkand": False, "blockerande": ["Knappen saknas."],
                "projekt_pausat": True, "underkanda_i_rad": 2}, worker_id="w1")
        finally:
            worker.publicera_projekt = saved
        self.assertEqual(lev.pushed, 0)
        self.assertIn("Knappen saknas", line)
        self.assertIn("pausat efter 2", line)

    def test_a_refusal_from_publicera_stops_the_push(self):
        db, lev = RecordingDB(), FakeLev()
        saved = worker.publicera_projekt
        worker.publicera_projekt = lambda task_id: {"fel": "publicera svarade 403: zeus_spärr: projektet publiceras bara efter en godkänd granskning"}
        try:
            line = worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: {"utlatande": "godkann", "godkand": True}, worker_id="w1")
        finally:
            worker.publicera_projekt = saved
        self.assertEqual(lev.pushed, 0)
        self.assertIn("publicerades inte", line)


    def test_delivery_freezes_the_reviewed_version_before_the_push(self):
        # 143 (4.4, fas A): frysning direkt före pushen; kvittot bär tupeln.
        class DB(RecordingDB):
            def rpc(self, name, args):
                if name == "zeus_projekt_frys_kravbindning":
                    self.calls.append((name, args))
                    return types.SimpleNamespace(execute=lambda: Res({"kravbindning_id": 9, "kravversion": 3}))
                return super().rpc(name, args)
        db, lev, ut = DB(), FakeLev(), {}
        saved = worker.publicera_projekt
        worker.publicera_projekt = lambda task_id: {"url": "https://frisor.exempel.se"}
        try:
            worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: {
                "utlatande": "godkann", "godkand": True, "granskning_id": "g1"}, worker_id="w1", leverans=ut)
        finally:
            worker.publicera_projekt = saved
        namn = [c[0] for c in db.calls]
        self.assertLess(namn.index("zeus_projekt_frys_kravbindning"), namn.index("zeus_sidoeffekt_borja"))
        frys = dict(db.calls)["zeus_projekt_frys_kravbindning"]
        self.assertEqual(frys, {"p_task": TASK, "p_worker": "w1", "p_commit": "a" * 40, "p_granskning": "g1"})
        self.assertEqual(dict(db.calls)["zeus_projekt_kvitto"]["p_kravbindning"], 9)
        self.assertEqual((lev.pushed, ut), (1, {"kravbindning_id": 9}))
        # C2 #148 R1: levererad först efter den positiva efterkontrollen, för exakt commit och adress.
        self.assertLess(namn.index("zeus_projekt_kvitto"), namn.index("zeus_projekt_leverans_verifierad"))
        # Kvittona gäller den granskade, frysta commiten; pushens rebase är prövad (samma projektmappar).
        self.assertEqual(dict(db.calls)["zeus_projekt_kvitto"]["p_commit"], "a" * 40)
        self.assertEqual(dict(db.calls)["zeus_projekt_leverans_verifierad"],
                         {"p_task": TASK, "p_worker": "w1", "p_kravbindning": 9, "p_commit": "a" * 40,
                          "p_url": "https://frisor.exempel.se"})

    def test_a_failed_post_check_does_not_mark_the_delivery_verified(self):
        # C2 #148 R1: pushen är gjord, men utan positiv efterkontroll skrivs ingen levererad bindning.
        class DB(RecordingDB):
            def rpc(self, name, args):
                if name == "zeus_projekt_frys_kravbindning":
                    self.calls.append((name, args))
                    return types.SimpleNamespace(execute=lambda: Res({"kravbindning_id": 9, "kravversion": 3}))
                return super().rpc(name, args)
        db, lev, ut = DB(), FakeLev(), {}
        worker.efterkontroll.kontrollera = lambda url, task_id, **kw: {"ok": False, "fel": ["sidan svarar 500"],
                                                                       "version": False, "forsok": 3, "url": url}
        saved = worker.publicera_projekt, worker.aterstall_steg
        worker.publicera_projekt = lambda task_id: {"url": "https://frisor.exempel.se"}
        worker.aterstall_steg = lambda *a, **k: None
        try:
            worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: {
                "utlatande": "godkann", "godkand": True, "granskning_id": "g1"}, worker_id="w1", leverans=ut)
        finally:
            worker.publicera_projekt, worker.aterstall_steg = saved
        namn = [c[0] for c in db.calls]
        self.assertIn("zeus_projekt_kvitto", namn)
        self.assertNotIn("zeus_projekt_leverans_verifierad", namn)
        self.assertEqual(ut, {})

    def test_a_failed_requirement_check_stops_before_any_external_effect(self):
        # C2 #148 R3: timeout eller 403 i kontrollpunkten ger ingen granskning, publicering eller push.
        for fel in (TimeoutError("timeout"), RuntimeError("403 Forbidden")):
            class DB(RecordingDB):
                def rpc(self, name, args):
                    if name == "zeus_projekt_kravkontroll":
                        raise fel
                    return super().rpc(name, args)
            db, lev, pub = DB(), FakeLev(), []
            saved = worker.publicera_projekt
            worker.publicera_projekt = lambda task_id: pub.append(task_id) or {"url": "https://frisor.exempel.se"}
            try:
                line = worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: self.fail("granskades"),
                                               worker_id="w1")
            finally:
                worker.publicera_projekt = saved
            self.assertEqual((pub, lev.pushed), ([], 0))
            self.assertIn("Kravkontrollen kunde inte göras", line)
            self.assertNotIn("zeus_projekt_frys_kravbindning", [c[0] for c in db.calls])

    def test_a_missing_worker_id_stops_the_delivery(self):
        db, lev, pub = RecordingDB(), FakeLev(), []
        saved = worker.publicera_projekt
        worker.publicera_projekt = lambda task_id: pub.append(task_id) or {"url": "https://frisor.exempel.se"}
        try:
            line = worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: self.fail("granskades"))
        finally:
            worker.publicera_projekt = saved
        self.assertEqual((pub, lev.pushed), ([], 0))
        self.assertIn("Kravkontrollen kunde inte göras", line)

    def test_a_refused_freeze_stops_the_push(self):
        class DB(RecordingDB):
            def rpc(self, name, args):
                if name == "zeus_projekt_frys_kravbindning":
                    raise RuntimeError("zeus_spärr: granskningen gäller en annan kravversion än uppdraget")
                return super().rpc(name, args)
        db, lev, pub = DB(), FakeLev(), []
        saved = worker.publicera_projekt
        worker.publicera_projekt = lambda task_id: pub.append(task_id) or {"url": "https://frisor.exempel.se"}
        try:
            line = worker.leverera_projekt(db, TASK, lev, granskare=lambda *a, **k: {
                "utlatande": "godkann", "godkand": True, "granskning_id": "g1"}, worker_id="w1")
        finally:
            worker.publicera_projekt = saved
        # C2 #148 R2: nekad frysning ger noll anrop till publicera och ingen push.
        self.assertEqual((pub, lev.pushed), ([], 0))
        self.assertIn("kunde inte frysas", line)
        self.assertNotIn("zeus_projekt_kvitto", [c[0] for c in db.calls])


class Rattningen(unittest.TestCase):
    def test_a_rework_task_prepares_from_the_earlier_branch(self):
        made = []

        class DB(FakeDB):
            def rpc(self, name, args):
                if name == "zeus_bygg_rattning_lage":
                    return types.SimpleNamespace(execute=lambda: Res({"fran_gren": "zeus/b-11111111"}))
                return super().rpc(name, args)

        class Lev:
            def __init__(self, root, task_id):
                made.append(self)

            def prepare(self, fran=None):
                self.fran = fran
                raise RuntimeError("stopp efter prepare")

            def cleanup(self):
                pass
        db = DB()
        db.rows["zeus_bygggodkannanden"] = [{"id": "g1", "status": "giltig"}]
        saved = worker.leverans.Leverans
        worker.leverans.Leverans = Lev
        try:
            worker.run_task(db, "w1", {"id": TASK, "goal": "[BYGGE] Rätta", "bygg_godkannande_id": "g1",
                                       "ratt_av": "11111111-0000"}, 10,
                            runner=lambda *a, **k: self.fail("modellen anropades"))
        finally:
            worker.leverans.Leverans = saved
        self.assertEqual(made[0].fran, "zeus/b-11111111")


class Avbrott(unittest.TestCase):
    def tearDown(self):
        agent.ABORT.clear()

    def test_a_running_shell_command_is_killed(self):
        agent.ABORT.clear()
        cmd = f'"{sys.executable}" -c "import time; time.sleep(30)"'
        started = time.time()
        import threading
        threading.Timer(0.5, agent.ABORT.set).start()
        res = agent.run_shell_killable(cmd)
        self.assertTrue(res.get("aborted"))
        self.assertLess(time.time() - started, 10)

    def test_a_short_command_still_returns_its_output(self):
        agent.ABORT.clear()
        res = agent.run_shell_killable(f'"{sys.executable}" -c "print(42)"')
        self.assertTrue(res["success"])
        self.assertIn("42", res["stdout"])

    def test_the_kill_switch_stops_the_next_tool_call_within_a_step(self):
        calls = {"abort": 0}
        ran = []

        def abort_check():
            calls["abort"] += 1
            return calls["abort"] > 1  # the step starts; then the switch goes off

        def ask_agent(goal, history, task_state):
            time.sleep(0.4)  # the model call; the watcher fires meanwhile
            return types.SimpleNamespace(stop_reason="tool_use", content=[types.SimpleNamespace(
                type="tool_use", name="write_file", input={"path": "docs/x.md", "content": "x"})])
        saved = agent.ask_agent, agent.ABORT_POLL_S
        agent.ask_agent, agent.ABORT_POLL_S = ask_agent, 0.05
        try:
            out = agent.run_agent("Skriv x", abort_check=abort_check,
                                  tool_policy=lambda name, args: ran.append(name))
        finally:
            agent.ask_agent, agent.ABORT_POLL_S = saved
        self.assertEqual(out["status"], "aborted")
        self.assertEqual(ran, [])
        self.assertFalse(agent.ABORT.is_set(), "nästa körning börjar utan avbrott")

    def _run_with_replies(self, replies):
        asked = []

        def ask_agent(goal, history, task_state):
            asked.append(1)
            return replies.pop(0) if replies else types.SimpleNamespace(stop_reason="end_turn", content=[])
        saved = agent.ask_agent
        agent.ask_agent = ask_agent
        try:
            return agent.run_agent("Bedöm idén"), len(asked)
        finally:
            agent.ask_agent = saved

    def test_an_empty_model_reply_is_asked_again_not_taken_as_the_answer(self):
        # Gemini via Vertex returned 0 tokens on three board runs; the task
        # failed with "No executable action returned".
        empty = types.SimpleNamespace(stop_reason="end_turn", content=[])
        text = types.SimpleNamespace(stop_reason="end_turn", content=[types.SimpleNamespace(type="text", text="ÄNDRA (CHANGE)")])
        out, asked = self._run_with_replies([empty, text])
        # empty (asked again), text (pushed back to a tool call), empty (asked
        # again, the last allowed), empty: the run stops and keeps the text.
        self.assertEqual(asked, 4)
        self.assertEqual(out["status"], "stopped")
        self.assertEqual(out["summary"], "ÄNDRA (CHANGE)")

    def test_empty_replies_are_retried_only_a_bounded_number_of_times(self):
        out, asked = self._run_with_replies([])
        self.assertEqual(asked, agent.EMPTY_REPLY_RETRIES + 1)
        self.assertEqual(out["status"], "stopped")
        self.assertEqual(out["summary"], "No executable action returned.")


    def test_a_text_reply_is_pushed_back_to_a_tool_call_with_the_text_kept(self):
        # QA 2026-10-19: the system map was written as text and nothing was saved.
        seen = []
        replies = [types.SimpleNamespace(stop_reason="end_turn", content=[types.SimpleNamespace(type="text", text="Komponenter: A, B")]),
                   types.SimpleNamespace(stop_reason="tool_use", content=[types.SimpleNamespace(
                       type="tool_use", name="write_file", input={"path": "docs/x.md", "content": "A, B"})])]

        def ask_agent(goal, history, task_state):
            seen.append([dict(h) for h in history])
            return replies.pop(0) if replies else types.SimpleNamespace(stop_reason="end_turn", content=[])
        ran = []
        saved = agent.ask_agent
        agent.ask_agent = ask_agent
        try:
            agent.run_agent("Rita kartan", tool_policy=lambda name, args: ran.append(name) or {"success": True})
        finally:
            agent.ask_agent = saved
        self.assertEqual(ran, ["write_file"], "after the push-back the tool call runs")
        pushed = seen[1][-1]
        self.assertEqual(pushed["action"], "text_svar")
        self.assertEqual(pushed["arguments"]["text"], "Komponenter: A, B")
        self.assertIn("called no tool", pushed["execution_result"]["message"])

    def test_text_replies_are_pushed_back_only_a_bounded_number_of_times(self):
        text = lambda: types.SimpleNamespace(stop_reason="end_turn", content=[types.SimpleNamespace(type="text", text="Bara text")])
        out, asked = self._run_with_replies([text() for _ in range(10)])
        self.assertEqual(asked, agent.TEXT_REPLY_RETRIES + 1)
        self.assertEqual(out["status"], "stopped")
        self.assertEqual(out["summary"], "Bara text")


class Migrationen(unittest.TestCase):
    def test_085_only_adds_and_keeps_the_guards(self):
        sql = (REPO / "supabase" / "migrations" / "085_granskning_rattning.sql").read_text(encoding="utf-8")
        low = sql.lower()
        for bad in ("delete from", "truncate", "drop table", "drop function"):
            self.assertNotIn(bad, low)
        for needle in ("create trigger zeus_granskning_guard before insert or update or delete on zeus_granskningar",
                       "create trigger zeus_uppdrag_ratt_guard before insert or update on agent_tasks",
                       "klass = 'granska'", "v_gjorda >= v_max", "zeus_projekt_publicera_lage",
                       "grant execute on function zeus_granskning_spara(uuid, text, text, jsonb, jsonb, jsonb, text) to service_role"):
            self.assertIn(needle, sql)

    def test_the_ported_code_keeps_its_notices(self):
        for f, needle in (("granskning.py", "LICENSES/foreman-MIT.txt"), ("sokvagar.py", "LICENSES/open-agents-MIT.txt"),
                          ("desktop_agent_v1_2.py", "LICENSES/open-agents-MIT.txt")):
            self.assertIn(needle, (REPO / f).read_text(encoding="utf-8"))
        for lic in ("foreman-MIT.txt", "open-agents-MIT.txt"):
            text = (REPO / "LICENSES" / lic).read_text(encoding="utf-8")
            self.assertIn("Copyright (c) 2026 Vercel, Inc.", text)
            self.assertIn("WITHOUT WARRANTY OF ANY KIND", text)


if __name__ == "__main__":
    unittest.main()
