# Kvitto: 320 i drift (2026-11-16)

**Beslut:** Tobias ja för 320 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "Ja, merga och driftsätt 320"). GitHub Actions run 43845400141 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/320_cockpit_fraga_uppfoljning.sql` |
| Filens sha256 (godkänd) | `8c708071a3f8470f004033aa8da517244b046ea9df9425e2bed1a005fc4a4ddb` |
| main | `64a0d04a0ce0d3b2b955d0d68c86f3fe7e31e878` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116100427` |
| Namn | `320_cockpit_fraga_uppfoljning` |
| Installationstid | 2026-11-16 10:04:27 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '320 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43845400141', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_mergevakt_cockpit_ja_316 25/25 zeus_selftest_cockpit_fraga_320 9/9 |
| Lagrad md5 = md5 av körtexten (`57ac6bd4b32cabd3ec5476d18a23f511`), en sats | lika |
| Självtest i drift | zeus_selftest_mergevakt_cockpit_ja_316 25/25 zeus_selftest_cockpit_fraga_320 9/9 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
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
  "verified_at": "2026-11-16T10:04:27Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "64a0d04a0ce0d3b2b955d0d68c86f3fe7e31e878",
  "migration_ledger": [
    {
      "version": "20261116100427",
      "name": "320_cockpit_fraga_uppfoljning",
      "checksum_md5": "57ac6bd4b32cabd3ec5476d18a23f511",
      "sha256": "69f13eac100e3913c2172cbeaeeb1da1b1db668b652657a5f5b57a418c9fdaea",
      "checksum_avser": "markörraden plus supabase/migrations/320_cockpit_fraga_uppfoljning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_mergevakt_cockpit_ja_316 25/25 zeus_selftest_cockpit_fraga_320 9/9"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43845400141",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"Ja, merga och driftsätt 320\"",
    "supabase_migrations.schema_migrations 20261116100427"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-16 11:13 CET, endast SELECT)

- `supabase_migrations.schema_migrations`: senaste är 20261116100427 `320_cockpit_fraga_uppfoljning`.
- md5(prosrc) `zeus_cockpit_rapportera_272(jsonb)`: d54dac9330b83520a51bae459411aa4e.
- md5(prosrc) `zeus_selftest_cockpit_fraga_320`: 48b094344be5f938aa28cc5fe21c72ad.
- md5(prosrc) `zeus_selftest_mergevakt_cockpit_ja_316`: e4371a03e8b22d8d3e8d3d49431efe32.
- `zeus_selftest_cockpit_fraga_320()`: 9/9.
- `zeus_selftest_mergevakt_cockpit_ja_316()`: 25/25.
- Advisors enligt workflowets efterkontroll: 20/0/160/1 (oförändrat).
