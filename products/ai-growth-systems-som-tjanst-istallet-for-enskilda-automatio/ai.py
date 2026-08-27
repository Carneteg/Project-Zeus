"""AI enrichment for the review queue (v2).

The rules in rules.py still decide score, rejection and status — those
gates stay deterministic so the acceptance test means the same thing in
AI mode. What the AI does is write the three text fields a human actually
reads (reason summary, follow-up draft, content draft) grounded in the
lead's own data and the offer context, instead of filling templates.

Privacy and safety posture:
- The Anthropic key is read from the repo-root .env on this machine and is
  never printed, never written to any file, never part of the queue.
- Lead data goes to the Anthropic API and nowhere else. Nothing is sent to
  any recipient; output lands in the local review queue like before.
- Any API failure falls back to the rule-based templates for that lead,
  so a network problem can never empty the queue.
"""

from __future__ import annotations

import json
import urllib.error
import urllib.request
from pathlib import Path
from typing import Dict, Optional

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parents[1]
OFFER_CONTEXT_PATH = BASE_DIR / "offer-context.md"

API_URL = "https://api.anthropic.com/v1/messages"
API_VERSION = "2023-06-01"
DEFAULT_MODEL = "claude-opus-5"
MAX_TOKENS = 2000
TIMEOUT_SECONDS = 60
MAX_LEADS_PER_RUN = 50  # cost guard; the pilot niche is far smaller anyway


def _load_env_value(name: str) -> str:
    """Read one value from the repo-root .env without touching os.environ.

    Manual runs from cmd don't inherit the worker's environment, so the
    product loads what it needs itself. Only the named key is read.
    """
    import os

    direct = os.environ.get(name, "").strip()
    if direct:
        return direct
    env_path = REPO_ROOT / ".env"
    if not env_path.exists():
        return ""
    for raw in env_path.read_text(encoding="utf-8-sig").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        if key.strip() == name:
            return value.strip().strip('"').strip("'").strip()
    return ""


def ai_available() -> bool:
    return bool(_load_env_value("ANTHROPIC_API_KEY"))


def _offer_context() -> str:
    if OFFER_CONTEXT_PATH.exists():
        return OFFER_CONTEXT_PATH.read_text(encoding="utf-8")[:6000]
    return "(offer-context.md saknas — skriv generellt men konkret.)"


SYSTEM_PROMPT = (
    "Du skriver underlag till en GRANSKNINGSKÖ för en svensk konsult. "
    "Ingenting du skriver skickas någonstans — en människa granskar, "
    "redigerar och beslutar. Regler: skriv på svenska; var konkret och "
    "personlig utifrån leadets egna fält; hitta ALDRIG på fakta, siffror "
    "eller namn som inte finns i underlaget; inga superlativ, inga löften "
    "om resultat; följ erbjudandekontextens ton och förbjudna påståenden. "
    "Svara ENBART med ett JSON-objekt (ingen kodstaket, ingen inledning) "
    "med exakt nycklarna reason_summary "
    "(1-2 meningar: varför denna prioritering, på leadets egna meriter), "
    "followup_draft (kort personligt uppföljningsmejl, max 120 ord, ingen "
    "signatur) och content_draft (utkast till kort LinkedIn-inlägg eller "
    "mejlämne+ingress som knyter an till leadets bransch och smärtpunkt)."
)


def _call_llm(payload: dict, api_key: str) -> dict:
    """One Messages API call. Isolated so tests can stub it without a
    network. The key goes in the x-api-key header and nowhere else."""
    request = urllib.request.Request(
        API_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "x-api-key": api_key,
            "anthropic-version": API_VERSION,
        },
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as resp:
        return json.loads(resp.read().decode("utf-8", "replace"))


def enrich_item(lead: Dict[str, str], evaluation: Dict[str, object]) -> Optional[Dict[str, str]]:
    """Return AI-written text fields for one lead, or None to keep templates.

    Never raises: any failure (no key, network, bad JSON, missing keys)
    means the caller keeps the deterministic template output for this lead.
    """
    api_key = _load_env_value("ANTHROPIC_API_KEY")
    if not api_key:
        return None

    lead_facts = {k: str(v).strip() for k, v in lead.items() if str(v).strip()}
    user_prompt = (
        f"ERBJUDANDEKONTEXT:\n{_offer_context()}\n\n"
        f"LEAD (endast dessa fakta får användas):\n"
        f"{json.dumps(lead_facts, ensure_ascii=False, indent=2)}\n\n"
        f"REGELMOTORNS BEDÖMNING: poäng {evaluation.get('score')}, "
        f"status {evaluation.get('status')}"
        + (
            f", avvisningsskäl: {evaluation.get('rejection_reason')}"
            if str(evaluation.get("rejection_reason") or "").strip()
            else ""
        )
    )
    payload = {
        "model": _load_env_value("PRODUCT_AI_MODEL") or DEFAULT_MODEL,
        "max_tokens": MAX_TOKENS,
        "system": SYSTEM_PROMPT,
        "messages": [{"role": "user", "content": user_prompt}],
    }
    try:
        data = _call_llm(payload, api_key)
        text = "\n".join(
            block.get("text", "")
            for block in data.get("content", [])
            if block.get("type") == "text"
        ).strip()
        # Be forgiving about a fenced block even though we asked for none.
        if text.startswith("```"):
            text = text.split("\n", 1)[1].rsplit("```", 1)[0]
        parsed = json.loads(text)
        fields = {
            "reason_summary": str(parsed["reason_summary"]).strip(),
            "followup_draft": str(parsed["followup_draft"]).strip(),
            "content_draft": str(parsed["content_draft"]).strip(),
        }
        if all(fields.values()):
            return fields
        return None
    except (urllib.error.URLError, KeyError, ValueError, TypeError, json.JSONDecodeError):
        return None
