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
from urllib.parse import urlsplit
import hashlib
import ipaddress
import json
import os
import re
import socket


# Anchored to this file, not the working directory: a build (B8) runs the
# agent inside its own worktree, where there is no logs/ directory.
LOG_DIR = Path(__file__).resolve().parent / "logs"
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
}

INPUT_ACTIONS = {
    "browser_fill",
}

# ---- Shell / terminal access -------------------------------------------
# run_shell lets the agent use the terminal. Three tiers:
#   BLOCKED  - references secrets or tries to disable safety (never runs)
#   GREEN    - matches the user's pre-approved allowlist AND has no shell
#              chaining/metacharacters (runs directly)
#   RED      - everything else (requires the owner's approval in the admin)
#
# Exact commands, not prefixes (2026-10-17, ChatGPT's review: "git branch -D x",
# "git remote remove origin" and "lsanything" were GREEN by prefix). Each entry
# is (command words, allowed flags, how many other arguments). Only reads are
# here; anything that changes something needs the owner.
#
# SHELL_ALLOWLIST in .env (comma-separated) adds exact commands; an entry that
# ends with " *" also allows any further arguments ("pytest *"). Variables,
# quotes, chaining and redirection are never GREEN, whatever the list says.
_GIT_LOG_FLAGS = frozenset({"--oneline", "--stat", "--graph", "--decorate", "--all", "--name-only",
                            "--name-status", "--no-color", "--reverse", "-p", "--patch", "--shortstat"})
SHELL_GREEN = (
    (("git", "status"), frozenset({"--short", "-s", "--porcelain", "-b", "--branch"}), 0),
    (("git", "log"), _GIT_LOG_FLAGS, 3),
    (("git", "diff"), frozenset({"--stat", "--name-only", "--name-status", "--cached", "--staged",
                                 "--no-color", "--shortstat"}), 3),
    (("git", "branch"), frozenset({"-a", "--all", "-r", "-v", "-vv", "--list", "--show-current"}), 0),
    (("git", "remote"), frozenset({"-v", "--verbose"}), 0),
    (("ls",), frozenset({"-l", "-a", "-la", "-al", "-1", "-lh", "-lah", "-R"}), 3),
    (("dir",), frozenset({"/w", "/b", "/s", "/a"}), 3),
    (("pwd",), frozenset(), 0), (("whoami",), frozenset(), 0), (("hostname",), frozenset(), 0),
    (("date",), frozenset(), 0), (("cd",), frozenset(), 1), (("echo",), frozenset(), 20),
    (("python", "--version"), frozenset(), 0), (("pip", "--version"), frozenset(), 0), (("pip", "list"), frozenset(), 0),
    (("node", "--version"), frozenset(), 0), (("npm", "--version"), frozenset(), 0), (("npm", "ls"), frozenset(), 0),
)
DEFAULT_SHELL_ALLOWLIST = tuple(" ".join(ord_) for ord_, _, _ in SHELL_GREEN)
_ANTAL_FLAGGA = re.compile(r"^(-\d{1,4}|--max-count=\d{1,4})$")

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
    """The commands that run without approval: the built-in reads plus the
    owner's exact additions from SHELL_ALLOWLIST."""
    raw = os.environ.get("SHELL_ALLOWLIST", "").strip()
    egna = tuple(" ".join(item.lower().split()) for item in raw.split(",") if item.strip())
    return DEFAULT_SHELL_ALLOWLIST + tuple(e for e in egna if e not in DEFAULT_SHELL_ALLOWLIST)


def _shell_gron(command):
    """True if the command is exactly an allowed read (see SHELL_GREEN) or one
    of the owner's exact additions. The caller has already refused chaining."""
    if any(c in command for c in ("$", "%", "'", '"', "~")):
        return False
    ord_ = command.lower().split()
    if not ord_:
        return False
    raw = os.environ.get("SHELL_ALLOWLIST", "").strip()
    for item in (i for i in raw.split(",") if i.strip()):
        e = item.lower().split()
        if e[-1:] == ["*"] and len(e) > 1 and ord_[:len(e) - 1] == e[:-1]:
            return True
        if ord_ == e:
            return True
    for namn, flaggor, max_arg in SHELL_GREEN:
        if tuple(ord_[:len(namn)]) != namn:
            continue
        rest, argument, i = ord_[len(namn):], 0, 0
        while i < len(rest):
            t = rest[i]
            if namn[:1] == ("dir",) and t.startswith("/"):
                if t not in flaggor:
                    return False
            elif t.startswith("-"):
                if namn == ("git", "log") and t == "-n" and i + 1 < len(rest) and rest[i + 1].isdigit():
                    i += 1
                elif not (t in flaggor or (namn == ("git", "log") and _ANTAL_FLAGGA.match(t))):
                    return False
            else:
                argument += 1
            i += 1
        return argument <= max_arg
    return False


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


# ---- Environment ---------------------------------------------------------
# Commands and generated code (the agent's shell, a build's own tests) get
# only what programs need to run, never the worker's keys (SUPABASE_*,
# STRIPE_*, ANTHROPIC_* and the rest of .env). ChatGPT's review, finding 2.
MINIMAL_MILJO = ("PATH", "PATHEXT", "SYSTEMROOT", "SYSTEMDRIVE", "WINDIR", "COMSPEC", "TEMP", "TMP", "TMPDIR",
                 "HOME", "USERPROFILE", "HOMEDRIVE", "HOMEPATH", "APPDATA", "LOCALAPPDATA", "PROGRAMDATA",
                 "PROGRAMFILES", "PROGRAMFILES(X86)", "COMMONPROGRAMFILES", "NUMBER_OF_PROCESSORS",
                 "PROCESSOR_ARCHITECTURE", "OS", "LANG", "LC_ALL", "LC_CTYPE", "TERM", "USER", "USERNAME", "LOGNAME",
                 "SHELL", "PYTHONIOENCODING", "PYTHONUTF8")


def minimal_miljo(miljo=None):
    miljo = os.environ if miljo is None else miljo
    tillatna = {k.upper() for k in MINIMAL_MILJO}
    ut = {k: v for k, v in miljo.items() if k.upper() in tillatna}
    ut["PYTHONDONTWRITEBYTECODE"] = "1"
    ut["GIT_TERMINAL_PROMPT"] = "0"
    return ut


# ---- Addresses ---------------------------------------------------------
# fetch_url reaches public addresses only. The classification checks the URL;
# nathamtning.py checks the address actually connected to (after DNS and on
# every redirect), so a public name that resolves to a private address is
# refused too (DNS rebinding).
_LOKALA_NAMN = (".localhost", ".local", ".internal", ".lan", ".home.arpa", ".intranet", ".corp")


def ip_tillaten(adress):
    """True only for a global unicast address (IPv4 or IPv6)."""
    try:
        ip = ipaddress.ip_address(str(adress).split("%", 1)[0])
    except ValueError:
        return False
    if isinstance(ip, ipaddress.IPv6Address) and (ip.ipv4_mapped or ip.sixtofour or ip.teredo):
        inre = ip.ipv4_mapped or ip.sixtofour or (ip.teredo[1] if ip.teredo else None)
        if inre is None or not ip_tillaten(str(inre)):
            return False
    return ip.is_global and not ip.is_multicast and not ip.is_reserved


def _ip_ur_varden(varden):
    """An IP literal in any form a resolver accepts (127.1, 0x7f.1, 2130706433), or None."""
    try:
        return ipaddress.ip_address(varden)
    except ValueError:
        pass
    if re.fullmatch(r"[0-9a-fx.]+", varden):
        try:
            return ipaddress.ip_address(socket.inet_aton(varden))
        except OSError:
            return None
    return None


def url_blockerad(url):
    """Why fetch_url refuses the URL, or None for a public http(s) address."""
    url = str(url or "").strip()
    try:
        delar = urlsplit(url)
        varden = (delar.hostname or "").rstrip(".").lower()
        delar.port  # noqa: B018 - raises on an invalid port
    except ValueError:
        return "ogiltig adress"
    if delar.scheme.lower() not in ("http", "https"):
        return "bara http(s)-adresser hämtas"
    if not varden:
        return "adressen saknar värd"
    if varden == "localhost" or varden.endswith(_LOKALA_NAMN) or "." not in varden and ":" not in varden \
            and _ip_ur_varden(varden) is None:
        return f"{varden} är ett lokalt namn"
    ip = _ip_ur_varden(varden)
    if ip is not None and not ip_tillaten(str(ip)):
        return f"{varden} är en lokal eller privat adress"
    return None


# ---- Masking -------------------------------------------------------------
# Nothing secret or personal goes to audit.jsonl, the database's events or an
# approval's description. File contents and form values are reduced to their
# length and a hash; key-like strings are replaced wherever they appear.
_HEMLIGA_MONSTER = (
    re.compile(r"sk-ant-[A-Za-z0-9_-]{10,}"), re.compile(r"\bsk-[A-Za-z0-9_-]{20,}"),
    re.compile(r"sb_secret_[A-Za-z0-9_-]{10,}"), re.compile(r"\b[rsp]k_(live|test)_[A-Za-z0-9]{8,}"),
    re.compile(r"\bwhsec_[A-Za-z0-9]{10,}"), re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}"),
    re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}"), re.compile(r"\bAIza[0-9A-Za-z_-]{20,}"),
    re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}"), re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}"),
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(-----END [A-Z ]*PRIVATE KEY-----|$)"),
    re.compile(r"(?i)\bbearer\s+\S+"),
    re.compile(r"(?i)\b(password|passwd|pwd|lösenord|token|secret|api[_-]?key|apikey|authorization)\s*[=:]\s*\S+"),
    re.compile(r"\b(\d{2})?\d{6}[-+]?\d{4}\b"),  # personnummer, 10 eller 12 siffror
    re.compile(r"\b(?:\d[ -]?){13,19}\b"),  # kortnummer
)
# "innehall" (250): filinnehåll som repo_las läser ur projektets privata repo når aldrig loggar eller händelser.
_INNEHALLSFALT = frozenset({"content", "text", "value", "body", "page_excerpt", "stdout", "stderr", "html", "innehall"})


def fel_for_stdout(error):
    """Feltypen och en eventuell felkod. Meddelandet kan bära uppdragets text eller den nekade databasraden."""
    kod = str(getattr(error, "code", None) or "")
    return type(error).__name__ + (f" {kod}" if re.fullmatch(r"[A-Z0-9]{3,10}", kod) else "")


def maskera_text(text):
    text = str(text)
    for m in _HEMLIGA_MONSTER:
        text = m.sub("***", text)
    return text


def maskera(data, _djup=0):
    """A copy of data that is safe to log: contents and form values become
    their length and sha256, secrets become ***, long strings are cut."""
    if _djup > 6:
        return "…"
    if isinstance(data, dict):
        ut = {}
        for k, v in list(data.items())[:50]:
            if str(k).lower() in _INNEHALLSFALT and isinstance(v, str):
                ut[k] = f"<{len(v)} tecken, sha256:{hashlib.sha256(v.encode('utf-8')).hexdigest()[:12]}>"
            else:
                ut[k] = maskera(v, _djup + 1)
        return ut
    if isinstance(data, (list, tuple)):
        return [maskera(v, _djup + 1) for v in list(data)[:50]]
    if isinstance(data, str):
        t = maskera_text(data)
        return t if len(t) <= 500 else t[:500] + f"… ({len(t)} tecken)"
    return data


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

        if _shell_gron(command.strip()):
            return (GREEN, "Shell command on the pre-approved allowlist.")

        return (RED, "Shell command not on the allowlist — requires approval.")

    if action == "fetch_url":
        orsak = url_blockerad(str((args or {}).get("url") or ""))
        if orsak:
            return (BLOCKED, f"fetch_url: {orsak}")
        return (GREEN, "Read-only fetch of a public web page.")

    if action.startswith("board_"):
        # Writes to OUR OWN control plane: portfolio, decision log, owner
        # queue, dispatch, ideas, revenue. Nothing here leaves the machine
        # or spends money — a purchase can only be PROPOSED into the
        # owner's queue, and the hard caps are database triggers the agent
        # cannot reach. Outward actions keep their own classification.
        return (GREEN, "Board bookkeeping on our own control plane.")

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
        # Only browser_fill remains. There is no desktop and no typing into
        # windows, so the old terminal/secrets-document checks have nothing
        # left to guard — the credential check is the one that still matters.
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
            "args": maskera(args),
            "context": maskera({k: (context or {}).get(k) for k in ("browser_url", "browser_title")}),
            "description": maskera_text(description)[:500],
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
                "description": maskera_text(description)[:500],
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
