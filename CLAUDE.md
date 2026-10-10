# Project Zeus — project instructions

Project Zeus is the project's name (formerly DesktopAgent). The frozen v1.0 files in `archive/v1.0-v1.1/` keep their internal DesktopAgent naming.

This is a PRIVATE project. Never copy any of its content into a public repository, and never into another project's repository.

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

- `safety_v2.py` is the live safety gate (`safety_check_v2`). The v1 module `safety.py` and the other frozen v1.0/v1.1 files are checkpoints in `archive/v1.0-v1.1/` — history, not running code.
- `requirements-worker.txt` is the complete dependency list (supabase, anthropic, playwright). The old v1.0 environment, with its desktop-automation and OpenAI packages, is archived in `archive/v1.0-v1.1/requirements.txt`.
- Board OS charter (mandate, gates, caps, revenue ladder, Stripe): `docs/BOARD_OS.md`. The v1.0 audit is archived at `archive/v1.0-v1.1/HANDOFF.md`.
- Supabase control plane: project ref `zxxxmxrhvhxpvgqebqhb` (eu-north-1; dashboard name may show desktop-agent or Project Zeus); migrations in `supabase/migrations/`. RLS deny-by-default; service role key only on the Windows PC, only as an env var.
- Runtime artifacts (`screenshots/`, `logs/`, `browser-profile/`) and `.env` are git-ignored and must never be committed.
