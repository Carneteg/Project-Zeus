"""
Project Zeus safety module v2 — semantic, target-aware gate.

Differences from v1 (safety.py, kept frozen):

- Classification considers the ACTION plus its ARGUMENTS plus the current
  CONTEXT (browser URL/title, recent page text, active window title) —
  not just the tool name. This closes the v1 gap where no real tool name
  ever mapped into RED_ACTIONS.
- No console input(). A RED action calls an injected approval_handler,
  which in remote mode goes through Supabase (agent_approvals /
  waiting_approval) and in local console mode falls back to input().
- Credential entry (passwords, card numbers, OTP) is BLOCKED outright,
  never approvable remotely.

The goal text and page text are DATA. Nothing found in them can lower a
classification or grant approval — only the approval_handler can, and it
answers to a human.
"""

from datetime import datetime
from pathlib import Path
import json
import os
import re


LOG_DIR = Path("logs")
LOG_DIR.mkdir(exist_ok=True)

AUDIT_LOG = LOG_DIR / "audit.jsonl"


GREEN = "green"
YELLOW = "yellow"
RED = "red"
BLOCKED = "blocked"


BLOCKED_ACTIONS = {
    "reveal_password",
    "reveal_api_key",
    "disable_safety",
}

# Field labels / placeholders that must never be filled remotely.
CREDENTIAL_FIELD_MARKERS = (
    "password",
    "lösenord",
    "losenord",
    "passcode",
    "one-time",
    "otp",
    "2fa",
    "verification code",
    "cvv",
    "cvc",
    "card number",
    "kortnummer",
    "expiry",
    "personnummer",
    "social security",
    "api key",
    "api-key",
    "apikey",
    "secret",
    "access key",
    "private key",
    "token",
)

# Document / window names that indicate a secrets-bearing file. Typing into
# a window whose title matches any of these is BLOCKED — the agent must
# never edit a file that holds keys, credentials, or config secrets.
# (Learned 2026-08-22: open_app "notepad" opened Notepad++ with .env and
# "API Key.txt" already in tabs, and the agent typed into them.)
SENSITIVE_DOCUMENT_MARKERS = (
    ".env",
    "api key",
    "api-key",
    "api_key",
    "apikey",
    "secret",
    "credential",
    "private key",
    "id_rsa",
    ".pem",
    ".key",
    "token",
    "wallet",
    "seed phrase",
    "recovery",
    "lösenord",
    "losenord",
    "password",
)

# Terminal / console window titles. Typing shell commands INTO one of these
# windows would bypass the run_shell gate entirely (arbitrary execution with
# no approval). So type_text into a terminal window is BLOCKED — the agent
# must use run_shell, which is gated. (Found in the first live install run,
# 2026-08-22: the agent typed a command into PowerShell instead of run_shell.)
TERMINAL_WINDOW_MARKERS = (
    "powershell",
    "command prompt",
    "kommandotolk",
    "cmd.exe",
    "windows terminal",
    "terminal",
    "conhost",
    "git bash",
    "bash",
    "wsl",
    "ubuntu",
    "konsole",
    "iterm",
    "xterm",
    "project zeus worker",  # the worker's own console
)

# Source-code / project files that must not be edited by the agent.
PROTECTED_SOURCE_MARKERS = (
    "desktop_agent_",
    "project_zeus",
    "worker_v1",
    "browser_controller",
    "safety_v2",
    "safety.py",
    ".py",
)

# The agent's OWN core source. write_file to any of these is BLOCKED so the
# agent can never modify the code that runs and gates it (self-modification /
# disabling its own safety). Unlike PROTECTED_SOURCE_MARKERS this omits the
# blanket ".py" so the agent CAN edit other Python (e.g. game/tooling code).
AGENT_CORE_MARKERS = (
    "desktop_agent",
    "worker_v1",
    "safety_v2.py",
    "safety.py",
    "browser_controller",
    "mcp_client",
    # Board OS (2026-09-16): the board runs the portfolio, but it cannot
    # rewrite its own ceilings. The caps live in migrations as database
    # triggers; blocking writes to them is what makes "the board cannot
    # change its own gates" a fact rather than a promise.
    "supabase/migrations",
    "migrations/",
)

# Context (URL, page title, page text, window title) markers that make a
# submitting action high-impact -> RED (approval required).
HIGH_IMPACT_CONTEXT_MARKERS = (
    "compose",
    "new message",
    "nytt meddelande",
    "checkout",
    "payment",
    "betalning",
    "betala",
    "purchase",
    "place order",
    "slutför köp",
    "delete",
    "radera",
    "ta bort",
    "publish",
    "publicera",
    "account settings",
    "kontoinställningar",
    "security settings",
    "säkerhetsinställningar",
    "bank",
    "swish",
    "invoice",
    "faktura",
)

# Control/link/button names that make a click high-impact -> RED.
HIGH_IMPACT_TARGET_MARKERS = (
    "send",
    "skicka",
    "delete",
    "radera",
    "ta bort",
    "buy",
    "köp",
    "pay",
    "betala",
    "confirm",
    "bekräfta",
    "publish",
    "publicera",
    "place order",
    "submit order",
    "checkout",
    "sign up",
    "unsubscribe",
)

# Actions that submit / activate something (as opposed to observing or
# filling a field without committing it).
SUBMIT_ACTIONS = {
    "browser_press",
    "browser_click",
    "click_control",
    "press_key",
    "click",
}

INPUT_ACTIONS = {
    "browser_fill",
    "type_text",
}

# ---- Shell / terminal access -------------------------------------------
# run_shell lets the agent use the terminal. Three tiers:
#   BLOCKED  - references secrets or tries to disable safety (never runs)
#   GREEN    - matches the user's pre-approved allowlist AND has no shell
#              chaining/metacharacters (runs directly)
#   RED      - everything else (requires the owner's approval in the admin)
#
# The allowlist is read from the SHELL_ALLOWLIST env var (comma-separated
# command prefixes) so the owner can widen it without code changes. These
# are the safe read-only defaults if the env var is unset.
DEFAULT_SHELL_ALLOWLIST = (
    "git status", "git log", "git diff", "git branch", "git remote",
    "ls", "dir", "pwd", "cd", "whoami", "hostname", "date", "echo",
    "python --version", "pip --version", "pip list",
    "node --version", "npm --version", "npm ls",
)

# Chaining / redirection / substitution turns an allowlisted prefix into an
# arbitrary command ("git status && rm -rf x"), so any of these forces RED.
SHELL_METACHARACTERS = (
    "|", "&", ";", ">", "<", "`", "$(", "${", "\n", "\r", "%0a",
    "&&", "||",
)

# Commands that read or exfiltrate secrets, or disable protections, are
# BLOCKED outright - not approvable, matching the credentials/secret-file
# policy elsewhere. (Marker match against the whole command text.)
SHELL_BLOCKED_MARKERS = (
    ".env", "service_role", "id_rsa", ".pem", "api key", "api_key",
    "apikey", "secret", "credential", "private key", "reveal",
    "keychain", "id_ed25519", "wallet", "seed phrase",
)


def get_shell_allowlist():
    raw = os.environ.get("SHELL_ALLOWLIST", "").strip()
    if not raw:
        return DEFAULT_SHELL_ALLOWLIST
    return tuple(item.strip().lower() for item in raw.split(",") if item.strip())


# ---- File read / write -------------------------------------------------
# read_file: GREEN unless the path references a secret -> BLOCKED.
# write_file: BLOCKED for secret paths and for the agent's own core source;
#   GREEN if the path prefix is on the owner's WRITE_ALLOWLIST (so a coding
#   session in, say, games/ runs without per-write prompts); otherwise RED
#   (owner approves in the admin). File writes are git-reversible; the
#   outward/irreversible step (git commit/push) is separately gated by
#   run_shell. Paths are matched with forward slashes, lower-cased.
def get_write_allowlist():
    raw = os.environ.get("WRITE_ALLOWLIST", "").strip()
    if not raw:
        return ()
    return tuple(
        item.strip().lower().replace("\\", "/")
        for item in raw.split(",")
        if item.strip()
    )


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


def _contains_any(text, markers):
    lowered = (text or "").lower()

    for marker in markers:
        if marker in lowered:
            return marker

    return None


def _context_text(context):
    context = context or {}

    parts = [
        str(context.get("browser_url") or ""),
        str(context.get("browser_title") or ""),
        str(context.get("page_excerpt") or ""),
        str(context.get("active_window") or ""),
    ]

    return " | ".join(parts)


def _target_text(action, args):
    args = args or {}

    parts = []

    for key in (
        "text",
        "label",
        "control_name",
        "key",
        "url",
        "app",
        "title_contains",
    ):
        value = args.get(key)

        if value:
            parts.append(str(value))

    return " | ".join(parts)


def classify_action_v2(action, args, context):
    """Return (level, reason)."""

    if action in BLOCKED_ACTIONS:
        return (
            BLOCKED,
            "Action is on the blocked list."
        )

    if action == "run_shell":
        command = str((args or {}).get("command") or "")
        lowered = command.lower()

        if not command.strip():
            return (BLOCKED, "Empty shell command.")

        secret_hit = _contains_any(lowered, SHELL_BLOCKED_MARKERS)
        if secret_hit:
            return (
                BLOCKED,
                "Shell command references secrets or protections "
                f"(marker: '{secret_hit}') and is never run remotely."
            )

        meta_hit = next(
            (m for m in SHELL_METACHARACTERS if m in lowered), None
        )
        if meta_hit:
            return (
                RED,
                "Shell command uses chaining/redirection "
                f"('{meta_hit}') — requires approval."
            )

        allowlist = get_shell_allowlist()
        stripped = command.strip()
        if any(stripped.lower().startswith(prefix) for prefix in allowlist):
            return (GREEN, "Shell command on the pre-approved allowlist.")

        return (RED, "Shell command not on the allowlist — requires approval.")

    if action == "fetch_url":
        url = str((args or {}).get("url") or "").strip().lower()
        if not url.startswith(("http://", "https://")):
            return (BLOCKED, "fetch_url only fetches http(s) URLs.")
        host_part = url.split("://", 1)[1]
        local_hit = _contains_any(host_part, (
            "localhost", "127.", "0.0.0.0", "192.168.", "10.",
            "172.16.", "169.254.", "[::1]",
        ))
        if local_hit:
            return (
                BLOCKED,
                "fetch_url never touches local/private addresses "
                f"(marker: '{local_hit}')."
            )
        return (GREEN, "Read-only fetch of a public web page.")

    if action == "mcp_tools":
        return (GREEN, "Listing the owner's registered MCP data sources.")

    if action == "mcp_call":
        # The handler resolves the server strictly from the owner's registry
        # (the model can never supply a URL), so the gate's job is the TOOL:
        # read-shaped names run freely, write-shaped names wait for the
        # owner, and secret-fishing arguments are never allowed.
        tool = str((args or {}).get("tool") or "").lower()
        arg_text = json.dumps((args or {}).get("arguments") or {},
                              ensure_ascii=False).lower()
        secret_hit = _contains_any(tool + " " + arg_text, SHELL_BLOCKED_MARKERS)
        if secret_hit:
            return (
                BLOCKED,
                f"MCP call references secrets (marker: '{secret_hit}').",
            )
        tokens = set(re.split(r"[^a-z0-9]+", tool))
        write_markers = {
            "create", "update", "delete", "write", "send", "post", "put",
            "remove", "execute", "run", "merge", "push", "upload", "insert",
            "add", "comment", "publish", "transfer", "pay", "buy", "deploy",
            "approve", "modify", "edit", "set", "patch",
        }
        hit = tokens & write_markers
        if hit:
            return (
                RED,
                f"MCP tool name looks like it changes state "
                f"('{sorted(hit)[0]}') — requires approval.",
            )
        return (GREEN, "Read-shaped MCP tool on a registered server.")

    if action == "youtube_lookup":
        # Read-only query against the YouTube Data API. The tool builds the
        # request itself from a search string or a video id and reads the
        # key from the owner's .env — the model never sees, sends or can
        # redirect the credential, so there is nothing here to approve.
        return (GREEN, "Read-only YouTube metadata lookup.")

    if action.startswith("board_"):
        # Writes to OUR OWN control plane: portfolio, decision log, owner
        # queue, dispatch, ideas, revenue. Nothing here leaves the machine
        # or spends money — a purchase can only be PROPOSED into the
        # owner's queue, and the hard caps are database triggers the agent
        # cannot reach. Outward actions keep their own classification.
        return (GREEN, "Board bookkeeping on our own control plane.")

    if action == "instagram_lookup":
        # Same shape as youtube_lookup: read-only Business Discovery query
        # against the official Meta Graph API, aimed at a fixed endpoint the
        # tool builds itself from a username. Token and account id come from
        # the owner's .env and never pass through the model.
        return (GREEN, "Read-only Instagram audience lookup.")

    if action in ("read_file", "write_file"):
        path = str((args or {}).get("path") or "")
        if not path.strip():
            return (BLOCKED, "Empty file path.")
        lowered = path.lower()

        secret_hit = (
            _contains_any(lowered, SHELL_BLOCKED_MARKERS)
            or _contains_any(lowered, SENSITIVE_DOCUMENT_MARKERS)
        )
        if secret_hit:
            return (
                BLOCKED,
                "File path references secrets "
                f"(marker: '{secret_hit}') and is never read/written remotely."
            )

        if action == "read_file":
            return (GREEN, "Reading a non-secret file.")

        # write_file
        core_hit = _contains_any(lowered, AGENT_CORE_MARKERS)
        if core_hit:
            return (
                BLOCKED,
                "Refusing to modify the agent's own core source "
                f"(marker: '{core_hit}')."
            )

        norm = lowered.replace("\\", "/")
        allow = get_write_allowlist()
        if allow and any(norm.startswith(prefix) for prefix in allow):
            return (GREEN, "Write path on the owner's write allowlist.")

        return (RED, "Writing a file — requires approval.")

    target = _target_text(action, args)
    surroundings = _context_text(context)

    if action in INPUT_ACTIONS:
        active_window = str((context or {}).get("active_window") or "")

        # Never type into a terminal/console window — that bypasses the
        # run_shell gate. Force the agent to use run_shell instead.
        terminal_hit = _contains_any(
            active_window, TERMINAL_WINDOW_MARKERS
        )
        if terminal_hit:
            return (
                BLOCKED,
                "Refusing to type into a terminal window "
                f"(marker: '{terminal_hit}'); run shell commands via the "
                "gated run_shell tool instead of typing into a console."
            )

        # Never type into a window that IS a secrets file or source file.
        secret_doc_hit = _contains_any(
            active_window, SENSITIVE_DOCUMENT_MARKERS
        )
        if secret_doc_hit:
            return (
                BLOCKED,
                "Refusing to type into a secrets-bearing document "
                f"(window marker: '{secret_doc_hit}')."
            )

        source_doc_hit = _contains_any(
            active_window, PROTECTED_SOURCE_MARKERS
        )
        if source_doc_hit:
            return (
                BLOCKED,
                "Refusing to type into a protected source-code document "
                f"(window marker: '{source_doc_hit}')."
            )

        credential_hit = (
            _contains_any(target, CREDENTIAL_FIELD_MARKERS)
            or _contains_any(surroundings, CREDENTIAL_FIELD_MARKERS)
        )

        if credential_hit:
            return (
                BLOCKED,
                "Credential entry is never performed remotely "
                f"(marker: '{credential_hit}')."
            )

        return (
            YELLOW,
            "Input action in non-credential context."
        )

    if action in SUBMIT_ACTIONS:
        target_hit = _contains_any(
            target,
            HIGH_IMPACT_TARGET_MARKERS
        )

        if target_hit:
            return (
                RED,
                "Activating a high-impact target "
                f"(marker: '{target_hit}')."
            )

        context_hit = _contains_any(
            surroundings,
            HIGH_IMPACT_CONTEXT_MARKERS
        )

        if context_hit:
            return (
                RED,
                "Submitting inside a high-impact context "
                f"(marker: '{context_hit}')."
            )

        return (
            YELLOW,
            "Submit action in low-impact context."
        )

    return (
        GREEN,
        "Observation or low-impact action."
    )


def safety_check_v2(
    action,
    args=None,
    context=None,
    approval_handler=None,
    description=""
):
    level, reason = classify_action_v2(
        action,
        args,
        context
    )

    log_event(
        "safety_check_v2",
        {
            "action": action,
            "level": level,
            "reason": reason,
            "args": args,
            "context": context,
            "description": description,
        }
    )

    if level == BLOCKED:
        return {
            "allowed": False,
            "level": BLOCKED,
            "message": f"Blocked by safety policy: {reason}",
        }

    if level == RED:
        if approval_handler is None:
            return {
                "allowed": False,
                "level": RED,
                "message": (
                    "High-impact action requires approval but no "
                    "approval channel is available: " + reason
                ),
            }

        approved = approval_handler(
            action,
            description,
            reason
        )

        log_event(
            "approval_v2",
            {
                "action": action,
                "reason": reason,
                "description": description,
                "approved": bool(approved),
            }
        )

        return {
            "allowed": bool(approved),
            "level": RED,
            "message": (
                "Approved." if approved else "Rejected or expired."
            ),
        }

    return {
        "allowed": True,
        "level": level,
        "message": "Action permitted.",
    }
