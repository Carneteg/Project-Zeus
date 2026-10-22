"""Arbetsläget (147): synkskriptets bild av PR:er och steg. Inget nätverk."""
import datetime as dt
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import arbetslage_synk as s  # noqa: E402

NU = dt.datetime(2026, 10, 22, 10, 0, tzinfo=dt.timezone.utc)
SHA = "a" * 40


def pr(nr, **kw):
    base = {"number": nr, "title": f"PR {nr}", "state": "open", "draft": True, "merged_at": None,
            "html_url": f"https://github.com/Carneteg/Project-Zeus/pull/{nr}", "head": {"sha": SHA, "ref": "claude/x"},
            "updated_at": "2026-10-22T09:00:00Z", "body": ""}
    base.update(kw)
    return base


BLOCK = """Beskrivning.

<!-- zeus-läge
läge: väntar
ansvarig: Tobias
väntar på: Merge (Tobias)
nästa: Driftsätt workern före 146
område: C1 3A agent
-->
"""


class Block(unittest.TestCase):
    def test_the_hidden_block_gives_the_fields(self):
        self.assertEqual(s.lasa_block(BLOCK), {"lage": "vantar", "ansvarig": "tobias", "vantar_pa": "Merge (Tobias)",
                                               "nasta": "Driftsätt workern före 146", "omrade": "C1 3A agent"})

    def test_unknown_values_and_lines_are_ignored(self):
        b = "<!-- zeus-läge\nläge: kanske\nansvarig: någon\nhemligt: x\nnästa: ok\n-->"
        self.assertEqual(s.lasa_block(b), {"nasta": "ok"})
        self.assertEqual(s.lasa_block("ingen rad"), {})
        self.assertEqual(s.lasa_block(None), {})


class Ci(unittest.TestCase):
    def test_ci_state_from_check_runs(self):
        ok = {"status": "completed", "conclusion": "success"}
        self.assertEqual(s.ci_lage([ok, ok]), "gron")
        self.assertEqual(s.ci_lage([ok, {"status": "completed", "conclusion": "failure"}]), "rod")
        self.assertEqual(s.ci_lage([ok, {"status": "in_progress", "conclusion": None}]), "kor")
        self.assertEqual(s.ci_lage([]), "okand")


class Rader(unittest.TestCase):
    def test_open_pr_with_block(self):
        r = s.rad_fran_pr(pr(154, body=BLOCK), [{"status": "completed", "conclusion": "success"}], 1)
        self.assertEqual((r["nyckel"], r["lage"], r["ansvarig"], r["pr_lage"], r["ci"], r["head_sha"]),
                         ("pr-154", "vantar", "tobias", "utkast", "gron", SHA))

    def test_open_pr_without_block_says_so(self):
        r = s.rad_fran_pr(pr(160, draft=False), [], 1)
        self.assertEqual((r["lage"], r["pr_lage"], r["ci"]), ("vantar", "oppen", "okand"))
        self.assertIn("zeus-läge", r["vantar_pa"])

    def test_merged_is_always_done_and_closed_is_left_out(self):
        r = s.rad_fran_pr(pr(148, state="closed", merged_at="2026-10-21T10:00:00Z", body=BLOCK), None, 1)
        self.assertEqual((r["lage"], r["pr_lage"]), ("klar", "mergad"))
        self.assertNotIn("ci", r)
        self.assertIsNone(s.rad_fran_pr(pr(150, state="closed"), None, 1))

    def test_codex_branch_defaults_to_codex(self):
        self.assertEqual(s.rad_fran_pr(pr(155, head={"sha": SHA, "ref": "codex/ci-146"}), [], 1)["ansvarig"], "codex")

    def test_snapshot_skips_old_merges_and_adds_steps(self):
        prs = [pr(157), pr(148, state="closed", merged_at="2026-10-21T10:00:00Z"),
               pr(120, state="closed", merged_at="2026-10-01T10:00:00Z")]
        steg = [{"nyckel": "drift-146", "lage": "stoppad", "sak": "Köra 146 i drift", "ansvarig": "tobias"}]
        bild = s.ogonblicksbild(prs, {157: []}, steg, NU)
        self.assertEqual([r["nyckel"] for r in bild], ["pr-157", "pr-148", "drift-146"])
        self.assertEqual([r["ordning"] for r in bild], [1, 2, 3])

    def test_invalid_step_stops_the_sync(self):
        for bad in ({"nyckel": "pr-1", "lage": "klar", "sak": "x", "ansvarig": "claude"},
                    {"nyckel": "x", "lage": "kanske", "sak": "x", "ansvarig": "claude"},
                    {"nyckel": "x", "lage": "klar", "sak": "x", "ansvarig": "någon"}):
            with self.assertRaises(ValueError):
                s.rader_fran_steg([bad], 1)

    def test_rows_only_carry_fields_the_database_accepts(self):
        sql = (ROOT / "supabase" / "migrations" / "147_arbetslage.sql").read_text(encoding="utf-8")
        tillatna = set(re.search(r"k not in\s*\((.*?)\)\) then", sql, re.S).group(1).replace("'", "").replace("\n", "")
                       .replace(" ", "").split(","))
        steg = json.loads((ROOT / "docs" / "arbetslage.json").read_text(encoding="utf-8"))["steg"]
        bild = s.ogonblicksbild([pr(154, body=BLOCK), pr(148, state="closed", merged_at="2026-10-21T10:00:00Z")],
                                {154: []}, steg, NU)
        for r in bild:
            self.assertLessEqual(set(r), tillatna, r["nyckel"])
            self.assertIn(r["lage"], ("pagar", "vantar", "stoppad", "ej_paborjad", "klar"))

    def test_the_committed_steps_file_is_valid(self):
        steg = json.loads((ROOT / "docs" / "arbetslage.json").read_text(encoding="utf-8"))["steg"]
        self.assertTrue(s.rader_fran_steg(steg, 1))


class Main(unittest.TestCase):
    def test_without_token_nothing_is_fetched(self):
        import os
        saved = os.environ.pop("GITHUB_TOKEN", None)
        try:
            self.assertEqual(s.main(["--torr"]), 2)
        finally:
            if saved is not None:
                os.environ["GITHUB_TOKEN"] = saved


if __name__ == "__main__":
    unittest.main()
