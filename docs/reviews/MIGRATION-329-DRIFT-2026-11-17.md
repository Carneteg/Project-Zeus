# Kvitto: 329 i drift (2026-11-17)

**Beslut:** Tobias ja för 329 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "det ingår i ditt mandat"). GitHub Actions run 44068013279 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/329_github_avrakning_grans.sql` |
| Filens sha256 (godkänd) | `fc8ed7b7d6898eb1d6a301a6f7c8772491e26c198f5c696b42886fb5348522e6` |
| main | `44ce7ec69c29d482773557dcc268ce4fd431748c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261117104759` |
| Namn | `329_github_avrakning_grans` |
| Installationstid | 2026-11-17 10:47:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '329 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44068013279', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_github_prisrad_323 5/5 zeus_selftest_github_avrakning_329 3/3 |
| Lagrad md5 = md5 av körtexten (`be3d7de2c3fbaf31cb7aab3712d5c157`), en sats | lika |
| Självtest i drift | zeus_selftest_github_prisrad_323 5/5 zeus_selftest_github_avrakning_329 3/3 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-17T10:47:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "44ce7ec69c29d482773557dcc268ce4fd431748c",
  "migration_ledger": [
    {
      "version": "20261117104759",
      "name": "329_github_avrakning_grans",
      "checksum_md5": "be3d7de2c3fbaf31cb7aab3712d5c157",
      "sha256": "f90f767b2df14e05fd7af524de284e1ac5964912835efcbd124c317da044b1e3",
      "checksum_avser": "markörraden plus supabase/migrations/329_github_avrakning_grans.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_github_prisrad_323 5/5 zeus_selftest_github_avrakning_329 3/3"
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
    "GitHub Actions run 44068013279",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"det ingår i ditt mandat\"",
    "supabase_migrations.schema_migrations 20261117104759"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (2026-11-17)

- `zeus-drift-godkand` körning 66 (run 44068013279).
- `supabase_migrations.schema_migrations`: 20261117104759 `329_github_avrakning_grans`.
- Självtest:
  - `zeus_selftest_github_avrakning_329()`: 3/3
  - `zeus_selftest_github_prisrad_323()`: 5/5
- Advisors: 23/0/160/1, oförändrat.
