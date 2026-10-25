# Kimi analysis via Vaxeln: offline preparation

Status: implemented offline candidate, not a production connection. Owner
approved specifying the connection and testing simulated replies, 2026-10-25.
Base: main 9daae21a329305f974d24ef5be27aac0f37507ba.

## Decision

Keep managed Kimi Claw/Kain unchanged. Route future model-only analysis via
the existing Vaxeln, Vault, central reservation and logging. Do not introduce
a second budget ledger, queue, direct Python HTTP client or provider key copy.
This supersedes the investigation's suggestion of a standalone direct client:
LESSONS 2026-10-24 already requires the existing model gateway.

The implemented cloud/kimi_analysis.py builds existing Vaxeln v2 requests and
an offline candidate for its provider-body translation. No HTTP transport is
implemented or invoked. run_live always raises; neither environment variables
nor an enabled argument can activate it. Nothing is registered with the worker.
This module does not repair or activate the dormant OpenClaw swarm runner.

## Implemented and testable without spending

- Strict matching project/task identifiers on supplied context. No shared
  transcript or global report cache. Specialists receive only the brief;
  synthesis receives only this run's specialist reports.
- Fixed analysis roles; no tools in the Vaxeln request. Candidate Kimi body
  contains tool_choice=none, stream=false and max_completion_tokens=2048.
- Existing request schema v2, stable payload-bound idempotency key, distinct
  key per attempt, and at most two attempts per specialist and synthesis.
- Integer ore budget up to 3980. Synthetic reservation covers all planned
  passes and both attempts before the first simulated dispatch.
- Known billable invalid answers consume cost and attempts. Unknown outcomes,
  missing cost, exception or over-bound cost retain the unaccounted reservation
  and stop. Unavailable provider stops without a fallback call.
- Stop check before every pass/attempt; unavailable stop state fails closed.
- Results explicitly synthetic=true and live_delivery=false. Error text and
  sensitive context are absent from repr/result diagnostics.

Simulation callbacks are trusted test fixtures, not a sandbox. Matching labels
cannot prove that the brief came from authorized rows. There is no persistent
reservation, concurrency guarantee, crash recovery or cost settlement here.
The per-attempt amounts are test inputs, NOT researched Kimi prices.

## Required production contract (not implemented in this PR)

| Boundary | Required evidence before activation |
| --- | --- |
| Context | Trusted DB read binds owner/workspace/project/task, revision and allowed documents; no caller-authored scope labels as authority. |
| Routing | Vaxeln v2 selects model itself. Add a reviewed server-controlled analysis profile pinned to the verified model; do not smuggle model fields into v2 or change global routing for this pilot. |
| Tools | Server enforces analysis-only policy and rejects tool output; prompt text is not a permission boundary. |
| Budget | Reuse central reservation atomically for the entire run, all attempts and synthesis; count existing pending/unknown spend. No Python-only financial gate. |
| Pricing | Verify exact model, input/output/thinking/cache-write/cache-read components, tokenizer bounds, currency conversion and applicable taxes before reservation. |
| External cap | Soft project limits and estimated token costs are not an external hard cap. Current 39.80 SEK ceiling is unchanged; missing required guarantee keeps live blocked. |
| Attempts | Persistent intent + lease/fence before dispatch; count provider attempts, including internal gateway fallbacks. Maximum two, not two calls each containing extra retries. |
| Unknown | Persist unknown cost on timeout/crash/lost acknowledgement; no automatic release/retry. Reconcile against provider evidence first. |
| Completion | Validate response, usage and evidence; store project-bound result and accounting separately. A usage object is not a verified monetary receipt. |
| Activation | Review exact code, green CI, DB isolation/concurrency tests, deployed version check and then an explicitly bounded live proof. |

## Sources checked 2026-10-25

- https://platform.kimi.ai/docs/api/chat
  documents max_completion_tokens; max_tokens is deprecated.
- https://platform.kimi.ai/docs/guide/use-kimi-in-openclaw
  still uses maxTokensField=max_tokens in its compatibility example. Verify
  the actual selected model/API contract, not just copy either example.
- https://docs.openclaw.ai/gateway/openai-http-api
  operator-level shared bearer and the same agent/tool path as Gateway;
  endpoint support on managed 2026.14 has not been established.
- https://docs.openclaw.ai/cli/agent
  ambiguous transport loss must not cause blind retries.

Native Kimi Swarm is not established by these docs or by sequential role
prompting. This capability is named Kimi analysis, not native Swarm.

## Verification

Run: python3 -m unittest cloud.test_kimi_analysis -v
The existing mandatory cloud discovery in .github/workflows/kontrakt.yml
includes this suite; jsonschema is already installed by that workflow.
No new runtime dependency, migration, key, production state or paid model
test is part of this change. Full CI is distinct from local offline tests.

Local result: 17/17 tests passed. Removing scope, budget or two-attempt
stop guards was detected by focused regression tests. This is offline evidence.
