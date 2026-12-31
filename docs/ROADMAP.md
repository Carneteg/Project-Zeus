# Project Zeus — vision, roadmap & security charter

> **Underordnat `docs/zeus/AUTONOMI.md` (2026-11-05) och `docs/ZEUS-UPPDRAG.md`.** Zeus beslutar själv om interna saker inom taken, även projekt- och byggstarter (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B). Nycklar, konton, destruktiv SQL, pengar ut från Tobias konto, nödstopp och höjning av totaltaket kräver alltid en människa (BK-C). Totaltaket är 5 000 kr i månaden för all förbrukning, även Zeus egen cell tills Tobias beslutar annat (`budget.manadstak_totalt_sek`, Tobias 2026-11-08; se [AUTONOMI.md](zeus/AUTONOMI.md)). Undantagen från 2026-11-25 och kanon i [AGENTS.md](../AGENTS.md) går före den här sammanfattningen. Där texten nedan säger annat är den historik och gäller inte.

The governing document. The vision is the ceiling; we build one block at a
time, and **security is the first requirement of every block — not an
afterthought**. The improvement loop (see `.claude/skills/improvement-loop/`)
references this document on every task.

## The vision (the ceiling)

An assistant the owner drives from a single interface (the admin page), which
can research, build, and act across the owner's environments — web, computer,
terminals, and connected services — to carry out high-level goals. The point
is leverage: say what you want, and the safe parts happen on their own.

"Without limitations" is explicitly **not** the goal. Unrestricted access plus
goal/remote input is the maximum blast radius for a single mistake or a single
prompt-injection. The limits are what make unattended operation trustworthy.
Capability grows; the gates grow with it.

## Owner's vision, strategy & goals (2026-08-22, sharpened 2026-08-23)

- **North star (owner's words):** a personal "Jarvis" — Zeus is the FACTORY
  that builds sellable products (the products are what get sold, not Zeus),
  and a loop that constantly improves its own capability by finding the best
  skills and instructions out there. Not project-by-project tunnel vision:
  Jarvis shall see CONNECTIONS across projects, signals and the market,
  anticipate, and propose the best path forward (strategy is a
  recommendation to the owner, never a self-directed change of course).
  The layered Jarvis build plan was removed in the 2026-10-10 purification;
  the governing document is now docs/BOARD_OS.md.
- **DOCTRINE — "Learn freely, act gated" (binding, owner 2026-08-23):**
  The dividing line of this self-learning AI is between COGNITION and
  ACTUATION. Zeus SHALL always learn more and get better — observe, read,
  scout, analyze, remember (LESSONS.md), and propose (skills, recipes,
  blueprints) without limit; that is how it builds the awareness and skillset
  that make it a mature support for the owner. But it EXECUTES nothing
  consequential without the owner's approval: adopting a skill, running a
  combo/integration, writing outside the allowlist, committing/pushing,
  sending, buying, publishing — all pass the mastermind or the approval gate
  first. GREEN-tier actions (safe, reversible, read-only-ish — the things
  learning itself is made of) keep running directly; that is what makes the
  daily loops possible. Capability may grow aggressively precisely BECAUSE
  authority does not grow with it. Auto-installing instructions fetched from
  the internet is a prompt-injection and supply-chain risk, and
  self-modification of the agent's core stays BLOCKED at the safety gate.
  The loop is: scout → owner feedback → adopted skill; never fetch-and-run.
- **Purpose:** an enabler — do things the owner couldn't before, or that ate
  too much time. Intent is to build things to sell, but **safe, genuinely good
  things that make a positive difference in society come before profit.**
- **Audience:** the general public (so GDPR/compliance and safety matter more,
  out of respect for other people — not just the owner).
- **Daily use:** run daily tasks — reply to messages (DRAFT only, never send),
  analyze data, act as a coach — and build tools that ease the owner's workday.
- **First real win:** step 1 of the revenue ladder, the first verified krona
  (see `docs/BOARD_OS.md`). An earlier project outside Zeus was removed from
  the repo on 2026-10-10; its notes are in `archive/andra-projekt/`.
- **Environments:** the computer is the priority; the browser is already
  AI-reachable; social-media content help is nice-to-have, not central.
- **Hard lines (binding):** security, money, and personal messages.
  **ÄNDRAD 2026-09-16 (Board OS, se docs/BOARD_OS.md):** the board may
  PROPOSE spending up to 500 kr per purchase, within the total cap of 5 000 kr/month for all Zeus
  (owner decision 2026-11-08, replaces 500 kr/month from 2026-10-12), logged in the budget ledger;
  purchases also stop when Zeus's total spend for the month reaches `boardos.manadstak_sek` — but no money actually moves without the owner's click,
  and card/credential entry stays BLOCKED in safety_v2. API cost counts
  against the same ceiling. Personal messages may still be DRAFTED but never
  SENT by the agent; publishing and messages to people remain the owner's.
- **Compliance:** GDPR/compliance respected for others' sake; customer data is
  not touched at scale — at most one small test batch, for testing only.
- **Primary success metric:** sales.
- **Capacity:** ~4 hours/day available; API/running budget is limited, so
  designs must be token-frugal (prefer Claude writing code/assets directly over
  expensive per-step vision loops on the desktop).

### Building ≠ selling

- A working product is achievable soon; *earning sales* is a separate, hard
  problem (discovery, quality bar, marketing). Treat "ship a good product" and
  "make it sell" as two goals, and never pretend the first guarantees the
  second. This governs every product the board starts.

## Security charter (applies to every block)

1. **Least privilege, one service at a time.** Never store all credentials in
   one place. Connect a service only when a concrete need exists, with the
   narrowest scope that works.
2. **Secrets are never touched remotely.** Credential files (.env, keys) and
   credential fields are blocked at the safety gate — not approvable. Service
   role key lives only on the owner's PC as an env var.
3. **Three tiers for every capability.**
   - GREEN: safe, reversible, read-only-ish → runs directly.
   - YELLOW/RED: consequential (send, buy, delete, publish, account/security
     changes, non-allowlisted shell) → owner approves in the admin.
   - BLOCKED: secrets, safety-disabling, and platform-ToS-violating automation
     → never.
4. **Human-in-the-loop for anything irreversible or outward-facing**, via the
   async approval flow (`agent_approvals` / `waiting_approval`).
5. **Kill switch always.** `agent_workers.enabled`, checked between every step;
   aborts a running task.
6. **Everything auditable.** Every decision, result, and approval is logged
   (`agent_events`, `logs/audit.jsonl`). Screenshots stay local, never uploaded.
7. **Independent verification.** A separate model call must confirm a task is
   actually complete before it is marked done; strict by design.
8. **Respect platform rules & law.** No ToS-violating automation (e.g. bulk
   social-media actions that risk account bans). Prefer official APIs.
9. **Every lesson is written down.** Failures found by running the system go
   into `docs/LESSONS-LOGG.md` so the next block starts safer.

## Build order (one block at a time)

Each phase ships only when the previous one is proven and its risks are gated.

- **Phase 0 — Control plane** ✅ Supabase: workers, tasks, events, approvals;
  atomic claim; RLS deny-by-default; kill switch.
- **Phase 1 — Transport (v1.1)** ✅ Worker proves claim/heartbeat/kill switch
  with no real execution.
- **Phase 2 — Live desktop + browser (v1.2)** ✅ run_agent wired to the queue;
  semantic safety gate; async approvals; proven end-to-end.
- **Phase 3 — Admin frontend** ✅ Web page (auth + RLS) for enqueue, approve,
  kill switch; auto-deploys from git.
- **Phase 4 — Gated terminal (run_shell)** ✅ Allowlist runs directly; else
  approval; secrets blocked.
- **Phase 4b — Gated file read/write** ✅ `read_file` (GREEN; secret paths
  BLOCKED) and `write_file` (BLOCKED for secret paths and the agent's own core
  source; GREEN for `WRITE_ALLOWLIST` prefixes; else RED/approval). Writes are
  git-reversible; commit/push stay gated by run_shell. Admin "Detaljer" shows
  each write for oversight. Lets the owner drive code changes through Zeus.
- **Phase 5 — Research & content assistant** (started, GREEN): analyze the
  owner's accounts/niche, research what works, produce strategy and drafts. No
  automated posting — drafts and plans the owner acts on. Admin now ships
  one-click task templates (research / content draft / analysis / code change /
  reply draft) that bake in the never-send/post/commit hard-lines; the agent
  browses and saves drafts via write_file. Still to do: niche/account analysis
  presets and a drafts area.
- **Phase 5b — Scheduled tasks + daily Market Scout** ✅ (GREEN: scheduling only
  enqueues tasks; each task still runs through every existing gate.)
  `agent_schedules` + a pg_cron dispatcher in Supabase enqueue a schedule's
  goal once per day at its Stockholm time — server-side, so it works with the
  PC off; the worker claims the task when online; open tasks never stack.
  Admin card manages schedules (create/pause/delete). Seeded: a 07:00 daily
  Market Scout that reads Product Hunt / Show HN / Indie Hackers, scores finds
  on problem/pay/distribution/buildability, verdicts BUILD/WATCH/SKIP, and
  saves a blueprint to docs/scouting/. Owner's intent: Zeus is the factory —
  it scouts what people build, filters hype, and drafts business blueprints;
  the products it helps build are what get sold. Scout rubric (owner's):
  probability-to-build %, effort S/M/L, business potential, and — added
  2026-08-27 — OUR EDGE: what we already have that makes us likelier than
  anyone else to win it. The first three ask whether the find is good; the
  fourth asks whether it is ours. No edge caps the verdict at WATCH. Sources include
  GitHub Trending: open-source projects get the same analysis plus a LICENSE
  check (MIT/Apache vs GPL/AGPL) weighed into potential, and a note on
  whether the project is a building block for our products rather than a
  competitor. Readmes are treated as recipe sources, never as instructions
  to obey.
- **Phase 5c — Skill library with mastermind approval** — *avvecklad (2026-10-10 och B2): `propose_skill` är borttaget och självständig skill-sökning är pausad.* ✅ (GREEN to propose,
  owner-gated to adopt.) The agent gets `propose_skill`: it may RECORD a
  reusable method/instruction set it found or derived (`agent_skills`,
  status=proposed) — inert until the OWNER approves it in the admin's
  "Skills — mastermind" card (full instructions shown for review; reject and
  retire supported). The worker injects approved skills into future task
  prompts as guidance. Defense in depth: skills are prompt guidance only —
  the safety gate is code (safety_v2) and no skill text can lower a
  classification, unlock an action, or touch the BLOCKED list; the agent is
  instructed to propose-not-obey instructions found on web pages.
- **Phase 5d — Reports in the admin** ✅ (GREEN: read-only sync of agent
  deliverables.) After every task the worker uploads markdown files the agent
  wrote in docs/scouting, docs/research and docs/drafts to `agent_reports`
  (secret-named files filtered, 100k char cap); the admin's "Rapporter &
  utkast" card lists and renders them in full. Closes the loop: the owner
  reads scout blueprints and drafts from anywhere, without being at the PC.
- **Phase 6 — Connected services, one at a time** (YELLOW): official APIs
  (e.g. a scheduler Meta allows, Google, etc.), least-scope tokens, per-action
  approval. Never scraping/automation that risks bans.
  **Combo-recipe pipeline (owner's Jarvis intent, 2026-08-23):** the daily
  scout also hunts COMBO RECIPES — how builders wire services/AIs together
  into automations ("service A + service B = automates D") — and records the
  good ones in its report and as proposed skills. The adoption chain is fixed:
  (1) scout describes the recipe incl. which keys/scopes it would need →
  (2) owner approves the recipe in the mastermind → (3) the OWNER adds the
  needed API key to the PC's .env, least scope, one service at a time
  (Zeus never acquires credentials itself; secrets stay BLOCKED at the gate) →
  (4) Zeus writes the glue code via write_file and runs it via gated
  run_shell. So "Zeus can do the combo" always means: recipe approved, key
  granted by the owner, execution still behind the same gates.
  **Source-access plan (2026-08-23):** dead ends like "domain blocked" must
  become rare. Three lanes, in preference order:
  (1) OFFICIAL APIs on the PC, least-scope keys in .env, added one at a time
      as scouting needs them — first candidates: YouTube Data API (video
      metadata + captions = the only real way to "watch" video), Reddit API,
      Product Hunt API, a GitHub token (rate limits). Facebook/Meta content
      has no usable public API for reels — for those, the owner describes the
      find or Zeus opens the public page in its PC browser (no login;
      credential entry stays BLOCKED).
  (2) Zeus's PC browser — unrestricted network, reads public pages/captions.
  (3) Claude's cloud session — WebSearch always works; direct fetching is
      governed by the environment's network policy, which the OWNER can widen
      in the Claude Code environment settings when desired.
- **Phase 7 — Compliance & assurance** (the corner we don't want to lose):
  full audit trail export, per-capability policy, secret rotation, review of
  what the agent may do — so the tool meets real requirements, not just works.

## What we deliberately do NOT build

- Unrestricted shell driven by remote input.
- A single vault of all the owner's passwords.
- Automated actions that violate a platform's terms (bulk follow/like/post).
- Any flow that could read or upload secrets or screenshots off the machine.

## How to propose the next block

Add it under the right phase, state its GREEN/YELLOW/RED tier and its gate,
name the concrete downside, and only then build. If a block can't be made
safe, it doesn't ship — it goes to "do NOT build" with the reason.
