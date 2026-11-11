# STOPP: migration 243 installerad men inte godkänd (2026-11-07)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 243 är 13/0/145/1, väntat 13/0/137/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/243_projektkanvas.sql` |
| Filens sha256 (godkänd) | `4d9046cfd66107c4ceb3ed58b8111a4049c3f548865f883736e2e1905e32ae9a` |
| main | `8d366739f51fb71ebafd23f4e2ee405bae10465c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107025707` |
| Namn | `243_projektkanvas` |
| Installationstid | 2026-11-07 02:57:08 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '243 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42331634676', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kanvas_243 22/22 |
| Lagrad md5 = md5 av körtexten (`088740bbf787dc0d479d65f912902fde`), en sats | lika |
| Självtest i drift | zeus_selftest_kanvas_243 22/22 |
| DDL-vakt | 108 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 13/0/137/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T02:57:08Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "8d366739f51fb71ebafd23f4e2ee405bae10465c",
  "migration_ledger": [
    {
      "version": "20261107025707",
      "name": "243_projektkanvas",
      "checksum_md5": "088740bbf787dc0d479d65f912902fde",
      "sha256": "889ba7e07a2e56adbeb605f44588b4d1d3c02e1e2373d02dd3585cff7c81fe53",
      "checksum_avser": "markörraden plus supabase/migrations/243_projektkanvas.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kanvas_243 22/22"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "pass"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "fail"
    }
  ],
  "drift": "unexpected",
  "evidence_refs": [
    "GitHub Actions run 42331634676",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"243, 249, 251, 252 nd 253 is yes\"",
    "supabase_migrations.schema_migrations 20261107025707"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
