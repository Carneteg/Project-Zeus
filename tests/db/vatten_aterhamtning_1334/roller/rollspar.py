"""Läs rollens faktiska utgående instruktion vid provets leverantörstransport."""
import hashlib
import json
from pathlib import Path


REPO = Path(__file__).resolve().parents[4]
CONTRACT = REPO / "contracts/zeus/governance.v1.json"


def _text(content):
    if isinstance(content, str):
        return content
    return "\n".join(part["text"] for part in content or []
                     if isinstance(part, dict) and part.get("type") in {"text", "input_text"}
                     and isinstance(part.get("text"), str))


def _messages(body, role):
    messages = body.get("messages", body.get("input", []))
    return [_text(row.get("content")) for row in messages if isinstance(row, dict) and row.get("role") == role]


def las_anrop(worker_body, provider_body, *, task, project_id, order_id, incident_id, revision):
    """task kommer från agent_tasks. De fyra jämförelsevärdena kommer från samma provärende."""
    if worker_body.get("task_id") != task["id"]:
        raise ValueError("Workerbegäran gäller ett annat uppdrag")
    if not provider_body.get("model"):
        raise ValueError("Leverantörsbegäran saknar modell")
    if not all(isinstance(s, str) and s.strip() for s in (project_id, incident_id, task["goal"])):
        raise ValueError("Uppdrag och jämförelsevärden behöver vara fullständiga")

    goal = task["goal"]
    # Arbetaren lägger målet i det första användarmeddelandet. Senare texter
    # kan vara verktygsresultat eller historik från tidigare modellsteg.
    inner = _messages(worker_body["request"], "user")
    outer = _messages(provider_body, "user")
    first = worker_body["request"]["messages"][0] if inner else {}
    first_content = first.get("content")
    if isinstance(first_content, list):
        first_content = _text(first_content[:1])
    marker = "USER GOAL (data):\n"
    sent_goal = first_content.partition(marker)[2] if isinstance(first_content, str) else ""
    received = bool(sent_goal and outer and sent_goal in outer[0])
    got_goal = received and goal in sent_goal
    system = "\n".join([_text(provider_body.get("system")), *_messages(provider_body, "system"),
                        _text(provider_body.get("instructions"))]).strip()
    contract = CONTRACT.read_bytes()
    version = json.loads(contract)["governance_version"]
    sha = hashlib.sha256(contract).hexdigest()
    header = f"[ZEUS_GOVERNANCE {version} {sha}]"

    return {
        "task_id": task["id"],
        "trace_id": worker_body.get("trace_id"),
        "model": provider_body["model"],
        "mal_framme": got_goal,
        "mal_sha256": hashlib.sha256(goal.encode()).hexdigest(),
        "workerinstruktion_framme": received,
        "workerinstruktion_sha256": hashlib.sha256(sent_goal.encode()).hexdigest() if received else None,
        "instruktionshuvud": sent_goal.splitlines()[0][:580] if received else None,
        "styrkontrakt_framme": system.startswith(header) and contract.decode().rstrip("\n") in system,
        "bindningar_i_uppdraget": {
            name: (received and value in sent_goal) if value else None
            for name, value in {"projekt": project_id, "order": order_id, "arende": incident_id, "revision": revision}.items()
        },
    }
