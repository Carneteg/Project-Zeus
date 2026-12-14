# Kvitto: 439 i drift (2026-12-08)

**Beslut:** Tobias ja för 439 står i `supabase/migrations/DRIFT_JA.json` (2026-12-08: "Ja, driftsätt när CI är grön"). GitHub Actions run 48169554574 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/439_kritisk_plan_omforsok.sql` |
| Filens sha256 (godkänd) | `27d59f94c08ed34bb4b97024691687a541693dde71e7d442ed271ee136039a6f` |
| main | `51ba87f5c80cd24201534e828521baa970c2eea1` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261208215032` |
| Namn | `439_kritisk_plan_omforsok` |
| Installationstid | 2026-12-08 21:50:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '439 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48169554574', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kritisk_omforsok_439 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`c0976c76d86c9985095eb4da6b03f97c`), en sats | lika |
| Självtest i drift | zeus_selftest_kritisk_omforsok_439 4/4 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-08T21:50:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "51ba87f5c80cd24201534e828521baa970c2eea1",
  "migration_ledger": [
    {
      "version": "20261208215032",
      "name": "439_kritisk_plan_omforsok",
      "checksum_md5": "c0976c76d86c9985095eb4da6b03f97c",
      "sha256": "75aac7c5d3fe6358f8bb1e1f7635b9ba4699e08e16565d45fd29b201062a335c",
      "checksum_avser": "markörraden plus supabase/migrations/439_kritisk_plan_omforsok.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kritisk_omforsok_439 4/4"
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
    "GitHub Actions run 48169554574",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-08: \"Ja, driftsätt när CI är grön\"",
    "supabase_migrations.schema_migrations 20261208215032"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
