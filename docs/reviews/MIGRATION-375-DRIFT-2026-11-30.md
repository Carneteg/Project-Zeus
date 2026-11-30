# Kvitto: 375 i drift (2026-11-30)

**Beslut:** Tobias ja för 375 står i `supabase/migrations/DRIFT_JA.json` (2026-11-29: "375 drift-ja ***"). GitHub Actions run 46360035647 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/375_rollhandelse.sql` |
| Filens sha256 (godkänd) | `6fd5c82c9ff98486b76ecbe47197497eefa9c80e933b73c2b95fd38387078f2b` |
| main | `1bfc2d62ebef5fdc62c926806bbe0d6b3cceedbb` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261130053122` |
| Namn | `375_rollhandelse` |
| Installationstid | 2026-11-30 05:31:25 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '375 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46360035647', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 0 *** 1 *** *** 7 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 4 *** 0 *** *** 0 *** 1 *** / zeus_selftest_rollhandelse_375 7/7 |
| Lagrad md5 = md5 av körtexten (`877aa9ca94bf685ee22469e9211ba8e0`), en sats | lika |
| Självtest i drift | zeus_selftest_rollhandelse_375 7/7 |
| DDL-vakt | 19 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 0c491c40 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1169
- ärende 61baff55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1179

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-30T05:31:25Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1bfc2d62ebef5fdc62c926806bbe0d6b3cceedbb",
  "migration_ledger": [
    {
      "version": "20261130053122",
      "name": "375_rollhandelse",
      "checksum_md5": "877aa9ca94bf685ee22469e9211ba8e0",
      "sha256": "b26b645a9e438e06559c7f068ab30e4764eca2e4d7e092ad301cad174192d911",
      "checksum_avser": "markörraden plus supabase/migrations/375_rollhandelse.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rollhandelse_375 7/7"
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
    "GitHub Actions run 46360035647",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-29: \"375 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261130053122"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
