"""Test för scripts/zeus_version.py (v0.1): exakt format, inget "@"."""
import importlib.util
import os
import re
import subprocess
import sys
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = os.path.join(ROOT, "scripts", "zeus_version.py")

GIT_RE = re.compile(r"^git: (?:[0-9a-f]{4,40}(?: \(dirty\))?|okänd)$")
PY_RE = re.compile(r"^python: \d+\.\d+\.\d+$")


def _load():
    spec = importlib.util.spec_from_file_location("zeus_version", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class ZeusVersionTest(unittest.TestCase):
    def test_script_output_is_exactly_two_lines_in_exact_format(self):
        env = dict(os.environ, PYTHONIOENCODING="utf-8")
        proc = subprocess.run(
            [sys.executable, SCRIPT],
            capture_output=True, env=env, timeout=60,
        )
        self.assertEqual(proc.returncode, 0)
        out = proc.stdout.decode("utf-8")
        lines = out.splitlines()
        self.assertEqual(len(lines), 2, out)
        self.assertRegex(lines[0], GIT_RE)
        self.assertRegex(lines[1], PY_RE)
        v = sys.version_info
        self.assertEqual(lines[1], "python: %d.%d.%d" % (v[0], v[1], v[2]))
        self.assertNotIn("@", out)

    def test_git_failure_gives_okand(self):
        mod = _load()
        with mock.patch.object(mod, "_git", side_effect=OSError("ingen git")):
            self.assertEqual(mod.git_line(), "git: okänd")

    def test_dirty_suffix(self):
        mod = _load()

        def fake(*args):
            return "abc1234\n" if args[0] == "rev-parse" else " M fil.py\n"

        with mock.patch.object(mod, "_git", side_effect=fake):
            self.assertEqual(mod.git_line(), "git: abc1234 (dirty)")

    def test_clean_has_no_suffix(self):
        mod = _load()

        def fake(*args):
            return "abc1234\n" if args[0] == "rev-parse" else ""

        with mock.patch.object(mod, "_git", side_effect=fake):
            self.assertEqual(mod.git_line(), "git: abc1234")


if __name__ == "__main__":
    unittest.main()
