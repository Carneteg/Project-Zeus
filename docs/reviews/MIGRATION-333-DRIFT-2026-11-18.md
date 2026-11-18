# Kvitto: 333 i drift (2026-11-18)

**Beslut:** Tobias ja för 333 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "Ja 333"). GitHub Actions run 44248170418 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/333_l_stadning.sql` |
| Filens sha256 (godkänd) | `84d45727a43b19a109f12afbc6fd50a1afd15ac49f5bfb8e5c1fc3baf5ce2634` |
| main | `4c09d1479d42acca07ee759f407dfb288ca60617` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261118060229` |
| Namn | `333_l_stadning` |
| Installationstid | 2026-11-18 06:02:30 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '333 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44248170418', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 2 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_incidenter_261 16/16 zeus_selftest_styrkontrakt 8/8 zeus_selftest_fable_koda_stor_326 6/6 zeus_selftest_modellval_uppgift 6/6 zeus_selftest_byggplan_repo_327 4/4 zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_l_stadning_333 9/9 |
| Lagrad md5 = md5 av körtexten (`0c314dec5bcfc8d26643804f15894431`), en sats | lika |
| Självtest i drift | zeus_selftest_incidenter_261 16/16 zeus_selftest_styrkontrakt 8/8 zeus_selftest_fable_koda_stor_326 6/6 zeus_selftest_modellval_uppgift 6/6 zeus_selftest_byggplan_repo_327 4/4 zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_l_stadning_333 9/9 |
| DDL-vakt | 12 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/160/1 → 23/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja
- ärende 16b1a283 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #816
- ärende 8a1b189d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #815
- ärende 59614f7a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #814
- ärende cc890fc7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #823
- ärende 39addc57 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #826
- ärende f592ab55 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #829
- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 09b7ef11 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #827
- ärende 62b6748d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #828
- ärende 0585a180 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #833
- ärende 874b9afc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #836
- ärende e660b92f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #799
- ärende d3fe5421 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #832
- ärende 453a3c1d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #838
- ärende 2ce10b60 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #834

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-18T06:02:30Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4c09d1479d42acca07ee759f407dfb288ca60617",
  "migration_ledger": [
    {
      "version": "20261118060229",
      "name": "333_l_stadning",
      "checksum_md5": "0c314dec5bcfc8d26643804f15894431",
      "sha256": "3ca51b4d0d6b96efea9794746c6d8fb2b050fb56fe424b11855fde49db194490",
      "checksum_avser": "markörraden plus supabase/migrations/333_l_stadning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_incidenter_261 16/16 zeus_selftest_styrkontrakt 8/8 zeus_selftest_fable_koda_stor_326 6/6 zeus_selftest_modellval_uppgift 6/6 zeus_selftest_byggplan_repo_327 4/4 zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_l_stadning_333 9/9"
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
      "utfall": "23/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 44248170418",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"Ja 333\"",
    "supabase_migrations.schema_migrations 20261118060229"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
