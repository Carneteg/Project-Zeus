"""Offline write checks in the poller's actual systemd mount namespace.

Only random probe files are touched. No OpenClaw configuration, approval
policy, token, gateway or model is read or invoked here.
"""

from __future__ import annotations

import json
import ctypes
import os
import secrets
import stat
from pathlib import Path


class PreflightError(RuntimeError):
    """A required runtime directory could not safely persist a probe."""


def _rename_noreplace(source: str, target: str, directory_fd: int) -> None:
    """Linux atomic no-replace rename; never overwrite another actor's file."""
    libc = ctypes.CDLL(None, use_errno=True)
    rename = getattr(libc, "renameat2", None)
    if rename is None:
        raise PreflightError("atomic_noreplace_unavailable")
    rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int,
                       ctypes.c_char_p, ctypes.c_uint)
    rename.restype = ctypes.c_int
    if rename(directory_fd, os.fsencode(source), directory_fd,
              os.fsencode(target), 1) != 0:  # RENAME_NOREPLACE
        raise OSError(ctypes.get_errno(), "atomic_probe_rename_failed")


def probe_directory(directory: Path) -> None:
    """Prove create/write/fsync/read/rename/unlink, without opening other files."""
    directory = directory.absolute()
    if directory.resolve(strict=True) != directory:
        raise PreflightError("symlink_directory")
    directory_fd = os.open(directory, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    nonce = secrets.token_hex(24)
    source = f".zeus-kain-preflight-{nonce}.tmp"
    target = f".zeus-kain-preflight-{nonce}.done"
    identity: tuple[int, int] | None = None
    content = b"zeus-kain-offline-write-probe-v1\n"
    try:
        fd = os.open(source, os.O_CREAT | os.O_EXCL | os.O_RDWR | os.O_NOFOLLOW,
                     0o600, dir_fd=directory_fd)
        try:
            info = os.fstat(fd)
            identity = (info.st_dev, info.st_ino)
            if not stat.S_ISREG(info.st_mode):
                raise PreflightError("probe_not_regular")
            if os.write(fd, content) != len(content):
                raise PreflightError("probe_short_write")
            os.fsync(fd)
            os.lseek(fd, 0, os.SEEK_SET)
            if os.read(fd, len(content) + 1) != content:
                raise PreflightError("probe_read_mismatch")
        finally:
            os.close(fd)
        # Both names are unique probe names, never an approvals/config path.
        _rename_noreplace(source, target, directory_fd)
        os.fsync(directory_fd)
        renamed = os.stat(target, dir_fd=directory_fd, follow_symlinks=False)
        if (renamed.st_dev, renamed.st_ino) != identity:
            raise PreflightError("probe_identity_changed")
    finally:
        try:
            # Do not remove a file another actor substituted for our own probe.
            if identity is not None:
                for name in (source, target):
                    try:
                        info = os.stat(name, dir_fd=directory_fd, follow_symlinks=False)
                    except FileNotFoundError:
                        continue
                    if (info.st_dev, info.st_ino) != identity:
                        raise PreflightError("probe_cleanup_identity_changed")
                    os.unlink(name, dir_fd=directory_fd)
                os.fsync(directory_fd)
        finally:
            os.close(directory_fd)


def check(home: Path, repo: Path) -> dict:
    checks = (
        ("repository", repo),
        ("poller_state", home / ".local/state/kain"),
        ("agent_state", home / ".openclaw/agents/kain-main"),
        ("exec_approvals_parent", home / ".openclaw"),
    )
    for label, directory in checks:
        try:
            probe_directory(directory)
        except (OSError, PreflightError, ValueError):
            # Fixed labels only: exceptions and paths can contain private data.
            return {"schema_version": 1, "status": "blocked", "check": label}
    return {"schema_version": 1, "status": "ok", "checks": len(checks),
            "scope": "filesystem_only", "delivery_verified": False}


def main() -> int:
    result = check(Path.home(), Path(__file__).resolve().parents[2])
    print(json.dumps(result, sort_keys=True))
    return 0 if result["status"] == "ok" else 2


if __name__ == "__main__":
    raise SystemExit(main())
