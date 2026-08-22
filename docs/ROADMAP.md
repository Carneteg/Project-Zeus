# Project Zeus — vision, roadmap & security charter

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
   into `docs/LESSONS.md` so the next block starts safer.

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
- **Phase 5 — Research & content assistant** (next, GREEN): analyze the owner's
  accounts/niche, research what works, produce strategy and drafts. No
  automated posting — drafts and plans the owner acts on. Safe, high value.
- **Phase 6 — Connected services, one at a time** (YELLOW): official APIs
  (e.g. a scheduler Meta allows, Google, etc.), least-scope tokens, per-action
  approval. Never scraping/automation that risks bans.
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
