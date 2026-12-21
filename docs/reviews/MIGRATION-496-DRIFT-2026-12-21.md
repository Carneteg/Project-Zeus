# Kvitto: 496 i drift (2026-12-21)

**Beslut:** Tobias ja för 496 står i `supabase/migrations/DRIFT_JA.json` (2026-12-21: "Ja, med grindar (Recommended)"). GitHub Actions run 50906286040 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/496_lage_k1_fraga.sql` |
| Filens sha256 (godkänd) | `bf21dcc7c7465cf9bacb80b0b09e78d232ca23b5cefa2e1a7443b02e932ae3e1` |
| main | `cf081504056ed5d2be8be3a4821cefd8234263c8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261221214504` |
| Namn | `496_lage_k1_fraga` |
| Installationstid | 2026-12-21 21:45:06 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '496 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50906286040', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_lage_fraga_496 8/8 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`8b569b3db32117d8fc3f58bc37e1b44e`), en sats | lika |
| Självtest i drift | zeus_selftest_lage_fraga_496 8/8 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 44/0/179/1 → 45/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende add75db4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1595
- ärende f0a6f913 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1596
- ärende e7b44217 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1597
- ärende 03d6ed40 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1598
- ärende f20247fb merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1599
- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende b3a0da2f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1702
- ärende 8fc93663 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1707
- ärende e8af3773 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1710
- ärende 4cdc776a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1709
- ärende 57fb80f0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1705
- ärende 2d2bb4e0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1711

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-21T21:45:06Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cf081504056ed5d2be8be3a4821cefd8234263c8",
  "migration_ledger": [
    {
      "version": "20261221214504",
      "name": "496_lage_k1_fraga",
      "checksum_md5": "8b569b3db32117d8fc3f58bc37e1b44e",
      "sha256": "6689ad5dc7bffb207b163cd35c456168b7e8c9edda9a432c8602760d98ff8897",
      "checksum_avser": "markörraden plus supabase/migrations/496_lage_k1_fraga.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_lage_fraga_496 8/8"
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
      "utfall": "45/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50906286040",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-21: \"Ja, med grindar (Recommended)\"",
    "supabase_migrations.schema_migrations 20261221214504"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
