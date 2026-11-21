# Kvitto: 342 i drift (2026-11-20)

**Beslut:** Tobias ja för 342 står i `supabase/migrations/DRIFT_JA.json` (2026-11-20: "ja 342 b9dc910c"). GitHub Actions run 44797833607 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/342_moln_lasordning.sql` |
| Filens sha256 (godkänd) | `b9dc910c81e286d53798ca91e5589bf00755c5cd871539d3549d7ad96cb36aa5` |
| main | `012bb02f242343bc7beef3c3d4e2c42cb918a434` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261120185930` |
| Namn | `342_moln_lasordning` |
| Installationstid | 2026-11-20 18:59:30 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '342 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44797833607', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_moln_lasordning_342 5/5 |
| Lagrad md5 = md5 av körtexten (`b69f0f02b7ce6736abe20e6044dc54b6`), en sats | lika |
| Självtest i drift | zeus_selftest_moln_lasordning_342 5/5 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 25/0/162/1 (+2 övriga) → 25/0/162/1 (+2 övriga) |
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
  "verified_at": "2026-11-20T18:59:30Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "012bb02f242343bc7beef3c3d4e2c42cb918a434",
  "migration_ledger": [
    {
      "version": "20261120185930",
      "name": "342_moln_lasordning",
      "checksum_md5": "b69f0f02b7ce6736abe20e6044dc54b6",
      "sha256": "b864d38d85d35dbdc9af76af6bc07c5aba024785f6906a4b87a1a5de675e5aac",
      "checksum_avser": "markörraden plus supabase/migrations/342_moln_lasordning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_moln_lasordning_342 5/5"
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
      "utfall": "25/0/162/1 (+2 övriga), väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 44797833607",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-20: \"ja 342 b9dc910c\"",
    "supabase_migrations.schema_migrations 20261120185930"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
