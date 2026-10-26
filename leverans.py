"""B8 (migration 061): a build approved by the owner is delivered on its own
branch, zeus/b-<task8>, never on main.

The worker - not the agent - prepares a separate git worktree outside the
worker's own checkout (which auto-pulls main), runs the repository's tests
there after the agent is done, commits, pushes the branch and records a
delivery receipt with zeus_leverans_kvittera. Green tests make the order
delivered; red tests escalate it to the owner. Merging to main is still the
owner's click.

The agent never gets git commit or push: safety_v2 keeps denying them. Its
reads and writes are confined to the worktree by build_policy (sokvagar).

085 (ADR-002): a rework task (agent_tasks.ratt_av) starts from the earlier
build's branch instead of main, and diff() gives the reviewer the whole
change against main.
"""
import contextlib
import os
import re
import subprocess
import sys
import time
from pathlib import Path

import mutation
import sokvagar
from safety_v2 import minimal_miljo

_MOLN_SOKVAGAR = {}

BRANCH_PREFIX = "zeus/b-"
GIT_TIMEOUT_S = 180
TEST_TIMEOUT_S = 900
# -v: the names of skipped tests are only printed in verbose mode.
TEST_COMMAND = ("-m", "unittest", "discover", "-v", "-s", "tests")
# #104/#105: a project's own tests live beside its folder, never in it, under a
# root that can never be a product slug (an underscore never occurs in one).
PROJEKT_TESTROT = "zeus_tests"
PROJEKT_SLUG = re.compile(r"^[a-z0-9]([a-z0-9-]{1,28}[a-z0-9])$")
PROJEKT_TESTFIL = re.compile(r"^test_[a-z0-9_]{1,60}\.py$")


def bind_moln_sokvagar(task_id, paths):
    """Bind en betrodd, fryst fillista till nästa molnbygge för uppdraget."""
    if (not isinstance(paths, (list, tuple)) or not paths
            or any(not isinstance(path, str) or not path for path in paths)
            or len(set(paths)) != len(paths)):
        raise ValueError("Molnbyggets frysta sökvägspolicy är ogiltig")
    _MOLN_SOKVAGAR[str(task_id)] = frozenset(paths)


def clear_moln_sokvagar(task_id):
    _MOLN_SOKVAGAR.pop(str(task_id), None)


def projekt_testkatalog(slug):
    """zeus_tests/<slug> for a valid product slug; ValueError otherwise."""
    if not isinstance(slug, str) or not PROJEKT_SLUG.match(slug):
        raise ValueError("projektets mapp är ogiltig")
    return f"{PROJEKT_TESTROT}/{slug}"


def test_command(katalog="tests"):
    """The unittest arguments for Zeus's tests/ or one project's derived test
    folder. Never a free string: anything else is refused. Without -t the
    start folder is the top level, so no __init__.py is needed and the tests
    read the product's files relative to the repository root."""
    if katalog != "tests":
        slug = katalog[len(PROJEKT_TESTROT) + 1:] if isinstance(katalog, str) and katalog.startswith(PROJEKT_TESTROT + "/") else None
        if slug is None or projekt_testkatalog(slug) != katalog:
            raise ValueError("testkatalogen är ogiltig")
    return ("-m", "unittest", "discover", "-v", "-s", katalog)
AUTHOR_NAME = "Zeus worker"
AUTHOR_EMAIL = "zeus-worker@noreply.invalid"
MAX_DIFF_CHARS = 60_000
_BRANCH = re.compile(r"zeus/b-[0-9a-f]{8}")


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


_SKIPPED_TEST = re.compile(r"^(\w+) \(([^)]+)\)(?:\n[^\n]*?)? \.\.\. skipped", re.M)


_SKIP_MARK = re.compile(
    r"(@(unittest\.)?skip(If|Unless)?\b|\.skipTest\(|\bSkipTest\b|@(unittest\.)?expectedFailure\b"
    r"|pytest\.mark\.(skip|skipif|xfail)\b|\bpytest\.(skip|xfail)\(|\btest\.(fixme|skip)\("
    r"|\b(it|test|describe)\.(skip|only)\(|\bx(it|describe)\()")


def parse_hoppade(output):
    """(skipped, expected failures, unexpected successes) from unittest's
    summary line. A skipped test is never a delivered one (ADR-002)."""
    def n(label):
        m = re.search(label + r"=(\d+)", output)
        return int(m.group(1)) if m else 0
    return n("skipped"), n("expected failures"), n("unexpected successes")


def parse_skipped(output, limit=20):
    """The ids of skipped tests from verbose output, at most limit."""
    names = []
    for short, full in _SKIPPED_TEST.findall(output):
        name = full or short
        if name not in names:
            names.append(name)
    return names[:limit]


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
        self.main = None
        # A fresh machine (the CI runner, the cloud executor) has no global git
        # identity; rebase and commit must not depend on one.
        self.env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GCM_INTERACTIVE="Never",
                        GIT_AUTHOR_NAME=AUTHOR_NAME, GIT_AUTHOR_EMAIL=AUTHOR_EMAIL,
                        GIT_COMMITTER_NAME=AUTHOR_NAME, GIT_COMMITTER_EMAIL=AUTHOR_EMAIL)

    def git(self, *args, cwd=None, env=None):
        # UTF-8 explicitly: Windows would otherwise decode with cp1252.
        return self._run(["git", *args], cwd=str(cwd or self.dir), env=env or self.env,
                         capture_output=True, text=True, encoding="utf-8",
                         check=True, timeout=GIT_TIMEOUT_S).stdout.strip()

    def _commit(self, message):
        """A commit dated like its parent: the same content on the same parent
        gives the same sha, so a resumed run (101) delivers the same commit."""
        datum = self.git("log", "-1", "--format=%cI", "HEAD")
        self.git("-c", f"user.name={AUTHOR_NAME}", "-c", f"user.email={AUTHOR_EMAIL}",
                 "commit", "-q", "-m", message,
                 env=dict(self.env, GIT_AUTHOR_DATE=datum, GIT_COMMITTER_DATE=datum))
        return self.git("rev-parse", "HEAD")

    def prepare(self, fran=None):
        """A fresh worktree on zeus/b-<task8> from the latest origin/main, or
        for a rework from the earlier build's branch fran (zeus/b-*)."""
        if fran is not None and not _BRANCH.fullmatch(fran or ""):
            raise RuntimeError("B8: okänd gren att rätta från")
        self.git("fetch", "--no-tags", "origin", "main", cwd=self.repo)
        self.main = self.base = self.git("rev-parse", "FETCH_HEAD", cwd=self.repo)
        if fran:
            self.git("fetch", "--no-tags", "origin", fran, cwd=self.repo)
            self.base = self.git("rev-parse", "FETCH_HEAD", cwd=self.repo)
        if self.dir.exists():
            self.git("worktree", "remove", "--force", str(self.dir), cwd=self.repo)
        self.dir.parent.mkdir(parents=True, exist_ok=True)
        self.git("worktree", "add", "-B", self.branch, str(self.dir), self.base, cwd=self.repo)
        return self.dir

    def atersta(self, sha, base, main):
        """101: the worktree at a verified commit from an earlier run of the same
        task, or False if that commit is gone or does not build on base."""
        if not all(isinstance(x, str) and re.fullmatch(r"[0-9a-f]{40}", x) for x in (sha, base, main)):
            return False
        try:
            self.git("cat-file", "-e", sha + "^{commit}", cwd=self.repo)
            self.git("merge-base", "--is-ancestor", base, sha, cwd=self.repo)
            if self.dir.exists():
                self.git("worktree", "remove", "--force", str(self.dir), cwd=self.repo)
            self.dir.parent.mkdir(parents=True, exist_ok=True)
            self.git("worktree", "add", "-B", self.branch, str(self.dir), sha, cwd=self.repo)
        except Exception:
            return False
        self.base, self.main = base, main
        return True

    def huvud(self):
        """(sha, files) for everything committed since base, or None."""
        sha = self.git("rev-parse", "HEAD")
        if sha == self.base:
            return None
        return sha, [f for f in self.git("diff", "--name-only", self.base, sha).splitlines() if f]

    def prepare_ref(self, ref):
        """A detached worktree of origin/<ref> (main or a zeus/b-* branch),
        for running the suite on code that is already pushed."""
        if ref != "main" and not _BRANCH.fullmatch(ref or ""):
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
        """read_file and write_file only inside the worktree, never into .git,
        through a symlink or into a secret file. Other tools are left to the
        normal safety gate (run_shell needs the owner)."""
        root = self.dir.resolve()
        allowed = _MOLN_SOKVAGAR.get(self.task_id)

        def policy(name, args):
            if name not in ("write_file", "read_file"):
                return None
            rel = sokvagar.relativ(root, args.get("path"))
            if rel is None:
                return {"success": False,
                        "message": f"B8: ett bygge läser och skriver bara i sin arbetskopia ({self.branch}), "
                                   "aldrig i .git eller hemliga filer."}
            if name == "write_file" and allowed is not None:
                if rel not in allowed:
                    return {"success": False,
                            "message": "B8: filen finns inte i molnbyggets frysta exakta fillista."}
                if rel.startswith("tests/") and (root / rel).exists():
                    return {"success": False,
                            "message": "B8: molnbygget får bara lägga till en uttryckligen godkänd ny testfil, aldrig ändra en befintlig."}
            return None

        return policy

    def run_tests(self, timeout=TEST_TIMEOUT_S):
        command = [self._python, *TEST_COMMAND]
        shown = "python " + " ".join(TEST_COMMAND)
        try:
            # No bytecode: the test run must not leave files that end up in the commit.
            # ZEUS_LOOP comes from the worker's .bat loop; the suite must not
            # inherit it (it changed check_code_update's path, 2026-10-15).
            # The suite is the build's own (generated) code: it never sees the worker's keys.
            env = minimal_miljo(self.env)
            borjan = time.monotonic()
            res = self._run(command, cwd=str(self.dir), env=env,
                            capture_output=True,
                            text=True, encoding="utf-8", errors="replace", timeout=timeout)
        except subprocess.TimeoutExpired:
            return {"ok": False, "kommando": shown, "antal": 0, "misslyckade": 0,
                    "fel": f"tidsgränsen {int(timeout)} s"}
        output = (res.stdout or "") + "\n" + (res.stderr or "")
        ran, failed = parse_unittest(output)
        hoppade, forvantade, ovantade = parse_hoppade(output)
        failed += ovantade
        # At least one test must really run. Skips that the suite already had
        # (a missing optional tool on the PC) are reported; new ones are
        # refused by nya_hoppningar() on the build's diff (ADR-002).
        ok = res.returncode == 0 and ran - hoppade > 0 and ovantade == 0
        result = {"ok": ok, "kommando": shown, "antal": ran, "misslyckade": failed,
                  "hoppade": hoppade, "forvantade_fel": forvantade,
                  "sekunder": round(time.monotonic() - borjan, 1)}
        if hoppade:
            result["hoppade_tester"] = parse_skipped(output)
        if not ok:
            if ran and ran - hoppade <= 0:
                result["fel"] = "alla tester hoppades över; inget test kördes"
            # Which tests, so a red receipt can be acted on without the PC.
            result["fel_tester"] = parse_failures(output)
            result["utdrag"] = tail(output)
        return result

    def commit(self):
        """Commit everything in the worktree. (sha, files) or None if nothing changed."""
        self.git("add", "-A")
        if not self.git("status", "--porcelain"):
            return None
        sha = self._commit(f"B8: bygge {self.task_id[:8]}")
        files = [f for f in self.git("diff", "--name-only", self.base, sha).splitlines() if f]
        return sha, files

    def diff(self, sha, mapp=None, limit=MAX_DIFF_CHARS):
        """The change from where it left main to sha, for the reviewer: (text,
        cut). Optionally only one folder, or a list of folders."""
        start = self.git("merge-base", self.main or self.base, sha)
        args = ["diff", "--no-color", "--no-ext-diff", start, sha]
        if mapp:
            # One folder, or several (a project's folder and its test folder).
            args += ["--", *([mapp] if isinstance(mapp, str) else list(mapp))]
        text = self.git(*args)
        return (text[:limit], len(text) > limit)

    def nya_hoppningar(self, sha, limit=20):
        """Lines the build added that skip a test or mark it as an expected
        failure ("fil:rad: text"). A build may never turn a red test into a
        skipped one (Playwright's healer does exactly that with test.fixme)."""
        start = self.git("merge-base", self.main or self.base, sha)
        hits, fil, rad = [], None, 0
        for line in self.git("diff", "--no-color", "--no-ext-diff", "-U0", start, sha).splitlines():
            if line.startswith("+++ "):
                fil = line[6:] if line.startswith("+++ b/") else None
            elif line.startswith("@@"):
                m = re.search(r"\+(\d+)", line)
                rad = int(m.group(1)) if m else 0
            elif line.startswith("+") and fil:
                if _SKIP_MARK.search(line[1:]):
                    hits.append(f"{fil}:{rad}: {line[1:].strip()[:120]}")
                rad += 1
        return hits[:limit]

    def mutationstest(self, sha, antal, testtid_s=None):
        """119: högst antal mutanter på byggets ändrade rader (mutation.py),
        med samma testkommando. Arbetskopian återställs efter varje mutant."""
        start = self.git("merge-base", self.main or self.base, sha)
        diff = self.git("diff", "--no-color", "--no-ext-diff", "-U0", start, sha)

        def ren():
            try:
                return self._run(["git", "diff", "--quiet", "HEAD"], cwd=str(self.dir), env=self.env,
                                 capture_output=True, timeout=GIT_TIMEOUT_S).returncode == 0
            except Exception:
                return False

        def aterstall(fil):
            self.git("checkout", "--", fil)

        return mutation.kor(self.dir, diff, lambda timeout: self.run_tests(timeout=timeout), ren, aterstall,
                            antal, testtid_s)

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

