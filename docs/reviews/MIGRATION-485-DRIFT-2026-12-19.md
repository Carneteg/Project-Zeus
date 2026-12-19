# Kvitto: 485 i drift (2026-12-19)

**Beslut:** Tobias ja för 485 står i `supabase/migrations/DRIFT_JA.json` (2026-12-19: "Ja, driftsätt nu"). GitHub Actions run 50473164215 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/485_k1_overifierad.sql` |
| Filens sha256 (godkänd) | `37b20e7a396c9161e7a1793b6ccdb4611a62057677882927ab32aec13bc46206` |
| main | `b2ebc61cc620bdaa59a509ceacdb7c982119dd0a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261219095508` |
| Namn | `485_k1_overifierad` |
| Installationstid | 2026-12-19 09:55:08 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '485 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50473164215', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_k1_overifierad_485 12/12 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`d6a4872dcad9640206489efe3b399510`), en sats | lika |
| Självtest i drift | zeus_selftest_k1_overifierad_485 12/12 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 40/0/176/1 → 41/0/176/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026
- ärende 3a93c2ca merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1048
- ärende 5957a170 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1055
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende f91b6c14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1200
- ärende 16ed7957 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1239

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-19T09:55:08Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b2ebc61cc620bdaa59a509ceacdb7c982119dd0a",
  "migration_ledger": [
    {
      "version": "20261219095508",
      "name": "485_k1_overifierad",
      "checksum_md5": "d6a4872dcad9640206489efe3b399510",
      "sha256": "e0e684b6f73b0ad3281ca34c6c45fa709a27da1027fdc5d43ccd4dd1fed51f16",
      "checksum_avser": "markörraden plus supabase/migrations/485_k1_overifierad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_k1_overifierad_485 12/12"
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
      "utfall": "41/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50473164215",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-19: \"Ja, driftsätt nu\"",
    "supabase_migrations.schema_migrations 20261219095508"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
