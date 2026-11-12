import re

_BELOPP = re.compile(r"([-−]?)(\d{1,3}(?:[  ]\d{3})+|\d+)(?:,(\d{1,2}))?[  ]?(?:kr)?")


def tolka_belopp(text):
    m = _BELOPP.fullmatch(text.strip()) if isinstance(text, str) else None
    if not m:
        raise ValueError("ogiltigt belopp")
    kronor = int(re.sub(r"[  ]", "", m.group(2)))
    oren = int((m.group(3) or "0").ljust(2, "0"))
    varde = kronor * 100 + oren
    return -varde if m.group(1) else varde
