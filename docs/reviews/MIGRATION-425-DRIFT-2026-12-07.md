# Kvitto: 425 i drift (2026-12-07)

**Beslut:** Tobias ja för 425 står i `supabase/migrations/DRIFT_JA.json` (2026-12-07: "gör steg 1 och 2"). GitHub Actions run 47909977783 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/425_projektledare_agerar.sql` |
| Filens sha256 (godkänd) | `b87f4c0417820b0322638bb859210905d12674f41bb00810b435af69e6f903e7` |
| main | `01f61d8d284a4585c3bfed6fcc7d21437f068c00` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261207202031` |
| Namn | `425_projektledare_agerar` |
| Installationstid | 2026-12-07 20:20:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '425 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47909977783', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** *** 4 *** 0 *** *** 6 *** 0 *** *** 1 *** 0 *** *** 10 *** 0 *** *** 2 *** 0 *** *** 8 *** 0 *** *** 1 *** 0 *** / zeus_selftest_projektledare_agerar_425 8/8 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`258ee7a08259aaf17658979be60902fb`), en sats | lika |
| Självtest i drift | zeus_selftest_projektledare_agerar_425 8/8 |
| DDL-vakt | 27 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-07T20:20:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "01f61d8d284a4585c3bfed6fcc7d21437f068c00",
  "migration_ledger": [
    {
      "version": "20261207202031",
      "name": "425_projektledare_agerar",
      "checksum_md5": "258ee7a08259aaf17658979be60902fb",
      "sha256": "73dc9c9c8299810f6967d0a6e772280c8b9a6449c78fc07363c28cb1c9926090",
      "checksum_avser": "markörraden plus supabase/migrations/425_projektledare_agerar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektledare_agerar_425 8/8"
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
    "GitHub Actions run 47909977783",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-07: \"gör steg 1 och 2\"",
    "supabase_migrations.schema_migrations 20261207202031"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
