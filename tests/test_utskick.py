"""Migrations 077 and 079 in the worker: the daily outreach task proposes a
target group and three e-mails, then for reviewed campaigns fetches companies
from SCB, adds general company addresses, queues personal mails and hands them
to Edge Function utskick. The database checks everything again."""
import io
import json
import sys
import types
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import scb  # noqa: E402

AKTIV = {"kampanj_id": "k1", "kvar_idag": 5, "malgrupp": {"beskrivning": "x", "scb": {"sni": ["41"]}},
         "kontaktade_orgnr": ["5566778899"]}


def db_with(calls, data_for, settings=None):
    class DB(FakeDB):
        def rpc(self, name, args):
            calls.append((name, args))
            return types.SimpleNamespace(execute=lambda: Res(data_for(name)))

        def table(self, name):
            row = [{"varde": (settings or {}).get("utskick.scb_bas_url", "")}]
            q = types.SimpleNamespace()
            q.select = lambda *a: q
            q.eq = lambda *a: q
            q.execute = lambda: Res(row)
            return q
    return DB()


class Outreach(unittest.TestCase):
    def setUp(self):
        self.saved = worker.idempotent
        worker.idempotent = lambda client, task_id, name, fn, **kw: fn

    def tearDown(self):
        worker.idempotent = self.saved

    def test_the_proposal_goes_to_the_database_with_the_task(self):
        calls = []
        db = db_with(calls, lambda n: {"forslag": [{"kampanj_id": "k1"}], "aktiva": []}
                     if n == "zeus_utskick_lage" else {"status": "vantar_granskning"})
        ops = worker.make_utskick_ops(db, "t1")
        lage = ops["utskick_lage"]({})
        self.assertEqual(lage["forslag"][0]["kampanj_id"], "k1")
        out = ops["utskick_forslag"]({"kampanj_id": "k1", "malgrupp": {"beskrivning": "x"}, "utkast": [{}, {}, {}]})
        self.assertTrue(out["success"])
        self.assertIn("granskning", out["message"])
        self.assertEqual([c[0] for c in calls], ["zeus_utskick_lage", "zeus_utskick_forslag"])
        self.assertEqual(calls[1][1]["p_task"], "t1")

    def test_a_refusal_is_an_answer(self):
        class DB(FakeDB):
            def rpc(self, name, args):
                raise RuntimeError("zeus_spärr: varje utkast måste innehålla {{avregistrera}}")
        out = worker.make_utskick_ops(DB(), "t1")["utskick_forslag"]({})
        self.assertFalse(out["success"])
        self.assertIn("avregistrera", out["message"])

    def test_candidates_need_scb_access_and_an_active_campaign(self):
        calls = []
        ops = worker.make_utskick_ops(db_with(calls, lambda n: {"aktiva": [AKTIV]}), "t1")
        with mock.patch.dict("os.environ", {"ZEUS_SCB_CERT": "", "ZEUS_SCB_KEY": ""}):
            out = ops["utskick_kandidater"]({"kampanj_id": "k1", "antal": 5})
        self.assertFalse(out["success"])
        self.assertIn("SCB-åtkomst saknas", out["message"])
        out = ops["utskick_kandidater"]({"kampanj_id": "annan", "antal": 5})
        self.assertFalse(out["success"])
        self.assertIn("inte aktiv", out["message"])

    def test_candidates_use_the_campaign_filter_from_the_database(self):
        seen = {}

        class Klient:
            def __init__(self, bas, cert, key):
                seen["bas"] = bas

            def sok(self, filter_, antal, kontaktade):
                seen.update(filter=filter_, antal=antal, kontaktade=kontaktade)
                return [{"orgnr": "556111-2222", "foretag": "Annat AB"}]
        ops = worker.make_utskick_ops(db_with([], lambda n: {"aktiva": [AKTIV]},
                                              {"utskick.scb_bas_url": "https://api.scb.se/x"}), "t1")
        with mock.patch.dict("os.environ", {"ZEUS_SCB_CERT": "/c.pem", "ZEUS_SCB_KEY": "/k.pem"}), \
                mock.patch.object(worker.scb, "ScbKlient", Klient):
            out = ops["utskick_kandidater"]({"kampanj_id": "k1", "antal": 99})
        self.assertTrue(out["success"])
        self.assertEqual(seen["filter"], {"sni": ["41"]})
        self.assertEqual(seen["antal"], scb.MAX_ANTAL)
        self.assertEqual(seen["kontaktade"], ["5566778899"])
        self.assertIn("allmän adress", out["message"])

    def test_recipient_and_mail_go_to_the_database_with_the_task(self):
        calls = []
        ops = worker.make_utskick_ops(db_with(calls, lambda n: "id-1"), "t1")
        self.assertTrue(ops["utskick_mottagare"]({"kampanj_id": "k1", "orgnr": "556111-2222", "foretag": "A",
                                                  "bolagsform": "Aktiebolag", "epost": "info@a.se",
                                                  "webbplats": "https://a.se"})["success"])
        self.assertTrue(ops["utskick_koa"]({"mottagare_id": "m1", "steg": 1, "amne": "Ä", "text": "T"})["success"])
        self.assertEqual([c[0] for c in calls], ["zeus_utskick_mottagare_webb", "zeus_utskick_koa"])
        self.assertTrue(all(c[1]["p_task"] == "t1" for c in calls))
        self.assertEqual(calls[0][1]["p_webbplats"], "https://a.se")

    def test_sending_is_the_edge_function_with_the_service_key(self):
        sent = {}

        def urlopen(req, timeout=None):
            sent.update(url=req.full_url, auth=req.headers.get("Authorization"), body=json.loads(req.data))
            return io.BytesIO(json.dumps({"att_skicka": 2, "skickade": 2, "fel": []}).encode())
        ops = worker.make_utskick_ops(db_with([], lambda n: None), "t1")
        with mock.patch.dict("os.environ", {"SUPABASE_URL": "https://abc.supabase.co/", "SUPABASE_SERVICE_ROLE_KEY": "KEY"}), \
                mock.patch.object(worker.urllib.request, "urlopen", urlopen):
            out = ops["utskick_skicka"]({})
        self.assertTrue(out["success"])
        self.assertEqual(sent["url"], "https://abc.supabase.co/functions/v1/utskick")
        self.assertEqual(sent["auth"], "Bearer KEY")
        self.assertEqual(sent["body"], {"task_id": "t1"})
        self.assertEqual(out["skickade"], 2)

    def test_the_agent_has_the_tools_and_routes_them(self):
        names = [t["name"] for t in agent.TOOLS]
        for n in ("utskick_lage", "utskick_forslag", "utskick_kandidater", "utskick_mottagare", "utskick_koa",
                  "utskick_skicka"):
            self.assertIn(n, names)
        src = Path(agent.__file__).read_text(encoding="utf-8")
        self.assertIn('name.startswith("board_") or name in ("idea_submit", "idea_incomplete", "systemkarta_spara", "leveranssteg_foresla", "fordelning_spara", "fordelning_besluta", "budget_begar") or name.startswith(("utskick_", "projekt_"))', src)
        self.assertEqual(set(worker.make_utskick_ops(FakeDB(), "t1")), {n for n in names if n.startswith("utskick_")})

    def test_only_the_scheduled_outreach_task_gets_the_tools(self):
        marker = worker.UTSKICK_MARKER
        project = "33333333-4444-4555-8666-777777777777"
        evidence = f"[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE {project}] [KRITISK] Underlag: {marker}"
        cases = ((f"[TEXTLÄGE] {marker} Följ upp utskick.", "schema", True),
                 (f"[TEXTLÄGE] {marker} Följ upp utskick.", None, False),
                 ("[TEXTLÄGE] Följ upp.", "schema", False),
                 (evidence, "schema", False))
        with mock.patch.object(worker, "make_vaxel_client", return_value=None), mock.patch.object(worker, "sync_reports"):
            for goal, schedule_id, expected in cases:
                with self.subTest(goal=goal, schedule_id=schedule_id):
                    db = FakeDB()
                    task = {"id": "t1", "goal": goal, "schedule_id": schedule_id, "claimed_by": "w1"}
                    db.rows["agent_tasks"] = [task]
                    runner = mock.Mock(return_value={"status": "completed", "summary": "OK"})
                    worker.run_task(db, "w1", task, 180, runner=runner)
                    runner.assert_called_once()
                    self.assertEqual("utskick_skicka" in (runner.call_args.kwargs["board_ops"] or {}), expected)
        sql = (REPO / "supabase" / "migrations" / "079_utskick_leverans.sql").read_text(encoding="utf-8")
        self.assertIn("'[TEXTLÄGE] [UTSKICK] ", sql)
        self.assertIn("utskick_skicka", sql)

    def test_outreach_never_goes_through_resend(self):
        for f in [REPO / "scb.py", *(REPO / "supabase" / "functions").glob("utskick*/*.ts"),
                  *(REPO / "supabase" / "functions" / "avregistrera").glob("*.ts")]:
            if f.name.endswith("_test.ts"):
                continue
            text = f.read_text(encoding="utf-8")
            hits = [ln for ln in text.splitlines() if "resend" in ln.lower() and "villkor" not in ln.lower()]
            self.assertEqual(hits, [], f.name)


class Scb(unittest.TestCase):
    def test_only_legal_persons_not_already_contacted(self):
        svar = {"Foretag": [
            {"PeOrgNr": "165566778899", "Företagsnamn": "Bygg AB", "Juridisk form, kod": "49", "Bransch_1, kod": "41200"},
            {"PeOrgNr": "5561112222", "Företagsnamn": "Annat AB", "Juridisk form, kod": "49", "PostOrt": "Lund"},
            {"PeOrgNr": "8501011234", "Företagsnamn": "Eriks Bygg", "Juridisk form, kod": "10"},
            {"PeOrgNr": "5562223333", "Företagsnamn": "Ideell", "Juridisk form, kod": "61"},
            {"PeOrgNr": "196001011234", "Företagsnamn": "Felkodad", "Juridisk form, kod": "49"},
            "skräp"]}
        ut = scb.tolka(svar, kontaktade=["5566778899"])
        self.assertEqual([f["orgnr"] for f in ut], ["556111-2222"])
        self.assertEqual(ut[0]["bolagsform"], "Aktiebolag")
        self.assertEqual(ut[0]["ort"], "Lund")

    def test_the_query_never_asks_for_sole_traders_and_is_capped(self):
        q = scb.fraga({"juridisk_form": ["10", "49"], "sni": ["41"], "storlek": ["3"]}, 500)
        self.assertEqual(q["Kategorier"][0], {"Kategori": "Juridisk form", "Kod": ["49"]})
        self.assertEqual(q["MaxAntal"], scb.MAX_ANTAL)
        self.assertEqual(scb.fraga(None, 0)["Kategorier"][0]["Kod"], list(scb.TILLATNA_FORMER))
        self.assertNotIn("10", scb.TILLATNA_FORMER)

    def test_the_client_requires_https(self):
        with self.assertRaises(ValueError):
            scb.ScbKlient("http://api.scb.se", "/c", "/k")


if __name__ == "__main__":
    unittest.main()
