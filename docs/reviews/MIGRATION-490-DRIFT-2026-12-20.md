# Kvitto: 490 i drift (2026-12-20)

**Beslut:** Tobias ja för 490 står i `supabase/migrations/DRIFT_JA.json` (2026-12-20: "ja"). GitHub Actions run 50665694464 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/490_extern_manadsbudget.sql` |
| Filens sha256 (godkänd) | `8d99a246843fbe6581fa1468956ac357c2761a4ee86a5b2cdbe07b28e4fd5709` |
| main | `869008ef85b0879692301cf34ca56d806a178337` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261220185220` |
| Namn | `490_extern_manadsbudget` |
| Installationstid | 2026-12-20 18:52:20 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '490 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50665694464', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_extern_manad_490 4/4 definer: 1/1 |
| Lagrad md5 = md5 av körtexten (`8a0c5376e18cbd1d6ccfda5b7617e55f`), en sats | lika |
| Självtest i drift | zeus_selftest_extern_manad_490 4/4 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 43/0/178/1 → 43/0/179/1 |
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
  "verified_at": "2026-12-20T18:52:20Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "869008ef85b0879692301cf34ca56d806a178337",
  "migration_ledger": [
    {
      "version": "20261220185220",
      "name": "490_extern_manadsbudget",
      "checksum_md5": "8a0c5376e18cbd1d6ccfda5b7617e55f",
      "sha256": "02485368d57faa8c09e5f26489cf7933573a69cb39111507f1191f789f8182e0",
      "checksum_avser": "markörraden plus supabase/migrations/490_extern_manadsbudget.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_extern_manad_490 4/4"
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
      "utfall": "43/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50665694464",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-20: \"ja\"",
    "supabase_migrations.schema_migrations 20261220185220"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
