# Kvitto: 417 i drift (2026-12-07)

**Beslut:** Tobias ja för 417 står i `supabase/migrations/DRIFT_JA.json` (2026-12-07: "Ja, driftsätt 415–417"). GitHub Actions run 47784073995 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/417_support.sql` |
| Filens sha256 (godkänd) | `6b2f2b930bdf4e049e24382f51f8ae636695d7df52a013a0a77ce9b7eb8d9f9e` |
| main | `4edf3072f06cdf2458bc6474fc60876fb375f66e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261207085112` |
| Namn | `417_support` |
| Installationstid | 2026-12-07 08:51:13 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '417 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47784073995', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 9 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 5 *** 0 *** *** 1 *** 0 *** *** 22 *** 0 *** / zeus_selftest_support_417 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`b41dc510796b910a99a7ccdcc4eebf07`), en sats | lika |
| Självtest i drift | zeus_selftest_support_417 6/6 |
| DDL-vakt | 30 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-07T08:51:13Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4edf3072f06cdf2458bc6474fc60876fb375f66e",
  "migration_ledger": [
    {
      "version": "20261207085112",
      "name": "417_support",
      "checksum_md5": "b41dc510796b910a99a7ccdcc4eebf07",
      "sha256": "06dff1251a73dcae1ce69ad6a13e19fc424c4fc3c97f5fb0f30d2258ce75e51c",
      "checksum_avser": "markörraden plus supabase/migrations/417_support.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_support_417 6/6"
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
    "GitHub Actions run 47784073995",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-07: \"Ja, driftsätt 415–417\"",
    "supabase_migrations.schema_migrations 20261207085112"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
