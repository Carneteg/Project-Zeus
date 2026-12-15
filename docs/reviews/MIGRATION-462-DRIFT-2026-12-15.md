# Kvitto: 462 i drift (2026-12-15)

**Beslut:** Tobias ja för 462 står i `supabase/migrations/DRIFT_JA.json` (2026-12-15: "Svar ja"). GitHub Actions run 49536416814 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/462_natt_granskarprov.sql` |
| Filens sha256 (godkänd) | `3dd728b81c895f727780be496494f414444acfb4d6599099a06f2d3e6da81aa4` |
| main | `965780910477bfaf706f653f64478249ff8d858f` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261215121140` |
| Namn | `462_natt_granskarprov` |
| Installationstid | 2026-12-15 12:11:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '462 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49536416814', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_natt_granskarprov_462 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`15b5afed06af5e358e49aabaf9d9265d`), en sats | lika |
| Självtest i drift | zeus_selftest_natt_granskarprov_462 2/2 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 27/0/173/1 → 27/0/173/1 |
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
  "verified_at": "2026-12-15T12:11:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "965780910477bfaf706f653f64478249ff8d858f",
  "migration_ledger": [
    {
      "version": "20261215121140",
      "name": "462_natt_granskarprov",
      "checksum_md5": "15b5afed06af5e358e49aabaf9d9265d",
      "sha256": "9adea8d9f7df283424daede78482fb6a2c1d3d7f5f325746177e091a39464527",
      "checksum_avser": "markörraden plus supabase/migrations/462_natt_granskarprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_natt_granskarprov_462 2/2"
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
      "utfall": "27/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49536416814",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-15: \"Svar ja\"",
    "supabase_migrations.schema_migrations 20261215121140"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
