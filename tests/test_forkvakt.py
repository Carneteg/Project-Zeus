"""Publikt repo (Tobias 2026-12-09): inget jobb med hemligheter eller skrivrätt körs för en PR eller körning från en fork."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forkvakt  # noqa: E402

WF = Path(__file__).resolve().parents[1] / ".github" / "workflows"

# Jobb som får händelser som en fork kan starta (pull_request_target, workflow_run) och har hemligheter eller skrivrätt.
VAKTADE = {
    "zeus-agentaktivitet.yml": ("rapportera", "github.ref == 'refs/heads/main'"),
    "zeus-kodhandelser.yml": ("registrera", "github.ref == 'refs/heads/main'"),
    "zeus-inget-fastnar.yml": ("vakt", "vars.ZEUS_INGET_FASTNAR_AKTIV == 'true' && github.ref == 'refs/heads/main'"),
    "zeus-agarbeslut.yml": ("verkstall", "github.ref == 'refs/heads/main'"),
    "zeus-arbetslage-synk.yml": ("sync", "github.ref == 'refs/heads/main'"),
    "zeus-pr-drift-report.yml": ("publish", "github.repository == 'Carneteg/Project-Zeus' && github.ref == 'refs/heads/main'"),
}
# Egen vakt eller utan sådana händelser från en fork: förhandsvisningen kräver PR-gren i samma repo och prefixet zeus/;
# avräkningen startas bara av två workflows som körs med workflow_dispatch på main.
EGEN_VAKT = {"zeus-forhandsvisning.yml", "zeus-github-settlement.yml"}


def _on(d):
    return d.get("on", d.get(True)) or {}


class Forkvakt(unittest.TestCase):
    def test_vaktade_jobb_har_forkvakten(self):
        for fil, (jobb, forsta) in VAKTADE.items():
            with self.subTest(fil=fil):
                text = (WF / fil).read_text(encoding="utf-8")
                self.assertIn("  " + jobb + ":\n", text)
                self.assertIn(forkvakt.villkor(forsta), text)
                forkvakt.utan_vakt(text)  # exakt en gång

    def test_inga_andra_workflows_tar_forkhandelser(self):
        for p in sorted(WF.glob("*.yml")):
            d = yaml.safe_load(p.read_text(encoding="utf-8"))
            on = _on(d)
            nycklar = set(on) if isinstance(on, dict) else set(on if isinstance(on, list) else [on])
            if nycklar & {"pull_request_target", "workflow_run"}:
                with self.subTest(fil=p.name):
                    self.assertIn(p.name, set(VAKTADE) | EGEN_VAKT,
                                  "ny workflow med pull_request_target eller workflow_run: lägg till forkvakten")

    def test_forhandsvisningen_kraver_samma_repo(self):
        text = (WF / "zeus-forhandsvisning.yml").read_text(encoding="utf-8")
        self.assertIn("github.event.pull_request.head.repo.full_name == github.repository", text)


if __name__ == "__main__":
    unittest.main()
