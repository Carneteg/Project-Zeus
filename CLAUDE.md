# Project Zeus — project instructions

Project Zeus is the project's name (formerly DesktopAgent). The frozen v1.0 agent files keep their internal DesktopAgent naming.

This is a PRIVATE project. Never copy any of its content into a public repository (Carneteg/cc-dashboard is public).

## Mandatory improvement loop

Before starting ANY task in this repo, invoke the `improvement-loop` skill (`.claude/skills/improvement-loop/SKILL.md`):

1. Read `docs/LESSONS.md` — binding working rules and accumulated project memory.
2. Check `.claude/skills/` for a skill matching the task type and follow it.
3. After finishing: append new lessons to `docs/LESSONS.md`, improve/create skills for recurring task types, and commit so the memory persists.

## Governing document

`docs/ROADMAP.md` holds the vision, the phased build order, and the security
charter. Security is the first requirement of every block, never an
afterthought. Read it before proposing or building new capability.

## Key facts

- `safety.py` is the safety module the agent imports; versioned snapshots live in `archive/`.
- `requirements.txt` is the frozen v1.0 environment — do not clean up its pins. Worker deps: `requirements-worker.txt`.
- Architecture, gap analysis, and security posture: `docs/HANDOFF.md`.
- Supabase control plane: project ref `zxxxmxrhvhxpvgqebqhb` (eu-north-1; dashboard name may show desktop-agent or Project Zeus); migrations in `supabase/migrations/`. RLS deny-by-default; service role key only on the Windows PC, only as an env var.
- Runtime artifacts (`screenshots/`, `logs/`, `browser-profile/`) and `.env` are git-ignored and must never be committed.
