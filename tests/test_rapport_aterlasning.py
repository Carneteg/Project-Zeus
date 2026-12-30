"""Idékö 57: workern läser tillbaka rådets rapport från disk, så att verifieraren inte kräver det av modellen."""

import json
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base
import test_vaxel_klient as switchboard
from test_rad import skill

agent, worker = base.agent, base.worker
MAPP = "docs/rad/syntetisk"
TEXT = "# Syntetisk rapport\n\nVERIFIERAT: åäö finns i filen.\nANTAGANDE: köparen är okänd.\n"
SUMMARY = "VÄNTA. Köparen är okänd."
ROLLER = (("expert", "butik", f"{MAPP}/butik.md"),
          ("domare", "domaren", f"{MAPP}/utlatande.md"),
          ("board", "annan-styrelse", f"{MAPP}/the-board.md"))


class RapportAterlasning(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.db = base.FakeDB()
        self.db.rows["zeus_rad"] = [{"id": "r", "ide_id": "ide", "mapp": MAPP, "fraga": "En syntetisk idé?"}]
        self.db.rows["zeus_rad_skills"] = [skill(id_, id_, roll, "Rolltext " + id_) for roll, id_, _ in ROLLER]
        self.db.rows["agent_tasks"] = []

    def prepare(self, roll="expert", id_="butik"):
        opts = {}
        goal, policy = worker.prepare_rad_task(
            self.db, {"id": "t", "rad_id": "r", "rad_skill": id_, "rad_roll": roll}, self.root, agent_options=opts)
        return goal, policy, opts

    def verify(self, goal, opts, verdict="VERIFIED"):
        with patch.object(agent, "_model_client") as client:
            create = client.return_value.messages.create
            create.return_value = SimpleNamespace(
                stop_reason="end_turn", content=[SimpleNamespace(type="text", text=verdict)])
            return agent.verify_completion(goal, SUMMARY, [], {}, **opts), create

    def test_every_role_gets_a_readback_of_the_file_its_goal_names(self):
        for roll, id_, path in ROLLER:
            with self.subTest(roll=roll):
                goal, policy, opts = self.prepare(roll, id_)
                self.assertIn(path, goal)
                receipt = policy("write_file", {"path": path, "content": TEXT})
                self.assertTrue(receipt["report_readback"]["matches_last_write"])
                out, create = self.verify(goal, opts)
                self.assertTrue(out["verified"])
                call = create.call_args.kwargs
                self.assertIn("REPORT READ-BACK: report_readback", call["system"])
                proof = json.loads(call["messages"][0]["content"].split(
                    "AUTHORITATIVE EXTERNAL EVIDENCE:\n")[1])["report_readback"]
                self.assertEqual(proof["path"], path)
                self.assertEqual(proof["characters"], len(TEXT))
                self.assertEqual(proof["bytes"], (self.root / path).stat().st_size)

    def test_readback_does_not_replace_the_content_verdict(self):
        goal, policy, opts = self.prepare()
        policy("write_file", {"path": f"{MAPP}/butik.md", "content": TEXT})
        out, create = self.verify(goal, opts, "FAILED: Betalningsvilja bedöms inte.")
        self.assertFalse(out["verified"])
        create.assert_called_once()

    def test_missing_or_contradicting_receipt_fails_before_the_model(self):
        path = f"{MAPP}/butik.md"

        def write(policy, text=TEXT, target=path):
            return policy("write_file", {"path": target, "content": text})

        def link(policy):
            write(policy)
            (self.root / path).rename(self.root / "flyttad.md")
            (self.root / path).symlink_to(self.root / "flyttad.md")

        def failed_write(policy):
            write(policy)
            with patch.object(Path, "write_text", side_effect=OSError("disk")), self.assertRaises(OSError):
                write(policy, "ny")

        cases = {
            "aldrig skriven": lambda policy: None,
            "annan fil i mappen": lambda policy: write(policy, target=f"{MAPP}/fel-namn.md"),
            "ändrad efteråt": lambda policy: (write(policy), (self.root / path).write_text("annat", encoding="utf-8")),
            "förlängd efteråt": lambda policy: (write(policy), (self.root / path).open("a").write("x")),
            "borttagen": lambda policy: (write(policy), (self.root / path).unlink()),
            "symlänk": link,
            "tom": lambda policy: write(policy, " \n"),
            "nekad omskrivning": lambda policy: (write(policy), write(policy, None)),
            "misslyckad omskrivning": failed_write,
        }
        for name, act in cases.items():
            with self.subTest(name=name):
                (self.root / path).unlink(missing_ok=True)
                goal, policy, opts = self.prepare()
                act(policy)
                out, create = self.verify(goal, opts)
                self.assertFalse(out["verified"])
                self.assertIn(path, out["feedback"])
                create.assert_not_called()

    def test_a_refused_rewrite_tells_the_agent_to_write_the_report_again(self):
        _, policy, _ = self.prepare()
        refused = {"content": "x" * (worker.RAD_WRITE_MAX_CHARS + 1)}
        self.assertIn("före finish_task", policy("write_file", {"path": f"{MAPP}/butik.md", **refused})["message"])
        self.assertNotIn("före finish_task", policy("write_file", {"path": f"{MAPP}/sida.md", **refused})["message"])

    def test_a_new_run_does_not_inherit_the_previous_receipt(self):
        _, policy, _ = self.prepare()
        policy("write_file", {"path": f"{MAPP}/butik.md", "content": TEXT})
        goal, _, opts = self.prepare()
        self.assertFalse(self.verify(goal, opts)[0]["verified"])

    def test_last_write_counts_also_through_an_alias_path(self):
        goal, policy, opts = self.prepare()
        policy("write_file", {"path": f"{MAPP}/butik.md", "content": "första"})
        policy("write_file", {"path": f"{MAPP}/./butik.md", "content": TEXT})
        self.assertTrue(self.verify(goal, opts)[0]["verified"])
        self.assertEqual(opts["report_readback"]()["characters"], len(TEXT))

    def test_other_tasks_keep_the_ordinary_verifier_prompt(self):
        with_readback = self.prepare()
        with_readback[1]("write_file", {"path": f"{MAPP}/butik.md", "content": TEXT})
        plain = self.verify("Mål", {})[1].call_args.kwargs["system"]
        self.assertNotIn("REPORT READ-BACK", plain)
        self.assertTrue(self.verify(with_readback[0], with_readback[2])[1].call_args.kwargs["system"].startswith(plain))

    def test_whole_run_passes_the_readback_to_the_single_verification(self):
        goal, policy, opts = self.prepare()
        steps = (("write_file", {"path": f"{MAPP}/butik.md", "content": TEXT}), ("finish_task", {"summary": SUMMARY}))
        replies = [{"content": [{"type": "tool_use", "name": name, "id": f"t{i}", "input": fields}],
                    "stop_reason": "tool_use"} for i, (name, fields) in enumerate(steps)]
        replies.append({"content": [{"type": "text", "text": "VERIFIED"}], "stop_reason": "end_turn"})
        for reply in replies:
            reply.update(usage={"input_tokens": 1, "output_tokens": 1}, kostnad_sek=0)
        client = worker.VaxelClient("https://unused.invalid", "synthetic", "zeus",
                                    switchboard.TASK, "skriva", "zeus-cloud", 1000)
        with patch.object(worker.urllib.request, "urlopen",
                          side_effect=[switchboard.FakeResponse(r) for r in replies]) as requests:
            out = agent.run_agent(goal, model_client=client, model="synthetic", tool_policy=policy,
                                  max_verify_attempts=1, **opts)
        self.assertEqual(out["status"], "completed", out)
        sent = json.loads(requests.call_args.args[0].data)["request"]
        # The write receipt in ACTION HISTORY has the same key, so read only the external evidence.
        proof = json.loads(sent["messages"][0]["content"].split("AUTHORITATIVE EXTERNAL EVIDENCE:\n")[1])
        self.assertEqual(proof["report_readback"]["path"], f"{MAPP}/butik.md")
        self.assertIn("REPORT READ-BACK: report_readback", json.dumps(sent["system"]))


if __name__ == "__main__":
    unittest.main()
