"""Runner for AI growth systems som tjänst (v2).

Reads a local leads CSV, scores each lead with deterministic rules,
generates follow-up and content drafts, and writes a local review queue.
Nothing is ever sent anywhere; a human reviews everything.

Default mode uses templates only (no network). With --ai, the three text
fields are written by the LLM instead — grounded in the lead's own data
and offer-context.md — while score, rejection and status stay rule-based,
so the acceptance test means the same in both modes. Any AI failure falls
back to the template for that lead.
"""

from __future__ import annotations

import csv
import sys
from pathlib import Path
from typing import Dict, List, Tuple

from rules import ALLOWED_STATUSES, build_content_draft, build_followup_draft, evaluate_lead

BASE_DIR = Path(__file__).resolve().parent
INPUT_CANDIDATES = [BASE_DIR / "leads.csv", BASE_DIR / "leads-example.csv"]
OUTPUT_PATH = BASE_DIR / "review-queue.csv"

REQUIRED_QUEUE_FIELDS = [
    "company",
    "contact_name",
    "email",
    "city",
    "niche",
    "employees",
    "marketing_maturity",
    "growth_signal",
    "pain_points",
    "specialty",
    "score",
    "reason_summary",
    "rejection_reason",
    "followup_draft",
    "content_draft",
    "status",
    "never_auto_approve",
]


def pick_input_file() -> Path:
    for candidate in INPUT_CANDIDATES:
        if candidate.exists():
            return candidate
    raise FileNotFoundError(
        "No input file found. Add leads.csv or keep leads-example.csv in the product folder."
    )


def read_leads(path: Path) -> List[Dict[str, str]]:
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        return [dict(row) for row in reader]


def build_review_items(
    leads: List[Dict[str, str]], use_ai: bool = False
) -> Tuple[List[Dict[str, str]], int]:
    """Returns (items, ai_written_count)."""
    ai_module = None
    if use_ai:
        import ai as ai_module  # local module; no effect without a key
    items: List[Dict[str, str]] = []
    ai_written = 0
    for lead in leads:
        evaluation = evaluate_lead(lead)
        item = {key: str(lead.get(key, "")).strip() for key in [
            "company",
            "contact_name",
            "email",
            "city",
            "niche",
            "employees",
            "marketing_maturity",
            "growth_signal",
            "pain_points",
            "specialty",
        ]}
        item.update(
            {
                "score": str(evaluation["score"]),
                "reason_summary": str(evaluation["reason_summary"]),
                "rejection_reason": str(evaluation["rejection_reason"]),
                "followup_draft": build_followup_draft(lead, evaluation),
                "content_draft": build_content_draft(lead, evaluation),
                "status": str(evaluation["status"]),
                "never_auto_approve": str(evaluation["never_auto_approve"]),
            }
        )
        if ai_module is not None:
            enriched = ai_module.enrich_item(lead, evaluation)
            if enriched is not None:
                item.update(enriched)
                ai_written += 1
        if item["status"] not in ALLOWED_STATUSES:
            raise ValueError(f"Illegal status generated: {item['status']}")
        items.append(item)
    return items, ai_written


def write_review_queue(path: Path, items: List[Dict[str, str]]) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=REQUIRED_QUEUE_FIELDS)
        writer.writeheader()
        writer.writerows(items)


def count_complete_items(items: List[Dict[str, str]]) -> int:
    complete = 0
    for item in items:
        required_values = [
            item["company"],
            item["score"],
            item["reason_summary"],
            item["followup_draft"],
            item["content_draft"],
            item["status"],
            item["never_auto_approve"],
        ]
        if item["status"] == "Avvisad":
            required_values.append(item["rejection_reason"])
        if all(str(value).strip() for value in required_values):
            complete += 1
    return complete


def validate(items: List[Dict[str, str]], lead_count: int) -> Dict[str, int]:
    rejected = sum(1 for item in items if item["status"] == "Avvisad")
    waiting = sum(1 for item in items if item["status"] == "Väntar på godkännande")
    complete = count_complete_items(items)
    bad_status = sum(
        1
        for item in items
        if item["status"].lower() not in {"väntar på godkännande", "avvisad"}
    )
    return {
        "lead_count": lead_count,
        "queue_count": len(items),
        "rejected": rejected,
        "waiting": waiting,
        "complete": complete,
        "bad_status": bad_status,
    }


def print_summary(
    input_file: Path, output_file: Path, stats: Dict[str, int],
    use_ai: bool = False, ai_written: int = 0,
) -> None:
    print("AI growth systems som tjänst — v2")
    print(f"Inputfil: {input_file.name}")
    print(f"Granskningskö: {output_file.name}")
    print(f"Leads lästa: {stats['lead_count']}")
    print(f"Ärenden i kö: {stats['queue_count']}")
    print(f"Kompletta ärenden: {stats['complete']}")
    print(f"Väntar på godkännande: {stats['waiting']}")
    print(f"Avvisade: {stats['rejected']}")
    print(f"Otillåtna statusar: {stats['bad_status']}")
    if use_ai:
        print(f"AI-läge: PÅ — {ai_written} av {stats['queue_count']} "
              f"ärenden AI-skrivna, {stats['queue_count'] - ai_written} "
              f"föll tillbaka på mallar.")
    else:
        print("AI-läge: av (kör med --ai för AI-skrivna utkast).")
    if input_file.name == "leads.csv":
        print("OBS: riktiga leads — committa INTE leads.csv eller "
              "review-queue.csv (båda är git-ignorerade).")

    accepted = (
        stats["queue_count"] == stats["lead_count"]
        and stats["complete"] >= 8
        and stats["rejected"] >= 2
        and stats["bad_status"] == 0
    )
    print(f"Acceptanstest: {'GODKÄNT' if accepted else 'UNDERKÄNT'}")


def main() -> None:
    use_ai = "--ai" in sys.argv[1:]
    input_file = pick_input_file()
    leads = read_leads(input_file)
    review_items, ai_written = build_review_items(leads, use_ai=use_ai)
    write_review_queue(OUTPUT_PATH, review_items)
    stats = validate(review_items, len(leads))
    print_summary(input_file, OUTPUT_PATH, stats, use_ai, ai_written)


if __name__ == "__main__":
    main()
