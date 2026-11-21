# Kvitto: 340 i drift (2026-11-20)

**Beslut:** Tobias ja för 340 står i `supabase/migrations/DRIFT_JA.json` (2026-11-20: "ja 340"). GitHub Actions run 44707496421 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/340_utredning_markering.sql` |
| Filens sha256 (godkänd) | `b685bf66e66506d8c79ef622cc447b5fd69ab1af64cc4ca2e871fd239d7ba897` |
| main | `77f0b6aa171bed61314d43af2aa452ac0305872b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261120090425` |
| Namn | `340_utredning_markering` |
| Installationstid | 2026-11-20 09:04:29 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '340 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44707496421', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 6 *** 0 *** *** 18 *** 0 *** *** 10 *** 0 *** *** 10 *** 0 *** *** 31 *** 0 *** *** 1 *** 0 *** / zeus_selftest_utredning_markering_340 6/6 |
| Lagrad md5 = md5 av körtexten (`59d5a286536f87f3fb6bf87d4be13ea7`), en sats | lika |
| Självtest i drift | zeus_selftest_utredning_markering_340 6/6 |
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
  "verified_at": "2026-11-20T09:04:29Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "77f0b6aa171bed61314d43af2aa452ac0305872b",
  "migration_ledger": [
    {
      "version": "20261120090425",
      "name": "340_utredning_markering",
      "checksum_md5": "59d5a286536f87f3fb6bf87d4be13ea7",
      "sha256": "85e9278f9732f6bc4f1446eb0c30816fdd9d781a94c9c25d1424dd18c9da4ffc",
      "checksum_avser": "markörraden plus supabase/migrations/340_utredning_markering.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_utredning_markering_340 6/6"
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
    "GitHub Actions run 44707496421",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-20: \"ja 340\"",
    "supabase_migrations.schema_migrations 20261120090425"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
