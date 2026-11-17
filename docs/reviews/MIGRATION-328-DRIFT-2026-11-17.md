# Kvitto: 328 i drift (2026-11-17)

**Beslut:** Tobias ja för 328 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "det ingår i ditt mandat"). GitHub Actions run 44072922385 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/328_fortsattning_nekad.sql` |
| Filens sha256 (godkänd) | `c16ad5ed0d43840c1cebcfd20ca49d964ee9dbfaff53b167d622f2a588440d7f` |
| main | `3d7765a6bdb012e5b1a2d9a68c4ca3361214f47f` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261117111959` |
| Namn | `328_fortsattning_nekad` |
| Installationstid | 2026-11-17 11:19:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '328 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44072922385', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_fortsattning_nekad_328 3/3 |
| Lagrad md5 = md5 av körtexten (`fc547643d76b19111606fd8065cd5afc`), en sats | lika |
| Självtest i drift | zeus_selftest_fortsattning_nekad_328 3/3 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-17T11:19:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3d7765a6bdb012e5b1a2d9a68c4ca3361214f47f",
  "migration_ledger": [
    {
      "version": "20261117111959",
      "name": "328_fortsattning_nekad",
      "checksum_md5": "fc547643d76b19111606fd8065cd5afc",
      "sha256": "a4534b212dfa0127a43f2a0afea801dde7dce84ddc7e69210f626124efc28cce",
      "checksum_avser": "markörraden plus supabase/migrations/328_fortsattning_nekad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_fortsattning_nekad_328 3/3"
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
    "GitHub Actions run 44072922385",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"det ingår i ditt mandat\"",
    "supabase_migrations.schema_migrations 20261117111959"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (2026-11-17)

- `zeus-drift-godkand` körning 67 (run 44072922385).
- `supabase_migrations.schema_migrations`: 20261117111959 `328_fortsattning_nekad`.
- Självtest:
  - `zeus_selftest_fortsattning_nekad_328()`: 3/3
  - `zeus_selftest_rapport_uppfoljning_319()`: 11/11
- Advisors: 23/0/160/1, oförändrat.
