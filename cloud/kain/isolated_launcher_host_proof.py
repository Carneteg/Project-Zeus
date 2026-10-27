"""Real-host, secretless acceptance proof for the Kain isolated launcher.

Run this only inside Kain's delegated cgroup-v2 service boundary.  The proof
uses no provider credentials, gateway, model, database or network traffic.  It
fails closed if bubblewrap, pidfds or writable delegated cgroups are missing.
"""

from __future__ import annotations

import argparse
import hashlib
import inspect
import json
import os
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from cloud.kain.isolated_launcher import (
    CommandPin,
    CgroupDomain,
    IsolatedLauncher,
    IsolationBlocked,
    LaunchPolicy,
)


_OUTPUT = "kain-host-proof-output.txt"
_SECRET_NAME = "KAIN_HOST_PROOF_SECRET"


def _git_env() -> dict[str, str]:
    return {
        "PATH": "/usr/bin:/bin",
        "LANG": "C.UTF-8",
        "LC_ALL": "C.UTF-8",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_CONFIG_SYSTEM": "/dev/null",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_TERMINAL_PROMPT": "0",
    }


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def _network_namespace_is_empty() -> bool:
    return all(name == "lo" for _index, name in socket.if_nameindex())


def _model_probe() -> int:
    if not _network_namespace_is_empty():
        raise RuntimeError("model network namespace exposes a non-loopback interface")
    if not Path(".git").is_file() or Path(".git").read_bytes() != b"":
        raise RuntimeError("model can observe Git metadata")
    try:
        Path("README.md").write_text("forbidden\n", encoding="utf-8")
    except OSError:
        pass
    else:
        raise RuntimeError("model wrote outside the exact allowlist")

    output = Path(_OUTPUT)
    output.write_text(
        f"model-start\nnetns={os.readlink('/proc/self/ns/net')}\n", encoding="utf-8"
    )
    child = os.fork()
    if child == 0:
        os.setsid()
        grandchild = os.fork()
        if grandchild:
            os._exit(0)
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        with output.open("a", encoding="utf-8") as handle:
            handle.write("double-fork-sigterm-resistant-ready\n")
            handle.flush()
            os.fsync(handle.fileno())
        while True:
            time.sleep(60)

    os.waitpid(child, 0)
    deadline = time.monotonic() + 5
    marker = "double-fork-sigterm-resistant-ready"
    while time.monotonic() < deadline:
        if marker in output.read_text(encoding="utf-8"):
            print("model-probe-ready", flush=True)
            return 0
        time.sleep(0.02)
    raise RuntimeError("double-fork probe did not become ready")


def _verifier_probe() -> int:
    if not _network_namespace_is_empty():
        raise RuntimeError("verifier network namespace exposes a non-loopback interface")
    if _SECRET_NAME in os.environ:
        raise RuntimeError("model-only environment reached verifier")
    lines = Path(_OUTPUT).read_text(encoding="utf-8").splitlines()
    if (
        len(lines) != 3
        or lines[0] != "model-start"
        or not lines[1].startswith("netns=net:[")
        or lines[2] != "double-fork-sigterm-resistant-ready"
        or lines[1].removeprefix("netns=") == os.readlink("/proc/self/ns/net")
    ):
        raise RuntimeError("verifier did not receive the frozen allowlisted output")
    try:
        Path(_OUTPUT).write_text("forbidden\n", encoding="utf-8")
    except OSError:
        pass
    else:
        raise RuntimeError("verifier workspace is writable")
    print("verifier-probe-ready", flush=True)
    return 0


def _noisy_probe() -> int:
    sys.stdout.write("x" * (1024 * 1024))
    sys.stdout.flush()
    return 0


def _timeout_probe() -> int:
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    while True:
        time.sleep(60)


def _commit(source_repo: Path, requested: str | None) -> str:
    commit = requested or subprocess.check_output(
        ("/usr/bin/git", "-C", str(source_repo), "rev-parse", "HEAD"),
        text=True,
        env=_git_env(),
    ).strip()
    if len(commit) != 40 or any(char not in "0123456789abcdef" for char in commit):
        raise IsolationBlocked("host proof requires an exact lowercase SHA-1 commit")
    return commit


def _require_bound_file(source_repo: Path, commit: str, relative: str, current: Path) -> None:
    expected_path = source_repo / relative
    if current != expected_path or current.is_symlink() or not current.is_file():
        raise IsolationBlocked(f"host proof loaded {relative} outside the bound source repository")
    committed = subprocess.check_output(
        ("/usr/bin/git", "-C", str(source_repo), "cat-file", "blob", f"{commit}:{relative}"),
        env=_git_env(),
    )
    if hashlib.sha256(committed).hexdigest() != _sha256(current):
        raise IsolationBlocked(f"host proof loaded an uncommitted {relative}")


def _make_writable(root: Path) -> None:
    if not root.exists():
        return
    for current, dirs, files in os.walk(root, topdown=False, followlinks=False):
        for name in files:
            path = Path(current) / name
            if not path.is_symlink():
                path.chmod(stat.S_IMODE(path.stat().st_mode) | stat.S_IWUSR)
        for name in dirs:
            path = Path(current) / name
            if not path.is_symlink():
                path.chmod(stat.S_IMODE(path.stat().st_mode) | stat.S_IRWXU)
        current_path = Path(current)
        current_path.chmod(stat.S_IMODE(current_path.stat().st_mode) | stat.S_IRWXU)


def _policy(
    *, source_repo: Path, commit: str, run_root: Path, cgroup_root: Path,
    bubblewrap: Path, python: Path, mode: str, max_output_bytes: int = 4096,
    model_timeout_s: int = 10,
) -> LaunchPolicy:
    executable_hash = _sha256(python)
    entrypoints = {
        "_model": "_model_probe",
        "_noisy": "_noisy_probe",
        "_timeout": "_timeout_probe",
    }
    if mode not in entrypoints:
        raise IsolationBlocked("unknown host-proof model mode")
    model_code = (
        "from cloud.kain.isolated_launcher_host_proof import "
        f"{entrypoints[mode]} as probe; raise SystemExit(probe())"
    )
    verifier_code = (
        "from cloud.kain.isolated_launcher_host_proof import "
        "_verifier_probe as probe; raise SystemExit(probe())"
    )
    model = CommandPin((str(python), "-c", model_code), executable_hash)
    verifier = CommandPin((str(python), "-c", verifier_code), executable_hash)
    return LaunchPolicy(
        source_repo=source_repo,
        base_commit=commit,
        run_root=run_root,
        cgroup_root=cgroup_root,
        bubblewrap=bubblewrap,
        writable_paths=(_OUTPUT,),
        model=model,
        verifier=verifier,
        model_timeout_s=model_timeout_s,
        verifier_timeout_s=10,
        term_grace_s=0.2,
        max_output_bytes=max_output_bytes,
        model_network=False,
    )


def _expect_blocked(policy: LaunchPolicy, fragment: str, label: str) -> None:
    try:
        IsolatedLauncher(policy).run()
    except IsolationBlocked as exc:
        if fragment not in str(exc):
            raise IsolationBlocked(f"{label} blocked for the wrong reason: {exc}") from exc
    else:
        raise IsolationBlocked(f"{label} was not blocked")


def _prove_real_cgroup_reaping(cgroup_root: Path, proof_root: Path) -> None:
    """Prove that setsid/double-fork cannot escape the delegated cgroup."""
    marker = proof_root / "double-fork.marker"
    domain = CgroupDomain(cgroup_root, f"kain-host-proof-{os.getpid()}")
    created = False
    try:
        domain.create()
        created = True
        child_code = (
            "import os,signal,time;"
            "pid=os.fork();"
            "os._exit(0) if pid else None;"
            "os.setsid();"
            "pid=os.fork();"
            "os._exit(0) if pid else None;"
            "signal.signal(signal.SIGTERM,signal.SIG_IGN);"
            f"open({str(marker)!r},'w').write(str(os.getpid()));"
            "time.sleep(300)"
        )
        process = subprocess.Popen(
            (str(Path(sys.executable).resolve(strict=True)), "-c", child_code),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
            env={"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"},
            preexec_fn=domain.preexec(4096),
        )
        process.wait(timeout=5)
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline and not marker.is_file():
            time.sleep(0.02)
        if not marker.is_file() or not domain.pids():
            raise IsolationBlocked("double-fork process did not remain in the delegated cgroup")
        domain.terminate(0.2)
        if domain.populated() or domain.pids():
            raise IsolationBlocked("double-fork process escaped cgroup cleanup")
    finally:
        if created:
            if domain.path.exists() and (domain.populated() or domain.pids()):
                domain.terminate(0.2)
            domain.remove()


def run_host_proof(args: argparse.Namespace) -> int:
    if not hasattr(os, "pidfd_open") or not hasattr(signal, "pidfd_send_signal"):
        raise IsolationBlocked("host lacks pidfd process identity support")
    source_repo = Path(args.source_repo).resolve(strict=True)
    cgroup_root = Path(args.cgroup_root).resolve(strict=True)
    bubblewrap = Path(args.bubblewrap).resolve(strict=True)
    python = Path(sys.executable).resolve(strict=True)
    commit = _commit(source_repo, args.base_commit)
    script = Path(__file__).resolve(strict=True)
    launcher_source = Path(inspect.getsourcefile(IsolatedLauncher) or "").resolve(strict=True)
    _require_bound_file(
        source_repo, commit, "cloud/kain/isolated_launcher_host_proof.py", script
    )
    _require_bound_file(
        source_repo, commit, "cloud/kain/isolated_launcher.py", launcher_source
    )
    before = {entry.name for entry in cgroup_root.iterdir() if entry.is_dir()}
    proof_root = Path(tempfile.mkdtemp(prefix="kain-isolation-host-proof-"))
    proof_root.chmod(0o700)
    run_root = proof_root / "runs"
    run_root.mkdir(mode=0o700)
    payload: dict[str, object] | None = None
    try:
        _prove_real_cgroup_reaping(cgroup_root, proof_root)
        success = _policy(
            source_repo=source_repo, commit=commit, run_root=run_root,
            cgroup_root=cgroup_root, bubblewrap=bubblewrap, python=python, mode="_model",
        )
        result = IsolatedLauncher(success).run(
            model_env={_SECRET_NAME: "model-only-host-proof-sentinel"}
        )
        if not all(vars(result.evidence).values()):
            raise IsolationBlocked("launcher did not return complete isolation evidence")
        model_netns = (result.worktree / _OUTPUT).read_text(encoding="utf-8").splitlines()[1]
        if model_netns.removeprefix("netns=") == os.readlink("/proc/self/ns/net"):
            raise IsolationBlocked("model did not enter a separate network namespace")

        noisy = _policy(
            source_repo=source_repo, commit=commit, run_root=run_root,
            cgroup_root=cgroup_root, bubblewrap=bubblewrap, python=python,
            mode="_noisy", max_output_bytes=1024,
        )
        noisy_launcher = IsolatedLauncher(noisy)
        noisy_launcher.prepare()
        noisy_domain = CgroupDomain(
            cgroup_root, f"kain-output-proof-{os.getpid()}"
        )
        try:
            noisy_result = noisy_launcher._execute(
                noisy_launcher.model_argv(),
                noisy.model_timeout_s,
                noisy_domain,
                extra_env=noisy_launcher.model_environment(None),
            )
        except IsolationBlocked as exc:
            if str(exc) != "isolated phase output exceeded limit":
                raise IsolationBlocked(f"output cap blocked for the wrong reason: {exc}") from exc
        else:
            if noisy_result.exit_code == 0 or noisy_result.output_bytes != noisy.max_output_bytes:
                raise IsolationBlocked("output cap was not enforced at the configured byte limit")

        timeout = _policy(
            source_repo=source_repo, commit=commit, run_root=run_root,
            cgroup_root=cgroup_root, bubblewrap=bubblewrap, python=python,
            mode="_timeout", model_timeout_s=1,
        )
        _expect_blocked(timeout, "timed out", "timeout")

        after = {entry.name for entry in cgroup_root.iterdir() if entry.is_dir()}
        if after != before:
            raise IsolationBlocked("host proof left a residual cgroup")
        payload = {
            "status": "passed",
            "base_commit": commit,
            "bubblewrap_sha256": _sha256(bubblewrap),
            "python_sha256": _sha256(python),
            "proof_script_sha256": _sha256(script),
            "model_exit_code": result.model.exit_code,
            "verifier_exit_code": result.verifier.exit_code,
            "model_output_bytes": result.model.output_bytes,
            "verifier_output_bytes": result.verifier.output_bytes,
            "evidence": vars(result.evidence),
            "checks": [
                "networkless_model", "exact_write_allowlist", "hidden_git_metadata",
                "setsid_double_fork", "sigterm_resistant_descendant", "cgroup_empty",
                "frozen_workspace", "networkless_secretless_verifier",
                "output_cap", "timeout", "residual_cleanup",
            ],
        }
    finally:
        _make_writable(proof_root)
        shutil.rmtree(proof_root, ignore_errors=False)
    if payload is None:
        raise IsolationBlocked("host proof did not produce a result")
    print(json.dumps(payload, sort_keys=True, separators=(",", ":")))
    return 0


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-repo", required=True, help="absolute path to a clean local Zeus clone")
    parser.add_argument("--cgroup-root", required=True, help="absolute delegated cgroup-v2 directory")
    parser.add_argument("--base-commit", help="exact reviewed commit; defaults to source HEAD")
    parser.add_argument("--bubblewrap", default="/usr/bin/bwrap", help="absolute bubblewrap executable")
    return parser


def main(argv: list[str] | None = None) -> int:
    arguments = _parser().parse_args(argv)
    try:
        return run_host_proof(arguments)
    except (IsolationBlocked, OSError, subprocess.SubprocessError) as exc:
        print(json.dumps({"status": "blocked", "reason": str(exc)}, sort_keys=True), file=sys.stderr)
        return 2


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] in {"_model", "_verifier", "_noisy", "_timeout"}:
        raise SystemExit({
            "_model": _model_probe,
            "_verifier": _verifier_probe,
            "_noisy": _noisy_probe,
            "_timeout": _timeout_probe,
        }[sys.argv[1]]())
    raise SystemExit(main())
