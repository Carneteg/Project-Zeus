"""ZEUS-UPPDRAG B2 and B11: no agent tool hunts for skills or scouts on its
own, and the agent's own instructions state the delivery mandate instead of
an autonomous business-building one."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent = base.worker, base.agent


class B2NoSkillHunt(unittest.TestCase):
    def test_no_tool_searches_for_skills_or_scouts(self):
        names = [t["name"] for t in agent.TOOLS]
        for name in names:
            self.assertNotRegex(name, r"skill|scout|signal|mcp_", name)

    def test_the_removed_skill_tools_are_refused_for_free(self):
        for name in ("propose_skill", "record_signal", "mcp_call", "mcp_tools"):
            self.assertIn(name, worker.REMOVED_TOOLS)


class B11Mandate(unittest.TestCase):
    def test_the_agent_is_told_the_delivery_mandate(self):
        text = agent.SYSTEM_INSTRUCTIONS
        self.assertNotIn("builds businesses", text)
        self.assertIn("never start", text)
        self.assertIn("Tobias's explicit approval", text)
        self.assertIn("500 kr per month", text)

    def test_no_tool_text_invites_a_project_start(self):
        for tool in agent.TOOLS:
            self.assertNotIn("When starting a project", tool.get("description", ""), tool["name"])

    def test_the_board_has_no_build_template(self):
        self.assertNotIn("bygge", worker.BOARD_GOAL_TEMPLATES)
        self.assertNotIn("bygge", worker.BOARD_DISPATCH_TYPES)


if __name__ == "__main__":
    unittest.main()
