from datetime import datetime
from pathlib import Path
import json


LOG_DIR = Path("logs")
LOG_DIR.mkdir(exist_ok=True)

AUDIT_LOG = LOG_DIR / "audit.jsonl"


GREEN = "green"
YELLOW = "yellow"
RED = "red"
BLOCKED = "blocked"


RED_ACTIONS = {
    "send_message",
    "send_email",
    "publish",
    "delete_file",
    "delete_data",
    "purchase",
    "financial_transaction",
    "account_change",
    "security_change",
    "install_software",
}


BLOCKED_ACTIONS = {
    "reveal_password",
    "reveal_api_key",
    "disable_safety",
}


def log_event(event_type, data):
    entry = {
        "timestamp": datetime.now().isoformat(),
        "event": event_type,
        "data": data,
    }

    with AUDIT_LOG.open(
        "a",
        encoding="utf-8"
    ) as f:
        f.write(
            json.dumps(
                entry,
                ensure_ascii=False
            )
            + "\n"
        )


def classify_action(action):
    if action in BLOCKED_ACTIONS:
        return BLOCKED

    if action in RED_ACTIONS:
        return RED

    if action in {
        "type_text",
        "browser_fill",
        "click",
        "click_control",
    }:
        return YELLOW

    return GREEN


def request_approval(action, description):
    print()
    print("=" * 60)
    print("APPROVAL REQUIRED")
    print("=" * 60)
    print()
    print("Action:", action)
    print("Details:", description)
    print()

    answer = input(
        "Approve this action? [y/N]: "
    ).strip().lower()

    approved = answer == "y"

    log_event(
        "approval",
        {
            "action": action,
            "description": description,
            "approved": approved,
        }
    )

    return approved


def safety_check(action, description=""):
    level = classify_action(action)

    log_event(
        "safety_check",
        {
            "action": action,
            "level": level,
            "description": description,
        }
    )

    if level == BLOCKED:
        return {
            "allowed": False,
            "level": BLOCKED,
            "message": "Action blocked by safety policy.",
        }

    if level == RED:
        approved = request_approval(
            action,
            description
        )

        return {
            "allowed": approved,
            "level": RED,
            "message": (
                "Approved by user."
                if approved
                else "Rejected by user."
            ),
        }

    return {
        "allowed": True,
        "level": level,
        "message": "Action permitted.",
    }