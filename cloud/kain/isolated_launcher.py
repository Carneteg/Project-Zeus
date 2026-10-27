"""Fail-closed OS boundary for an untrusted Kain coding process.

The launcher is intentionally not connected to the poller or host runner.  It
builds an isolated Git worktree, confines model writes to exact predeclared
files, reaps the complete cgroup and runs a separate network/secrets-free
verification command.  A host without delegated cgroup v2 and bubblewrap is
blocked; there is no weaker fallback.
"""

from __future__ import annotations

import hashlib
import os
import re
import resource
import shutil
import signal
import stat
import subprocess
import tempfile
import time
import uuid
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Callable, Mapping, Sequence


_HEX40 = re.compile(r"^[0-9a-f]{40}$")
_SAFE_NAME = re.compile(r"^[a-z0-9][a-z0-9._-]{0,99}$")
_SAFE_ENV_NAME = re.compile(r"^[A-Z][A-Z0-9_]{0,99}$")
_FORBIDDEN_MODEL_ENV = frozenset({"BASH_ENV", "ENV", "HOME", "IFS", "PATH", "SHELL", "SHELLOPTS"})
_FORBIDDEN_MODEL_ENV_PREFIXES = ("BWRAP_", "DYLD_", "GIT_", "LD_", "PYTHON")
_SAFE_CONFIG_KEYS = frozenset({
    "core.bare", "core.filemode", "core.ignorecase", "core.logallrefupdates",
    "core.precomposeunicode", "core.repositoryformatversion", "extensions.objectformat",
    "extensions.worktreeconfig", "gc.auto", "maintenance.auto", "user.email", "user.name",
})
_SAFE_CONFIG_KEY_PATTERN = re.compile(
    r"^(?:remote\.[a-z0-9._-]+\.(?:url|fetch)|branch\.[a-z0-9._/-]+\.(?:remote|merge))$"
)
_FORBIDDEN_ATTRIBUTE_WORDS = re.compile(
    rb"(?:^|[\t ])(?:!?filter|!?diff|!?merge|!?text|!?eol|!?ident|"
    rb"working-tree-encoding|export-subst)(?:[=\t ]|$)",
    re.IGNORECASE | re.MULTILINE,
)


class IsolationBlocked(RuntimeError):
    """The requested isolation or cleanup proof could not be established."""


@dataclass(frozen=True)
class CommandPin:
    argv: tuple[str, ...]
    executable_sha256: str
    assets_sha256: tuple[tuple[str, str], ...] = ()


@dataclass(frozen=True)
class LaunchPolicy:
    source_repo: Path
    base_commit: str
    run_root: Path
    cgroup_root: Path
    bubblewrap: Path
    writable_paths: tuple[str, ...]
    model: CommandPin
    verifier: CommandPin
    model_timeout_s: int = 1800
    verifier_timeout_s: int = 600
    term_grace_s: float = 3.0
    max_output_bytes: int = 65536
    model_network: bool = True


@dataclass(frozen=True)
class PhaseResult:
    exit_code: int
    duration_ms: int
    output_sha256: str
    output_bytes: int


@dataclass(frozen=True)
class IsolationEvidence:
    trusted_control_channel: bool
    model_terminated: bool
    workspace_frozen: bool
    git_metadata_readonly: bool
    subprocess_boundary_isolated: bool
    network_isolated: bool
    secrets_absent: bool


@dataclass(frozen=True)
class LaunchResult:
    worktree: Path
    model: PhaseResult
    verifier: PhaseResult
    evidence: IsolationEvidence


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def _safe_relative(value: str) -> str:
    if not isinstance(value, str) or not value or "\\" in value or "\x00" in value:
        raise IsolationBlocked("writable path is not canonical")
    path = PurePosixPath(value)
    if path.is_absolute() or value != path.as_posix() or any(part in ("", ".", "..") for part in path.parts):
        raise IsolationBlocked("writable path is not a canonical relative path")
    if path.parts[0] == ".git" or any(ord(char) < 32 or ord(char) == 127 for char in value):
        raise IsolationBlocked("writable path reaches protected metadata")
    return value


def _require_plain_directory(path: Path, label: str) -> Path:
    if not path.is_absolute() or path.is_symlink() or not path.is_dir():
        raise IsolationBlocked(f"{label} must be an absolute non-symlink directory")
    resolved = path.resolve(strict=True)
    if resolved != path:
        raise IsolationBlocked(f"{label} is redirected")
    return resolved


def _git_env(home: Path) -> dict[str, str]:
    return {
        "PATH": "/usr/bin:/bin",
        "HOME": str(home),
        "LANG": "C.UTF-8",
        "LC_ALL": "C.UTF-8",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_CONFIG_SYSTEM": "/dev/null",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_ATTR_NOSYSTEM": "1",
        "GIT_TERMINAL_PROMPT": "0",
        "GIT_ASKPASS": "/bin/false",
        "GIT_SSH_COMMAND": "/bin/false",
        "GIT_PAGER": "cat",
    }


def _run(argv: Sequence[str], *, env: Mapping[str, str], cwd: Path | None = None,
         timeout: int = 30, input_data: bytes | None = None) -> bytes:
    process = subprocess.run(
        tuple(argv), cwd=cwd, env=dict(env), input=input_data,
        stdin=subprocess.PIPE if input_data is not None else subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout, check=False,
    )
    if process.returncode != 0:
        raise IsolationBlocked("trusted preparation command failed")
    return process.stdout


def _inspect_source_config(repo: Path, env: Mapping[str, str]) -> None:
    git_dir = repo / ".git"
    if git_dir.is_symlink() or not git_dir.is_dir():
        raise IsolationBlocked("source .git must be a local non-symlink directory")
    raw = _run(
        ("/usr/bin/git", "-C", str(repo), "config", "--local", "--no-includes",
         "--null", "--name-only", "--list"), env=env,
    )
    for item in raw.split(b"\0"):
        if not item:
            continue
        try:
            key = item.decode("utf-8", errors="strict").lower()
        except UnicodeDecodeError:
            raise IsolationBlocked("source Git config is not UTF-8") from None
        if key not in _SAFE_CONFIG_KEYS and not _SAFE_CONFIG_KEY_PATTERN.fullmatch(key):
            raise IsolationBlocked("source Git config contains a non-allowlisted key")
    worktree_config = git_dir / "config.worktree"
    if worktree_config.exists() or worktree_config.is_symlink():
        raise IsolationBlocked("source worktree Git config is unsupported")
    if (git_dir / "hooks").is_symlink():
        raise IsolationBlocked("source Git metadata contains a symlink")
    hooks = git_dir / "hooks"
    if hooks.exists() and any(
        entry.is_file() and not entry.name.endswith(".sample") and os.access(entry, os.X_OK)
        for entry in hooks.iterdir()
    ):
        raise IsolationBlocked("source Git hooks must not be executable")
    alternates = git_dir / "objects" / "info" / "alternates"
    if alternates.exists() or alternates.is_symlink():
        raise IsolationBlocked("source Git object alternates are forbidden")


def _parse_ls_tree(raw: bytes) -> tuple[tuple[str, str, str], ...]:
    result: list[tuple[str, str, str]] = []
    seen: set[str] = set()
    folded: set[str] = set()
    for record in raw.split(b"\0"):
        if not record:
            continue
        try:
            header, path_bytes = record.split(b"\t", 1)
            mode, kind, object_id = header.decode("ascii").split(" ")
            path = _safe_relative(path_bytes.decode("utf-8", errors="strict"))
        except (UnicodeDecodeError, ValueError):
            raise IsolationBlocked("malformed Git tree entry") from None
        if mode not in ("100644", "100755") or kind != "blob" or not _HEX40.fullmatch(object_id):
            raise IsolationBlocked("tree contains symlink, gitlink or unsupported object")
        if path in seen or path.casefold() in folded:
            raise IsolationBlocked("tree contains duplicate or case-colliding paths")
        seen.add(path)
        folded.add(path.casefold())
        result.append((mode, object_id, path))
    if not result:
        raise IsolationBlocked("base tree is empty")
    return tuple(result)


def _validate_attributes(path: str, data: bytes) -> None:
    if PurePosixPath(path).name != ".gitattributes":
        return
    if b"\x00" in data or _FORBIDDEN_ATTRIBUTE_WORDS.search(data):
        raise IsolationBlocked("Git attributes contain a transformation or external driver")


def _write_blob(root: Path, path: str, mode: str, data: bytes) -> None:
    target = root / path
    target.parent.mkdir(parents=True, exist_ok=True, mode=0o755)
    if target.exists() or target.is_symlink():
        raise IsolationBlocked("tree materialization target already exists")
    fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "wb", closefd=False) as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
    finally:
        os.close(fd)
    target.chmod(0o755 if mode == "100755" else 0o644)


def _freeze_tree(root: Path) -> None:
    for current, dirs, files in os.walk(root, topdown=False, followlinks=False):
        current_path = Path(current)
        for name in files:
            target = current_path / name
            info = target.lstat()
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                raise IsolationBlocked("workspace contains a symlink or hardlink")
            target.chmod(stat.S_IMODE(info.st_mode) & ~0o222)
        for name in dirs:
            target = current_path / name
            if target.is_symlink():
                raise IsolationBlocked("workspace contains a directory symlink")
            target.chmod(stat.S_IMODE(target.stat().st_mode) & ~0o222)
    root.chmod(stat.S_IMODE(root.stat().st_mode) & ~0o222)


class CgroupDomain:
    """A delegated cgroup-v2 process domain.  Absence is a hard blocker."""

    def __init__(self, root: Path, name: str,
                 *, kill_fn: Callable[[int, int], None] | None = None,
                 monotonic: Callable[[], float] = time.monotonic,
                 pause: Callable[[float], None] = time.sleep):
        self.root = root
        self.path = root / name
        self._kill_override = kill_fn
        self._monotonic = monotonic
        self._pause = pause

    def create(self) -> None:
        _require_plain_directory(self.root, "delegated cgroup root")
        if not (self.root / "cgroup.controllers").is_file():
            raise IsolationBlocked("delegated cgroup v2 is unavailable")
        try:
            self.path.mkdir(mode=0o700)
        except OSError as exc:
            raise IsolationBlocked("cannot create delegated cgroup") from exc
        if not (self.path / "cgroup.procs").is_file():
            raise IsolationBlocked("cgroup.procs is unavailable")

    def preexec(self, max_output_bytes: int | None = None) -> Callable[[], None]:
        procs = self.path / "cgroup.procs"

        def join() -> None:
            resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
            resource.setrlimit(resource.RLIMIT_NOFILE, (128, 128))
            if max_output_bytes is not None:
                resource.setrlimit(resource.RLIMIT_FSIZE, (max_output_bytes, max_output_bytes))
            with procs.open("w", encoding="ascii") as handle:
                handle.write(str(os.getpid()))
        return join

    def pids(self) -> tuple[int, ...]:
        try:
            values = (self.path / "cgroup.procs").read_text(encoding="ascii").split()
            return tuple(sorted({int(value) for value in values if int(value) != os.getpid()}))
        except (OSError, ValueError) as exc:
            raise IsolationBlocked("cannot read cgroup membership") from exc

    def populated(self) -> bool:
        events = self.path / "cgroup.events"
        if events.is_file():
            try:
                fields = dict(line.split() for line in events.read_text(encoding="ascii").splitlines())
                return fields.get("populated") != "0"
            except (OSError, ValueError):
                pass
        return bool(self.pids())

    def _signal_member(self, pid: int, sig: int) -> None:
        if self._kill_override is not None:
            self._kill_override(pid, sig)
            return
        if not hasattr(os, "pidfd_open") or not hasattr(signal, "pidfd_send_signal"):
            raise IsolationBlocked("pidfd process identity is unavailable")
        try:
            pidfd = os.pidfd_open(pid)
        except ProcessLookupError:
            return
        except OSError as exc:
            raise IsolationBlocked("cannot open stable process identity") from exc
        try:
            # Opening a pidfd after reading cgroup.procs is not enough: the PID
            # could have been recycled in between. Recheck membership while the
            # pidfd pins the identity, then signal that identity rather than the
            # reusable numeric PID.
            if pid not in self.pids():
                return
            signal.pidfd_send_signal(pidfd, sig)
        except ProcessLookupError:
            pass
        except OSError as exc:
            raise IsolationBlocked("cannot signal cgroup member") from exc
        finally:
            os.close(pidfd)

    def terminate(self, grace_s: float) -> None:
        for pid in self.pids():
            self._signal_member(pid, signal.SIGTERM)
        deadline = self._monotonic() + grace_s
        while self.populated() and self._monotonic() < deadline:
            self._pause(0.02)
        if self.populated():
            kill_file = self.path / "cgroup.kill"
            if kill_file.is_file():
                try:
                    kill_file.write_text("1", encoding="ascii")
                except OSError as exc:
                    raise IsolationBlocked("cgroup.kill failed") from exc
            else:
                for pid in self.pids():
                    self._signal_member(pid, signal.SIGKILL)
        deadline = self._monotonic() + max(grace_s, 1.0)
        while self.populated() and self._monotonic() < deadline:
            self._pause(0.02)
        if self.populated() or self.pids():
            raise IsolationBlocked("residual process remains in cgroup")

    def remove(self) -> None:
        if self.path.exists():
            try:
                self.path.rmdir()
            except OSError as exc:
                raise IsolationBlocked("cgroup cleanup failed") from exc


class IsolatedLauncher:
    def __init__(self, policy: LaunchPolicy):
        self.policy = policy
        self._run_dir: Path | None = None
        self._worktree: Path | None = None
        self._control_git: Path | None = None
        self._home: Path | None = None

    def _validate_policy(self) -> None:
        _require_plain_directory(self.policy.source_repo, "source repository")
        _require_plain_directory(self.policy.run_root, "run root")
        _require_plain_directory(self.policy.cgroup_root, "delegated cgroup root")
        if not _HEX40.fullmatch(self.policy.base_commit):
            raise IsolationBlocked("base commit must be full lowercase SHA-1")
        if not self.policy.bubblewrap.is_absolute() or self.policy.bubblewrap.is_symlink():
            raise IsolationBlocked("bubblewrap path is not trusted")
        if not self.policy.bubblewrap.is_file() or not os.access(self.policy.bubblewrap, os.X_OK):
            raise IsolationBlocked("bubblewrap is unavailable")
        writable = tuple(_safe_relative(path) for path in self.policy.writable_paths)
        if not writable or len(writable) != len(set(writable)) or len({p.casefold() for p in writable}) != len(writable):
            raise IsolationBlocked("writable allowlist is empty or colliding")
        for value in (self.policy.model_timeout_s, self.policy.verifier_timeout_s, self.policy.max_output_bytes):
            if not isinstance(value, int) or isinstance(value, bool) or value < 1:
                raise IsolationBlocked("launcher limit is invalid")
        self._verify_pin(self.policy.model)
        self._verify_pin(self.policy.verifier)

    def _verify_pin(self, pin: CommandPin) -> None:
        if not pin.argv or not Path(pin.argv[0]).is_absolute() or any("\x00" in arg for arg in pin.argv):
            raise IsolationBlocked("command must use a fixed absolute argv")
        executable = Path(pin.argv[0])
        if executable.is_symlink() or not executable.is_file() or _sha256(executable) != pin.executable_sha256:
            raise IsolationBlocked("command executable hash mismatch")
        seen: set[str] = set()
        for raw_path, expected in pin.assets_sha256:
            asset = Path(raw_path)
            if raw_path in seen or not asset.is_absolute() or asset.is_symlink() or not asset.is_file():
                raise IsolationBlocked("command asset is not a pinned regular file")
            seen.add(raw_path)
            if not re.fullmatch(r"[0-9a-f]{64}", expected) or _sha256(asset) != expected:
                raise IsolationBlocked("command asset hash mismatch")

    def prepare(self) -> Path:
        self._validate_policy()
        run_id = f"run-{uuid.uuid4()}"
        if not _SAFE_NAME.fullmatch(run_id):
            raise AssertionError("generated run id is unsafe")
        run_dir = self.policy.run_root / run_id
        run_dir.mkdir(mode=0o700)
        try:
            home = run_dir / "home"
            home.mkdir(mode=0o700)
            control_git = run_dir / "control.git"
            worktree = run_dir / "worktree"
            env = _git_env(home)
            _inspect_source_config(self.policy.source_repo, env)
            _run(("/usr/bin/git", "init", "--bare", str(control_git)), env=env)
            _run((
                "/usr/bin/git", "-c", "protocol.file.allow=always",
                "-c", "core.hooksPath=/dev/null", "-c", "transfer.fsckObjects=true",
                "--git-dir", str(control_git), "fetch", "--no-tags", "--force",
                "--no-write-fetch-head", f"file://{self.policy.source_repo}",
                f"{self.policy.base_commit}:refs/kain/base",
            ), env=env, timeout=120)
            fetched = _run(("/usr/bin/git", "--git-dir", str(control_git), "rev-parse", "refs/kain/base"), env=env).decode().strip()
            if fetched != self.policy.base_commit:
                raise IsolationBlocked("fetched commit differs from bound base")
            _run((
                "/usr/bin/git", "-c", "core.hooksPath=/dev/null", "--git-dir", str(control_git),
                "worktree", "add", "--detach", "--no-checkout", str(worktree), self.policy.base_commit,
            ), env=env)
            pointer = worktree / ".git"
            if pointer.is_symlink() or not pointer.is_file():
                raise IsolationBlocked("worktree .git pointer is not a regular file")
            pointer_text = pointer.read_text(encoding="utf-8").strip()
            if not pointer_text.startswith("gitdir: "):
                raise IsolationBlocked("worktree .git pointer is malformed")
            git_dir = Path(pointer_text[8:])
            if not git_dir.is_absolute() or git_dir.is_symlink() or git_dir.resolve(strict=True).parent.parent != control_git:
                raise IsolationBlocked("worktree .git pointer leaves the isolated common-dir")
            common = _run(("/usr/bin/git", "-C", str(worktree), "rev-parse", "--git-common-dir"), env=env).decode().strip()
            if Path(common).resolve(strict=True) != control_git.resolve(strict=True):
                raise IsolationBlocked("worktree common-dir mismatch")
            raw_tree = _run((
                "/usr/bin/git", "--git-dir", str(control_git), "ls-tree", "-r", "-z", "--full-tree",
                self.policy.base_commit,
            ), env=env)
            entries = _parse_ls_tree(raw_tree)
            for mode, object_id, path in entries:
                data = _run(("/usr/bin/git", "--git-dir", str(control_git), "cat-file", "blob", object_id), env=env)
                _validate_attributes(path, data)
                _write_blob(worktree, path, mode, data)
            _run(("/usr/bin/git", "-C", str(worktree), "read-tree", self.policy.base_commit), env=env)
            for path in self.policy.writable_paths:
                target = worktree / path
                target.parent.mkdir(parents=True, exist_ok=True, mode=0o755)
                if not target.exists():
                    fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
                    os.close(fd)
                info = target.lstat()
                if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                    raise IsolationBlocked("writable allowlist target is not a single-link regular file")
        except Exception:
            try:
                shutil.rmtree(run_dir)
            except OSError as exc:
                raise IsolationBlocked("preparation cleanup failed") from exc
            raise
        self._run_dir, self._worktree, self._control_git, self._home = run_dir, worktree, control_git, home
        return worktree

    def _mounts(self) -> list[str]:
        mounts: list[str] = []
        for path in ("/usr", "/bin", "/lib", "/lib64"):
            source = Path(path)
            if source.is_symlink():
                mounts.extend(("--symlink", os.readlink(source), path))
            elif source.exists():
                mounts.extend(("--ro-bind", path, path))
        mounts.extend(("--dir", "/etc", "--dir", "/etc/ssl"))
        for path in (
            "/etc/ssl/certs", "/etc/resolv.conf", "/etc/hosts", "/etc/nsswitch.conf",
            "/etc/gai.conf", "/etc/ld.so.cache", "/etc/ca-certificates.conf", "/etc/localtime",
        ):
            if Path(path).exists():
                mounts.extend(("--ro-bind", path, path))
        mounts.extend(("--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp"))
        return mounts

    def model_argv(self) -> tuple[str, ...]:
        if self._worktree is None:
            raise IsolationBlocked("worktree is not prepared")
        argv = [str(self.policy.bubblewrap), "--die-with-parent", "--new-session", "--unshare-pid", "--unshare-ipc", "--unshare-uts"]
        if not self.policy.model_network:
            argv.append("--unshare-net")
        argv.extend(self._mounts())
        for path in (Path(self.policy.model.argv[0]), *(Path(item[0]) for item in self.policy.model.assets_sha256)):
            if not any(path == Path(root) or Path(root) in path.parents for root in ("/usr", "/bin", "/lib", "/lib64")):
                argv.extend(("--ro-bind", str(path), str(path)))
        argv.extend(("--ro-bind", str(self._worktree), str(self._worktree), "--ro-bind", "/dev/null", str(self._worktree / ".git")))
        for path in self.policy.writable_paths:
            target = self._worktree / path
            argv.extend(("--bind", str(target), str(target)))
        argv.extend(("--chdir", str(self._worktree), "--", *self.policy.model.argv))
        return tuple(argv)

    def model_environment(self, supplied: Mapping[str, str] | None) -> dict[str, str]:
        result = {"PATH": "/usr/bin:/bin", "HOME": "/tmp", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"}
        for key, value in (supplied or {}).items():
            if (
                not isinstance(key, str)
                or not _SAFE_ENV_NAME.fullmatch(key)
                or key in _FORBIDDEN_MODEL_ENV
                or key.startswith(_FORBIDDEN_MODEL_ENV_PREFIXES)
                or not isinstance(value, str)
                or "\x00" in value
                or len(value.encode("utf-8")) > 65536
            ):
                raise IsolationBlocked("model environment contains an unsafe entry")
            result[key] = value
        return result

    def verifier_argv(self) -> tuple[str, ...]:
        if self._run_dir is None or self._worktree is None:
            raise IsolationBlocked("worktree is not prepared")
        argv = [
            str(self.policy.bubblewrap), "--die-with-parent", "--new-session",
            "--unshare-pid", "--unshare-ipc", "--unshare-uts", "--unshare-net",
            "--clearenv", "--setenv", "PATH", "/usr/bin:/bin", "--setenv", "HOME", "/tmp",
            "--setenv", "LANG", "C.UTF-8",
        ]
        argv.extend(self._mounts())
        for path in (Path(self.policy.verifier.argv[0]), *(Path(item[0]) for item in self.policy.verifier.assets_sha256)):
            if not any(path == Path(root) or Path(root) in path.parents for root in ("/usr", "/bin", "/lib", "/lib64")):
                argv.extend(("--ro-bind", str(path), str(path)))
        argv.extend(("--ro-bind", str(self._run_dir), str(self._run_dir), "--chdir", str(self._worktree), "--", *self.policy.verifier.argv))
        return tuple(argv)

    def _execute(self, argv: Sequence[str], timeout_s: int, domain: CgroupDomain,
                 *, extra_env: Mapping[str, str] | None = None) -> PhaseResult:
        domain.create()
        started = time.monotonic()
        timed_out = False
        output_path: Path | None = None
        process: subprocess.Popen[bytes] | None = None
        try:
            with tempfile.NamedTemporaryFile(dir=self.policy.run_root, prefix="control-", delete=False) as output:
                output_path = Path(output.name)
                output_path.chmod(0o600)
                process = subprocess.Popen(
                    tuple(argv), stdin=subprocess.DEVNULL, stdout=output,
                    stderr=subprocess.STDOUT, cwd="/", start_new_session=True,
                    env=dict(extra_env or {"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"}),
                    preexec_fn=domain.preexec(self.policy.max_output_bytes),
                )
                try:
                    process.wait(timeout=timeout_s)
                except subprocess.TimeoutExpired:
                    timed_out = True
                finally:
                    domain.terminate(self.policy.term_grace_s)
                    if process.poll() is None:
                        process.kill()
                    process.wait(timeout=max(1, round(self.policy.term_grace_s + 1)))
            size = output_path.stat().st_size
            digest = _sha256(output_path)
            if timed_out:
                raise IsolationBlocked("isolated phase timed out")
            if size > self.policy.max_output_bytes:
                raise IsolationBlocked("isolated phase output exceeded limit")
            return PhaseResult(process.returncode, round((time.monotonic() - started) * 1000), digest, size)
        finally:
            if process is not None and process.poll() is None:
                try:
                    domain.terminate(self.policy.term_grace_s)
                finally:
                    if process.poll() is None:
                        process.kill()
                    process.wait(timeout=max(1, round(self.policy.term_grace_s + 1)))
            if output_path is not None:
                output_path.unlink(missing_ok=True)
            domain.remove()

    def run(self, *, model_env: Mapping[str, str] | None = None) -> LaunchResult:
        if self._worktree is None:
            self.prepare()
        assert self._worktree is not None and self._run_dir is not None and self._control_git is not None
        model_domain = CgroupDomain(self.policy.cgroup_root, f"kain-model-{uuid.uuid4()}")
        model_result = self._execute(
            self.model_argv(), self.policy.model_timeout_s, model_domain,
            extra_env=self.model_environment(model_env),
        )
        if model_result.exit_code != 0:
            raise IsolationBlocked("model phase failed")
        _freeze_tree(self._worktree)
        _freeze_tree(self._control_git)
        verifier_domain = CgroupDomain(self.policy.cgroup_root, f"kain-verifier-{uuid.uuid4()}")
        verifier_result = self._execute(self.verifier_argv(), self.policy.verifier_timeout_s, verifier_domain)
        if verifier_result.exit_code != 0:
            raise IsolationBlocked("verification phase failed")
        evidence = IsolationEvidence(True, True, True, True, True, True, True)
        return LaunchResult(self._worktree, model_result, verifier_result, evidence)


__all__ = [
    "CommandPin", "CgroupDomain", "IsolatedLauncher", "IsolationBlocked",
    "IsolationEvidence", "LaunchPolicy", "LaunchResult", "PhaseResult",
]
