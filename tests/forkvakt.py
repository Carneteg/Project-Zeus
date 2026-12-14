"""Forkvakten i workflows med hemligheter eller skrivrätt (Tobias 2026-12-09, repot är publikt).

Jobbet körs aldrig för en PR eller en körning från en fork. Villkoret läser bara forkens namn ur händelsen, aldrig
PR:ens kod eller text. Proven som förbjuder github.event.pull_request i workflowen tar bort exakt de här raderna
först, så att förbudet gäller allt annat (en checkout av PR-headen, PR-titeln i ett skript och så vidare)."""
from __future__ import annotations

RADER = (
    "      && (github.event_name != 'pull_request_target' || github.event.pull_request.head.repo.full_name == github.repository)\n",
    "      && (github.event_name != 'workflow_run' || github.event.workflow_run.head_repository.full_name == github.repository)\n",
)


def villkor(forsta: str) -> str:
    """Jobbets hela if-block med forkvakten, när första villkoret är forsta."""
    return "    if: >-\n      " + forsta + "\n" + "".join(RADER)


def utan_vakt(text: str) -> str:
    """text utan forkvaktens rader. Raderna måste finnas exakt en gång var."""
    for rad in RADER:
        if text.count(rad) != 1:
            raise AssertionError("forkvakten saknas eller står flera gånger: " + rad.strip())
        text = text.replace(rad, "")
    return text
