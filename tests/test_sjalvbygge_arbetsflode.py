"""Prov för självbyggets arbetsflöde (.github/workflows/zeus-sjalvbygge.yml).

Filen läses som text, utan YAML-bibliotek. Proven kontrollerar fyra saker:
1. on har bara workflow_dispatch.
2. permissions för GITHUB_TOKEN är bara contents: read.
3. Steget med proven körs före första steget som använder secrets.
4. Jobbet körs bara på refs/heads/main.
"""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "zeus-sjalvbygge.yml"

TOP_KEY = re.compile(r"^([A-Za-z_][A-Za-z0-9_-]*):(.*)$")
SECRET_USE = re.compile(r"\$\{\{[^}]*\bsecrets\b[^}]*\}\}")


def load_lines():
    text = WORKFLOW.read_text(encoding="utf-8")
    # Kommentarer och tomma rader ska inte påverka proven.
    return [
        line for line in text.splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]


def top_level_blocks(lines):
    """Delar filen i block per nyckel på översta nivån (indrag 0)."""
    blocks = {}
    current = None
    for line in lines:
        match = TOP_KEY.match(line)
        if match:
            current = match.group(1)
            if current in blocks:
                raise AssertionError(f"nyckeln {current} finns två gånger")
            blocks[current] = {"rest": match.group(2).strip(), "body": []}
        elif current is not None:
            blocks[current]["body"].append(line)
    return blocks


def child_keys(body, indent):
    """Nycklar på exakt givet indrag i ett block."""
    pattern = re.compile(r"^ {%d}([A-Za-z_][A-Za-z0-9_-]*):" % indent)
    return [m.group(1) for m in (pattern.match(line) for line in body) if m]


def job_blocks(blocks):
    body = blocks["jobs"]["body"]
    jobs = {}
    current = None
    for line in body:
        match = re.match(r"^  ([A-Za-z0-9_-]+):\s*$", line)
        if match:
            current = match.group(1)
            jobs[current] = []
        elif current is not None:
            jobs[current].append(line)
    return jobs


def steps_of(job_body):
    """Returnerar stegen som listor av rader, i den ordning de står."""
    steps = []
    in_steps = False
    for line in job_body:
        indent = len(line) - len(line.lstrip(" "))
        if indent == 4:
            in_steps = line.strip() == "steps:"
            continue
        if not in_steps:
            continue
        if re.match(r"^      -(\s|$)", line):
            steps.append([line])
        elif steps:
            steps[-1].append(line)
    return steps


class SjalvbyggeArbetsflode(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lines = load_lines()
        cls.blocks = top_level_blocks(cls.lines)
        cls.jobs = job_blocks(cls.blocks)

    def test_arbetsflodet_finns_och_har_ett_jobb(self):
        self.assertTrue(WORKFLOW.is_file(), "arbetsflödet saknas")
        self.assertEqual(list(self.jobs), ["sjalvbygge"])

    def test_on_har_bara_workflow_dispatch(self):
        self.assertIn("on", self.blocks)
        block = self.blocks["on"]
        # Ingen kortform som `on: push` eller `on: [push]`.
        self.assertEqual(block["rest"], "", "on ska vara en nyckellista")
        self.assertEqual(child_keys(block["body"], 2), ["workflow_dispatch"])
        # Inga andra händelser får stå på något indrag direkt under on.
        for line in block["body"]:
            indent = len(line) - len(line.lstrip(" "))
            if indent <= 2:
                self.assertEqual(line.strip().split(":")[0], "workflow_dispatch")
        joined = "\n".join(block["body"])
        for forbidden in (
            "push", "pull_request", "pull_request_target", "schedule",
            "workflow_run", "repository_dispatch", "issue_comment",
        ):
            self.assertNotRegex(joined, r"(?m)^\s*%s\s*:" % forbidden)

    def test_permissions_ar_bara_contents_read(self):
        self.assertIn("permissions", self.blocks)
        block = self.blocks["permissions"]
        self.assertEqual(block["rest"], "", "permissions ska vara en nyckellista")
        entries = [line.strip() for line in block["body"]]
        self.assertEqual(entries, ["contents: read"])
        # Inga behörigheter satta på jobbnivå som skulle utöka dem.
        for name, body in self.jobs.items():
            self.assertNotIn(
                "permissions", child_keys(body, 4),
                f"jobbet {name} får inte sätta egna permissions",
            )

    def test_proven_kors_fore_forsta_steget_med_secrets(self):
        steps = steps_of(self.jobs["sjalvbygge"])
        self.assertTrue(steps, "inga steg hittades")
        texts = ["\n".join(step) for step in steps]

        prove = [
            i for i, text in enumerate(texts)
            if "python -m unittest" in text and "cloud.test_sjalvbygge" in text
        ]
        self.assertEqual(len(prove), 1, "exakt ett steg ska köra proven")

        secret_steps = [i for i, text in enumerate(texts) if SECRET_USE.search(text)]
        self.assertTrue(secret_steps, "inget steg använder secrets")
        self.assertLess(prove[0], secret_steps[0])

        # Inga secrets utanför stegen (workflow- eller jobbnivå).
        outside = [
            line for line in self.lines
            if SECRET_USE.search(line)
            and not any(line in step for step in steps)
        ]
        self.assertEqual(outside, [])
        job_level = [
            line for line in self.jobs["sjalvbygge"]
            if SECRET_USE.search(line)
            and not any(line in step for step in steps)
        ]
        self.assertEqual(job_level, [])

    def test_jobbet_kors_bara_pa_refs_heads_main(self):
        body = self.jobs["sjalvbygge"]
        conditions = [
            line.strip() for line in body
            if re.match(r"^    if:", line)
        ]
        self.assertEqual(len(conditions), 1, "jobbet ska ha exakt ett if")
        condition = conditions[0]
        self.assertIn("github.ref == 'refs/heads/main'", condition)
        # Villkoret får bara kombineras med && så att main alltid krävs.
        self.assertNotIn("||", condition)
        # Ingen annan gren får nämnas i villkoret.
        refs = re.findall(r"refs/[A-Za-z0-9_/.-]+", condition)
        self.assertEqual(set(refs), {"refs/heads/main"})


if __name__ == "__main__":
    unittest.main()
