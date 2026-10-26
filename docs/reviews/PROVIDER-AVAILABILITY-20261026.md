# Truthful provider availability — draft candidate

Builder: Codex/ChatGPT (`provider_truthful_availability`). Base: `c3e132cafce32ac4739fd6320c380a5b798e21dc` on main. Scope: provider contract, pure availability policy, Växeln's opt-in filter, offline report and focused regression tests. Acceptance: catalog entries and local tests never establish live availability; enforcement denies incomplete evidence before secrets/reservations; existing shadow traffic and central budget/accounting stay intact. External provider cost: 0 SEK; no live calls, secret reads, production apply or merge authorized/performed.

## Classification

`node --experimental-strip-types scripts/provider_availability.mjs` emits an offline JSON report. It reads the checked-in catalog only; it does not report current production state. `kan_anropas_av_vaxeln` is retained as a compatibility flag for implemented adapters. It never grants live availability.

| Provider/executor | Catalogued provider | Implemented in ordinary Växeln | Local adapter tests | Live verified in this evidence set | Path |
|---|---|---|---|---|---|
| Anthropic / Claude API | yes | yes | yes | no | Växeln |
| Gemini Vertex EU | yes | yes | yes | no | Växeln, EU OAuth |
| Mistral | yes | yes | yes | no | Växeln |
| Moonshot / Kimi API | yes | yes | yes | no | Växeln, pinned Moonshot endpoint |
| OpenAI | yes | no | no | no | Catalog only |
| Gemini AI Studio | yes | no | no | no | Catalog only |
| DeepInfra | yes | no | no | no | Catalog only |
| Nebius | yes | no | no | no | Catalog only |
| Jev / TypeSafe | yes | no | no | no | Separate owner trial; paused policy remains |
| Kain / OpenClaw | no | no | no ordinary provider adapter | no | Separate gateway/poller/runner |

Implementation and adapter tests are evidenced by `supabase/functions/vaxel/contract.ts`, `vaxel_test.ts`, `vertex_test.ts` and the offline HTTP/accounting tests. No versions-bound terminal live receipt was supplied or found in the inspected repository evidence. This does not assert that a provider has never worked. Claude subscription sessions are separate from Anthropic's API; host subscriptions, saved keys and Kain pulses are not provider receipts.

## Deployment-safe policy and activation boundary

The new setting is `vaxel.availability.v1`. Absence means **shadow**: current routing and all current database gates run as before, without extra receipt reads. An explicit valid `mode: shadow` behaves the same. The static report/recommendation helper is strict in either mode and never recommends a catalog-only or unverified provider.

An explicitly installed policy must have `policy_version: 1`, `adapter_revision: vaxel-availability-1`, `mode: shadow|enforce` and an `attestations` array. Enforcement additionally requires a positive integer `generation`, incremented on every policy/attestation revision. Unknown or malformed configured policies fail closed. No setting, attestations or activation migration is installed by this PR. **Runtime enforcement remains unactivated.** Existing static runtime routing remains the legacy controlled flow until that separate activation; this PR is not a claim that every existing request already satisfies MODELLRUTT-1.

In enforcement, each exact workspace/provider/model needs one attestation:

```json
{
  "workspace": "zeus",
  "provider": "anthropic",
  "model": "the-reviewed-exact-model-id",
  "receipt_id": "the-reviewed-terminal-log-uuid",
  "price_snapshot": {
    "checked_at": "the-reviewed-UTC-ISO-timestamp-with-milliseconds",
    "source_ref": "https://the-official-provider/pricing-source",
    "price": {"the-entire-selected-price-row": "including-optional-accounting-fields"}
  }
}
```

This is documentation of the shape, deliberately not a valid activation fixture. The price snapshot must match provider, model, tier, active flag, effective date and every input/output/cache/long-context accounting field. A reviewed check is valid for less than 24 hours, cannot be in the future, and rejects unknown, negative or non-finite amounts. `giltig_fran` is an effective date, not freshness evidence. The request captures an immutable canonical policy fingerprint, including generation. Before secret access, OAuth, reservation and provider transport it re-reads the current price row and policy, compares the exact decision epoch, then checks freshness after both reads. Policy is read last; generation changes, removal, mode changes and same-generation edits stop the in-flight request.

The referenced trusted ledger row must match receipt ID, workspace ID, provider and model, have terminal `status=klar`, no error, nonnegative integer input usage, positive integer output usage and a known finite nonnegative cost. Read errors, conflicting/missing attestations and mismatches deny the route. The attestation is a reviewed statement that this receipt still applies to the adapter revision; it does not manufacture a terminal row or a new live test. Bump the revision and re-review attestations when changing the adapter/usage contract. Reservation, allowlists, locks, key checks, privacy rules and the existing accounting failure behavior remain separate required gates.

## Separately blocked follow-up

Activation requires a separate owner decision and reviewed migration/operations change that registers the setting, installs exact attestations and switches to enforcement atomically. It must establish the applicable live receipts and fresh prices through the existing budget-reserved path. A receipt acquired in legacy controlled operation can be reviewed for that transition; never add an unbudgeted bootstrap path. A freshness refresh/expiry operational procedure is also required because enforced routes stop after 24 hours without a refreshed checked snapshot. No automatic provider fetch, billable trial or refresh job is part of this candidate. Migrations 163–166 and their budget/reservation ownership remain untouched.

## Verification and limits

- Offline HTTP/accounting + policy suite: 52/52, including all named classifications, legacy/shadow positive controls, enforced positive control, invalid policies/receipts, stale and mismatching prices, expiry during authentication, budget denial and existing unknown-cost preservation cases.
- Focused Python contract parity: 2/2; complete contract checksum manifest: 1/1. Provider checksum updated in the same change. Optional JSON-schema/example validation was skipped locally because jsonschema is absent; CI installs it.
- Strict TypeScript checks for changed runtime and policy tests: pass using local TypeScript with a temporary Deno ambient declaration. Deno itself is not installed locally; exact-head Deno CI remains required.
- Offline report executed; `git diff --check` passes.

Full repository CI and independent Codex/Claude review on the exact final head are required before merge. No production drift status or deployment is claimed; no `zeus_driftstatus()` query was executed as part of these offline changes.


## Independent review corrections (2026-10-26)

Review of initial head `52aa4c775318f8dbff1cb3fe2ca6afd9de86097e` found two P2 races: freshness could expire during receipt/reservation I/O, and a cached policy survived attestation revocation. Deterministic regressions start at 24 hours minus 50 ms and advance 100 ms during receipt read or reservation. Additional regressions revoke attestations during secret read, change generation, edit the same generation, fail a current-policy read, and change the live price row. These catch the original implementation; the corrected suite passes 52/52.

Every sensitive boundary now re-reads policy and prices against the immutable decision epoch. There is no await between the completed revalidation and invocation of the protected step. If expiry/revocation is detected after reservation but before transport, the provider is definitively unsent: a confirmed `finish(status=fel, kostnad_sek=0)` releases that reservation. A failed finish returns an error and leaves its original reservation intact. No in-request retry or provider fallback follows that stop.

This is client-side revalidation at each boundary, not a claim of one database transaction spanning external provider transport. A change committed after the final policy read cannot atomically cancel an already-dispatched external operation. Activation remains a separate reviewed operation; no SQL or production policy is changed here.
