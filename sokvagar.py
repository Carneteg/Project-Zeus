"""Sökvägsskydd för byggen och projekt (ADR-002, punkt 2).

Mönstret kommer från Open Agents (vercel-labs/open-agents,
packages/agent/tools/path-security.ts, MIT, Copyright (c) 2026 Vercel, Inc.;
se LICENSES/open-agents-MIT.txt): en sökväg löses mot arbetskopian, får inte
hamna utanför den, och .env-filer nekas oavsett var de ligger. Här även
symlänkar, .git och andra filer som brukar innehålla nycklar. Omskrivet i
Python för Zeus.
"""
from pathlib import Path

# Filnamn (gemener) som aldrig läses eller skrivs av ett bygge.
HEMLIGA_NAMN = ("id_rsa", "id_ed25519", "credentials", "credentials.json", ".npmrc", ".pypirc", ".netrc")
HEMLIGA_SLUT = (".pem", ".key", ".p12", ".pfx")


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
