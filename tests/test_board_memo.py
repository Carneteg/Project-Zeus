"""One real council write policy + ordinary verifier, with a synthetic model response."""

import hashlib
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as harness

agent = harness.agent
worker = harness.worker
FOLDER = "docs/rad/synthetic-board"
REPORT = FOLDER + "/the-board.md"
ROLE = json.loads((harness.REPO / "contracts/rad/skills/the-board.json").read_text(encoding="utf-8"))
SUMMARY = ("VÄNTA (WAIT) — Låg säkerhet. Testa efterfrågan.\n"
           "Effort: S — ett isolerat prov.\nTeknisk svårighet: Låg — ett formulär.\n"
           "Affärspotential: Osäker — verifierad betalningsvilja saknas.")
PREFIX = "## AGENT OPINION — preliminär slutsats\n" + "- ASSUMPTION: ett fristående antagande.\n" * 100
TAIL = "| [QUESTION] Vad återstår att pröva? | Kapital |\nRECOMMENDATION — avvakta.\n"


def role_structure():
    """Every heading, metadata row and reply row the catalogued Board role asks for, read from the role text."""
    role = ROLE["text"]
    seats = ["PRODUCT", "CUSTOMER", "MONETIZATION", "STRATEGY", "CAPITAL", "RISK"]
    chairman, memo = role.split("CHAIRMAN. ")[1].split("BOARD MEMO. ")
    chairman = [p.strip(" .\n") for p in chairman[chairman.index("1 strongest"):].split("·")]
    memo = [p.strip(" .\n") for p in memo[memo.index("1 Opportunity"):memo.index("What a good memo")].split("·")]
    exchanges = re.findall(r"^  ([A-Z]+ → [A-Z]+):", role, re.MULTILINE)
    assert (len(chairman), len(memo), len(exchanges)) == (8, 16, 6)
    rows = ["ROUND 1 — INDEPENDENT ANALYSIS", *seats, "ROUND 2 — BOARD DEBATE"]
    for exchange in exchanges:
        asks, answers = exchange.split(" → ")
        rows += [exchange] + [s + " svarar:" for s in (seats if answers == "EVERYONE" else [answers, asks])]
    return (rows + ["ROUND 3 — DECISION", *seats, "CHAIRMAN", *chairman, "BOARD MEMO", "Idea: Syntetisk idé",
                    "Date: 2030-01-01", "Decision being evaluated: Om Zeus ska bygga tjänsten.", *memo])


class BoardMemo(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.db = harness.FakeDB()
        self.db.rows["zeus_rad"] = [{"id": "rad", "ide_id": "ide", "mapp": FOLDER, "fraga": "En syntetisk idé?"}]
        self.db.rows["zeus_rad_skills"] = [dict(ROLE, aktiv=True)]
        self.db.rows["agent_tasks"] = []
        self.goal, self.policy, self.opts = self.prepare()

    def prepare(self):
        opts = {}
        skill = self.db.rows["zeus_rad_skills"][0]
        goal, policy = worker.prepare_rad_task(
            self.db, {"id": "board-memo-task", "rad_id": "rad", "rad_skill": skill["id"], "rad_roll": skill["roll"]},
            self.root, agent_options=opts)
        return goal, policy, opts

    def write(self, text, path=REPORT):
        return self.policy("write_file", {"path": path, "content": text})

    def test_full_memo_and_separate_summary_keep_the_normal_content_verdict(self):
        text = PREFIX + TAIL
        receipt = self.write(text)
        self.assertEqual(receipt["path"], REPORT)
        history = [{"action": "write_file", "arguments": {"path": REPORT, "content": text},
                    "execution_result": receipt}]
        self.assertNotIn(TAIL.strip(), json.dumps(agent._verification_history(history, None), ensure_ascii=False))
        for verdict, expected in (("FAILED: Kundunderlaget saknas.", False), ("VERIFIED", True)):
            with self.subTest(verdict=verdict), patch.object(agent, "_model_client") as client:
                client.return_value.messages.create.return_value = SimpleNamespace(
                    stop_reason="end_turn",
                    content=[SimpleNamespace(type="text", text=verdict)])
                result = agent.verify_completion(self.goal, SUMMARY, history, {}, **self.opts)
                self.assertIs(result["verified"], expected, result)
                send = client.return_value.messages.create
                send.assert_called_once()
                self.assertIn("REPORT READ-BACK: board_memo_line_labels", send.call_args.kwargs["system"])
                prompt = send.call_args.kwargs["messages"][0]["content"]
                self.assertIn("AGENT SUMMARY:\n" + SUMMARY, prompt)
                proof = json.loads(prompt.split("AUTHORITATIVE EXTERNAL EVIDENCE:\n")[1])["board_memo_line_labels"]
                self.assertEqual(proof["nonempty_lines"], 103)
                self.assertEqual(proof["unprefixed_count"], 0)
                self.assertEqual(proof["sha256"], hashlib.sha256((self.root / REPORT).read_bytes()).hexdigest())

    def test_verifier_receives_late_unprefixed_content_from_the_last_write(self):
        self.write(PREFIX + TAIL)
        self.write(PREFIX + "\nOklassad slutröst.\n", FOLDER + "/./the-board.md")
        with patch.object(agent, "_model_client") as model:
            model.return_value.messages.create.return_value = SimpleNamespace(
                stop_reason="end_turn",
                content=[SimpleNamespace(type="text", text="FAILED: Rad 103 är en omärkt slutröst.")])
            out = agent.verify_completion(self.goal, SUMMARY, [], {}, **self.opts)
            self.assertFalse(out["verified"])
            prompt = model.return_value.messages.create.call_args.kwargs["messages"][0]["content"]
            proof = json.loads(prompt.split("AUTHORITATIVE EXTERNAL EVIDENCE:\n")[1])["board_memo_line_labels"]
            self.assertEqual(proof["unprefixed_excerpts"], [{"line": 103, "text": "Oklassad slutröst."}])
        self.write(PREFIX + TAIL)
        self.assertEqual(self.opts["board_memo_evidence"]()["unprefixed_count"], 0)

    def test_requires_a_current_successful_write_in_this_run(self):
        call = self.opts["board_memo_evidence"]
        self.write("ASSUMPTION: tidigare körning.")
        _, _, new = self.prepare()
        self.assertIn("error", new["board_memo_evidence"]())
        self.write("QUESTION: sidofil?", FOLDER + "/other.md")
        self.assertEqual(call()["unprefixed_count"], 0)
        self.assertFalse(self.write(None)["success"])
        self.assertIn("error", call())
        self.write("QUESTION: aktuell?")
        (self.root / REPORT).write_text("ASSUMPTION: annan skribent.", encoding="utf-8")
        self.assertIn("error", call())
        self.write("  \n")
        self.assertIn("tom", call()["error"])
        (self.root / REPORT).unlink()
        self.assertIn("error", call())

    def test_cloud_council_finish_dispatches_the_bound_check_once(self):
        import cloud_runtime
        import test_vaxel_klient as switchboard

        policy = cloud_runtime.task_tool_policy(self.root, "rad_text", self.policy)
        for text, semantic, expected in (
                (PREFIX + "Oklassad slutröst.", "FAILED: Oklassad slutröst.", "verification_failed"),
                (PREFIX + TAIL, "FAILED: Rösterna motiveras inte.", "verification_failed"),
                (PREFIX + TAIL, "VERIFIED", "completed")):
            with self.subTest(expected=expected, semantic=semantic):
                calls = (
                    ("write_file", {"path": REPORT, "content": text}),
                    ("finish_task", {"summary": SUMMARY}))
                replies = [{"content": [{"type": "tool_use", "name": name, "id": "tool_" + str(i),
                                         "input": fields}], "stop_reason": "tool_use"}
                           for i, (name, fields) in enumerate(calls)]
                if semantic:
                    replies.append({"content": [{"type": "text", "text": semantic}], "stop_reason": "end_turn"})
                for reply in replies:
                    reply.update(usage={"input_tokens": 1, "output_tokens": 1}, kostnad_sek=0)
                client = worker.VaxelClient("https://unused.invalid", "synthetic", "zeus",
                                            switchboard.TASK, "skriva", "zeus-cloud", 1000)
                responses = [switchboard.FakeResponse(reply) for reply in replies]
                with patch.object(worker.urllib.request, "urlopen", side_effect=responses) as requests:
                    out = agent.run_agent(self.goal, model_client=client, model="synthetic",
                                          tool_policy=policy, max_verify_attempts=1, **self.opts)
                self.assertEqual(out["status"], expected, out)
                self.assertEqual(out["summary"], SUMMARY)
                self.assertEqual(requests.call_count, 3 if semantic else 2)

    def test_ordinary_write_feedback_can_be_repaired_before_the_single_verification(self):
        import cloud_runtime
        import test_vaxel_klient as switchboard

        policy = cloud_runtime.task_tool_policy(self.root, "rad_text", self.policy)
        requests = []
        steps = iter(("bad_write", "repair", "finish", "semantic"))

        def synthetic_model(req, timeout=None):
            step = next(steps)
            payload = json.loads(req.data)["request"]
            requests.append(step)
            if step == "semantic":
                self.assertIn("AGENT SUMMARY:\n" + SUMMARY, payload["messages"][0]["content"])
                response = {"type": "text", "text": "VERIFIED"}
            else:
                if step != "bad_write":
                    blocks = payload["messages"][0]["content"]
                    prompt = "\n".join(b.get("text", "") for b in blocks)
                    history = json.loads(prompt.split("RECENT ACTION HISTORY:\n")[1].split("\n\n")[0])
                    receipt = history[-1]["execution_result"]
                    self.assertTrue(receipt["success"])  # the file itself was written
                    proof = receipt["board_memo_line_labels"]
                    self.assertEqual(proof["sample_line_numbers"], [102] if step == "repair" else [])
                    if step == "repair":
                        self.assertIn("Kontrollera sakrader", receipt["message"])
                        self.assertNotIn("unprefixed_excerpts", proof)
                name = "finish_task" if step == "finish" else "write_file"
                text = PREFIX + ("Oklassad slutröst." if step == "bad_write" else TAIL)
                fields = {"summary": SUMMARY} if step == "finish" else {"path": REPORT, "content": text}
                response = {"type": "tool_use", "name": name, "id": step, "input": fields}
            return switchboard.FakeResponse({"content": [response], "usage": {"input_tokens": 1, "output_tokens": 1},
                "stop_reason": "end_turn" if step == "semantic" else "tool_use", "kostnad_sek": 0})

        client = worker.VaxelClient("https://unused.invalid", "synthetic", "zeus",
                                    switchboard.TASK, "skriva", "zeus-cloud", 1000)
        with patch.object(worker.urllib.request, "urlopen", side_effect=synthetic_model):
            out = agent.run_agent(self.goal, model_client=client, model="synthetic", tool_policy=policy,
                                  max_verify_attempts=1, **self.opts)
        self.assertEqual(out["status"], "completed", out)
        self.assertEqual(requests, ["bad_write", "repair", "finish", "semantic"])
        self.assertEqual((self.root / REPORT).read_text(encoding="utf-8"), PREFIX + TAIL)

    def test_term_in_prose_establishes_presence_only_and_semantics_can_fail(self):
        receipt = self.write("Den syntetiska texten nämner ordet QUESTION mitt i en mening.")
        proof = receipt["board_memo_line_labels"]
        self.assertEqual(proof["unprefixed_count"], 1)
        self.assertIn("Prefix counts are lexical", proof["scope"])
        with patch.object(agent, "_model_client") as client:
            client.return_value.messages.create.return_value = SimpleNamespace(
                stop_reason="end_turn",
                content=[SimpleNamespace(type="text", text="FAILED: Ordet används inte som en källetikett.")])
            self.assertFalse(agent.verify_completion(self.goal, SUMMARY, [], {}, **self.opts)["verified"])

    def test_unlabelled_structure_can_pass_and_text_samples_are_only_in_final_verification(self):
        structure = "# Kundens idé\nIdea: Syntetiskt fall\nDate: 2030-01-01\nDecision being evaluated: Pilot\nROUND 1\nCHAIRMAN\nBOARD MEMO\n## 12 Board vote\n"
        receipt = self.write(structure + "VERIFIED FACT — här finns ett lokalt test.\n")
        self.assertEqual(receipt["board_memo_line_labels"]["unprefixed_count"], 8)
        self.assertNotIn("unprefixed_excerpts", receipt["board_memo_line_labels"])
        with patch.object(agent, "_model_client") as model:
            model.return_value.messages.create.return_value = SimpleNamespace(
                stop_reason="end_turn",
                content=[SimpleNamespace(type="text", text="VERIFIED")])
            self.assertTrue(agent.verify_completion(self.goal, SUMMARY, [], {}, **self.opts)["verified"])
            proof = self.opts["board_memo_evidence"]()
            self.assertEqual(proof["sample_line_numbers"], [1, 2, 6, 7, 8])
            self.assertEqual([row["line"] for row in proof["unprefixed_excerpts"]], list(range(1, 9)))
            self.assertEqual(proof["unprefixed_excerpts"][-1], {"line": 8, "text": "## 12 Board vote"})

    def test_middle_untagged_claim_is_not_lost_before_verification(self):
        structure = ["# Pilot", "ROUND 1", "Omärkt sakpåstående i mitten.", "ROUND 2", "CHAIRMAN", "BOARD MEMO"]
        self.write(PREFIX + "\n".join(structure) + "\n")
        with patch.object(agent, "_model_client") as model:
            model.return_value.messages.create.return_value = SimpleNamespace(
                stop_reason="end_turn", content=[SimpleNamespace(type="text", text="FAILED: Omärkt sakrad.")])
            self.assertFalse(agent.verify_completion(self.goal, SUMMARY, [], {}, **self.opts)["verified"])
            prompt = model.return_value.messages.create.call_args.kwargs["messages"][0]["content"]
            self.assertIn(structure[2], prompt)

    def test_every_heading_the_role_requires_fits_with_replies_and_reaches_the_verifier(self):
        # 2027-01-02: alla sakrader var märkta, men struktur- och svarsraderna rymdes inte i det gamla taket.
        structure = role_structure()
        self.assertEqual(len(structure), 66)
        text = "".join(row + "\nAGENT OPINION: En märkt sakrad.\n" for row in structure)
        receipt = self.write(text)
        self.assertNotIn("ryms inte", receipt["message"])
        with patch.object(agent, "_model_client") as model:
            model.return_value.messages.create.return_value = SimpleNamespace(
                stop_reason="end_turn", content=[SimpleNamespace(type="text", text="VERIFIED")])
            self.assertTrue(agent.verify_completion(self.goal, SUMMARY, [], {}, **self.opts)["verified"])
            prompt = model.return_value.messages.create.call_args.kwargs["messages"][0]["content"]
        proof = json.loads(prompt.split("AUTHORITATIVE EXTERNAL EVIDENCE:\n")[1])["board_memo_line_labels"]
        self.assertEqual([row["text"] for row in proof["unprefixed_excerpts"]], structure)

    def test_missing_data_label_from_the_role_counts_as_a_label_in_receipt_and_instruction(self):
        self.assertIn("tagged ASSUMPTION or CURRENT DATA NOT VERIFIED", ROLE["text"])
        self.write("CURRENT DATA NOT VERIFIED: kostnad per sida.\nData not verified här.\n")
        proof = self.opts["board_memo_evidence"]()
        self.assertEqual([row["line"] for row in proof["unprefixed_excerpts"]], [2])
        self.assertIn("får i stället börja med CURRENT DATA NOT VERIFIED", self.goal)

    def test_instruction_names_every_kind_of_structure_the_role_requires(self):
        for part in ("debattens rubriker som PRODUCT → MONETIZATION", "svarsrader som bara anger vem som svarar",
                     "CHAIRMAN och dess numrerade punkter", "memots numrerade avsnitt"):
            self.assertIn(part, self.goal)

    def test_rejects_memo_when_all_untagged_lines_do_not_fit(self):
        receipt = self.write(("Otillräckligt märkt underlag " + "å" * 200 + "\n") * 20)
        self.assertIn("ryms inte", receipt["message"])
        with patch.object(agent, "_model_client") as model:
            result = agent.verify_completion(self.goal, SUMMARY, [], {}, **self.opts)
            self.assertFalse(result["verified"])
            model.assert_not_called()

    def test_scope_is_verified_catalog_rule_council_role_id_and_idea(self):
        self.assertIn("board_memo_evidence", self.opts)
        for idea, role, role_id, rule in (
            (None, "board", "the-board", ROLE["text"]),
            ("ide", "board", "the-board", "En annan lagrad rolltext."),
            ("ide", "board", "different-board", ROLE["text"]),
            ("ide", "expert", "expert", ROLE["text"]),
            ("ide", "domare", "domaren", ROLE["text"]),
        ):
            with self.subTest(idea=idea, role=role, role_id=role_id):
                self.db.rows["zeus_rad"][0]["ide_id"] = idea
                self.db.rows["zeus_rad_skills"] = [dict(ROLE, roll=role, id=role_id,
                    text=rule, sha=hashlib.sha256(rule.encode()).hexdigest())]
                goal, _, opts = self.prepare()
                self.assertNotIn("board_memo_evidence", opts)
                self.assertNotIn("varje icke-tom rad", goal)
