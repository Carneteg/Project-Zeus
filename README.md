# Project Zeus

A hybrid Windows computer-control agent: Windows UI Automation first, vision second, mouse/keyboard fallback last, with independent completion verification and a static safety gate.

Formerly known as **DesktopAgent** — the frozen v1.0 release files keep their internal DesktopAgent naming, since verified files are never edited in place.

**This is a private project. Do not publish, fork publicly, or share credentials/screenshots from it.**

## Layout

| Path | Purpose |
|---|---|
| `desktop_agent_v1_verified.py` | The frozen v1.0 verified release — main agent loop (`run_agent`), 14 tools, error classification, loop detection, independent `verify_completion`. |
| `browser_controller.py` | Persistent headed Chromium (Playwright) with text/label-based interaction and a key allowlist. |
| `safety.py` | Safety module (contents of `safety_v11_verified.py`). Named `safety.py` because the agent does `from safety import safety_check, log_event`. |
| `requirements.txt` | Pinned Windows environment (converted to UTF-8 from the original UTF-16 export). Includes fastapi/starlette/uvicorn staged for the admin direction and the nonstandard `httpcore2`/`httpx2` pins — do not "clean up" without checking the real machine. |
| `worker_v1_1.py` | v1.1 transport-test worker. Does **not** import the agent — polls Supabase, proves the kill switch, atomic claiming, status transitions, events, and heartbeat. Marks tasks `done_test`, never `completed`. |
| `requirements-worker.txt` | Dependencies for the worker only (`supabase`), separate from the frozen v1.0 environment. |
| `archive/desktop_agent_v19_verified.py` | v0.19 predecessor snapshot. Byte-identical to v1.0 except the version string. Kept for checkpoint history. |
| `docs/HANDOFF.md` | Full architecture audit, implemented-vs-described gaps, security risks before remote execution, and the v1.1 worker design. |
| `supabase/migrations/` | v1.1 Supabase control plane: workers (kill switch), tasks, events, approvals, atomic `claim_next_task` (001); hardening — pinned `search_path` on the security definer function (002) and `claim_next_task` execute revoked from anon/authenticated, service_role only (003). RLS on all tables, zero policies. Applied to the dedicated `desktop-agent` Supabase project. |

## Running (Windows only)

```
pip install -r requirements.txt
set OPENAI_API_KEY=...        (env var, never in code)
python desktop_agent_v1_verified.py
```

Runtime artifacts (`screenshots/`, `logs/`, `browser-profile/`) are created next to the script and are git-ignored — screenshots and audit logs must never be committed or uploaded.

## Known gaps before remote execution (v1.1+)

See `docs/HANDOFF.md` §2–3 for the full list. Headlines:

1. The RED approval path is effectively unreachable — no actual tool name maps into `RED_ACTIONS`, so high-impact browser actions are gated only by the system prompt.
2. YELLOW has no behavioral effect (log + allow, same as GREEN).
3. `log_event` is imported by the agent but never called from the agent loop.
4. Source protection is a window-title heuristic, not a guarantee.

## Running the v1.1 worker (transport test)

```
pip install -r requirements-worker.txt
set SUPABASE_URL=https://<project-ref>.supabase.co
set SUPABASE_SERVICE_ROLE_KEY=...   (env var, never in code, never in any frontend)
set WORKER_NAME=tobias-pc-1         (optional, this is the default)
python worker_v1_1.py
```

Kill switch: `update agent_workers set enabled = false where name = 'tobias-pc-1';` — the worker idles within one poll cycle. Set it back to `true` to resume.

## Roadmap

- **v1.1**: `worker_v1_1.py` — Supabase polling worker that does **not** import the agent; proves kill switch, atomic claiming, and status transitions with print-only "execution" (`done_test`, never `completed`).
- **v1.2**: connect `run_agent(goal)` to claimed tasks, together with the semantic (target-aware) safety gate and async approvals — the moment remote input first touches the machine.
