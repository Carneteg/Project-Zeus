# Project Zeus — project instructions

> Aktiv bemanning från 2026-11-22 följer [kanon i AGENTS.md](AGENTS.md). Codex samordnar. Claude, Kimi och Gemini är pausade.

**Gällande ordning från 2026-11-17:** avsnittet "Gällande ordning från 2026-11-17 (läs först)" i [`AGENTS.md`](AGENTS.md) gäller även Claude Code och går före äldre text här. Rolltexterna nedan (Codex samordnar 2026-11-07, Codex är ute 2026-11-16) är historik. Säkerhets-, budget-, mandat- och driftgrindar består.

**Ägarbeslut 2026-11-10, roller och definition av klart:** Läs [`docs/zeus/ROLLER.md`](docs/zeus/ROLLER.md) före varje uppdrag. Den anger vilken roll du har just nu (koordinator, byggare eller granskare), vad rollen får och inte får göra, och när ett uppdrag räknas som klart. Har du ingen roll i bemanningstabellen: bygg, granska eller merga inget. Avsluta varje svar med `Klart.` eller `Inte klart: <vad> – <vem> – <vad Tobias ska göra>`.

**Ägarbeslut 2026-11-10, slutför uppdraget först:** Ett påbörjat uppdrag slutförs till sin slutpunkt (levererat, verifierat och kvitterat i #143) eller till en redovisad blockerare. Kommer Tobias med en ny idé, ett nytt önskemål eller en ny uppgift under tiden: börja inte på det. Lägg in det i [`docs/zeus/IDEKO.md`](docs/zeus/IDEKO.md) och svara kort att det ligger på idékön och att du fortsätter med det pågående uppdraget. Undantag endast när Tobias uttryckligen skriver "avbryt", "pausa" eller "prioritera om", eller när det nya visar att det pågående uppdraget är farligt, felaktigt eller blockerat. När uppdraget är klart: redovisa väntande punkter i idékön och föreslå ordning; starta ingen punkt utan Tobias ja. Fullständig regel i `docs/zeus/IDEKO.md`.

**Ägarbeslut 2026-11-09, #681:** [Riskbaserad kvalitetsmodell](docs/zeus/KVALITET.md) ersätter alla generella krav på oberoende AI-ACK i detta dokument och äldre rutiner. AI-granskning är frivillig; intern verifiering redovisas som intern. Exakt kodversion, relevanta tester, blockerande säkerhetsfynd och befintliga säkerhets-, mandat-, budget- och ägargrindar består. Historiska pass nedan bevaras som historik. Kritisk kvalitetsrisk kräver isolerat prov, återställning och uttryckligt ägarbeslut.

Project Zeus is the project's name (formerly DesktopAgent). The frozen v1.0 files in `archive/v1.0-v1.1/` keep their internal DesktopAgent naming.

## The current plan — read before every new job

*Historical since 2026-11-17: the reading order, the plan and the roles are in `AGENTS.md`, "Gällande ordning"; the current state is in `docs/zeus/KEDJELAGE.md`.* **Read [`docs/zeus/LAGE.md`](docs/zeus/LAGE.md) before starting any new job (owner decision, 2026-11-07).** It is the shared, current plan: what is live, what is merged but not live, what waits on whom, and the next steps. Codex updates it in a PR at every milestone so it is always the correct one. Where it disagrees with `STATUS.json` or the database, they win and the file is corrected. **The plan is information, not an assignment (owner decision, 2026-11-07):** no model or assistant acts on it (builds, reviews, merges, deploys or changes anything) without approval from Zeus's coordinator (Codex under the permanent owner decision of 2026-11-07 16:38, see `docs/OVERLAMNING.md`). Work starts only from an assignment the coordinator gave; an order or task already in Zeus's queue counts as approved, the plan itself never does. Propose instead of acting.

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
- **Historical since 2026-11-17 (roles now in `AGENTS.md`, "Gällande ordning"): owner decision 2026-11-16 (replaces the 2026-11-07 Codex assignment below):** Codex is out of the loop. Claude Code builds, coordinates, owns the queue, merges and deploys as described in `docs/SAMARBETE.md` ("Ägarbeslut 2026-11-16") and `docs/zeus/ROLLER.md`. Every larger change is reviewed on its exact head by a separate Claude reviewer without the builder's context before Claude merges; the builder never reviews its own change. Owner-reserved approvals (destructive SQL, the remaining C-list, secrets, budget caps, emergency stop) still need Tobias.
- **Historical: Codex permanently coordinates and builds Zeus (owner decision, 2026-11-07 16:38).** Codex owns the queue and assigns bounded scopes with one writer per file. Other models receive work after the invocation path, price, budget/reservation and acknowledgement are verified under MODELLRUTT/SAMORDNING. Claude performs read-only reviews when requested, with no standing build, merge or production assignment. Quality follows #681: AI review is optional, internal verification is labelled internal, and exact-version tests, blocking findings and owner-reserved decisions remain binding. Roles and the pass log: `docs/SAMARBETE.md`.
- **GitHub `main` and Supabase `zxxxmxrhvhxpvgqebqhb` are the only source of truth.** Nothing in a chat, a Site or a local copy overrides them.
- **One executor only.** The cloud executor (172) is the only executor; the PC worker and its launchers were removed on 2026-10-29. Never run a local worker against production while `exekverare.molnet` is on. Two executors on one queue is the failure c7d65f2 fixed for one machine.
- **No service_role in any web page.** Caps and gates stay database triggers, never page logic.

## Handoffs and review (owner decision, 2026-10-18, revised 2026-10-30)

**Read `README.md` first, every session, and update it in the same PR as any change that alters what runs, what exists or how to start it (owner decision, 2026-10-30).** A change that leaves the README describing something that no longer exists is not finished.

Read `docs/OVERLAMNING.md` at the start of every session and after every push. Act only on currently assigned scopes; historical handoff tables do not restart completed work. Its five rules bind every assistant working here:

1. **What runs is what is on main.** The Kommandobrygga is published only from main, the worker runs main, and migrations in production are listed in `STATUS.json`.
2. **Handoffs are written in `docs/OVERLAMNING.md`**, not only in chat. A handoff that exists only as text for Tobias to paste does not count.
3. **A change the coordinator has asked for, or that the coordinator owns, is recorded in `docs/OVERLAMNING.md` or on the PR**, with the coordinator's answer before merge. Codex coordinates and may build. Each file has one assigned writer; a requested read-only reviewer leaves the reviewed head unchanged.
4. **Before reporting "done", check `zeus_driftstatus()`**, including the worker's actual commit and the migrations. A delivery the running worker cannot execute is not done. The cloud run installs `requirements-cloud.txt` (pinned with hashes) on every run, so a new dependency must be added there with its hash; it needs no action from Tobias.
5. **main is protected (2026-10-18).** Every change goes through a PR from a branch. The branch must be up to date and four CI checks must pass. There are no admin bypasses and no force pushes. No GitHub approval is required, because both assistants use the owner's account, so the coordinator's review is recorded in `OVERLAMNING.md` or on the PR. Never push directly to main.

## Mandatory improvement loop

Before starting ANY task in this repo, invoke the `improvement-loop` skill (`.claude/skills/improvement-loop/SKILL.md`):

For a requested read-only review, record the pass, lessons and evidence in the PR comment instead of
editing or committing files, including when a skill asks for memory changes. Codex reads new review
comments each pass and preserves relevant lessons with PR/comment/head sources in `docs/LESSONS.md`
in the next writing pass. Until then, record pending follow-up in #143 with owner and next action.
Coordination passes without file changes also report their actual decisions, evidence and next step there.

1. Read `docs/LESSONS.md` — binding working rules and accumulated project memory.
2. Check `.claude/skills/` for a skill matching the task type and follow it.
3. After finishing: append new lessons to `docs/LESSONS.md`, improve/create skills for recurring task types, and commit so the memory persists.

## Permanent agent coordination (owner decision, 2026-10-26)

For every non-trivial task, invoke `.claude/skills/agent-samordning/SKILL.md`
and follow the shared contracts `SAMORDNING-1`–`SAMORDNING-8` and
`MODELLRUTT-1`–`MODELLRUTT-7` in `docs/SAMARBETE.md`. An assigned model is active only
after a verified acknowledgement and actual commit, review or result. A queued
request, model name or subscription is not execution evidence. One writer owns
each file. Merge or runtime requires risk-based verification of the exact head
under #681, green required checks and the existing owner/production gates.
Historical (2026-11-07; roles since 2026-11-17 in `AGENTS.md`): Codex permanently coordinates and builds; Claude performs bounded read-only
reviews when requested. Internal verification is not independent review. Model roles (when, how and why each
provider is used, including DeepSeek, Xiaomi MiMo and the Qodo test worker) are
in `docs/specs/MODELLROLLER.md`: never send keys or customer data to a model;
running outside the EU is allowed except class `las-stor` (Vertex AI EU only);
a separately requested reviewer is not the builder. Failed work is reclassified and rerouted;
it is never blindly rerun.

## External APIs and research sources (owner decision, 2026-10-19)

When a task needs data or an external service that Zeus does not already have, use the `api-katalog` skill (`.claude/skills/api-katalog/SKILL.md`). It registers API-mega-list as a secondary discovery source, never a recommendation, and sets the order: need, at most three candidates, official docs and cost cap, small trial within the existing budget, integration only via its own PR. Budget and mandate gates are unchanged.

## Governing document

**Autonomy rule (owner decision 2026-11-05): `docs/zeus/AUTONOMI.md` overrides every document below where they conflict.** BK-A ("Själv": internal decisions within the caps, including merge and runtime of non-destructive changes, non-destructive SQL, flags and settings outside BK-C, Vercel builds of Zeus own pages, and starting or stopping internal projects) is decided by Zeus, logged in `zeus_sjalvandring` and reversible. BK-B ("Första gången": the first time per project and category that something involves other people, including the first public publication) needs the owner's yes. BK-C ("Alltid människa": keys and accounts, destructive SQL as defined by the SQL condition, money leaving the owner's account (payouts, refunds, transfers, bookkeeping), changing loop protection, the rate alert or the per-run cap, legal matters beyond agreements, the emergency stop, raising the 2 500 kr total cap for projects) always needs a human. Zeus own cell has no money cap (owner decision 2026-11-05, implemented in migration 235); loop protection, the rate alert and the emergency stop remain. A BK-A merge requires green CI and risk-based quality evidence under #681 on the exact head, no blocking findings, no F36 safety-rule hit and no file in the C-list of `docs/zeus/AUTONOMI.md` (among others `.github/workflows/`, `docs/zeus/AUTONOMI.md`, `CLAUDE.md`, `.claude/`, `docs/SAMARBETE.md`, rights/budget/security contracts and migrations and settings touching budget locks, caps, F36, the emergency stop, owner locks, RLS/auth, loop protection (`bygge.zeus_samma_fel_max`), the rate alert (`zeus.takt_larm_sek_per_timme`) or the per-run cap; the gate code `scripts/merge_vakt.py`, `scripts/agarbeslut_verkstall.py`, `cloud/sjalvbygge.py`, `cloud/sjalvvakt.py`, `cloud/github_app.py`, `cloud_runtime.py` and the escalation code in `worker_v1_2.py`; the alarms in migration 217 (`zeus_ddl_vakt`, `zeus_merge_vakt`) and any migration or setting that can disable them; and Zeus instructions and governing documents `docs/cloud/KONTEXT.md`, `AGENTS.md`, `docs/ZEUS-UPPDRAG.md`, `docs/zeus/UPPDRAG.md` and `docs/BESLUTSKO.md`). The decision queue only gets BK-B and BK-C questions. Codex coordinates execution only within the currently valid mandate. Historical transitional Claude roles grant no standing assignment; BK-B/BK-C and production gates remain binding.

`docs/ZEUS-UPPDRAG.md` v1.2 is the governing owner mandate. B1–B12 are approved as of 2026-10-12, subject to the owner's production SQL condition: show exact SQL, test on a Supabase branch, dry run, then obtain explicit owner approval before any database change that removes or overwrites data (including DROP, DELETE, TRUNCATE and UPDATE without WHERE). This condition overrides any older deployment shortcut. Since 2026-10-19 (owner decision) a non-destructive migration that has been merged to main (by the owner, or as BK-A under `docs/zeus/AUTONOMI.md`), with green CI on the merged commit, may be installed without a new approval after a rolled-back production dry run with green self-tests, followed by apply_migration of the exact file, a sha256 check of the stored SQL, the self-tests and the security advisors; stop and ask on any failure or new advisor finding, never install in parallel with Codex, and report with a STATUS.json PR. See "Driftsättning av mergade migrationer" in `docs/ZEUS-UPPDRAG.md`. The mandate also overrides conflicting autonomous portfolio goals. `docs/ROADMAP.md` holds the phased build order and the security
charter. Security is the first requirement of every block, never an
afterthought. Read it before proposing or building new capability.

## Key facts

- `safety_v2.py` is the live safety gate (`safety_check_v2`). The v1 module `safety.py` and the other frozen v1.0/v1.1 files are checkpoints in `archive/v1.0-v1.1/` — history, not running code.
- `requirements-worker.txt` is the complete dependency list (supabase, anthropic, playwright). The old v1.0 environment, with its desktop-automation and OpenAI packages, is archived in `archive/v1.0-v1.1/requirements.txt`.
- Board OS charter (mandate, gates, caps, revenue ladder, Stripe): `docs/BOARD_OS.md`. The v1.0 audit is archived at `archive/v1.0-v1.1/HANDOFF.md`.
- Supabase control plane: project ref `zxxxmxrhvhxpvgqebqhb` (eu-north-1; dashboard name may show desktop-agent or Project Zeus); migrations in `supabase/migrations/`. RLS deny-by-default; service role key only on the Windows PC, only as an env var.
- Runtime artifacts (`screenshots/`, `logs/`, `browser-profile/`) and `.env` are git-ignored and must never be committed.
