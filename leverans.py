"""B8 (migration 061): a build approved by the owner is delivered on its own
branch, zeus/b-<task8>, never on main.

The worker - not the agent - prepares a separate git worktree outside the
worker's own checkout (which auto-pulls main), runs the repository's tests
there after the agent is done, commits, pushes the branch and records a
delivery receipt with zeus_leverans_kvittera. Green tests make the order
delivered; red tests escalate it to the owner. Merging to main is still the
owner's click.

The agent never gets git commit or push: safety_v2 keeps denying them. Its
writes are confined to the worktree by build_policy.
"""
import contextlib
import os
import re
import subprocess
import sys
from pathlib import Path

BRANCH_PREFIX = "zeus/b-"
GIT_TIMEOUT_S = 180
TEST_TIMEOUT_S = 900
TEST_COMMAND = ("-m", "unittest", "discover", "-s", "tests")
AUTHOR_NAME = "Zeus worker"
AUTHOR_EMAIL = "zeus-worker@noreply.invalid"


def branch_for(task_id):
    return BRANCH_PREFIX + str(task_id)[:8]


_FAILED_TEST = re.compile(r"^(?:FAIL|ERROR): (\S+)(?: \(([^)]+)\))?", re.M)
_CREDENTIAL_URL = re.compile(r"(https?://)[^/\s@]+@")


def parse_failures(output, limit=20):
    """The ids of failed tests, e.g. 'test_x.Klass.test_y', at most limit."""
    names = []
    for short, full in _FAILED_TEST.findall(output):
        name = full or short
        if name not in names:
            names.append(name)
    return names[:limit]


def tail(output, lines=40):
    """The last lines of a test run, without credentials in URLs."""
    return [_CREDENTIAL_URL.sub(r"\1***@", r)[:300] for r in output.splitlines()[-lines:]]


def parse_unittest(output):
    """(tests run, failed + errors) from unittest's summary lines."""
    ran = re.search(r"^Ran (\d+) tests?", output, re.M)
    failed = sum(int(n) for n in re.findall(r"(?:failures|errors)=(\d+)", output))
    return (int(ran.group(1)) if ran else 0), failed


class Leverans:
    def __init__(self, repo_root, task_id, run=subprocess.run, python=sys.executable):
        self.repo = Path(repo_root).resolve()
        self.task_id = str(task_id)
        self.branch = branch_for(task_id)
        self.dir = self.repo.parent / "zeus-bygg" / self.task_id[:8]
        self._run = run
        self._python = python
        self.base = None
        self.env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GCM_INTERACTIVE="Never")

    def git(self, *args, cwd=None):
        # UTF-8 explicitly: Windows would otherwise decode with cp1252.
        return self._run(["git", *args], cwd=str(cwd or self.dir), env=self.env,
                         capture_output=True, text=True, encoding="utf-8",
                         check=True, timeout=GIT_TIMEOUT_S).stdout.strip()

    def prepare(self):
        """A fresh worktree on zeus/b-<task8> from the latest origin/main."""
        self.git("fetch", "--no-tags", "origin", "main", cwd=self.repo)
        self.base = self.git("rev-parse", "FETCH_HEAD", cwd=self.repo)
        if self.dir.exists():
            self.git("worktree", "remove", "--force", str(self.dir), cwd=self.repo)
        self.dir.parent.mkdir(parents=True, exist_ok=True)
        self.git("worktree", "add", "-B", self.branch, str(self.dir), self.base, cwd=self.repo)
        return self.dir

    def prepare_ref(self, ref):
        """A detached worktree of origin/<ref> (main or a zeus/b-* branch),
        for running the suite on code that is already pushed."""
        if ref != "main" and not re.fullmatch(r"zeus/b-[0-9a-f]{8}", ref or ""):
            raise RuntimeError("B8: okänd gren")
        self.git("fetch", "--no-tags", "origin", ref, cwd=self.repo)
        self.base = self.git("rev-parse", "FETCH_HEAD", cwd=self.repo)
        if self.dir.exists():
            self.git("worktree", "remove", "--force", str(self.dir), cwd=self.repo)
        self.dir.parent.mkdir(parents=True, exist_ok=True)
        self.git("worktree", "add", "--detach", str(self.dir), self.base, cwd=self.repo)
        return self.dir

    @contextlib.contextmanager
    def inside(self):
        """The agent's relative paths resolve inside the worktree."""
        before = os.getcwd()
        os.chdir(self.dir)
        try:
            yield self.dir
        finally:
            os.chdir(before)

    def build_policy(self):
        """write_file only inside the worktree and never into .git. Other
        tools are left to the normal safety gate (run_shell needs the owner)."""
        root = self.dir.resolve()

        def deny():
            return {"success": False,
                    "message": f"B8: ett bygge skriver bara i sin arbetskopia ({self.branch})."}

        def policy(name, args):
            if name != "write_file":
                return None
            try:
                raw = Path(str(args.get("path", "")))
                p = raw if raw.is_absolute() else root / raw
                if any(x.is_symlink() for x in [p, *p.parents] if x != root):
                    return deny()
                rel = p.resolve().relative_to(root).as_posix()
            except (ValueError, TypeError, OSError):
                return deny()
            if rel == ".git" or rel.startswith(".git/"):
                return deny()
            return None

        return policy

    def run_tests(self):
        command = [self._python, *TEST_COMMAND]
        shown = "python " + " ".join(TEST_COMMAND)
        try:
            # No bytecode: the test run must not leave files that end up in the commit.
            # ZEUS_LOOP comes from the worker's .bat loop; the suite must not
            # inherit it (it changed check_code_update's path, 2026-10-15).
            env = {k: v for k, v in self.env.items() if k != "ZEUS_LOOP"}
            res = self._run(command, cwd=str(self.dir), env=dict(env, PYTHONDONTWRITEBYTECODE="1"),
                            capture_output=True,
                            text=True, encoding="utf-8", errors="replace", timeout=TEST_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            return {"ok": False, "kommando": shown, "antal": 0, "misslyckade": 0,
                    "fel": f"tidsgränsen {TEST_TIMEOUT_S} s"}
        output = (res.stdout or "") + "\n" + (res.stderr or "")
        ran, failed = parse_unittest(output)
        ok = res.returncode == 0 and ran > 0
        result = {"ok": ok, "kommando": shown, "antal": ran, "misslyckade": failed}
        if not ok:
            # Which tests, so a red receipt can be acted on without the PC.
            result["fel_tester"] = parse_failures(output)
            result["utdrag"] = tail(output)
        return result

    def commit(self):
        """Commit everything in the worktree. (sha, files) or None if nothing changed."""
        self.git("add", "-A")
        if not self.git("status", "--porcelain"):
            return None
        self.git("-c", f"user.name={AUTHOR_NAME}", "-c", f"user.email={AUTHOR_EMAIL}",
                 "commit", "-q", "-m", f"B8: bygge {self.task_id[:8]}")
        sha = self.git("rev-parse", "HEAD")
        files = [f for f in self.git("diff", "--name-only", self.base, sha).splitlines() if f]
        return sha, files

    def push(self):
        """Only this task's own branch; the refspec never names main."""
        if not self.branch.startswith(BRANCH_PREFIX) or self.branch in ("main", "master"):
            raise RuntimeError("B8: fel gren")
        self.git("push", "origin", f"+HEAD:refs/heads/{self.branch}")

    def cleanup(self):
        """The worktree goes; the commit stays on the local branch."""
        try:
            self.git("worktree", "remove", "--force", str(self.dir), cwd=self.repo)
        except Exception:
            pass
