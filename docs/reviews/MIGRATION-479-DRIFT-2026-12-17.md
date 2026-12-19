# Kvitto: 479 i drift (2026-12-17)

**Beslut:** Tobias ja för 479 står i `supabase/migrations/DRIFT_JA.json` (2026-12-17: "479 och 480 har mitt drift ja"). GitHub Actions run 49994301943 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/479_cell_ekonomi.sql` |
| Filens sha256 (godkänd) | `3d545b3561fead785714e19bac9abb4f2c4fc67ede8a6c65495163b3234cc8de` |
| main | `e1551a21ce381126abb1001d3e4faf4bba960fcd` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261217064348` |
| Namn | `479_cell_ekonomi` |
| Installationstid | 2026-12-17 06:43:48 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '479 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49994301943', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_cell_ekonomi_479 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`aa2c2cd7d7bd10312f7dde005e667246`), en sats | lika |
| Självtest i drift | zeus_selftest_cell_ekonomi_479 2/2 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 31/0/173/1 → 31/0/173/1 |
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
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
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
  "verified_at": "2026-12-17T06:43:48Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "e1551a21ce381126abb1001d3e4faf4bba960fcd",
  "migration_ledger": [
    {
      "version": "20261217064348",
      "name": "479_cell_ekonomi",
      "checksum_md5": "aa2c2cd7d7bd10312f7dde005e667246",
      "sha256": "29cd09a4bce1a779e4ba44dfc8c5028369b090a68a82d755a50b683da114c119",
      "checksum_avser": "markörraden plus supabase/migrations/479_cell_ekonomi.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_cell_ekonomi_479 2/2"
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
      "utfall": "31/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49994301943",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-17: \"479 och 480 har mitt drift ja\"",
    "supabase_migrations.schema_migrations 20261217064348"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
