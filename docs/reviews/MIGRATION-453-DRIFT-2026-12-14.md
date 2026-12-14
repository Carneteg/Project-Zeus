# Kvitto: 453 i drift (2026-12-14)

**Beslut:** Tobias ja för 453 står i `supabase/migrations/DRIFT_JA.json` (2026-12-13: "drift ja 453 och 454 och jag mergar de andra när det är klara för det"). GitHub Actions run 49269076164 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/453_stripe_abonnemang.sql` |
| Filens sha256 (godkänd) | `5414026f3ba683bb17f320b5ec08a016a39ed000a878fd8c064e2a05ed4ba23f` |
| main | `b8bbfbee70f4295811a96f2293b8308fc1c0b6f9` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261214105053` |
| Namn | `453_stripe_abonnemang` |
| Installationstid | 2026-12-14 10:50:53 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '453 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49269076164', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_stripe_abonnemang_453 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`ab5ad8504c219358b7396ab771787242`), en sats | lika |
| Självtest i drift | zeus_selftest_stripe_abonnemang_453 4/4 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/173/1 → 26/0/173/1 |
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
  "verified_at": "2026-12-14T10:50:53Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b8bbfbee70f4295811a96f2293b8308fc1c0b6f9",
  "migration_ledger": [
    {
      "version": "20261214105053",
      "name": "453_stripe_abonnemang",
      "checksum_md5": "ab5ad8504c219358b7396ab771787242",
      "sha256": "aa25bdbdec651a20108fe72cf17c6041fba901ba8395e555be15b83ea73f634b",
      "checksum_avser": "markörraden plus supabase/migrations/453_stripe_abonnemang.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_stripe_abonnemang_453 4/4"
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
      "utfall": "26/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49269076164",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-13: \"drift ja 453 och 454 och jag mergar de andra när det är klara för det\"",
    "supabase_migrations.schema_migrations 20261214105053"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
