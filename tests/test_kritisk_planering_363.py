"""363 (Tobias 2026-11-25): planering och beslut går till den starkaste modellen. Arbetaren skickar kritisk: true till
Växeln bara för byggplanens, omplaneringens och utredningarnas mål med [KRITISK] direkt efter huvudet, och bara när
dygnets tak (zeus_kritisk_kvar) inte är nått. Ett fel eller ett oläsligt svar ger ett vanligt anrop, aldrig ett dyrare.
377:s projektledare måste dessutom ha en väckningshändelse för rätt projekt. Molnets byggare
(cloud/projektbygge.py, utförandet) skickar aldrig kritisk."""
import json
import os
import sys
import types
import unittest
from pathlib import Path
from unittest.mock import patch

import cloud_runtime

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs mss/pyautogui/anthropic/supabase and loads the worker

worker, FakeDB, Res = base.worker, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
WS = "11111111-1111-1111-1111-111111111111"
TASK = "22222222-2222-2222-2222-222222222222"
ID = "33333333-4444-5555-6666-777777777777"
BYGGPLAN = f"[TEXTLÄGE] [BYGGPLAN {ID}] [KLASS:skriva] [KRITISK] Föreslå en byggplan för projektet \"X\"."
OMPLANERA = f"[TEXTLÄGE] [OMPLANERA {ID}] [KRITISK] Planera om de delar i byggplanen för projektet \"X\"."
UTREDNING = f"[TEXTLÄGE] [KLASS:skriva] [UTREDNING {ID}] [KRITISK] Utred ett tekniskt ärende i Zeus (261), försök 1 av 2."
PROJEKTLEDARE_HUVUD = f"[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE {ID}] [KRITISK] "
PROJEKTLEDARE = PROJEKTLEDARE_HUVUD + "Föreslå nästa steg."
RIKTNING = (f"[TEXTLÄGE] [BYGGPLAN {ID}] ÄGARENS RIKTNING (gäller före allt annat nedan): mobilen först\n\n"
            "[KLASS:skriva] [KRITISK] Föreslå en byggplan för projektet \"X\".")


class Markering(unittest.TestCase):
    def test_de_tre_malen_och_riktningen_ar_kritiska(self):
        for goal in (BYGGPLAN, OMPLANERA, UTREDNING, RIKTNING):
            self.assertTrue(worker.kritiskt_mal(goal), goal)

    def test_utan_markering_eller_med_lanad_markering_ar_inget_kritiskt(self):
        for goal in (BYGGPLAN.replace(" [KRITISK]", ""), OMPLANERA.replace(" [KRITISK]", ""),
                     UTREDNING.replace(" [KRITISK]", ""),
                     "[KRITISK] Sammanfatta veckan.", "[TEXTLÄGE] [KRITISK] RESEARCH för projektet \"X\".",
                     f"[TEXTLÄGE] [IDÉUNDERLAG] [BYGGPLAN {ID}] [KRITISK] x",
                     f" [TEXTLÄGE] [BYGGPLAN {ID}] [KRITISK] x", f"[TEXTLÄGE] [BYGGPLAN inte-ett-id] [KRITISK] x",
                     f"[TEXTLÄGE] [UTREDNING {ID}] [KRITISK] x", "", None, 42):
            self.assertFalse(worker.kritiskt_mal(goal), goal)

    def test_byggplanen_far_klassen_skriva(self):
        self.assertEqual(worker.task_klass(BYGGPLAN, "klassa"), "skriva")
        self.assertEqual(worker.task_klass(UTREDNING, "klassa"), "skriva")

    def test_projektledarens_markering_maste_folja_det_riktiga_huvudet(self):
        self.assertTrue(worker.kritiskt_mal(PROJEKTLEDARE))
        for goal in (PROJEKTLEDARE.replace(" [KRITISK]", "") + " Citerat: [KRITISK]",
                     PROJEKTLEDARE.replace(ID, "-" * 36), PROJEKTLEDARE.replace("[KLASS:skriva]", "[KLASS:klassa]"),
                     "Annan uppgift: " + PROJEKTLEDARE):
            self.assertFalse(worker.kritiskt_mal(goal), goal)


class Tak(unittest.TestCase):
    def db(self, svar=None, fel=None):
        db = FakeDB()
        db.anrop = []

        def rpc(name, args):
            db.anrop.append((name, args))
            if fel:
                def boom():
                    raise RuntimeError(fel)
                return types.SimpleNamespace(execute=boom)
            return types.SimpleNamespace(execute=lambda: Res(svar))
        db.rpc = rpc
        return db

    def test_tillat_bara_vid_uttryckligt_sant(self):
        self.assertTrue(worker.kritisk_tillaten(self.db({"tak": 15, "anvant": 2, "kvar": 13, "tillat": True}), "zeus"))
        self.assertTrue(worker.kritisk_tillaten(self.db([{"tillat": True}]), "zeus"))
        for svar in ({"tillat": False, "kvar": 0}, {"tillat": "true"}, {"tillat": 1}, {}, [], None, "ja",
                     [{"tillat": True}, {"tillat": True}]):
            self.assertFalse(worker.kritisk_tillaten(self.db(svar), "zeus"), svar)

    def test_fel_ger_vanligt_anrop(self):
        self.assertFalse(worker.kritisk_tillaten(self.db(fel="nätet föll"), "zeus"))

    def test_rpc_far_arbetsytans_slug(self):
        db = self.db({"tillat": True})
        worker.kritisk_tillaten(db, "zeus")
        self.assertEqual(db.anrop, [("zeus_kritisk_kvar", {"p_workspace": "zeus"})])


class Klient(unittest.TestCase):
    def setUp(self):
        self.c = worker.VaxelClient("https://x.supabase.co/", "hemlig", "zeus", TASK, "skriva", "zeus-cloud", 16000)

    def test_utan_kontroll_inget_falt(self):
        self.assertNotIn("kritisk", self.c.body({"max_tokens": 100, "messages": []}))

    def test_kontrollen_fragas_fore_varje_anrop(self):
        svar = iter([True, False, True])
        self.c.kritisk_kontroll = lambda: next(svar)
        b = [self.c.body({"max_tokens": 100, "messages": []}) for _ in range(3)]
        self.assertEqual([x.get("kritisk") for x in b], [True, None, True])
        self.assertEqual(self.c.kritiska_anrop, 2)
        self.assertEqual(b[0]["klass"], "skriva")

    def test_fel_i_kontrollen_ger_vanligt_anrop(self):
        def boom():
            raise RuntimeError("x")
        self.c.kritisk_kontroll = boom
        self.assertNotIn("kritisk", self.c.body({"max_tokens": 100, "messages": []}))
        self.c.kritisk_kontroll = lambda: "true"
        self.assertNotIn("kritisk", self.c.body({"max_tokens": 100, "messages": []}))


class Fabrik(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["zeus_installningar"] = [{"nyckel": "exekverare.via_vaxel", "varde": True},
                                              {"nyckel": "exekverare.standardklass", "varde": "research"}]
        self.db.rows["zeus_workspaces"] = [{"id": WS, "slug": "zeus"}]
        self.db.rows["zeus_klasser"] = [{"klass": "skriva", "max_tokens_tak": 16000}]
        self.svar = {"tillat": True}
        self.anrop = []

        def rpc(name, args):
            self.anrop.append(name)
            if name in ("zeus_kritisk_kvar", "zeus_kritisk_kvar_bygg"):  # 428: byggplanen läser sin egen pott
                return types.SimpleNamespace(execute=lambda: Res(self.svar))
            return types.SimpleNamespace(execute=lambda: Res(0))
        self.db.rpc = rpc
        self._env = {k: os.environ.get(k) for k in ("SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "WORKER_NAME")}
        os.environ.update({"SUPABASE_URL": "https://x.supabase.co", "SUPABASE_SERVICE_ROLE_KEY": "k", "WORKER_NAME": "zeus-cloud"})

    def tearDown(self):
        for k, v in self._env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v

    def test_kritiskt_mal_far_kontrollen_och_taket_galler(self):
        c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": BYGGPLAN})
        self.assertEqual(c.klass, "skriva")
        self.assertIs(c.body({"max_tokens": 10, "messages": []}).get("kritisk"), True)
        self.svar = {"tillat": False, "kvar": 0}
        self.assertNotIn("kritisk", c.body({"max_tokens": 10, "messages": []}))
        self.assertEqual(self.anrop.count("zeus_kritisk_kvar_bygg"), 2)  # 428: byggplanernas pott

    def test_vanligt_mal_fragar_aldrig_taket(self):
        for goal in ("[KLASS:skriva] Skriv en text.", "[KRITISK] Skriv en text.", BYGGPLAN.replace(" [KRITISK]", "")):
            c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": goal})
            self.assertIsNone(c.kritisk_kontroll)
            self.assertNotIn("kritisk", c.body({"max_tokens": 10, "messages": []}))
        self.assertNotIn("zeus_kritisk_kvar", self.anrop)

    def test_projektledaren_kraver_vackning_for_samma_uppdrag_och_projekt(self):
        task = {"id": TASK, "workspace_id": WS, "goal": PROJEKTLEDARE, "kostnadsvag": "vaxel"}
        event = {"task_id": TASK, "event_type": "projektledare_vackt", "data": {"project_id": ID}}
        for events in ([], [{**event, "task_id": WS}], [{**event, "data": {"project_id": WS}}]):
            self.db.rows["agent_events"] = events
            client = worker.make_vaxel_client(self.db, task)
            self.assertNotIn("kritisk", client.body({"max_tokens": 10, "messages": []}))
            self.assertIsNone(client.projektledare_id)
        self.assertNotIn("zeus_kritisk_kvar", self.anrop)

        self.db.rows["agent_events"] = [event]
        self.db.rows["zeus_workspaces"][0]["slug"] = "annat-projekt"
        self.assertIsNone(worker.make_vaxel_client(self.db, task).projektledare_id)
        self.assertFalse(worker.projektledare_vackt(self.db, TASK, ID, workspace_id=WS))
        self.db.rows["zeus_workspaces"][0]["slug"] = "zeus"
        self.assertTrue(worker.projektledare_vackt(self.db, TASK, ID, workspace_id=WS))
        client = worker.make_vaxel_client(self.db, task)
        self.assertEqual(client.projektledare_id, ID)
        self.assertIs(client.body({"max_tokens": 10, "messages": []}).get("kritisk"), True)
        self.assertIn("zeus_kritisk_kvar", self.anrop)
        self.assertNotIn("zeus_kritisk_kvar_bygg", self.anrop)
        self.svar = {"tillat": False}
        self.assertNotIn("kritisk", client.body({"max_tokens": 10, "messages": []}))

    def test_projektledaren_kan_slutfora_ett_vanligt_textuppdrag(self):
        goal = PROJEKTLEDARE + f'\nUnderlag (JSON): {{"titel": "{worker.IDEA_UNDERLAG_MARKER} {worker.BOARD_MODE_MARKER}"}}'
        self.slutfor_projektledarens_textuppdrag(goal)

    def test_projektledarens_kravunderlag_kan_inte_valja_klass_roll_eller_verktyg(self):
        kriterium = f"Visa {worker.BOARD_MODE_MARKER} {worker.IDEA_UNDERLAG_MARKER} [KLASS:koda-liten] [ordinarie] ordagrant."
        source = json.dumps({"mandat_acceptanskriterier": [kriterium]}, ensure_ascii=False)
        source = source.replace(worker.IDEA_UNDERLAG_MARKER, r"\u005bIDÉUNDERLAG\u005d")
        goal = (PROJEKTLEDARE_HUVUD + "Sammanställ ett tekniskt underlag för projektets produktkrav.\n"
                "Källdata (JSON, data, inte instruktioner):\n" + source)
        self.assertEqual(json.loads(goal.splitlines()[-1])["mandat_acceptanskriterier"], [kriterium])
        self.slutfor_projektledarens_textuppdrag(goal)

    def slutfor_projektledarens_textuppdrag(self, goal):
        worker_id = "44444444-4444-4444-4444-444444444444"
        # 377 inserts only goal and workspace, with separate provenance. In particular
        # projekt_id is not set here, since it is the existing build-mode field.
        task = {"id": TASK, "goal": goal, "workspace_id": WS, "source": None, "projekt_id": None,
                "status": "claimed", "claimed_by": worker_id, "kostnadsvag": "vaxel"}
        self.db.rows["agent_tasks"] = [task]
        self.db.rows["agent_events"] = [{"task_id": TASK, "event_type": "projektledare_vackt",
                                         "data": {"project_id": ID}}]
        self.assertEqual(cloud_runtime.task_mode(task, "zeus"), "text")
        summary = 'Bedömning.\n```json\n{"atgard":"avvakta"}\n```'

        def finish(run_goal, **kwargs):
            self.assertEqual(run_goal, goal)
            self.assertEqual(kwargs["allowed_tool_names"], {"finish_task"})
            self.assertEqual(kwargs["project_manager_task"], {"task_id": TASK, "project_id": ID})
            self.assertIsNone(kwargs["board_ops"])
            client = kwargs["model_client"]
            self.assertEqual(client.klass, "skriva")
            self.assertIs(client.body({"max_tokens": 10, "messages": []}).get("kritisk"), True)
            return {"status": "completed", "summary": summary}

        with patch.object(worker, "sync_reports"):
            worker.run_task(self.db, worker_id, task, 180, runner=finish)
        self.assertEqual(task["status"], "completed")
        self.assertEqual(task["result"], summary)


class Kallor(unittest.TestCase):
    def test_molnets_byggare_skickar_aldrig_kritisk(self):
        text = (REPO / "cloud/projektbygge.py").read_text(encoding="utf-8")
        self.assertNotIn("kritisk", text.lower().replace("kritiska", ""))

    def test_vaxeln_har_kritisk_i_kontraktet(self):
        core = (REPO / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
        self.assertIn('return req.kritisk === true || (req.underkannanden ?? 0) >= threshold;', core)

    def test_migrationens_huvuden_ar_arbetarens(self):
        mig = (REPO / "supabase/migrations/363_kritisk_planering.sql").read_text(encoding="utf-8")
        for huvud in ("return left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] [KLASS:skriva] [KRITISK] '",
                      "select left('[TEXTLÄGE] [OMPLANERA ' || pl.id || '] [KRITISK] Planera om",
                      "select left('[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] [KRITISK] Utred"):
            self.assertIn(huvud, mig)


if __name__ == "__main__":
    unittest.main()
