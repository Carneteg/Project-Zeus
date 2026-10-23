"""Dölj hemligheter innan något skrivs i logg eller skickas tillbaka.

Spegling av redactSecrets i supabase/functions/kain-gateway/core.ts: båda
sidor av gränsen ska redigera samma mönster.
"""

from __future__ import annotations

import re

_MONSTER: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"sk-[a-zA-Z0-9_-]{8,}"), "[REDAKT]"),
    (re.compile(r"gh[pousr]_[a-zA-Z0-9]{10,}"), "[REDAKT]"),
    (re.compile(r"ya29\.[a-zA-Z0-9._-]+"), "[REDAKT]"),
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"), "[REDAKT]"),
    (re.compile(r"zkain_[0-9a-f]{64}"), "[REDAKT]"),
    (re.compile(r"Bearer\s+[A-Za-z0-9._~-]{10,}"), "[REDAKT]"),
]


def redact(text: str) -> str:
    for monster, ersattning in _MONSTER:
        text = monster.sub(ersattning, text)
    return text
