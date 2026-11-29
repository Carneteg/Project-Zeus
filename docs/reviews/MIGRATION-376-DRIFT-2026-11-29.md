# Kvitto: 376 i drift (2026-11-29)

**Beslut:** Tobias ja för 376 står i `supabase/migrations/DRIFT_JA.json` (2026-11-29: "376 drift-ja ***"). GitHub Actions run 46293182040 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/376_leveranskvitto.sql` |
| Filens sha256 (godkänd) | `2c58227af361b77091f6fa58887cfb41bcd701166dbfc9b909c3d40e988cbc90` |
| main | `18921d8c98e881a820a9fe39a6e3388549726f0c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261129180548` |
| Namn | `376_leveranskvitto` |
| Installationstid | 2026-11-29 18:05:49 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '376 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46293182040', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 1 *** 0 *** *** 32 *** 0 *** *** 5 *** 0 *** / zeus_selftest_leveranskvitto_376 10/10 |
| Lagrad md5 = md5 av körtexten (`c4ac679c8ca40ea373317f7af2f28837`), en sats | lika |
| Självtest i drift | zeus_selftest_leveranskvitto_376 10/10 |
| DDL-vakt | 12 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 3cf6b460 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1162
- ärende a71b7602 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1166

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-29T18:05:49Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "18921d8c98e881a820a9fe39a6e3388549726f0c",
  "migration_ledger": [
    {
      "version": "20261129180548",
      "name": "376_leveranskvitto",
      "checksum_md5": "c4ac679c8ca40ea373317f7af2f28837",
      "sha256": "7f5ed870794bd05d1e1633e1cf28ce50fbd66abdb0a64567387e3a99d8b2778e",
      "checksum_avser": "markörraden plus supabase/migrations/376_leveranskvitto.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_leveranskvitto_376 10/10"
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
    "GitHub Actions run 46293182040",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-29: \"376 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261129180548"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
