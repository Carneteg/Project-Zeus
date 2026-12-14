# Kvitto: 407 i drift (2026-12-05)

**Beslut:** Tobias ja för 407 står i `supabase/migrations/DRIFT_JA.json` (2026-12-05: "Ja, merga och driftsätt"). GitHub Actions run 47553755083 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/407_borttagning_vakter.sql` |
| Filens sha256 (godkänd) | `e04612406caea361764481dfa157ab60e82630d48a3053ca9fdfd080644b1c20` |
| main | `11e476d7a210c577c5d1dbf2d803ae49fa5d75de` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261205182757` |
| Namn | `407_borttagning_vakter` |
| Installationstid | 2026-12-05 18:28:05 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '407 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47553755083', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 4 *** 0 *** *** 13 *** 0 *** *** 0 *** 4 *** *** 2 *** 0 *** *** 12 *** 0 *** *** 2 *** 0 *** *** 2 *** 0 *** *** 2 *** 0 *** *** 2 *** 0 *** *** 70 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 2 *** 0 *** *** 6 *** 0 *** *** 3 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 0 *** 3 *** *** 57 *** 0 *** *** 1 *** 0 *** / zeus_selftest_borttagning_407 9/9 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`7334dbc7153cc6318e040f60ee536fd9`), en sats | lika |
| Självtest i drift | zeus_selftest_borttagning_407 9/9 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/166/1 → 26/0/166/1 |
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
  "verified_at": "2026-12-05T18:28:05Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "11e476d7a210c577c5d1dbf2d803ae49fa5d75de",
  "migration_ledger": [
    {
      "version": "20261205182757",
      "name": "407_borttagning_vakter",
      "checksum_md5": "7334dbc7153cc6318e040f60ee536fd9",
      "sha256": "872a9b61dd4fca86a94ab9028ad7648d41d55c4dde2ca0109bf8738b8c91f2d3",
      "checksum_avser": "markörraden plus supabase/migrations/407_borttagning_vakter.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_borttagning_407 9/9"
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
      "utfall": "26/0/166/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 47553755083",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-05: \"Ja, merga och driftsätt\"",
    "supabase_migrations.schema_migrations 20261205182757"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
