---
name: agent-samordning
description: Permanent coordination and model-routing loop for every non-trivial Project Zeus task with multiple independent workstreams, agents, models, or a separate review.
---

# Agent coordination

Follow `SAMORDNING-1`–`SAMORDNING-8` and `MODELLRUTT-1`–`MODELLRUTT-7` in
`docs/SAMARBETE.md`. Those contracts are authoritative; this skill is the
execution checklist.

Owner decision #681 and `docs/zeus/KVALITET.md` govern this checklist: AI review
is optional, internal verification is labelled internal, and evidence must match
the exact final head. Risk-based tests, blocking findings and owner-reserved
decisions remain mandatory; an unavailable AI reviewer is not a blocker.

## 1. Classify and split

1. Read current `main`, `docs/LESSONS.md`, `docs/OVERLAMNING.md` and the
   relevant tests and runbooks.
2. Split only independent work into parallel tasks. Keep dependent changes in
   order.
3. Record for every task: owner, candidate model, base SHA, allowed files and
   effects, acceptance, budget, dependencies and report point.
4. Assign one writer per file. A reviewer has read-only ownership until a
   recorded handoff.

## 2. Select model by evidence

Consider OpenAI/ChatGPT, Claude, Google Gemini, Mistral, Kimi/Moonshot and any
other connected model. A name, subscription or catalog entry is not
availability. Before selection verify:

- a callable and authenticated path;
- an applicable price snapshot and budget reservation before paid work;
- a return channel that can deliver a result, commit or review to the project
  lead.

Score each candidate for the exact task on capability match, probability of
solving the task, total expected cost including retries and review, response
time, and security/correctness/external-effect risk.

Route simple checks to a fast inexpensive model, bounded code to a strong code
model, architecture/security/root-cause work to the strongest verified
reasoning model within budget, and visual QA to a visually strong model. Pick a
separate builder and reviewer when a separate AI review is requested, preferably
using different verified agents or models. This does not add a general AI-ACK gate.

## 3. Dispatch and supervise

- Require a verified acknowledgement and evidence of actual activity before
  marking a task active.
- Continue other independent work while a task runs.
- Require each report to include concrete result, commit or diff, tests, CI,
  actual cost, blockers and recommended next action.
- Verify the evidence and immediately assign the next highest-priority
  unblocked task. Do not create empty polling work.

## 4. Review and failure handling

- Verify the complete diff and relevant risk-based evidence on the exact final
  head and require green mandatory checks with no blocking findings.
- Code, workflow, SQL and runtime changes follow #681. Medium risk adds functional
  tests and code analysis; high risk adds security and negative tests with a
  documented risk; critical risk also requires real isolated testing, a working
  rollback path and an explicit owner decision before execution.
- AI review is optional. When requested, assign it separately from the builder
  and keep it read-only. Internal verification is never an independent AI-ACK.
  Missing AI review does not waive any test, version, security or owner gate.
- On failure, preserve the evidence, reclassify the problem and choose another
  model or strategy. Never blindly rerun.
- Recheck price and reservation before every new paid attempt. Unknown price,
  missing report path, conflicting ownership or uncertain external effect is a
  fail-closed stop for that task, not for unrelated safe work.

This skill authorizes no merge, deployment, secret access, purchase or budget
increase.
