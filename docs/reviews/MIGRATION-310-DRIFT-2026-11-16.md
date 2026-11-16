# Kvitto: 310 i drift (2026-11-16)

**Beslut:** Tobias ja för 310 står i `supabase/migrations/DRIFT_JA.json` (2026-11-16: "5. Drift ja"). GitHub Actions run 43926196782 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/310_felko_textlage_omtagning.sql` |
| Filens sha256 (godkänd) | `302938f2306d1221dda106b5a3da71b0f8b77282db9378e9c209ddb0f2fdb93c` |
| main | `a5c5f88bb758678008284e175568a676fa742fef` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261116181208` |
| Namn | `310_felko_textlage_omtagning` |
| Installationstid | 2026-11-16 18:12:08 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '310 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43926196782', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_felko_omtagning_725 13/13 |
| Lagrad md5 = md5 av körtexten (`e4e4560f04dc288fddb28a7e6d4dab72`), en sats | lika |
| Självtest i drift | zeus_selftest_felko_omtagning_725 13/13 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 22/0/160/1 → 22/0/160/1 |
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
  "verified_at": "2026-11-16T18:12:08Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "a5c5f88bb758678008284e175568a676fa742fef",
  "migration_ledger": [
    {
      "version": "20261116181208",
      "name": "310_felko_textlage_omtagning",
      "checksum_md5": "e4e4560f04dc288fddb28a7e6d4dab72",
      "sha256": "52dbb443ae3f86d2af99c6e2cd78bf98308b050f4923525fb0e917a1ff2f77c6",
      "checksum_avser": "markörraden plus supabase/migrations/310_felko_textlage_omtagning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_felko_omtagning_725 13/13"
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
      "utfall": "22/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43926196782",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-16: \"5. Drift ja\"",
    "supabase_migrations.schema_migrations 20261116181208"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-16, bara SELECT)
- **Självtest:** `zeus_selftest_felko_omtagning_725` 13/13.
- **Index:** `agent_events_moln_begaran_310` finns.
- **Advisors (security):** 22/0/160/1, oförändrade.
- Samlat kvitto per dygn: samma PR tar med 324 (#858) och 323.
