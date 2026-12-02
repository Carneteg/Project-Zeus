# Kvitto: 390 i drift (2026-12-01)

**Beslut:** Tobias ja för 390 står i `supabase/migrations/DRIFT_JA.json` (2026-12-01: "drift-ja på ***."). GitHub Actions run 46694132637 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/390_projektledare_verkstall.sql` |
| Filens sha256 (godkänd) | `2ce816e01ff389f21bbf2d37708dc9b408b1a3cd963c9f8e0b6a4b1bd671c21c` |
| main | `24c1ec936f7cf5d78c3fc9951d458424f42eb70b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261201164329` |
| Namn | `390_projektledare_verkstall` |
| Installationstid | 2026-12-01 16:43:29 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '390 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46694132637', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_projektledare_390 2/2 |
| Lagrad md5 = md5 av körtexten (`43f68b6cbac3a61ba8c79ee4fa6ceaff`), en sats | lika |
| Självtest i drift | zeus_selftest_projektledare_390 2/2 |
| DDL-vakt | 15 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende f91b6c14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1200
- ärende 591b90dc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1204

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-01T16:43:29Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "24c1ec936f7cf5d78c3fc9951d458424f42eb70b",
  "migration_ledger": [
    {
      "version": "20261201164329",
      "name": "390_projektledare_verkstall",
      "checksum_md5": "43f68b6cbac3a61ba8c79ee4fa6ceaff",
      "sha256": "53e3bf0114bcbe7d3afa881b6528152d8803aa91bb1a6d9537f4d102ba069577",
      "checksum_avser": "markörraden plus supabase/migrations/390_projektledare_verkstall.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektledare_390 2/2"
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
    "GitHub Actions run 46694132637",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-01: \"drift-ja på ***.\"",
    "supabase_migrations.schema_migrations 20261201164329"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
