# DesktopAgent — Verified v1.0 Audit & v1.1 Handoff

Audit of the frozen v1.0 release (`desktop_agent_v1_verified.py`, `browser_controller.py`, `safety.py`, `requirements.txt`), the gap analysis against the described capabilities, the security posture required before remote execution, and the v1.1 worker + Supabase control-plane design.

## 1. Architecture read-back

The two agent files are byte-identical except for the version string (v0.19 vs v1.0), so `desktop_agent_v1_verified.py` is the sole frozen release; v0.19 is just its predecessor snapshot.

The verified system is a single-process, single-machine loop. `run_agent(goal)` iterates up to `MAX_STEPS = 32`. Each step captures a full-monitor screenshot via MSS and the current window list via pywinauto UIA, then sends goal + UI state JSON + last-8-action history + full task-state JSON + the screenshot to the model (`client.responses.create`, model `gpt-5.4`) with 14 tools defined. Exactly one function call is executed per step (`calls[0]`). Every tool execution passes through `execute_tool`, which first maps the tool name to a safety action and calls `safety_check` from the safety module; blocked results short-circuit. Results are classified by `classify_error` into `blocked / control_not_found / window_not_found / app_not_ready / tool_failure` with recovery hints, failed signatures go into `do_not_repeat`, and three consecutive identical action names set `loop_detected`. `finish_task` never completes directly — it routes to `verify_completion`, an independent model call with strict evidence rules (exact-text, staleness, negative requirements, and the Notepad title-change carve-out), and a rejection is fed back into history as a failed step. The browser side is a module-global persistent Chromium context (Playwright, headed, persistent profile dir) with text/label-based interaction and a key allowlist. Safety is a static classifier: three sets (BLOCKED, RED, an inline YELLOW set), console `input()` approval for RED, and JSONL audit logging to `logs/audit.jsonl`.

Packaging note: the agent imports `from safety import ...`, so `safety_v11_verified.py` must exist as (or be copied to) `safety.py`. In this repo it is committed as `safety.py`.

## 2. Implemented vs. described

**Fully implemented:** UIA window listing with handles, inspect/focus/click_control, allowlisted `open_app` with before/after handle-diff window detection, `type_text` with source-protection and a 2,000-char cap, `press_key` and `browser_press` key allowlists, bounds-checked coordinate click fallback, all five browser tools plus `browser_links`/`browser_back` (defined in the controller but not exposed as tools), the full task-state dict, do_not_repeat, loop detection, independent completion verification, error classification, pyautogui FAILSAFE, audit logging.

**Described but weaker in code than described:**

1. **The RED approval path is effectively unreachable.** `RED_ACTIONS` contains names like `send_email`, `purchase`, `delete_file` — but no tool is named any of those. The safety gate classifies tool names, and the actual tools (`browser_click`, `browser_press`, `type_text`) all classify GREEN or YELLOW. The agent could fill a Gmail compose form (`browser_fill` → YELLOW, auto-allowed) and press Enter (`browser_press` → GREEN) and never trigger approval. Today, the only thing preventing high-impact actions is the system-prompt instruction — which is exactly the layer prompt injection attacks target. This is the single most important gap before remote execution.
2. **YELLOW has no behavioral effect.** `safety_check` treats YELLOW identically to GREEN (log + allow). It's a labeling tier only.
3. **`log_event` is imported by the agent but never called** — audit entries come only from inside `safety_check`/`request_approval`. Step-level agent events (decisions, results, verifications) are printed, not audited.
4. **Source protection is a title heuristic.** Blocking any active window whose title contains `.py`, `safety`, `desktop_agent_`, or `browser_controller` is a good direction, but it depends on the editor showing those fragments in its title bar. It's a guardrail, not a guarantee.
5. **Verifier verdict parsing is `startswith("VERIFIED")`** on free text — fine in practice, fragile in principle.
6. **`requirements.txt` includes fastapi/starlette/uvicorn** that nothing imports (presumably staged for the admin direction), and the nonstandard `httpcore2`/`httpx2` pins — noted so nobody "cleans up" something the environment depends on.

## 3. Security and architecture risks before remote execution

Ordered by severity for the remote milestone (beyond the RED-path gap above):

- **Prompt injection has two open channels.** `browser_state` returns up to 12,000 chars of arbitrary page text that flows into history and thence into both the acting model and the verifier. Once tasks arrive remotely, the goal itself becomes a second untrusted channel. Mitigation direction (later milestone, not v1.1): the goal and page text must be framed as data, the safety gate must become semantic/target-aware rather than tool-name-based, and the verifier must never be asked to relax rules based on content found in evidence.
- **Approval is a blocking console `input()`.** A remote worker running unattended would hang forever on a RED action. Approvals must move to an async Supabase state (`waiting_approval`) — designed into the schema now, wired up in a later milestone.
- **No atomicity anywhere yet.** Nothing in v1.0 needed it; the queue does. Claiming must be a single atomic database operation, not select-then-update from Python.
- **Screenshot exposure.** Screenshots accumulate unencrypted in `screenshots/` and are sent to OpenAI. That's the accepted local posture — but they must not be uploaded to Supabase. The schema deliberately has no screenshot column.
- **Credential placement.** The worker needs a privileged Supabase credential on the Windows PC (env var, never in code, never in any frontend). The future admin frontend gets only anon-key + RLS + authenticated user. Two different keys with two different blast radii; RLS must deny everything to anon from day one.
- **Kill switch.** Designed into the schema (`agent_workers.enabled`), enforced in the worker poll loop from v1.1 onward — so the disable mechanism is proven before any remote task can execute anything.

## 4. DesktopAgent v1.1 worker design

A new file, `worker_v1_1.py`, that does **not** import `desktop_agent_v1_verified.py` at all. Zero risk of remote input reaching Windows execution in this milestone.

Loop: read own worker row → if `enabled = false`, idle (kill switch proven first) → call an atomic `claim_next_task` RPC → if a task returns, set `running`, print the goal locally, sleep 2s to simulate work, set status `done_test` with a result note → heartbeat → poll again (3–5s interval with jitter). Every transition writes an `agent_events` row. Statuses used in v1.1: `pending → claimed → running → done_test | failed`. The full production status set (`waiting_approval`, `completed`, `cancelled`) exists in the schema from the start so no migration churn later; `done_test` is deliberately distinct from `completed` so nothing ever mistakes a transport test for a real execution.

Only after this transport is proven does "print the goal" become `run_agent(goal)` — in v1.2, together with the semantic safety fix, because that's the moment remote input first touches the machine.

## 5. Supabase schema

See `supabase/migrations/001_control_plane.sql` — four tables, one function:

- `agent_workers` — identity, `enabled` kill switch, liveness
- `agent_tasks` — goal, status state machine, claim/lifecycle timestamps
- `agent_events` — append-only event log per task/worker
- `agent_approvals` — async approval shape (unused until v1.2+)
- `claim_next_task(p_worker_id)` — `for update skip locked` inside a single `security definer` function makes double-execution impossible even with multiple workers or a crashed-and-restarted worker polling concurrently.

RLS is enabled on all four tables with **zero policies**: the anon key can do nothing; only the service-role key (worker, local env var) works. Frontend policies come with the admin milestone.

## 6. Verification steps for the migration

Run the migration as one script, then:

```sql
insert into agent_tasks (goal) values ('transport smoke test');
select * from claim_next_task((select gen_random_uuid())); -- expect: fails on FK
```

The FK failure is the correct result — it proves a task can't be claimed by a worker that doesn't exist. Then:

```sql
insert into agent_workers (name) values ('tobias-pc-1') returning id;
select id, status, claimed_by from claim_next_task('<that id>');
select * from claim_next_task('<that id>');  -- expect: zero rows (queue empty)
```

When you see one claimed task with the worker's id and an empty second claim, the control plane is done and the next step is the `worker_v1_1.py` polling script.
