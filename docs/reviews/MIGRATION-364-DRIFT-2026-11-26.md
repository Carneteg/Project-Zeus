# Kvitto: 364 i drift (2026-11-26)

**Beslut:** Tobias ja för 364 står i `supabase/migrations/DRIFT_JA.json` (2026-11-26: "ja 364 1605f38e"). GitHub Actions run 45878362723 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/364_arbetsfordelare.sql` |
| Filens sha256 (godkänd) | `1605f38e8d51c3daf5459c86ac120adb1aadbd3650bdb0f5a93c84adc4bec216` |
| main | `2ff1368e2d6d5832156222b89d158899d0544fb2` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261126184545` |
| Namn | `364_arbetsfordelare` |
| Installationstid | 2026-11-26 18:45:48 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '364 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45878362723', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 27 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 2 *** 0 *** *** 25 *** 0 *** *** 2 *** 0 *** *** 10 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_arbetsfordelare_364 8/8 |
| Lagrad md5 = md5 av körtexten (`7a0540aa62346fff38ccb440d7c847f2`), en sats | lika |
| Självtest i drift | zeus_selftest_arbetsfordelare_364 8/8 |
| DDL-vakt | 25 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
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
- ärende bed284fc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1103
- ärende bdc8f8ce merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1087

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-26T18:45:48Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2ff1368e2d6d5832156222b89d158899d0544fb2",
  "migration_ledger": [
    {
      "version": "20261126184545",
      "name": "364_arbetsfordelare",
      "checksum_md5": "7a0540aa62346fff38ccb440d7c847f2",
      "sha256": "3bdfca4a13f01505730f41afe12fae04d00cc636545a4950d09bd808e908a166",
      "checksum_avser": "markörraden plus supabase/migrations/364_arbetsfordelare.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_arbetsfordelare_364 8/8"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45878362723",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-26: \"ja 364 1605f38e\"",
    "supabase_migrations.schema_migrations 20261126184545"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
