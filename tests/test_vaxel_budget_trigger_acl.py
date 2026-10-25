"""Regression contract for migration 159's trigger-only definer boundary."""
import re
import unittest
from pathlib import Path

MIGRATIONS = Path(__file__).resolve().parents[1] / "supabase" / "migrations"
TARGET = r"(?:public\.)?zeus_vaxel_reserve_guard\s*\(\s*\)"
API_ROLES = {"public", "anon", "authenticated", "service_role"}


class VaxelBudgetTriggerAcl(unittest.TestCase):
    def test_final_definition_is_security_definer_and_trigger_only(self):
        """A later CREATE OR REPLACE must not silently undo migration 159."""
        definer = None
        acl = set()
        seen = False

        patterns = [
            ("create", re.compile(
                rf"create\s+or\s+replace\s+function\s+{TARGET}"
                rf"(?P<head>.*?)(?=\bas\s+\$[A-Za-z0-9_]*\$)", re.I | re.S)),
            ("alter", re.compile(
                rf"alter\s+function\s+{TARGET}\s+security\s+(?P<mode>definer|invoker)\s*;",
                re.I)),
            ("acl", re.compile(
                rf"(?P<op>grant|revoke)\s+(?:all(?:\s+privileges)?|execute)\s+on\s+function\s+"
                rf"{TARGET}\s+(?:to|from)\s+(?P<roles>[^;]+);", re.I)),
        ]

        for path in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql")):
            sql = path.read_text(encoding="utf-8")
            events = []
            for kind, pattern in patterns:
                events.extend((m.start(), kind, m) for m in pattern.finditer(sql))
            for _, kind, match in sorted(events, key=lambda event: event[0]):
                if kind == "create":
                    if not seen:
                        acl = {"public"}
                    seen = True
                    definer = bool(re.search(r"\bsecurity\s+definer\b", match.group("head"), re.I))
                elif kind == "alter":
                    definer = match.group("mode").lower() == "definer"
                else:
                    roles = {role.strip().lower() for role in match.group("roles").split(",")}
                    if match.group("op").lower() == "grant":
                        acl |= roles
                    else:
                        acl -= roles

        self.assertTrue(seen, "zeus_vaxel_reserve_guard() saknas i migrationerna")
        self.assertTrue(definer, "sista definitionen av reservations-triggern måste vara SECURITY DEFINER")
        self.assertEqual(
            acl & API_ROLES, set(),
            "reservations-triggern måste vara trigger-only för alla API-roller",
        )


if __name__ == "__main__":
    unittest.main()
