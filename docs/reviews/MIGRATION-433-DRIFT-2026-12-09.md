# Kvitto: 433 i drift (2026-12-09)

**Beslut:** Tobias ja för 433 står i `supabase/migrations/DRIFT_JA.json` (2026-12-09: "Ja, driftsätt 433"). GitHub Actions run 48209264979 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/433_produktforslag_fore_plan.sql` |
| Filens sha256 (godkänd) | `3b816e6f2fdbda82cdd3f28ce1b148a40e09b4ba50d36a3b61e9811c5deadd01` |
| main | `a9e72f3d30d855681e2261a26f17e17b7f2681c2` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261209015944` |
| Namn | `433_produktforslag_fore_plan` |
| Installationstid | 2026-12-09 01:59:45 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '433 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48209264979', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 6 *** 0 *** *** 2 *** 0 *** *** 6 *** 0 *** *** 2 *** 0 *** *** 1 *** 0 *** / zeus_selftest_produktforslag_433 7/7 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`9d103aa666d9e3292b2c7ebf7e2dea9e`), en sats | lika |
| Självtest i drift | zeus_selftest_produktforslag_433 7/7 |
| DDL-vakt | 29 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/172/1 → 26/0/172/1 |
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
- ärende 16ed7957 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1239

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-09T01:59:45Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "a9e72f3d30d855681e2261a26f17e17b7f2681c2",
  "migration_ledger": [
    {
      "version": "20261209015944",
      "name": "433_produktforslag_fore_plan",
      "checksum_md5": "9d103aa666d9e3292b2c7ebf7e2dea9e",
      "sha256": "9f71c40a38822add6322057709f798b69e203272bb36a064143e07f3484d29b7",
      "checksum_avser": "markörraden plus supabase/migrations/433_produktforslag_fore_plan.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_produktforslag_433 7/7"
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
      "utfall": "26/0/172/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 48209264979",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-09: \"Ja, driftsätt 433\"",
    "supabase_migrations.schema_migrations 20261209015944"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
