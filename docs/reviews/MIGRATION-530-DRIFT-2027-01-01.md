# Kvitto: 530 i drift (2027-01-01)

**Beslut:** Tobias ja för 530 står i `supabase/migrations/DRIFT_JA.json` (2026-12-30: "då driftsätter vi det"). GitHub Actions run 53109315892 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/530_qa.sql` |
| Filens sha256 (godkänd) | `460aa1bb2dc122947c29e50e188679e53443b5b8a3791e280606ced7f7ba0272` |
| main | `0896b631fe4eb8a2e2734dec88d9efeff5a92ef1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20270101075204` |
| Namn | `530_qa` |
| Installationstid | 2027-01-01 07:52:05 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '530 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 53109315892', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_qa_530 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`23393611f311f4a40ff953c37e5450cc`), en sats | lika |
| Självtest i drift | zeus_selftest_qa_530 3/3 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 49/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2027-01-01T07:52:05Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "0896b631fe4eb8a2e2734dec88d9efeff5a92ef1",
  "migration_ledger": [
    {
      "version": "20270101075204",
      "name": "530_qa",
      "checksum_md5": "23393611f311f4a40ff953c37e5450cc",
      "sha256": "81546527a858c8ee20731ca9b9d4011f9beeb0be123ca5113a8fa4b38e270be8",
      "checksum_avser": "markörraden plus supabase/migrations/530_qa.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_qa_530 3/3"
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
      "utfall": "49/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 53109315892",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-30: \"då driftsätter vi det\"",
    "supabase_migrations.schema_migrations 20270101075204"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
