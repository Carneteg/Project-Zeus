# Kvitto: 423 i drift (2026-12-07)

**Beslut:** Tobias ja för 423 står i `supabase/migrations/DRIFT_JA.json` (2026-12-07: "423 drift-ja ***"). GitHub Actions run 47833446332 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/423_support_rattning.sql` |
| Filens sha256 (godkänd) | `8e52815a534c061d7b8f48a929998c9bba8af5ff6872f6f88f26909b87888585` |
| main | `4607b873ee4d3331164c51ffddc914fa0a1bf773` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261207134313` |
| Namn | `423_support_rattning` |
| Installationstid | 2026-12-07 13:43:16 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '423 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47833446332', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 1 *** 0 *** *** 2 *** 0 *** *** 1 *** 0 *** *** 5 *** 0 *** *** 1 *** 0 *** *** 6 *** 0 *** *** 2 *** 0 *** / zeus_selftest_support_rattning_423 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`caf1f5be0201b8c555976fc5f979a26b`), en sats | lika |
| Självtest i drift | zeus_selftest_support_rattning_423 5/5 |
| DDL-vakt | 17 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/169/1 → 26/0/169/1 |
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
  "verified_at": "2026-12-07T13:43:16Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4607b873ee4d3331164c51ffddc914fa0a1bf773",
  "migration_ledger": [
    {
      "version": "20261207134313",
      "name": "423_support_rattning",
      "checksum_md5": "caf1f5be0201b8c555976fc5f979a26b",
      "sha256": "be67ed9b5f1f71b8d440ee5bad8a1ebfeb21196df19fb5b855237d89ef2ad27b",
      "checksum_avser": "markörraden plus supabase/migrations/423_support_rattning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_support_rattning_423 5/5"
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
      "utfall": "26/0/169/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 47833446332",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-07: \"423 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261207134313"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
