# Kvitto: 338 i drift (2026-11-19)

**Beslut:** Tobias ja för 338 står i `supabase/migrations/DRIFT_JA.json` (2026-11-19: "Ja 338"). GitHub Actions run 44620887613 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/338_nattprov_fixturer.sql` |
| Filens sha256 (godkänd) | `2ced1cfaf28521a0fbe5af5a92c586ad4e1e64e8d579ccd350e1454ec2cd4030` |
| main | `ea079de691a49683c1367080783ad3bfdb293ad9` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261119213939` |
| Namn | `338_nattprov_fixturer` |
| Installationstid | 2026-11-19 21:39:39 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '338 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44620887613', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_l_stadning_333 9/9 zeus_selftest_utfall 4/4 |
| Lagrad md5 = md5 av körtexten (`0527152c5d8b082e848523cc03239db7`), en sats | lika |
| Självtest i drift | zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_l_stadning_333 9/9 zeus_selftest_utfall 4/4 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/162/1 → 23/0/162/1 |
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
  "verified_at": "2026-11-19T21:39:39Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ea079de691a49683c1367080783ad3bfdb293ad9",
  "migration_ledger": [
    {
      "version": "20261119213939",
      "name": "338_nattprov_fixturer",
      "checksum_md5": "0527152c5d8b082e848523cc03239db7",
      "sha256": "815b65b2bf3462891893fb17c6513d6003bf4f1cf94b38ac3c641593bd2cc723",
      "checksum_avser": "markörraden plus supabase/migrations/338_nattprov_fixturer.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_l_stadning_333 9/9 zeus_selftest_utfall 4/4"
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
      "utfall": "23/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 44620887613",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-19: \"Ja 338\"",
    "supabase_migrations.schema_migrations 20261119213939"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
