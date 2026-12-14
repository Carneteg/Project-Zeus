# Kvitto: 457 i drift (2026-12-14)

**Beslut:** Tobias ja för 457 står i `supabase/migrations/DRIFT_JA.json` (2026-12-14: "Ja, driftsätt 457"). GitHub Actions run 49286547021 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/457_stripe_forsta_manad.sql` |
| Filens sha256 (godkänd) | `9096840723e0e714fb233a37a3f81151b379721fd8558144408aab226a7b7685` |
| main | `b535a8e086e532fde81784921893fcf884081b9b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261214123048` |
| Namn | `457_stripe_forsta_manad` |
| Installationstid | 2026-12-14 12:30:48 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '457 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49286547021', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 6 *** 0 *** / zeus_selftest_stripe_forsta_manad_457 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`f13e3e06699ec8320f843c6cbdbd4743`), en sats | lika |
| Självtest i drift | zeus_selftest_stripe_forsta_manad_457 4/4 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/173/1 → 27/0/173/1 |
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
  "verified_at": "2026-12-14T12:30:48Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b535a8e086e532fde81784921893fcf884081b9b",
  "migration_ledger": [
    {
      "version": "20261214123048",
      "name": "457_stripe_forsta_manad",
      "checksum_md5": "f13e3e06699ec8320f843c6cbdbd4743",
      "sha256": "69657338e1f4ace4806d05e2532d8de211f87c007a43f6db5466c430adb45de8",
      "checksum_avser": "markörraden plus supabase/migrations/457_stripe_forsta_manad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_stripe_forsta_manad_457 4/4"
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
    "GitHub Actions run 49286547021",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-14: \"Ja, driftsätt 457\"",
    "supabase_migrations.schema_migrations 20261214123048"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
