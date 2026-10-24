# Kain-gateway (149–151, 154): kontrakt och driftsättning

Migrationerna `149_kain_gateway.sql`, `150_kain_gateway_hotfix.sql` och
`151_kain_gateway_fencing.sql`, Edge Function `supabase/functions/kain-gateway/`
och pollern `cloud/kain/`. Kain exponeras aldrig publikt: pollern ringer
utgående HTTPS till Edge-funktionen med en bearer-token vars SHA-256 lagras
i kontrollplanet. Det är den enda dörren in.

## Register och rättigheter

| Objekt | Roll |
|---|---|
| `kain_tokens` | token-register: `token_sha256 char(64)` unik, namn, allowlist `workspace_ids uuid[]` |
| `kain_uppdrag` | separat exekveringskö: claim/leasing, monoton fence, retry/backoff och bindning till en central `agent_tasks`-reservation via `task_id` (154) |
| `kain_uppdrag_events` | append-only händelselog (UPDATE/DELETE revokerat från alla roller) |
| `kain_lage` | ägarvy över läget |
| `zeus_kain_uppdrag_skapa_v2/stoppa` | ägar-RPC (`zeus_is_owner_or_sql()`); v2 kräver budget och skapar central reservation före köjobb |
| `kain_claim/heartbeat/kor/slutfor/frigor/framsteg/event_logga/minneskontroll/token_valid/token_uppslag` | service-RPC, enbart `service_role` |

Trigger `kain_token_guard` validerar allowlist mot `zeus_workspaces` så en
token inte kan peka ut en arbetsyta som inte finns.

## Token-provisionering

1. Generera 64 slumpmässiga hex-tecken, sätt `zkain_` framför.
2. Spara bara hashen: `encode(extensions.digest('<token>', 'sha256'), 'hex')`.
3. `insert into kain_tokens (name, token_sha256, workspace_ids) values (...)`.
4. Token-delen överlämnas till Kain via hemlighets-kanal och skrivs i
   `~/.config/kain/kain.env` (chmod 600) på Kains maskin. Ingen annan kopia.

En produktionstoken har tidigare funnits för piloten. Alla Kain-token är nu
`enabled=false` och får inte återaktiveras förrän migration 151, Edge Function
och poller v2 är deployade och liveproven nedan är gröna.

## Driftsättning av Edge-funktionen

```sh
supabase functions deploy kain-gateway --no-verify-jwt
```

`verify_jwt=false` är avsiktligt: funktionen gör sin egen
constant-time-verifiering mot `kain_token_uppslag` och tar emot bearer-token
från en icke-Supabase-klient (pollern). CORS hålls stängd — machine-to-machine. Kontrakt v2 kräver `fence` på varje
skrivning efter claim; kontrakt v1 nekas fail-closed.

Driftordning: merge och kör migration 151, deploya Edge Function v2, installera
poller v2, verifiera fel-token och tom kö, återaktivera exakt en dedikerad token,
kör ett kostnadsfritt engångsjobb och verifiera claim → heartbeat → complete,
dubblett/idempotens, omstart/offline och att en gammal fence nekas.

## Fel- och storlekskontrakt

- Fel till klient: `ogiltigt_anrop` (400), `obehorig` (401), `sparr` (409),
  `for_stort` (413), `internt_fel` (500). Endast RPC-meddelanden som börjar
  med `kain_spärr:` lämnas ut; allt annat blir generiskt.
- Storlekar (kontrolleras i både DB och edge): payload ≤ 65536 oktetter,
  resultat ≤ 262144, feltext ≤ 2000 tecken, händelsedata ≤ 16384.
- Token loggas/svaras aldrig; den kan inte heller skickas i URL
  (frågesträng nekas med 400).
- Lease 60–3600 s (default 300), backoff 0–3600 s (default 120),
  `max_attempts` 1–10 (default 3), idempotency-nyckel `^[a-zA-Z0-9._-]{8,128}$`.

## Tester

- DB-självtest `zeus_selftest_kain_gateway()` (kört via `tests/db/selftest.sh`).
- Edge: `deno check`, `deno test --allow-read supabase/functions/kain-gateway/`,
  `node --experimental-strip-types supabase/functions/kain-gateway/http-test.mjs`.
- Poller: `python3 -m unittest cloud.kain.test_kain_poller`.

## Global budgetbindning (154)

Nya jobb skapas med `zeus_kain_uppdrag_skapa_v2(..., p_budget_sek, ...)`.
Skapandet, dashboarduppdraget och den befintliga direkta budgetreservationen sker i
samma transaktion. Claim och run nekar jobb utan en levande reservation. Migration
154 måste vara mergad, applicerad och självtestad innan detta räknas som drift.
En reservation ersätter inte leverantörens egen hårda kostnadsgräns; betalt liveprov
väntar därför på verifierat PAYG/Extra Usage-läge.
