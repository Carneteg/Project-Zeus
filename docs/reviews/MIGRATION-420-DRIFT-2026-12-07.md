# Kvitto: 420 i drift (2026-12-07)

**Beslut:** Tobias ja för 420 står i `supabase/migrations/DRIFT_JA.json` (2026-12-06: "Drift-ja för 420 med summan ***"). GitHub Actions run 47728432237 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/420_agarlage_en_sanning.sql` |
| Filens sha256 (godkänd) | `e328ee90e948641abfbf4a3aa8f489a1106e6dc3b75e8aef50630346117ec241` |
| main | `0017345cd6151515638aea0e67da0ced9c8202e1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261207012143` |
| Namn | `420_agarlage_en_sanning` |
| Installationstid | 2026-12-07 01:21:43 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '420 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47728432237', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_agarlage_420 5/5 definer: 1/1 |
| Lagrad md5 = md5 av körtexten (`6019f73674a96357c8ea0b251ecf05fb`), en sats | lika |
| Självtest i drift | zeus_selftest_agarlage_420 5/5 |
| DDL-vakt | 6 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/168/1 → 26/0/169/1 |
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
  "verified_at": "2026-12-07T01:21:43Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "0017345cd6151515638aea0e67da0ced9c8202e1",
  "migration_ledger": [
    {
      "version": "20261207012143",
      "name": "420_agarlage_en_sanning",
      "checksum_md5": "6019f73674a96357c8ea0b251ecf05fb",
      "sha256": "fe8ba4b83cdab40a6f5f33b814a1b8db1d7326af5709cd3485e49826de090229",
      "checksum_avser": "markörraden plus supabase/migrations/420_agarlage_en_sanning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_agarlage_420 5/5"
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
    "GitHub Actions run 47728432237",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-06: \"Drift-ja för 420 med summan ***\"",
    "supabase_migrations.schema_migrations 20261207012143"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
