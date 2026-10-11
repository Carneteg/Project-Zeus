"""Projektets regler som test (ägarbeslut 2026-10-11).

Refraim AB används inte i det här projektet: inte i källkoden, inte i
dokumentationen och inte på någon byggd sida.
"""
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
PRODUCT = HERE.parent
sys.path.insert(0, str(PRODUCT))

import json         # noqa: E402
import run          # noqa: E402
import sidbyggare   # noqa: E402

BANNED = "refr" + "aim"   # stavat i delar så att testet inte hittar sig självt
SKIP_DIRS = {"out", "data", "__pycache__", "fixtures"}
# Bara regeln själv får nämna bolaget: README:s regelavsnitt och det här testet.
RULE_FILES = {"README.md", "tests/test_regler.py"}


class IngetBolag(unittest.TestCase):
    def test_company_name_is_not_in_the_project(self):
        hits = []
        for path in PRODUCT.rglob("*"):
            if not path.is_file() or SKIP_DIRS.intersection(path.relative_to(PRODUCT).parts):
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            rel = path.relative_to(PRODUCT).as_posix()
            if rel == "README.md":
                text = text.split("## Projektets regler", 1)[0] + text.split("## Så publiceras", 1)[-1]
            elif rel in RULE_FILES:
                continue
            if BANNED in text.lower():
                hits.append(rel)
        self.assertEqual(hits, [], "bolagsnamnet får inte finnas i projektet")

    def test_company_name_is_not_on_any_built_page(self):
        tmp = Path(tempfile.mkdtemp())
        try:
            facts = tmp / "facts.json"
            assert run.main(["--fixtures", str(HERE / "fixtures"), "--out", str(facts),
                             "--zones", "SE1,SE3", "--date", "2026-10-11", "--days", "0"]) == 0
            sidbyggare.build(json.loads(facts.read_text(encoding="utf-8")), tmp / "site")
            for page in (tmp / "site").glob("*"):
                self.assertNotIn(BANNED, page.read_text(encoding="utf-8").lower(), page.name)
        finally:
            shutil.rmtree(tmp)


if __name__ == "__main__":
    unittest.main()
