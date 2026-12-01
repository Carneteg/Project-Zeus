"""Deterministiska regler för planförslag, före den LLM-baserade planverifieringen.

Byggregel 7 i projektmallen (projektmall/AGENTS.md): den enda obligatoriska mergekontrollen är CI-jobbet `test`
(`npm test`). Förhandsvisning, Vercel Preview och liknande får aldrig krävas i ORDER.md eller i klart-när-kriterier.
Växeln stoppar annars bygget med governance_escalation (Elpriskollen, order d4e291e7, 2026-11-30).

Samma ord som zeus_regel7_traff_384 i supabase/migrations/384_styrstopp_omplanering.sql (prövas i
tests/test_migration_384.py). Kod först: ingen modell, ingen kostnad.
"""
import json
import re

# Förhandsvisning eller preview (också Vercel Preview) som krav, men inte i filnamn eller paket: vercel.json,
# @vercel/analytics, src/preview.js och PreviewCard.tsx träffar inte. Ordet Vercel ensamt är inget krav på förhandsvisning.
REGEL7 = re.compile(r"((?<![@/.\w-])preview|(?<![@/.-])[fF][öÖ]rhands(?:vis|gransk))(?![\w-]*[./]\w)", re.IGNORECASE)
_JSON_BLOCK = re.compile(r"```json\s*(.*?)```", re.DOTALL | re.IGNORECASE)


def regel7_traff(text):
    return bool(REGEL7.search(str(text or "")))


def _plan(summary):
    for block in _JSON_BLOCK.findall(str(summary or "")):
        try:
            data = json.loads(block)
        except ValueError:
            continue
        if isinstance(data, dict) and isinstance(data.get("delar"), list):
            return data
    return None


def regel7_brister(summary):
    """Lista (delnummer, krav) där ett klart-när-krav kräver förhandsvisning eller preview (Vercel Preview).
    Ett svar utan tolkbar plan ger en tom lista: formatet prövas av databasen (230/356)."""
    plan = _plan(summary)
    if plan is None:
        return []
    ut = []
    for i, del_ in enumerate(plan["delar"], start=1):
        if not isinstance(del_, dict):
            continue
        krav = del_.get("klart_nar")
        for k in (krav if isinstance(krav, list) else [krav]):
            if isinstance(k, str) and regel7_traff(k):
                ut.append((del_.get("nr", i), k))
    return ut


def granska_plan(summary):
    """Underkännandets text för planeraren, eller None när planen följer reglerna."""
    brister = regel7_brister(summary)
    if not brister:
        return None
    rader = "; ".join(f"del {nr}: \"{k[:200]}\"" for nr, k in brister[:5])
    return ("FAILED: Byggregel 7 (projektmallen): den enda obligatoriska kontrollen är CI-jobbet test (npm test). "
            "Förhandsvisning, Vercel Preview och liknande får aldrig vara ett klart-när-krav. "
            f"Rätta dessa krav så att de prövas med npm test, eller ta bort dem: {rader}.")
