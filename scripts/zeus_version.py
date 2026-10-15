"""Skriver ut Zeus-version: git-hash och python-version (v0.1).

Exakt två rader:
    git: <kort hash>[ (dirty)]   eller   git: okänd
    python: <x.y.z>

Bara standardbibliotek, inga nätverksanrop. Alla git-fel ger "okänd".
"""
import os
import subprocess
import sys

OKAND = "okänd"
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _git(*args):
    """Kör git i repots rot och returnerar stdout som text. Kastar vid fel."""
    result = subprocess.run(
        ["git", *args],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=10,
        check=True,
    )
    return result.stdout


def git_line():
    try:
        short = _git("rev-parse", "--short", "HEAD").strip()
        if not short:
            return "git: " + OKAND
        dirty = bool(_git("status", "--porcelain").strip())
    except Exception:
        return "git: " + OKAND
    return "git: " + short + (" (dirty)" if dirty else "")


def python_line():
    v = sys.version_info
    return "python: %d.%d.%d" % (v[0], v[1], v[2])


def main():
    # "okänd" måste kunna skrivas i Windows cmd oavsett kodsida.
    try:
        sys.stdout.reconfigure(errors="replace")
    except Exception:
        pass
    print(git_line())
    print(python_line())
    return 0


if __name__ == "__main__":
    sys.exit(main())
