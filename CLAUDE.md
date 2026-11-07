# Project Zeus — project instructions

Project Zeus is the project's name (formerly DesktopAgent). The frozen v1.0 files in `archive/v1.0-v1.1/` keep their internal DesktopAgent naming.

## The current plan — read before every new job

**Read [`docs/zeus/LAGE.md`](docs/zeus/LAGE.md) before starting any new job (owner decision, 2026-11-07).** It is the shared, current plan: what is live, what is merged but not live, what waits on whom, and the next steps. Codex updates it in a PR at each milestone. Where it disagrees with `STATUS.json` or the database, they win and the file is corrected. **The plan is information, not an assignment:** no model or assistant acts on it without an assignment from Zeus's coordinator, **Codex, permanent coordinator and builder under Tobias's decision 2026-11-07 16:38**. Claude only performs bounded independent read-only reviews. An existing approved order or task counts as an assignment; the plan itself never does. Older temporary role descriptions are superseded. Budget, review, merge and production gates remain binding.

## Zeus mission and governance — read first, every session

**Read [`docs/zeus/UPPDRAG.md`](docs/zeus/UPPDRAG.md) at the start of every session (owner decision, 2026-11-02).** It is the owner's mission and governance model for Zeus: the two levels (portfolio core and project cells), strict separation between projects, earned autonomy (levels A–C), what always needs the owner's approval, the decision format, what Zeus may and may not change itself, and the rule for model choice, escalation and budget. Zeus core reads it too. It complements the execution plan; where they conflict, the plan's step order and evidence gates win.

This is a PRIVATE project. Never copy any of its content into a public repository, and never into another project's repository.

## "The board" is NOT Board OS

Two different things share almost the same name. Never mix them up.

- **Board OS** is Zeus's own board: six seats running against the Supabase control plane, caps as database triggers, the decision queue where only the owner approves. Charter: `docs/BOARD_OS.md`.
- **"The board"** is a separate project in the owner's Claude chat. It holds other material unrelated to Zeus. It is outside this repo's scope.

The only crossing is a narrow, manual, one-way lock:

- **The board → Zeus, only what the owner picks.** When something there concerns Zeus, the owner (or Claude at his explicit request) saves it as a memo in `docs/styrelsemote/`, headed `Källa: The board (ägarens underlag)`. Read those memos before board-related work. They are owner input, NOT Board OS decisions, and they authorize nothing — binding decisions live only in the decision queue. Bring over only the Zeus-relevant part, never surrounding context from The board.
- **Zeus → The board: nothing, ever, automatically.** No GitHub sync of this repo into that project, no copying docs there. The private-project rule above applies. If the owner wants something there, he moves it himself.

## Admin surface and collaboration (owner decision, 2026-10-11)

- **The Kommandobrygga is the owner's admin surface and the place for decisions** ("Zeus · Kommandobryggan", source in `sites-admin/`). Owner decision 2026-10-18: it runs standalone on Vercel from main at `https://project-zeus-sites-admin.vercel.app` (Vercel login on `*.vercel.app`, then Supabase login; data protected by RLS). Tobias confirmed the Vercel address on 2026-10-18; the ChatGPT Sites copy is retired and nothing more is published there.
- **The Vercel admin (`admin/`) is locked once the Kommandobrygga can do everything it can.** Until then both run on the same Supabase data and RLS; keep them functionally in step and test both (`tests/test_dashboard_render.py`, `tests/test_board_os.py`).
- **Codex permanently coordinates and builds Zeus (owner decision, 2026-11-07 16:38).** Codex owns the work queue and assigns bounded scopes with one writer per file. Other models receive work only after the invocation path, price, budget/reservation and acknowledgement are verified under MODELLRUTT/SAMORDNING. Claude only performs independent read-only reviews when asked, with no standing build, merge or production assignment. Codex never gives final approval to a PR it built; an actual independent ACK on the exact latest head and green required CI are mandatory. Owner-reserved decisions remain governed by `docs/zeus/AUTONOMI.md`. Roles, rules and the pass log: `docs/SAMARBETE.md`.
- **GitHub `main` and Supabase `zxxxmxrhvhxpvgqebqhb` are the only source of truth.** Nothing in a chat, a Site or a local copy overrides them.
- **One executor only.** The cloud executor (172) is the only executor; the PC worker and its launchers were removed on 2026-10-29. Never run a local worker against production while `exekverare.molnet` is on. Two executors on one queue is the failure c7d65f2 fixed for one machine.
- **No service_role in any web page.** Caps and gates stay database triggers, never page logic.

## Handoffs and review (owner decision, 2026-10-18, revised 2026-10-30)

**Read `README.md` first, every session, and update it in the same PR as any change that alters what runs, what exists or how to start it (owner decision, 2026-10-30).** A change that leaves the README describing something that no longer exists is not finished.

Read `docs/OVERLAMNING.md` at the start of every session and after every push. Act only on currently approved assignments for your role; older handoff tables do not restart completed work. Its five rules bind every assistant working here:

1. **What runs is what is on main.** The Kommandobrygga is published only from main, the worker runs main, and migrations in production are listed in `STATUS.json`.
2. **Handoffs are written in `docs/OVERLAMNING.md`**, not only in chat. A handoff that exists only as text for Tobias to paste does not count.
3. **A change the coordinator has asked for, or that the coordinator owns, is recorded in `docs/OVERLAMNING.md` or on the PR**, with the coordinator's answer before merge. Each file has one writer. Codex coordinates and may build, but never provides final review of its own work; Claude independently reviews the exact head without editing it.
4. **Before reporting "done", check `zeus_driftstatus()`**, including the worker's actual commit and the migrations. A delivery the running worker cannot execute is not done. The cloud run installs `requirements-cloud.txt` (pinned with hashes) on every run, so a new dependency must be added there with its hash; it needs no action from Tobias.
5. **main is protected (2026-10-18).** Every change goes through a PR from a branch. The branch must be up to date and four CI checks must pass. There are no admin bypasses and no force pushes. No GitHub approval is required, because both assistants use the owner's account, so the actual independent reviewer's exact-head ACK is recorded in `OVERLAMNING.md` or on the PR. Never push directly to main.

## Mandatory improvement loop

Before starting ANY task in this repo, invoke the `improvement-loop` skill (`.claude/skills/improvement-loop/SKILL.md`):

For an independent read-only review, record the pass, lessons, test evidence and actual exact-head ACK/NACK
in a PR comment instead of editing or committing files. This exception also applies to the skills' memory/pass
instructions below. Codex must read new review comments each pass and persist relevant lessons with their
PR/comment/head source in `docs/LESSONS.md` in the next writing pass. Until persisted, Codex records them
as pending follow-up in #143 with responsibility and next action; ownership/access blockers do not silently
drop them. Coordination passes without file changes must also record their decisions, evidence and next
action in #143 before finishing. The reviewer must leave the reviewed head unchanged.

1. Read `docs/LESSONS.md` — binding working rules and accumulated project memory.
2. Check `.claude/skills/` for a skill matching the task type and follow it.
3. After finishing: append new lessons to `docs/LESSONS.md`, improve/create skills for recurring task types, and commit so the memory persists.

## Permanent agent coordination (owner decision, 2026-10-26)

For every non-trivial task, invoke `.claude/skills/agent-samordning/SKILL.md`
and follow the shared contracts `SAMORDNING-1`–`SAMORDNING-8` and
`MODELLRUTT-1`–`MODELLRUTT-7` in `docs/SAMARBETE.md`. An assigned model is active only
after a verified acknowledgement and actual commit, review or result. A queued
request, model name or subscription is not execution evidence. One writer owns
each file, the builder cannot be the sole final reviewer, and merge or runtime
requires an actual independent review of the exact head plus green required checks.
Codex is the permanent coordinator and builder; Claude only performs bounded
read-only independent reviews (owner decision 2026-11-07 16:38). Model roles (when, how and why each
provider is used, including DeepSeek, Xiaomi MiMo and the Qodo test worker) are
in `docs/specs/MODELLROLLER.md`: never send keys or customer data to a model;
running outside the EU is allowed except class `las-stor` (Vertex AI EU only);
the builder is never the reviewer. Failed work is reclassified and rerouted;
it is never blindly rerun.

## External APIs and research sources (owner decision, 2026-10-19)

When a task needs data or an external service that Zeus does not already have, use the `api-katalog` skill (`.claude/skills/api-katalog/SKILL.md`). It registers API-mega-list as a secondary discovery source, never a recommendation, and sets the order: need, at most three candidates, official docs and cost cap, small trial within the existing budget, integration only via its own PR. Budget and mandate gates are unchanged.

## Governing document

**Autonomy rule (owner decision 2026-11-05): `docs/zeus/AUTONOMI.md` overrides every document below where they conflict.** BK-A ("Själv": internal decisions within the caps, including merge and runtime of non-destructive changes, non-destructive SQL, flags and settings outside BK-C, Vercel builds of Zeus own pages, and starting or stopping internal projects) is decided by Zeus, logged in `zeus_sjalvandring` and reversible. BK-B ("Första gången": the first time per project and category that something involves other people, including the first public publication) needs the owner's yes. BK-C ("Alltid människa": keys and accounts, destructive SQL as defined by the SQL condition, money leaving the owner's account (payouts, refunds, transfers, bookkeeping), changing loop protection, the rate alert or the per-run cap, legal matters beyond agreements, the emergency stop, raising the 2 500 kr total cap for projects) always needs a human. Zeus own cell has no money cap (owner decision 2026-11-05, implemented in migration 235); loop protection, the rate alert and the emergency stop remain. A BK-A merge requires green CI on the exact head, an ACK from an independent reviewer from a different provider than the builder, no F36 safety-rule hit and no file in the C-list of `docs/zeus/AUTONOMI.md` (among others `.github/workflows/`, `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `.claude/`, `docs/SAMARBETE.md`, rights/budget/security contracts and migrations and settings touching budget locks, caps, F36, the emergency stop, owner locks, RLS/auth, loop protection (`bygge.zeus_samma_fel_max`), the rate alert (`zeus.takt_larm_sek_per_timme`) or the per-run cap; the gate code `scripts/merge_vakt.py`, `scripts/agarbeslut_verkstall.py`, `cloud/sjalvbygge.py`, `cloud/sjalvvakt.py`, `cloud/github_app.py`, `cloud_runtime.py` and the escalation code in `worker_v1_2.py`; the alarms in migration 217 (`zeus_ddl_vakt`, `zeus_merge_vakt`) and any migration or setting that can disable them; and Zeus instructions and governing documents `docs/cloud/KONTEXT.md`, `AGENTS.md`, `docs/ZEUS-UPPDRAG.md`, `docs/zeus/UPPDRAG.md` and `docs/BESLUTSKO.md`). The decision queue only gets BK-B and BK-C questions. The transitional Claude operator role from 2026-11-05 is historical and superseded by the 2026-11-07 16:38 role decision; it grants Claude no standing merge or production assignment.

`docs/ZEUS-UPPDRAG.md` v1.2 is the governing owner mandate. B1–B12 are approved as of 2026-10-12, subject to the owner's production SQL condition: show exact SQL, test on a Supabase branch, dry run, then obtain explicit owner approval before any database change that removes or overwrites data (including DROP, DELETE, TRUNCATE and UPDATE without WHERE). This condition overrides any older deployment shortcut. Since 2026-10-19 (owner decision) a non-destructive migration that has been merged to main (by the owner, or as BK-A under `docs/zeus/AUTONOMI.md`), with green CI on the merged commit, may be installed without a new approval after a rolled-back production dry run with green self-tests, followed by apply_migration of the exact file, a sha256 check of the stored SQL, the self-tests and the security advisors; stop and ask on any failure or new advisor finding, never install in parallel with Codex, and report with a STATUS.json PR. See "Driftsättning av mergade migrationer" in `docs/ZEUS-UPPDRAG.md`. The mandate also overrides conflicting autonomous portfolio goals. `docs/ROADMAP.md` holds the phased build order and the security
charter. Security is the first requirement of every block, never an
afterthought. Read it before proposing or building new capability.

## Key facts

- `safety_v2.py` is the live safety gate (`safety_check_v2`). The v1 module `safety.py` and the other frozen v1.0/v1.1 files are checkpoints in `archive/v1.0-v1.1/` — history, not running code.
- `requirements-worker.txt` is the complete dependency list (supabase, anthropic, playwright). The old v1.0 environment, with its desktop-automation and OpenAI packages, is archived in `archive/v1.0-v1.1/requirements.txt`.
- Board OS charter (mandate, gates, caps, revenue ladder, Stripe): `docs/BOARD_OS.md`. The v1.0 audit is archived at `archive/v1.0-v1.1/HANDOFF.md`.
- Supabase control plane: project ref `zxxxmxrhvhxpvgqebqhb` (eu-north-1; dashboard name may show desktop-agent or Project Zeus); migrations in `supabase/migrations/`. RLS deny-by-default; service role key only on the Windows PC, only as an env var.
- Runtime artifacts (`screenshots/`, `logs/`, `browser-profile/`) and `.env` are git-ignored and must never be committed.
