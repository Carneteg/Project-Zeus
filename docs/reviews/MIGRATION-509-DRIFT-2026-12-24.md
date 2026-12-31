# Kvitto: 509 i drift (2026-12-24)

**Beslut:** Tobias ja för 509 står i `supabase/migrations/DRIFT_JA.json` (2026-12-24: "Ja, när proven är gröna"). GitHub Actions run 51589589896 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/509_provkrav_per_del.sql` |
| Filens sha256 (godkänd) | `a70efb10d9019b4d4ea24f61a7ce3d59c0338d81df59af07fb3ed341352ad28b` |
| main | `9eea9be20a12c03e293dc69997c4d83c579cd7b1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261224125753` |
| Namn | `509_provkrav_per_del` |
| Installationstid | 2026-12-24 12:57:53 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '509 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51589589896', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_provkrav_per_del_509 7/7 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`9ba8e02a795023e623df38f55c961b33`), en sats | lika |
| Självtest i drift | zeus_selftest_provkrav_per_del_509 7/7 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende 40b9fe0e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1760

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-24T12:57:53Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9eea9be20a12c03e293dc69997c4d83c579cd7b1",
  "migration_ledger": [
    {
      "version": "20261224125753",
      "name": "509_provkrav_per_del",
      "checksum_md5": "9ba8e02a795023e623df38f55c961b33",
      "sha256": "dda694d6e14c761bf6bc6dadb532c5b510fa8351353d0e9eb395dfd3b9d07d0f",
      "checksum_avser": "markörraden plus supabase/migrations/509_provkrav_per_del.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_provkrav_per_del_509 7/7"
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
      "utfall": "47/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51589589896",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-24: \"Ja, när proven är gröna\"",
    "supabase_migrations.schema_migrations 20261224125753"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
