"""Sökvägsskydd för byggen och projekt (ADR-002, punkt 2).

Mönstret kommer från Open Agents (vercel-labs/open-agents,
packages/agent/tools/path-security.ts, MIT, Copyright (c) 2026 Vercel, Inc.;
se LICENSES/open-agents-MIT.txt): en sökväg löses mot arbetskopian, får inte
hamna utanför den, och .env-filer nekas oavsett var de ligger. Här även
symlänkar, .git och andra filer som brukar innehålla nycklar. Omskrivet i
Python för Zeus.
"""
from pathlib import Path, PurePosixPath
import re

# Filnamn (gemener) som aldrig läses eller skrivs av ett bygge.
HEMLIGA_NAMN = ("id_rsa", "id_ed25519", "credentials", "credentials.json", ".npmrc", ".pypirc", ".netrc")
HEMLIGA_SLUT = (".pem", ".key", ".p12", ".pfx")
MOLN_PROBE_SCRIPT = re.compile(
    r"^scripts/zeus_cloud_probe_(\d{8})_v([1-9][0-9]*)\.py$")
MOLN_PROBE_TEST = re.compile(
    r"^tests/test_zeus_cloud_probe_(\d{8})_v([1-9][0-9]*)\.py$")


def moln_probe_par(paths):
    """Det exakta create-only-paret för en versionsbunden molnprobe."""
    if (not isinstance(paths, (list, tuple, set, frozenset))
            or len(paths) != 2 or any(not isinstance(path, str) for path in paths)):
        return None
    paths = frozenset(paths)
    if len(paths) != 2:
        return None
    scripts = [MOLN_PROBE_SCRIPT.fullmatch(path) for path in paths]
    tests = [MOLN_PROBE_TEST.fullmatch(path) for path in paths]
    script = next((match for match in scripts if match), None)
    test = next((match for match in tests if match), None)
    if script is None or test is None or script.groups() != test.groups():
        return None
    return paths


def moln_byggsokvagar(paths):
    """Fryst explicit allowlist; tests/ öppnar endast det exakta probe-paret."""
    if (not isinstance(paths, (list, tuple, set, frozenset)) or not paths
            or len(paths) > 200 or any(not isinstance(path, str) or not path for path in paths)):
        return None
    allowed = frozenset(paths)
    if len(allowed) != len(paths):
        return None
    for path in allowed:
        parsed = PurePosixPath(path)
        if (parsed.is_absolute() or ".." in parsed.parts or "\\" in path
                or any(part.startswith(".") for part in parsed.parts)):
            return None
    if any(path.startswith("tests/") for path in allowed):
        return moln_probe_par(allowed)
    return allowed


def ar_hemlig(path):
    """En .env-fil, en privat nyckel eller en fil med inloggningsuppgifter."""
    namn = Path(str(path).replace("\\", "/")).name.lower()
    return namn.startswith(".env") or namn in HEMLIGA_NAMN or namn.endswith(HEMLIGA_SLUT)


def inom(root, raw):
    """Sökvägen löst mot root, eller None om den hamnar utanför root, går
    via en symlänk, pekar in i .git eller är en hemlig fil."""
    if not str(raw or "").strip():
        return None
    root = Path(root).resolve()
    try:
        p = Path(str(raw or ""))
        p = p if p.is_absolute() else root / p
        if any(x.is_symlink() for x in [p, *p.parents] if x != root):
            return None
        resolved = p.resolve()
        rel = resolved.relative_to(root)
    except (ValueError, TypeError, OSError):
        return None
    if ".git" in rel.parts or ar_hemlig(raw) or ar_hemlig(resolved):
        return None
    return resolved


def relativ(root, raw):
    """Kanonisk POSIX-sökväg relativt arbetskopian, eller None.

    `./fil`, `fil` och en absolut sökväg inne i arbetskopian beskriver samma
    fil och måste därför prövas mot exakt samma frysta policy. Själva
    säkerhetskontrollen ägs fortsatt av `inom`.
    """
    raw_path = Path(str(raw or ""))
    # A canonical equivalent may use ``./`` or an absolute in-tree path, but
    # explicit parent traversal is never needed and is denied even when it
    # would resolve back inside the worktree.
    if ".." in raw_path.parts:
        return None
    root = Path(root).resolve()
    resolved = inom(root, raw)
    if resolved is None:
        return None
    return resolved.relative_to(root).as_posix()

