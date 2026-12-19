# Kvitto: 484 i drift (2026-12-18)

**Beslut:** Tobias ja för 484 står i `supabase/migrations/DRIFT_JA.json` (2026-12-18: "gör steg 1 och 2"). GitHub Actions run 50266087505 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/484_plan_motivering_kort.sql` |
| Filens sha256 (godkänd) | `5fb62ac15bb718f1ab383a3f863bff499a3b6b3c5e4818cd94f678be86f05d5e` |
| main | `6adbf54b5dae8a7f1b9c046c587fd6fef870e659` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261218092649` |
| Namn | `484_plan_motivering_kort` |
| Installationstid | 2026-12-18 09:26:50 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '484 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50266087505', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_plan_484 9/9 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`8baedc969a0649bfc5b16575e14f009c`), en sats | lika |
| Självtest i drift | zeus_selftest_plan_484 9/9 |
| DDL-vakt | 6 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 40/0/176/1 → 40/0/176/1 |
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
  "verified_at": "2026-12-18T09:26:50Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "6adbf54b5dae8a7f1b9c046c587fd6fef870e659",
  "migration_ledger": [
    {
      "version": "20261218092649",
      "name": "484_plan_motivering_kort",
      "checksum_md5": "8baedc969a0649bfc5b16575e14f009c",
      "sha256": "f310d7038823e9fbaae05e85ac7aaaa17a91d550b6fd03edc792bf238f0a8a4d",
      "checksum_avser": "markörraden plus supabase/migrations/484_plan_motivering_kort.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_plan_484 9/9"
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
      "utfall": "40/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50266087505",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-18: \"gör steg 1 och 2\"",
    "supabase_migrations.schema_migrations 20261218092649"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
