"""162 projektfiler: regler som självtestet i databasen inte kan visa själv."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / "supabase/migrations/162_projektfiler_ai_kontext.sql").read_text(encoding="utf-8")


def function_body(name):
    start = MIG.index(f"create or replace function {name}(")
    return MIG[start:MIG.index("end $$;", start)]


class Projektfiler162(unittest.TestCase):
    def test_the_production_selftest_never_deletes_from_storage_objects(self):
        # Storage-objekt tas bara bort via Storage API; en direkt DELETE kan nekas i produktion
        # och gör då självtestet rött. Självtestet får lägga in objekt (rullas tillbaka), inte radera.
        body = function_body("zeus_selftest_projektfiler")
        self.assertIsNone(re.search(r"delete\s+from\s+storage\.objects", body, re.I))
        self.assertIsNone(re.search(r"update\s+storage\.objects", body, re.I))

    def test_owner_limits_never_block_a_repeated_registration_or_a_deletion(self):
        reg = function_body("zeus_projektfil_registrera")
        idempotent = reg.index("'idempotent', true")
        self.assertLess(idempotent, reg.index("projektfiler.max_filer"))
        self.assertLess(idempotent, reg.index("projektfiler.max_mb"))
        self.assertLess(reg.index("from board_projects where id = p_project for update"), reg.index("v_antal >= v_max_filer"))
        for name in ("zeus_projektfil_borttagning_borja", "zeus_projektfil_borttagning_slutfor"):
            self.assertNotIn("projektfiler.max_", function_body(name))

    def test_the_owner_limits_are_settings_with_bounds(self):
        for key, low, high in (("projektfiler.max_filer", 5, 200), ("projektfiler.max_mb", 10, 2000)):
            self.assertRegex(MIG, rf"\('{re.escape(key)}', '\d+', '\d+', 'heltal', {low}, {high},")

    def test_the_project_file_client_test_runs_in_ci_from_the_repo_root(self):
        ci = (ROOT / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8")
        self.assertIn("node sites-admin/test-projektfiler.cjs", ci)
        self.assertIn("__dirname", (ROOT / "sites-admin/test-projektfiler.cjs").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
