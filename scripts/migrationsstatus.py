"""Migrationernas läge: supabase/migrations/STATUS.json plus de väntande filerna i supabase/migrations/vantar/.

Varför (2026-12-08): varje migrations-PR lade sitt nummer sist i ej_i_drift och sin text sist i driftordning i
STATUS.json, och varje driftkvitto flyttade ett nummer därifrån. Alla ändrade samma rader, så en PR krockade med
main varje gång en annan migration gick i drift (430 och 431 fick tre sammanslagningar var, och varje gav en ny
körning av databaskedjan). Nu lägger en ny migration i stället filen vantar/NNN.json:

    {"driftordning": "Ej i drift. Kräver 424. Advisors väntas bli a/b/c/d från e/f/g/h. ..."}

En fil per nummer, så två PR:er rör aldrig samma rad. STATUS.json ändras bara av driftkvittot (NNN sist i i_drift
med driftordningens text från vantar-filen och driftens rad). Vantar-filen ligger kvar efter driften; numret står då
under i_drift och filen hoppas över.

las(rot) ger samma form som STATUS.json: i_drift (körordning, bara ur STATUS.json), ej_i_drift (STATUS.json:s lista
och sedan varje väntande fil i nummerordning) och driftordning. Ett nummer får inte både stå under ej_i_drift i
STATUS.json och ha en vantar-fil, och en fil med fel namn eller form stoppar (ValueError): hellre ett fel än ett
tyst felaktigt läge."""

from __future__ import annotations

import json
import re
from pathlib import Path

ROT = Path(__file__).resolve().parents[1]
STATUS_SOKVAG = "supabase/migrations/STATUS.json"
VANTAR_KATALOG = "supabase/migrations/vantar"
VANTAR_FIL = re.compile(r"^([0-9]{3})\.json$")


def vantande_filer(rot: Path | None = None) -> dict[str, str]:
    """{nummer: driftordningens text} ur vantar/NNN.json. Varje fil i katalogen ska heta NNN.json och vara ett
    objekt med exakt nyckeln driftordning (en icke-tom sträng); annat stoppar."""
    katalog = (rot or ROT) / VANTAR_KATALOG
    if not katalog.is_dir():
        return {}
    ut = {}
    for p in sorted(katalog.iterdir()):
        if p.name == "README.md":
            continue
        m = VANTAR_FIL.match(p.name)
        if not m or p.is_symlink() or not p.is_file():
            raise ValueError("%s/%s: bara filer som heter NNN.json hör hemma här" % (VANTAR_KATALOG, p.name))
        d = json.loads(p.read_text(encoding="utf-8"))
        if not isinstance(d, dict) or set(d) != {"driftordning"} or not isinstance(d["driftordning"], str) \
                or not d["driftordning"].strip():
            raise ValueError("%s/%s: ska vara {\"driftordning\": \"...\"} med en icke-tom text"
                             % (VANTAR_KATALOG, p.name))
        ut[m.group(1)] = d["driftordning"]
    return ut


def las(rot: Path | None = None, status_fil: Path | None = None) -> dict:
    """STATUS.json (eller status_fil) med de väntande filerna under rot inlagda (se modulens text)."""
    rot = rot or ROT
    status = json.loads((status_fil or rot / STATUS_SOKVAG).read_text(encoding="utf-8"))
    if not isinstance(status, dict):
        raise ValueError("%s har fel form" % STATUS_SOKVAG)
    i_drift = [str(x) for x in status.get("i_drift") or []]
    ej = [str(x) for x in status.get("ej_i_drift") or []]
    ordning = dict(status.get("driftordning") or {})
    for nr, text in vantande_filer(rot).items():
        if nr in i_drift:
            continue
        if nr in ej:
            raise ValueError("%s står både under ej_i_drift i STATUS.json och i %s/%s.json; välj ett ställe"
                             % (nr, VANTAR_KATALOG, nr))
        ej.append(nr)
        ordning[nr] = text
    return {**status, "i_drift": i_drift, "ej_i_drift": ej, "driftordning": ordning}
