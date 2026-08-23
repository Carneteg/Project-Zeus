# Lessons ledger

Accumulated project memory. Read in full before starting any task (see `.claude/skills/improvement-loop/`). Append new lessons at the end of the matching section, dated. Never delete — mark superseded entries instead.

## Working rules (binding)

- Deliver complete files, never manual indentation edits or fragments the user must splice in. (User rule, 2026-08.)
- Keep checkpoint versions: superseded releases go to `archive/`, never deleted. (2026-08-22)
- The agent imports `from safety import ...` — the safety module must exist as `safety.py`. Versioned snapshots keep their `_vNN_verified` names only in `archive/`. (2026-08-22)
- `requirements.txt` is the frozen v1.0 Windows environment. It was exported as UTF-16 (converted to UTF-8 here), includes fastapi/starlette/uvicorn staged for the admin milestone, and pins nonstandard `httpcore2`/`httpx2`. Do not "clean it up". Worker deps live separately in `requirements-worker.txt`. (2026-08-22)
- Frozen/verified files (`desktop_agent_v1_verified.py`, `browser_controller.py`, `safety.py`) are not edited casually — changes go through a new version, verified, then frozen.

## Security & privacy (binding)

- This project is private. Never put any of its content in `Carneteg/cc-dashboard` or any other public repo — cc-dashboard is PUBLIC. (2026-08-22)
- Secrets (OpenAI key, Supabase service role key) live only in environment variables on the Windows PC. Never in code, never committed, never in a frontend. If a key is ever committed: rotate immediately — removing the file later does not remove it from git history. (2026-08-22)
- `screenshots/`, `logs/`, `browser-profile/` are git-ignored and must never be committed or uploaded to Supabase. Screenshots capture whatever is on screen. (2026-08-22)
- Supabase posture: RLS on with zero policies (deny-by-default); `claim_next_task` execute revoked from public/anon/authenticated, granted to service_role only; `search_path` pinned on the security definer function. Run `get_advisors` (security) after every DDL change — it caught the publicly-callable RPC. (2026-08-22)
- Transport tests mark tasks `done_test`, never `completed`, so a test can never be mistaken for a real execution. (2026-08-22)

## Environment constraints (learned the hard way)

- The Claude GitHub App cannot create repositories (403). The user creates the repo on github.com (private, empty — no README init); Claude then connects it via add_repo and pushes. (2026-08-22)
- A new Supabase project in this org costs 10 USD/month — always confirm cost with the user before creating one. Dedicated project chosen deliberately: the service role key on the PC can then only reach agent data. Project: `desktop-agent`, ref `zxxxmxrhvhxpvgqebqhb`, eu-north-1. (2026-08-22)
- Remote Claude sessions are ephemeral containers: `~/.claude` and any uncommitted file is lost when the container is reclaimed. Anything worth keeping must be committed and pushed. This repo is the only durable memory. (2026-08-22)

## Roadmap decisions (binding until user changes them)

- v1.1 = transport only: `worker_v1_1.py` does not import the agent; kill switch proven before anything else. (2026-08-22)
- v1.2 = first time remote input touches the machine: wire `run_agent(goal)` to claimed tasks TOGETHER WITH the semantic (target-aware) safety gate and async approvals — never before. The RED approval path being unreachable by tool name is the single most important gap. (2026-08-22)
- Approvals must become async via `agent_approvals`/`waiting_approval` — a console `input()` would hang an unattended worker. (2026-08-22)

## Honesty rule (binding)

- Do NOT default to "great idea!". Be the verifier: name the real downside, the ToS/ban risk, the security blast radius, and the cheaper/safer alternative BEFORE building. The user explicitly asked for this (2026-08-22) after noticing over-agreeableness. Agreeing to a risky ask without flagging it is a failure, not helpfulness.
- "No limitations" is the ask to push back on hardest: unrestricted access + remote/goal input = the maximum prompt-injection blast radius. Grow capability incrementally behind the approval/allowlist gates; that is what makes unattended running safe, not friction.
- Social-platform automation (e.g. Instagram) violates most platforms' ToS and automated actions risk account bans/shutdown. Research + strategy + drafting are safe; automated posting/following/liking is not. Always say this plainly.

## New lessons

- SECURITY HOLE found in first live run_shell task (2026-08-22): the agent
  bypassed the run_shell approval gate by opening a PowerShell window and
  TYPING the command via type_text + Enter. That means "gated terminal" was
  an illusion — arbitrary execution with no approval. FIX: safety_v2 now
  BLOCKS type_text into any terminal/console window (TERMINAL_WINDOW_MARKERS:
  powershell, cmd, kommandotolk, windows terminal, bash, wsl, the worker's
  own console, ...); SYSTEM_INSTRUCTIONS force run_shell for all commands.
  Unit-tested. Lesson: gating a tool isn't enough if another tool (typing)
  can reach the same capability — close every path to the capability, not
  just the named one.

- run_shell added 2026-08-22 (user chose "allowlist" tier): safe_v2 classifies shell — allowlist prefix + no metacharacters => GREEN (runs directly); secrets/protection markers => BLOCKED (never, even with approval); everything else => RED (owner approves in admin). Allowlist configurable via SHELL_ALLOWLIST env var. Unit-tested 11/11. The user CLI (admin_cli.py/zeus.bat) was removed — user confirmed the admin page is their only interface. (2026-08-22)

(Append here, dated. Move into a section above when a pattern is clear.)

- The project is named **Project Zeus** (user decision, 2026-08-22; formerly DesktopAgent). GitHub repo: `Carneteg/Project-Zeus` (private). Frozen v1.0 files keep their internal DesktopAgent naming — never rename verified files in place.
- Always verify a target repo is empty AND private before pushing — the name `Project-Zeus` briefly pointed at the old public Pulskoll repo during setup. (2026-08-22)
- v1.1 transport verified end-to-end 2026-08-22: heartbeat, claim→done_test in seconds, kill switch blocks claiming while disabled and resumes cleanly.
- v1.2 built 2026-08-22: `safety_v2.py` (semantic gate), `desktop_agent_v1_2.py` (goal-as-data, injected approval_handler + abort_check), `worker_v1_2.py` (live execution, kill switch checked between every step, async approvals via agent_approvals/waiting_approval). Semantic gate unit-tested (10/10 classifications; RED honors approve/deny). This is a NEW file set — the v1.0 frozen files are untouched.
- The v1.2 worker needs the FULL requirements.txt (it imports the agent → mss/pyautogui/pywinauto/openai), not just requirements-worker.txt. (2026-08-22)
- agent_tasks/agent_events have no ON DELETE CASCADE — delete events before tasks when cleaning up. (2026-08-22)
- Admin frontend must use anon key + RLS policies for authenticated users; service-role key never goes in a frontend. (2026-08-22)
- Admin built 2026-08-22: `admin/index.html` (magic-link auth, kill switch, approval queue, task enqueue/cancel). RLS policies (migrations 005-006) gate all four tables to `is_admin()` = the owner's email; worker (service role) bypasses RLS, anon gets nothing. Deployed to Vercel project `project-zeus-admin` (team tobiascarneteg-5898s-projects).
- Publishable key `sb_publishable_N0Whk7UaDZUhO21G96k8yg_PADS2-SX` is safe to embed in the frontend — RLS enforces access, not key secrecy. Only the service-role key is sensitive. (2026-08-22)
- The Vercel MCP deploy token can CREATE deployments but not read them back (list_deployments 403, get_deployment 404). Verify deploy status from the user's browser / Vercel dashboard, not via the MCP read tools. (2026-08-22)
- Supabase magic-link auth requires the deployed URL added under Auth → URL Configuration (Site URL + Redirect URLs), or the login link won't return to the app. User must do this in the dashboard. (2026-08-22)
- Admin page: added password login (signInWithPassword) alongside magic link — more reliable than email delivery for a single admin. Password input needed adding to the CSS input selector. (2026-08-22)
- Owner strongly prefers NOT using PowerShell/cmd. Do all GitHub/Supabase/Vercel changes directly via integrations; minimize local steps. The ONE irreducible local step is starting the worker (it must run on the Windows PC it controls). Added .env loader (no dependency) + setup-once.bat + start-worker.bat so the owner never types env vars or commands — double-click only. See OPERATIONS.md. (2026-08-22)
- A goal enqueued in agent_tasks addressed to Claude (a build request), not a desktop action, is not for the worker — the worker only controls the Windows desktop. Interpret intent: handle it directly, cancel the task with a note. (2026-08-22)
- Vercel MCP deploy token: could create the FIRST deployment but a later redeploy returned 403 "no permission to create a Production Deployment". Prefer connecting the GitHub repo to Vercel for git-push auto-deploy instead of relying on the MCP deploy token. (2026-08-22)
- .env pitfall: the real key was never saved — .env still held the placeholder `paste-...here` (length 32). Cause: Notepad "Save As" can write .env.txt, leaving .env untouched. Fix: open the existing .env and Ctrl+S (not Save As); the worker now prints a safe diagnostic (project ref, key type, length, first6/last4) so a placeholder/wrong/truncated key is obvious. (2026-08-22)
- FIRST live run found a real safety gap (2026-08-22): on this PC `notepad.exe` launches Notepad++ which had `.env` and `API Key.txt` open in tabs; the agent focused and typed test text into `API Key.txt` (unsaved). The v1 source-protection list did NOT include secret-file names. The independent verifier CORRECTLY refused to accept completion ("typing into an existing .env / API Key.txt document") — the verification layer worked and prevented a false success. Nothing was saved to disk.
  Fix applied: safety_v2 now BLOCKS type_text/browser_fill when the active window matches SENSITIVE_DOCUMENT_MARKERS (.env, api key, secret, token, .pem, private key, ...) or PROTECTED_SOURCE_MARKERS; credential markers extended to api key/secret/token; the agent's type_text mirrors the same lists (imported from safety_v2 so they never drift); SYSTEM_INSTRUCTIONS now forbid typing into any existing named document (only new/blank). Gate unit-tested. (2026-08-22)
- Lesson for testing on a real desktop: the agent types into whatever window is focused. Before a live typing test, close sensitive tabs in the editor, or the run will (now safely) refuse. Consider adding a real-blank-Notepad launch path rather than relying on notepad.exe (remapped to Notepad++ here). (2026-08-22)
- SECOND live run: safety fix + new-blank-doc instruction worked (agent avoided the .env tab, typed into a blank tab). But the document showed "Hello frn Project Zeus" — pyautogui.write() DROPS non-ASCII (å/ä/ö). Status bar confirmed 22 chars vs 23. The verifier correctly kept rejecting "omits the å in från", the agent flailed retyping (same bug each time) and hit MAX_STEPS -> failed. Root cause = the typing engine, not the logic. (2026-08-22)
- FIX: type_text now inserts text via the clipboard (pyperclip.copy + Ctrl+V), restoring the previous clipboard after. Non-ASCII is now exact. For non-ASCII text we NEVER fall back to pyautogui.write (it would silently drop å/ä/ö and look successful). browser_fill was already fine (Playwright handles Unicode). (2026-08-22)
- The verifier's exact-text strictness is a feature, not a bug: it caught a real one-character defect (missing å) that a lax check would have passed. Keep it strict. (2026-08-22)
- Windows console QuickEdit gotcha: clicking INSIDE the worker's cmd window pauses the process (heartbeat goes stale, tasks stop being claimed) until a key is pressed — looks like a crash but it's frozen. Symptom seen repeatedly: worker "alive" then stale within ~1 min, task stuck pending, no claimed/running row. Immediate unfreeze: click the title bar and press Esc/Enter. Durable fix added: worker calls disable_quickedit() at startup (ctypes SetConsoleMode). (2026-08-22)
- Running old code after a push: the worker runs whatever was on disk when it STARTED. update.bat pulls to disk but a still-running worker keeps old code in memory — must fully close the worker window and start-worker.bat again. Confirm the running version by a code-visible signal (e.g. the "via clipboard" suffix in the type_text result). Also watch for MULTIPLE worker windows from repeated launches; close all but one. (2026-08-22)
- Admin deployed + git-connected 2026-08-22: Vercel project `project-zeus-admin` connected to Carneteg/Project-Zeus (Root Directory `admin`), live at https://project-zeus-admin.vercel.app, auto-deploys on push. Gotcha: Root Directory must be set BEFORE the first deploy or the base URL 404s and the page sits under /admin/ — fixed by setting Root Directory=admin then Redeploy. Password login works with no Supabase URL config (signInWithPassword needs no redirect). (2026-08-22)
- Fully hands-off local setup: install-autostart.bat drops a launcher in the Windows Startup folder so the worker starts minimized at every login; the user then only uses the admin web page. (2026-08-22)
- ✅ v1.2 PROVEN END-TO-END 2026-08-22 14:14 UTC: task 2d9fa0cc "Öppna ett nytt tomt dokument i Anteckningar och skriv exakt: Hello från Project Zeus" reached `completed`. type_text used clipboard ("via clipboard"), the document contained exactly "Hello från Project Zeus" (23 tecken, å intact), and the independent verifier accepted with UIA + status-bar evidence. Full remote loop works: admin/SQL enqueue → atomic claim → live desktop control → semantic safety gate → independent verification → status write. The agent still spends extra steps re-verifying (opened a couple of tabs) but converges; acceptable. (2026-08-22)
- Verifier loop burns API budget on non-state-changing tasks (2026-08-23): a read-only probe ("look at the screen and answer 3 questions") could NEVER pass the strict verifier — it demands recorded tool-result evidence for a "state" that a report doesn't change — so it looped to MAX_STEPS, spending a gpt-5.4 vision call + a verifier call every step. Same failure had already killed a `rojo serve` task ("Maximum 32 steps reached"). TWO fixes in desktop_agent_v1_2.py: (A) MAX_VERIFY_ATTEMPTS=3 — after 3 rejected finish_task attempts the run returns status `verification_failed` with the agent summary + feedback instead of looping; (B) the verifier now treats OBSERVATION-ONLY goals (look/read/inspect/report/answer, with no create/type/save/send/buy/install/delete) as complete when the summary directly answers the goal, keeping the strict bar only for state-changing goals. Requires the owner to pull (update.bat) + restart the worker for it to take effect. (2026-08-23)
- Static Luau verification without Studio (2026-08-23): can't fetch the Roblox API dump through the agent proxy, so `selene`'s roblox std and `std="roblox"` fail, and `std="lua51"` rejects Luau syntax (`+=`, `[k]=v`). Working deterministic syntax check: `cargo install stylua --features luau` then `stylua --check *.lua` — full_moon parses Luau, so a parse failure = a real syntax error. All 6 Shade scripts parse clean. This is the "test" that needs no PC and no Studio. (2026-08-23)
- Rojo must be CONNECTED for repo scripts to reach Studio (2026-08-23): probe found Studio open but Rojo NOT serving (VS Code terminal showed "The term 'rojo' is not recognized" — rojo not on that shell's PATH; no localhost:34872, no "Connected"). Consequence: repo systems #7–#10 were NOT in the Studio tree, so pressing Play would test the old hand-built game, not the new code. Any playtest of repo-synced scripts must first confirm Rojo is connected. rojo resolves in the worker's shell (rokit) but not necessarily in the VS Code integrated terminal. (2026-08-23)
- Shade #9 testability gap fixed (2026-08-23): a fresh profile starts at 0 Ember and one survived night is only +100, so /buy lantern (150) could never succeed in a first sitting — the economy was untestable. Added a Studio-only `/grant <n>` chat command (hard-gated behind RunService:IsStudio()) so buy→save→rejoin persistence can be exercised today. Remove the whole dev block before publishing. (2026-08-23)
