# STOPP: migration 401 installerad men inte godkänd (2026-12-03)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 401 är 26/0/165/1, väntat 26/0/163/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/401_projekt_tjanster_puls.sql` |
| Filens sha256 (godkänd) | `9b0f367f9acc119d76a0b0f56921f2eb939335f6554dcc1cdc17013c77ec422f` |
| main | `c098a832829fbd4f65ecf2d26e33c016792c8f50` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261203160123` |
| Namn | `401_projekt_tjanster_puls` |
| Installationstid | 2026-12-03 16:01:23 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '401 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47145112113', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_projektpuls_401 7/7 |
| Lagrad md5 = md5 av körtexten (`46feebf1e406644422176a3106456a81`), en sats | lika |
| Självtest i drift | zeus_selftest_projektpuls_401 7/7 |
| DDL-vakt | 35 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/163/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-03T16:01:23Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "c098a832829fbd4f65ecf2d26e33c016792c8f50",
  "migration_ledger": [
    {
      "version": "20261203160123",
      "name": "401_projekt_tjanster_puls",
      "checksum_md5": "46feebf1e406644422176a3106456a81",
      "sha256": "d3bcf46685df114b431dcb012ee9bc1b22d3ec4e08c5419114279a71516e3c3b",
      "checksum_avser": "markörraden plus supabase/migrations/401_projekt_tjanster_puls.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektpuls_401 7/7"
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
    "GitHub Actions run 47145112113",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-03: \"drift-ja 399 ***, 400 ***, 401 9b0f367f9acc119d76a0b0f56921f2eb939335f6554dcc1\"",
    "supabase_migrations.schema_migrations 20261203160123"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
