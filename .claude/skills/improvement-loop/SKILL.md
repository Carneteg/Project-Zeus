---
name: improvement-loop
description: Mandatory workflow for EVERY task in this repo — assignments, bug fixes, features, reviews, and questions about approach. BEFORE starting work, read docs/LESSONS.md, search docs/LESSONS-LOGG.md and check the skills in .claude/skills/ to pick the best approach. AFTER finishing, write new lessons to docs/LESSONS-LOGG.md, improve or create skills for recurring patterns, and commit. Trigger on every new task, no exceptions.
---

# Improvement loop

Every task in this repo runs through this loop. The goal: nothing learned is ever lost between sessions, and the approach to each task gets better over time.

## Before starting any task (mandatory)

1. Read `docs/LESSONS.md` in full: the binding working rules. Then search `docs/LESSONS-LOGG.md` for the files, migration numbers and tools the task touches. The log is experience, not rules; a dated entry never overrides `AGENTS.md`.
2. Check `.claude/skills/` for a skill matching the task type. If one exists, follow it.
3. State briefly (one or two sentences) which lessons/skills apply before acting.

## While working

- Follow `docs/LESSONS.md` exactly (complete files, checkpoints, secrets handling, privacy).
- When you hit something that contradicts a lesson, stop and tell the user rather than silently overriding it.

## After finishing any task (mandatory)

1. Ask: what did I learn that a future session must know? Candidates:
   - A mistake made and how it was caught.
   - A constraint discovered (tool limitation, permission gap, cost, naming requirement).
   - A decision the user made that should bind future work.
2. Append those to `docs/LESSONS-LOGG.md`, dated, at the end. Keep entries short and imperative ("Do X because Y"). Add a rule to `docs/LESSONS.md` only when it must bind every task, and keep that file under 10,000 characters. Never delete lessons from the log; mark them superseded instead. For a requested read-only review, write the lessons in the PR comment instead of editing files.
3. If the same kind of task has now occurred twice or more, create or improve a dedicated skill under `.claude/skills/<task-type>/SKILL.md` capturing the proven approach.
4. Commit the lesson/skill changes together with (or right after) the task's own commit, so the memory travels with the repo.

## Why this lives in the repo

Remote sessions run in ephemeral containers — `~/.claude` does not persist. The repo is the only durable memory. Skills and lessons committed here load automatically in every future session on this repo; anything not committed is forgotten.
