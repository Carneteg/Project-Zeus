# Kvitto: 330 i drift (2026-11-18)

**Beslut:** Tobias ja för 330 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "ja till dessa: Läsrätt till importerade Carneteg-repon (Mingle)"). GitHub Actions run 44248170418 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/330_kallrepo_import_las.sql` |
| Filens sha256 (godkänd) | `b892bf07e74b8f54f79f7250fcd6707852414170e01748df239e0b6def4bafb9` |
| main | `4c09d1479d42acca07ee759f407dfb288ca60617` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261118060123` |
| Namn | `330_kallrepo_import_las` |
| Installationstid | 2026-11-18 06:01:23 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '330 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44248170418', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kallrepo_import_330 5/5 |
| Lagrad md5 = md5 av körtexten (`9919a006ee7fa9eb3494e668c8bbd0d9`), en sats | lika |
| Självtest i drift | zeus_selftest_kallrepo_import_330 5/5 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-18T06:01:23Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4c09d1479d42acca07ee759f407dfb288ca60617",
  "migration_ledger": [
    {
      "version": "20261118060123",
      "name": "330_kallrepo_import_las",
      "checksum_md5": "9919a006ee7fa9eb3494e668c8bbd0d9",
      "sha256": "0a7b0d2923c884141ea57a814b2cfe34e596a668d0ecf3cd46850f1add7d13b4",
      "checksum_avser": "markörraden plus supabase/migrations/330_kallrepo_import_las.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kallrepo_import_330 5/5"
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
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"ja till dessa: Läsrätt till importerade Carneteg-repon (Mingle)\"",
    "supabase_migrations.schema_migrations 20261118060123"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
