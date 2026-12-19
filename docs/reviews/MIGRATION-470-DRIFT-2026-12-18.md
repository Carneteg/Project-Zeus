# Kvitto: 470 i drift (2026-12-18)

**Beslut:** Tobias ja för 470 står i `supabase/migrations/DRIFT_JA.json` (2026-12-18: "ja vi kör på din rekommendation och ordning"). GitHub Actions run 50251741746 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/470_panel_rad.sql` |
| Filens sha256 (godkänd) | `1f18d82b2ecc794edd0402d95d9cbd6a9ef197a400b63622f945a1ba88396b21` |
| main | `4658e56355e34149c26dc918b8c00a793be8ec57` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261218075412` |
| Namn | `470_panel_rad` |
| Installationstid | 2026-12-18 07:54:13 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '470 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50251741746', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 3 *** 0 *** *** 10 *** 0 *** / zeus_selftest_panel_470 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`cd04713f89f7f8e8433adf90c3d89af1`), en sats | lika |
| Självtest i drift | zeus_selftest_panel_470 4/4 |
| DDL-vakt | 28 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 35/0/176/1 → 39/0/176/1 |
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
  "verified_at": "2026-12-18T07:54:13Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4658e56355e34149c26dc918b8c00a793be8ec57",
  "migration_ledger": [
    {
      "version": "20261218075412",
      "name": "470_panel_rad",
      "checksum_md5": "cd04713f89f7f8e8433adf90c3d89af1",
      "sha256": "4ce0f77a64faa4642056e174b947755e9a072dea3b2ec57964287058e7096c69",
      "checksum_avser": "markörraden plus supabase/migrations/470_panel_rad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_panel_470 4/4"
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
      "utfall": "39/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50251741746",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-18: \"ja vi kör på din rekommendation och ordning\"",
    "supabase_migrations.schema_migrations 20261218075412"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
