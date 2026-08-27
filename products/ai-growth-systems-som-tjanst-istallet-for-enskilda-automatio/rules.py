"""Rules and template helpers for Milstolpe 1.

V1 uses deterministic rules only: no API calls, no network, no auto-send.
Everything produced here must stay in a human review queue.
"""

from __future__ import annotations

from typing import Dict, List

ALLOWED_STATUSES = {"Väntar på godkännande", "Avvisad"}
NEVER_AUTO_APPROVE_REASONS = [
    "V1 får aldrig auto-godkänna eller skicka något.",
    "Alla leads och utkast kräver mänsklig granskning före användning.",
]

# Rejection rules stop a lead from getting approval-ready output.
# We still generate a review item so every input row appears in the queue.
REJECTION_RULES = {
    "out_of_niche": "Leadet ligger utanför vald nisch för lokala redovisningsbyråer.",
    "too_small": "Leadet är för litet för erbjudandet enligt reglerna.",
    "missing_contact": "Leadet saknar kontaktperson eller e-post för manuell uppföljning.",
    "no_recent_signal": "Leadet saknar färsk signal om behov eller aktivitet.",
}


def _to_int(value: str, default: int = 0) -> int:
    try:
        return int(str(value).strip())
    except (TypeError, ValueError):
        return default


def _has_text(value: str) -> bool:
    return bool(str(value or "").strip())


def evaluate_lead(lead: Dict[str, str]) -> Dict[str, object]:
    """Score one lead and decide whether it should be rejected.

    Chosen niche for V1: local accounting firms that could use a growth
    system for follow-up and educational content.
    """

    niche = str(lead.get("niche", "")).strip().lower()
    employees = _to_int(lead.get("employees", 0))
    marketing_maturity = str(lead.get("marketing_maturity", "")).strip().lower()
    growth_signal = str(lead.get("growth_signal", "")).strip().lower()
    pain_points = str(lead.get("pain_points", "")).strip().lower()
    city = str(lead.get("city", "")).strip()

    rejection_codes: List[str] = []
    if niche != "local accounting firm":
        rejection_codes.append("out_of_niche")
    if employees < 3:
        rejection_codes.append("too_small")
    if not _has_text(lead.get("contact_name")) or not _has_text(lead.get("email")):
        rejection_codes.append("missing_contact")
    if growth_signal in {"", "none", "stale"}:
        rejection_codes.append("no_recent_signal")

    score = 0
    reasons: List[str] = []

    if niche == "local accounting firm":
        score += 30
        reasons.append("Matchar vald nisch: lokal redovisningsbyrå.")
    else:
        reasons.append("Utanför vald nisch.")

    if employees >= 12:
        score += 20
        reasons.append("Har teamstorlek som kan bära ett återkommande arbetssätt.")
    elif employees >= 6:
        score += 12
        reasons.append("Har tillräcklig storlek för strukturerad uppföljning.")
    elif employees >= 3:
        score += 6
        reasons.append("Litet men möjligt team för pilot.")
    else:
        reasons.append("För litet team för erbjudandet just nu.")

    if marketing_maturity == "low":
        score += 15
        reasons.append("Låg marknadsmognad tyder på stort behov av systemstöd.")
    elif marketing_maturity == "medium":
        score += 10
        reasons.append("Viss marknadsstruktur finns redan att bygga vidare på.")
    elif marketing_maturity == "high":
        score += 4
        reasons.append("Hög marknadsmognad ger lägre förbättringsrum i v1.")

    if growth_signal in {"hiring", "new service", "event", "expanding"}:
        score += 20
        reasons.append(f"Färsk signal upptäckt: {growth_signal}.")
    elif growth_signal not in {"", "none", "stale"}:
        score += 8
        reasons.append(f"Viss aktivitet upptäckt: {growth_signal}.")
    else:
        reasons.append("Ingen färsk signal upptäckt.")

    if "follow-up" in pain_points or "uppföljning" in pain_points:
        score += 10
        reasons.append("Nämner uppföljning som smärtpunkt.")
    if "content" in pain_points or "innehåll" in pain_points:
        score += 8
        reasons.append("Nämner innehåll som smärtpunkt.")
    if "crm" in pain_points or "spreadsheet" in pain_points:
        score += 7
        reasons.append("Manuella arbetssätt tyder på automationspotential.")

    if city:
        score += 5
        reasons.append(f"Har lokal förankring i {city} för en smal pilotnisch.")

    score = min(score, 100)
    rejected = bool(rejection_codes)
    rejection_reason = " | ".join(REJECTION_RULES[code] for code in rejection_codes) if rejected else ""
    status = "Avvisad" if rejected else "Väntar på godkännande"

    return {
        "score": score,
        "reason_summary": " ".join(reasons[:4]),
        "rejected": rejected,
        "rejection_reason": rejection_reason,
        "status": status,
        "never_auto_approve": "; ".join(NEVER_AUTO_APPROVE_REASONS),
    }


def build_followup_draft(lead: Dict[str, str], evaluation: Dict[str, object]) -> str:
    company = lead.get("company", "det här bolaget")
    contact = lead.get("contact_name", "teamet")
    signal = lead.get("growth_signal", "ert senaste initiativ")
    pain_points = lead.get("pain_points", "uppföljning och innehåll")
    offer = (
        "ett enkelt AI-stött arbetssätt för att prioritera leads, skapa uppföljningsutkast "
        "och hålla allt i mänsklig granskningskö"
    )
    if evaluation["rejected"]:
        return (
            f"MANUELLT STOPP: {company} är avvisat enligt reglerna. "
            f"Skicka inte detta. Orsak: {evaluation['rejection_reason']}"
        )
    return (
        f"Hej {contact},\n\n"
        f"Jag såg signalen '{signal}' hos {company} och noterade också att ni nämnt {pain_points}. "
        f"Vi testar just nu {offer} för lokala redovisningsbyråer som vill få bättre struktur utan att tappa kontrollen.\n\n"
        f"Om det är relevant kan jag visa ett kort exempel på hur en granskningskö skulle kunna se ut för er.\n\n"
        f"Allt gott,\nZeus prototyp"
    )


def build_content_draft(lead: Dict[str, str], evaluation: Dict[str, object]) -> str:
    company = lead.get("company", "Bolaget")
    specialty = lead.get("specialty", "redovisning")
    pain_points = lead.get("pain_points", "uppföljning")
    if evaluation["rejected"]:
        return (
            f"MANUELLT STOPP: Inget innehållsutkast ska användas för {company}. "
            f"Orsak: {evaluation['rejection_reason']}"
        )
    return (
        f"Rubrik: 3 sätt för en lokal byrå inom {specialty} att minska tapp mellan första intresse och bokat möte\n"
        f"Vinkel: Visa hur manuella steg kring {pain_points} skapar läckage och hur en enkel granskningskö kan ge bättre struktur.\n"
        f"CTA: Bjud in till manuell genomgång av prioriterade leads innan något skickas."
    )
