# Kvitto: 508 i drift (2026-12-24)

**Beslut:** Tobias ja för 508 står i `supabase/migrations/DRIFT_JA.json` (2026-12-24: "Ja, när allt är grönt"). GitHub Actions run 51615827972 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/508_granskningens_utfall.sql` |
| Filens sha256 (godkänd) | `9db5d08180fb46345f1afb1032a6155d5de95ea68b599240aa9df8a11a88a3c5` |
| main | `45ff1ef3a5ee85b15156a692bc352236a1657360` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261224153452` |
| Namn | `508_granskningens_utfall` |
| Installationstid | 2026-12-24 15:34:52 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '508 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51615827972', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_granskningens_utfall_508 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`51a5a25ec96026ea04609512cfbd184c`), en sats | lika |
| Självtest i drift | zeus_selftest_granskningens_utfall_508 5/5 |
| DDL-vakt | 9 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende 40b9fe0e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1760
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-24T15:34:52Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "45ff1ef3a5ee85b15156a692bc352236a1657360",
  "migration_ledger": [
    {
      "version": "20261224153452",
      "name": "508_granskningens_utfall",
      "checksum_md5": "51a5a25ec96026ea04609512cfbd184c",
      "sha256": "efb7ec8a077259667520cdedf3b72e5e0a1f4c07e901fe3321dc04c135b8314d",
      "checksum_avser": "markörraden plus supabase/migrations/508_granskningens_utfall.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_granskningens_utfall_508 5/5"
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
    "GitHub Actions run 51615827972",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-24: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261224153452"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
