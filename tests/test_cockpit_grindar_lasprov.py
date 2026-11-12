"""The manual fixture generator accepts only the reviewed proposal, not arbitrary SELECTs."""
import hashlib
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from tests.db import cockpit_grindar_lasprov as proposal


class ReviewedFixture(unittest.TestCase):
    def setUp(self):
        self.source = proposal.SOURCE.read_text(encoding="utf-8")

    def test_reviewed_proposal_preserves_all_cases_and_mutations(self):
        generated = proposal.build_sql(self.source)
        self.assertEqual(hashlib.sha256(generated.encode()).hexdigest(),
                         "21a8dde26d18775f686bef758603990eec078231edd0500a3ac3d086baab6835")
        self.assertEqual(len(proposal.CASES), 24)
        self.assertEqual(len(proposal.MUTATIONS), 6)

    def test_side_effecting_calls_are_rejected_before_generation(self):
        for expression in [
            "pg_catalog.set_config('application_name','pr-payload',false)",
            "set_config('search_path','public',false)",
            "pg_catalog.pg_notify('fixture','payload')",
            "pg_catalog.pg_advisory_lock(42)",
        ]:
            with self.subTest(expression=expression):
                changed = self.source.replace("'dygn'::text AS enhet", expression + "::text AS enhet")
                self.assertNotEqual(changed, self.source)
                with self.assertRaises(ValueError):
                    proposal.build_sql(changed)

    def test_semantic_change_requires_new_review(self):
        with self.assertRaises(ValueError):
            proposal.build_sql(self.source.replace(">= 14 AS uppfylld", ">= 13 AS uppfylld"))

    def test_extra_statement_is_rejected(self):
        with self.assertRaises(ValueError):
            proposal.build_sql(self.source + "\nselect 1;")

    def test_rejected_input_does_not_overwrite_output(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / "proposal.sql"
            output = Path(directory) / "fixture.sql"
            source.write_text(self.source.replace("'dygn'::text AS enhet",
                              "set_config('application_name','payload',false)::text AS enhet"))
            output.write_text("previous inspected fixture")
            with patch.object(proposal, "SOURCE", source), patch.object(sys, "argv", [
                    "cockpit_grindar_lasprov.py", "--sql", str(output)]):
                with self.assertRaises(ValueError):
                    proposal.main()
            self.assertEqual(output.read_text(), "previous inspected fixture")
