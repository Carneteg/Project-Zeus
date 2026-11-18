# Kvitto: 327 i drift (2026-11-17)

**Beslut:** Tobias ja för 327 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "det ingår i ditt mandat"). GitHub Actions run 44063277298 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/327_byggplan_repovillkor.sql` |
| Filens sha256 (godkänd) | `9359ddeb6e6ab3a82479fe6d853f1974227e87c9ccd8cee2570c3d3808fa8b41` |
| main | `0d7c7f48dc6d03fc83af3ecc27764b4fe7d04166` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261117101702` |
| Namn | `327_byggplan_repovillkor` |
| Installationstid | 2026-11-17 10:17:02 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '327 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44063277298', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_byggplan_repo_327 4/4 |
| Lagrad md5 = md5 av körtexten (`7f00ff94e85188a28b7865308968f66b`), en sats | lika |
| Självtest i drift | zeus_selftest_byggplan_repo_327 4/4 |
| DDL-vakt | 13 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-17T10:17:02Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "0d7c7f48dc6d03fc83af3ecc27764b4fe7d04166",
  "migration_ledger": [
    {
      "version": "20261117101702",
      "name": "327_byggplan_repovillkor",
      "checksum_md5": "7f00ff94e85188a28b7865308968f66b",
      "sha256": "60f3e95231b84c871dd3ee3e8f6eca569105c60931a762edc0f3ee62d07799dc",
      "checksum_avser": "markörraden plus supabase/migrations/327_byggplan_repovillkor.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_byggplan_repo_327 4/4"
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
    "GitHub Actions run 44063277298",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"det ingår i ditt mandat\"",
    "supabase_migrations.schema_migrations 20261117101702"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (2026-11-17)

- `zeus-drift-godkand` körning 65 (run 44063277298).
- `supabase_migrations.schema_migrations`: 20261117101702 `327_byggplan_repovillkor`.
- Självtest:
  - `zeus_selftest_byggplan_repo_327()`: 4/4
- Advisors: 23/0/160/1, oförändrat.
