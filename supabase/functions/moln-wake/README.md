# moln-wake

Server-bound adapter that converts one atomic database reservation into one GitHub `repository_dispatch` event.

## Closed contract

- Fixed target: `Carneteg/Project-Zeus`
- Fixed event: `zeus-work-available`
- Fixed database origin: `https://zxxxmxrhvhxpvgqebqhb.supabase.co`
- Fixed payload: the database reservation only
- One provider attempt; uncertain external effect is parked, never retried blindly
- Caller must present the exact default server key in `apikey`; decoded JWT claims never grant admission
- Supabase platform verification must remain enabled; deployment with `--no-verify-jwt` is forbidden
- Secrets are read server-side only and are never returned or logged

The adapter expects these future database RPCs:

- `zeus_moln_wake_reservera`
- `zeus_moln_wake_kvittera` (must return JSON boolean `true` only after the unique ACK transition)
- `zeus_moln_wake_avvisad`
- `zeus_moln_wake_oklar`

Those RPCs must provide atomic uniqueness, global budget and emergency-stop enforcement, PC lock, ACK deadline, fencing, and reconciliation. Their SQL is intentionally outside this adapter scope and remains DB-owner work.

## Invocation

Server keys are sent only in the `apikey` header, both to the function and from the function to the pinned Zeus Data API origin; they are not JWTs and are never sent as bearer tokens. The handler compares the caller key to the injected default server key without trusting caller-controlled JWT claims. Reservations use the canonical UTC millisecond form `YYYY-MM-DDTHH:mm:ss.sssZ`; offset forms are rejected so the sender and receiver cannot disagree after a successful dispatch.

## Runtime secrets

- `SUPABASE_URL`
- `SUPABASE_SECRET_KEYS.default` (preferred) or legacy built-in `SUPABASE_SERVICE_ROLE_KEY`
- `GITHUB_ZEUS_DISPATCH_TOKEN` with only the repository permission needed to send the dispatch

This directory is source and contract only. It is not deployed, enabled, scheduled, or connected to production by this change.
