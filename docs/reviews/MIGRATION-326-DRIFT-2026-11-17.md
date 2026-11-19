# Kvitto: 326 i drift (2026-11-17)

**Beslut:** Tobias ja för 326 står i `supabase/migrations/DRIFT_JA.json` (2026-11-17: "3 ja"). GitHub Actions run 44040905680 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/326_fable_bort_koda_stor.sql` |
| Filens sha256 (godkänd) | `91171a3ca4977bf79c9ca66b05832d5c6e1f239f87ee6b1cebdba02fdbcc6b94` |
| main | `e522bdd8f8cae2932d60b01f86700d1d0c2382bb` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261117074440` |
| Namn | `326_fable_bort_koda_stor` |
| Installationstid | 2026-11-17 07:44:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '326 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44040905680', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 12 *** 1 *** / zeus_selftest_modellval_uppgift 6/6 zeus_selftest_fable_koda_stor_326 6/6 |
| Lagrad md5 = md5 av körtexten (`795d22a1aa287048066f281c66179608`), en sats | lika |
| Självtest i drift | zeus_selftest_modellval_uppgift 6/6 zeus_selftest_fable_koda_stor_326 6/6 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-17T07:44:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "e522bdd8f8cae2932d60b01f86700d1d0c2382bb",
  "migration_ledger": [
    {
      "version": "20261117074440",
      "name": "326_fable_bort_koda_stor",
      "checksum_md5": "795d22a1aa287048066f281c66179608",
      "sha256": "d541020255daa2242c1b363504405341efba15217891d80cf4a6f57d5b8c8183",
      "checksum_avser": "markörraden plus supabase/migrations/326_fable_bort_koda_stor.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_modellval_uppgift 6/6 zeus_selftest_fable_koda_stor_326 6/6"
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
    "GitHub Actions run 44040905680",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-17: \"3 ja\"",
    "supabase_migrations.schema_migrations 20261117074440"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (2026-11-17)

- `zeus-drift-godkand` körning 64 (run 44040905680).
- `supabase_migrations.schema_migrations`: 20261117074440 `326_fable_bort_koda_stor`.
- Lagrad md5: `795d22a1aa287048066f281c66179608`.
- Självtest:
  - `zeus_selftest_modellval_uppgift()`: 6/6
  - `zeus_selftest_fable_koda_stor_326()`: 6/6
- Advisors: 23/0/160/1, oförändrat.
- Samma PR tar också med kvittona för 327 (#873), 329 (#874), 328 (#875) och 331 (#879), samlat enligt Tobias kostnadsbeslut 2026-11-16 om ett kvitto per dygn.
