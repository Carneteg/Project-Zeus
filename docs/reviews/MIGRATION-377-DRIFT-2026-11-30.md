# Kvitto: 377 i drift (2026-11-30)

**Beslut:** Tobias ja för 377 står i `supabase/migrations/DRIFT_JA.json` (2026-11-29: "377 drift-ja ***"). GitHub Actions run 46372188958 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/377_projektledare.sql` |
| Filens sha256 (godkänd) | `c6a7e1bcb3f99eba600d4b1152301a366649bb79c0c9591720251f7c66f87a42` |
| main | `6763f526a4c716fe7ec310af30b99e85741c656c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261130071523` |
| Namn | `377_projektledare` |
| Installationstid | 2026-11-30 07:15:25 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '377 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46372188958', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 11 *** 0 *** *** 9 *** 0 *** *** 1 *** 0 *** *** 0 *** 1 *** / zeus_selftest_projektledare_377 10/10 |
| Lagrad md5 = md5 av körtexten (`8f5e31d0691b4a78f9512b4d999c22c0`), en sats | lika |
| Självtest i drift | zeus_selftest_projektledare_377 10/10 |
| DDL-vakt | 27 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 61baff55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1179
- ärende 0c491c40 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1169

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-30T07:15:25Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "6763f526a4c716fe7ec310af30b99e85741c656c",
  "migration_ledger": [
    {
      "version": "20261130071523",
      "name": "377_projektledare",
      "checksum_md5": "8f5e31d0691b4a78f9512b4d999c22c0",
      "sha256": "2006bf753ae2ead65a495db9d994ac727c5162b8212cf89662d67380fa196410",
      "checksum_avser": "markörraden plus supabase/migrations/377_projektledare.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektledare_377 10/10"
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
    "GitHub Actions run 46372188958",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-29: \"377 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261130071523"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
