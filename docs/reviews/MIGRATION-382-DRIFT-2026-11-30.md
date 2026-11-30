# Kvitto: 382 i drift (2026-11-30)

**Beslut:** Tobias ja för 382 står i `supabase/migrations/DRIFT_JA.json` (2026-11-30: "382 drift-ja ***"). GitHub Actions run 46460007574 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/382_planverifiering.sql` |
| Filens sha256 (godkänd) | `5b950cf11573587b0d6a102259b5e29cc5286506dc036093d40db422cbc6b2d9` |
| main | `de19a17b1a5e2e620bb72abf05147c145667d731` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261130161730` |
| Namn | `382_planverifiering` |
| Installationstid | 2026-11-30 16:17:30 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '382 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46460007574', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_planverifiering_382 2/2 |
| Lagrad md5 = md5 av körtexten (`4d44f95ee26e82df38977cf81df9116e`), en sats | lika |
| Självtest i drift | zeus_selftest_planverifiering_382 2/2 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/163/1 → 26/0/163/1 |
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
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende e26c6681 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1186
- ärende a73ed7cd merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1189

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-30T16:17:30Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "de19a17b1a5e2e620bb72abf05147c145667d731",
  "migration_ledger": [
    {
      "version": "20261130161730",
      "name": "382_planverifiering",
      "checksum_md5": "4d44f95ee26e82df38977cf81df9116e",
      "sha256": "6c6271bf58f5f27b2d95a31b1d2c95a30004e069bfdd384938fd257a472de1f3",
      "checksum_avser": "markörraden plus supabase/migrations/382_planverifiering.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planverifiering_382 2/2"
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
      "utfall": "26/0/163/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 46460007574",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-30: \"382 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261130161730"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
