"""107: återställning av produktkod. När efterkontrollen misslyckas får
projektets mapp innehållet från den senaste release som klarade sin
efterkontroll, som en ny commit ovanpå main: historiken skrivs aldrig om,
andra mappar rörs inte och ingen push görs två gånger efter en omstart.
Databasens val av mål och spärrar prövas i zeus_selftest_aterstallning (108).
Riktiga git-repon; databasen och efterkontrollen är attrapper."""
import json
import sys
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_aterupptagning as ater  # noqa: E402  (stubs, ResumeDB, Projekt och git-hjälpen)

worker, Res, git = ater.worker, ater.Res, ater.git
TASK = ater.TASK
PREV = "7e7e7e7e-0000-4000-8000-000000000107"
URL = "https://frisor.example.se"


class AterDB(ater.ResumeDB):
    """zeus_aterstallning_borja/klar (107) och utfallen (103), i minnet."""
    def __init__(self):
        super().__init__()
        self.aterstallningar, self.klar, self.utfall = {}, [], []
        self.mal = None
        self.borja_fel = None

    def rpc(self, name, args):
        if name in self.krasch_vid:
            return super().rpc(name, args)
        if name == "zeus_aterstallning_borja":
            self.calls.append(name)
            return types.SimpleNamespace(execute=lambda: Res(self.borja(args)))
        if name == "zeus_aterstallning_klar":
            self.calls.append(name)
            self.klar.append(args)
            rad = self.aterstallningar[args["p_task"]]
            if rad["status"] == "pagar":
                rad["status"] = "klar" if args["p_ok"] else "misslyckad"
            return types.SimpleNamespace(execute=lambda: Res(rad))
        if name == "zeus_utfall_registrera":
            self.utfall.append(args)
            return types.SimpleNamespace(execute=lambda: Res({"ny": True}))
        return super().rpc(name, args)

    def borja(self, args):
        if self.borja_fel:
            raise RuntimeError(self.borja_fel)
        rad = self.aterstallningar.get(args["p_task"])
        if rad:
            return {**rad, "ny": False}
        self.incident = args["p_incident"]
        rad = {"status": "pagar" if self.mal else "ingen_release", "mal_commit": self.mal,
               "mal_task_id": PREV if self.mal else None}
        self.aterstallningar[args["p_task"]] = rad
        return {**rad, "ny": True}

    def steg_utfall(self, steg):
        return [u for u in self.utfall if u["p_steg"] == steg]


class Aterstallning(ater.Projekt):
    def setUp(self):
        super().setUp()
        db = AterDB()
        db.rows = self.db.rows
        self.db = db
        # Den verifierade releasen: en tidigare version av mappen, med sitt uppdrags versionsfil.
        (self.repo / "frisor").mkdir()
        (self.repo / "frisor" / "index.html").write_text(
            '<!doctype html><html lang="sv"><head><title>Frisör v1</title></head><body><main>v1</main></body></html>',
            encoding="utf-8")
        (self.repo / "frisor" / "zeus-version.json").write_text(json.dumps({"uppdrag": PREV}) + "\n", encoding="utf-8")
        (self.repo / "annan").mkdir()
        (self.repo / "annan" / "index.html").write_text("ett annat projekt", encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "release v1")
        git(self.repo, "push", "-q", "origin", "main")
        self.release = git(self.repo, "rev-parse", "HEAD")
        self.db.mal = self.release
        self.kontroller = []

        def efter(url, task_id, **kw):
            self.kontroller.append(task_id)
            if task_id == PREV:
                return {"ok": True, "fel": [], "version": True, "forsok": 1, "url": url}
            return {"ok": False, "fel": ["startsidan svarade 500"], "version": True, "forsok": 3, "url": url}
        worker.efterkontroll.kontrollera = efter

    def main(self):
        return git(self.origin, "rev-parse", "refs/heads/main")

    def test_a_failed_check_restores_the_verified_folder_as_a_new_commit(self):
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        main = self.main()
        felande = self.db.incident["felande_commit"]
        # Mappen är exakt den verifierade, den felande commiten finns kvar i historiken.
        self.assertEqual(git(self.origin, "diff", "--name-only", self.release, main, "--", "frisor"), "")
        git(self.origin, "merge-base", "--is-ancestor", felande, main)
        self.assertIn("Återställning frisor", git(self.origin, "log", "-1", "--format=%s", main))
        self.assertEqual(git(self.origin, "show", "main:annan/index.html"), "ett annat projekt")
        # #104/#105: båda projektets mappar följer releasen; releasen v1 saknade testmapp,
        # så det felande byggets test försvinner också. Inget annat rörs.
        self.assertTrue(all(f.startswith(("frisor/", "zeus_tests/frisor/"))
                            for f in git(self.origin, "diff", "--name-only", f"{main}~1", main).split()))
        self.assertEqual(git(self.origin, "diff", "--name-only", self.release, main, "--", "zeus_tests/frisor"), "")
        self.assertIn("zeus_tests/frisor/test_sida.py",
                      git(self.origin, "ls-tree", "-r", "--name-only", felande, "--", "zeus_tests/frisor"))
        # Den återställda versionen kontrollerades med den verifierade releasens uppdrag.
        self.assertEqual(self.kontroller, [TASK, PREV])
        self.assertEqual(self.db.klar, [{"p_task": TASK, "p_commit": main, "p_ok": True,
                                         "p_efterkontroll": self.db.klar[0]["p_efterkontroll"]}])
        self.assertEqual([u["p_utfall"] for u in self.db.steg_utfall("aterstallning")], ["lyckad"])
        self.assertEqual(self.db.incident["skarmbilder"], f"zeus-granskningar/frisor/{felande[:12]}")
        self.assertIn("Återställd till " + self.release[:12], row["result"])

    def test_without_a_verified_release_nothing_is_pushed(self):
        self.db.mal = None
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertNotIn("Återställning", git(self.origin, "log", "-1", "--format=%s", "main"))
        self.assertEqual(self.db.klar, [])
        self.assertEqual([u["p_utfall"] for u in self.db.steg_utfall("aterstallning")], ["blockerad"])
        self.assertIn("Ingen återställning", row["result"])

    def test_a_block_in_the_database_stops_the_restore(self):
        self.db.borja_fel = "zeus_spärr: återställningen är avstängd (projekt.aterstallning)"
        row = self.kor(self.task)
        self.assertNotIn("Återställning", git(self.origin, "log", "-1", "--format=%s", "main"))
        self.assertEqual(self.db.steg_utfall("aterstallning")[0]["p_kategori"], "mandat")
        self.assertIn("avstängd", row["result"])

    def test_without_107_everything_runs_as_before(self):
        self.db.borja_fel = "{'code': 'PGRST202', 'message': 'Could not find the function public.zeus_aterstallning_borja'}"
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertNotIn("Återställ", row["result"])
        self.assertEqual(self.db.steg_utfall("aterstallning"), [])
        self.assertEqual(self.kontroller, [TASK])

    def test_a_crash_after_the_restore_push_does_not_push_again(self):
        self.db.krasch_vid.add("zeus_aterstallning_klar")
        self.kor(self.task, krasch="zeus_aterstallning_klar")
        main = self.main()
        antal = git(self.origin, "rev-list", "--count", "main")
        self.omstart()
        row = self.kor(self.task)
        # 143 (C2 #148 R5): återställningen slutkvitteras, men uppdraget är inte levererat: failed, aldrig completed.
        self.assertEqual(row["status"], "failed")
        self.assertIn("Återställningen är gjord", row["error"])
        self.assertEqual((self.main(), git(self.origin, "rev-list", "--count", "main")), (main, antal))
        self.assertEqual(self.db.klar[-1]["p_commit"], main)
        self.assertEqual(self.db.aterstallningar[TASK]["status"], "klar")

    def test_a_push_failure_releases_the_ledger_and_leaks_no_git_output(self):
        verklig = ater.projekt.ProjektLeverans.aterstall_till

        def trasig(lev, mal):
            raise RuntimeError("fatal: could not read from https://ghp_HEMLIGT0123456789@github.com/x")
        ater.projekt.ProjektLeverans.aterstall_till = trasig
        try:
            row = self.kor(self.task)
        finally:
            ater.projekt.ProjektLeverans.aterstall_till = verklig
        self.assertNotIn("HEMLIGT", row["result"])
        self.assertIn("kunde inte pushas", row["result"])
        self.assertEqual(self.db.klar[-1]["p_ok"], False)
        self.assertNotIn(f"projekt-aterstallning:{TASK}", self.db.rows.get("zeus_sidoeffekter", {}))
        self.assertEqual([u["p_utfall"] for u in self.db.steg_utfall("aterstallning")], ["misslyckad"])

    def test_a_successful_check_never_restores(self):
        worker.efterkontroll.kontrollera = lambda url, task_id, **kw: {"ok": True, "fel": [], "version": True,
                                                                     "forsok": 1, "url": url}
        row = self.kor(self.task)
        self.assertNotIn("zeus_aterstallning_borja", self.db.calls)
        self.assertIn("verifierad leverans", row["result"])


for namn in [n for n in dir(ater.Projekt) if n.startswith("test_")]:
    setattr(Aterstallning, namn, None)


class Driftrapport(unittest.TestCase):
    def test_status_lists_the_migrations_in_drift_by_file_name(self):
        stammar = worker.status_migrationer()
        status = json.loads((ater.REPO / "supabase" / "migrations" / "STATUS.json").read_text(encoding="utf-8"))
        self.assertEqual(len(stammar), len(status["i_drift"]))
        self.assertIn("105_larande", stammar)
        for n in status.get("ej_i_drift", []):  # bara det som är i drift
            self.assertFalse(any(x.startswith(n + "_") for x in stammar), n)

    def test_the_report_is_quiet_without_107_and_sends_a_fixed_shape(self):
        anrop = []

        class DB:
            def rpc(self, name, args):
                anrop.append((name, args))
                raise RuntimeError("{'code': 'PGRST202', 'message': 'Could not find the function public.zeus_drift_rapportera'}")
        worker.drift_rapport(DB(), "w1", onskad="a" * 40, faktisk="b" * 40)
        self.assertEqual(anrop[0][0], "zeus_drift_rapportera")
        self.assertEqual(set(anrop[0][1]), {"p_worker_id", "p_onskad", "p_faktisk", "p_migrationer", "p_fel"})


class Incidentbelagg(unittest.TestCase):
    def test_only_free_text_is_masked(self):
        # En commit med bara siffror i början ser ut som ett personnummer; sökvägen får inte bli ***.
        sedd = {}

        class DB:
            def rpc(self, name, args):
                sedd.update(args)
                raise RuntimeError("zeus_spärr: stopp efter incidenten")

        class Lev:
            slug = "frisor"

            def aterstall_till(self, mal):
                raise AssertionError("ingen återställning ska göras")
        sha = "285190210294" + "a" * 28
        efter = {"url": "https://frisor.example.se/?token=ghp_HEMLIGT0123456789abcdefghij",
                 "fel": ["fatal: https://ghp_HEMLIGT0123456789abcdefghij@github.com/x"], "forsok": 3}
        try:
            worker.aterstall_steg(DB(), TASK, Lev(), sha, efter)
        except Exception:
            pass
        inc = sedd["p_incident"]
        self.assertEqual((inc["felande_commit"], inc["skarmbilder"]), (sha, f"zeus-granskningar/frisor/{sha[:12]}"))
        self.assertNotIn("HEMLIGT", json.dumps(inc))


if __name__ == "__main__":
    unittest.main()
