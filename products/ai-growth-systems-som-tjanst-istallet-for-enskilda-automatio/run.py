"""Milestone 1 runner for AI growth systems som tjänst.

Reads a local leads CSV, scores each lead with deterministic rules,
generates follow-up and content drafts, and writes a local review queue.
No network calls, no external dependencies, no sending.
"""

from __future__ import annotations

import csv
from pathlib import Path
from typing import Dict, List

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


def build_review_items(leads: List[Dict[str, str]]) -> List[Dict[str, str]]:
    items: List[Dict[str, str]] = []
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
        if item["status"] not in ALLOWED_STATUSES:
            raise ValueError(f"Illegal status generated: {item['status']}")
        items.append(item)
    return items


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


def print_summary(input_file: Path, output_file: Path, stats: Dict[str, int]) -> None:
    print("AI growth systems som tjänst — Milstolpe 1")
    print(f"Inputfil: {input_file.name}")
    print(f"Granskningskö: {output_file.name}")
    print(f"Leads lästa: {stats['lead_count']}")
    print(f"Ärenden i kö: {stats['queue_count']}")
    print(f"Kompletta ärenden: {stats['complete']}")
    print(f"Väntar på godkännande: {stats['waiting']}")
    print(f"Avvisade: {stats['rejected']}")
    print(f"Otillåtna statusar: {stats['bad_status']}")

    accepted = (
        stats["queue_count"] == stats["lead_count"]
        and stats["complete"] >= 8
        and stats["rejected"] >= 2
        and stats["bad_status"] == 0
    )
    print(f"Acceptanstest: {'GODKÄNT' if accepted else 'UNDERKÄNT'}")


def main() -> None:
    input_file = pick_input_file()
    leads = read_leads(input_file)
    review_items = build_review_items(leads)
    write_review_queue(OUTPUT_PATH, review_items)
    stats = validate(review_items, len(leads))
    print_summary(input_file, OUTPUT_PATH, stats)


if __name__ == "__main__":
    main()
