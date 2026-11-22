# Kvitto: 348 i drift (2026-11-21)

**Beslut:** Tobias ja för 348 står i `supabase/migrations/DRIFT_JA.json` (2026-11-21: "drift ja 348"). GitHub Actions run 44893501209 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/348_nattprov_fixturer_335_261.sql` |
| Filens sha256 (godkänd) | `73a696c4b68b308e9b0d789fec42da793610c33da1317616a0aad7cfea0f1dc4` |
| main | `e3c2622fbec742bfbc3591974435ae687ed35384` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261121101708` |
| Namn | `348_nattprov_fixturer_335_261` |
| Installationstid | 2026-11-21 10:17:08 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '348 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44893501209', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kontrollprov_335 18/18 zeus_selftest_incidenter_261 16/16 |
| Lagrad md5 = md5 av körtexten (`234b90b689ccfd598718ab953d5ea6c4`), en sats | lika |
| Självtest i drift | zeus_selftest_kontrollprov_335 18/18 zeus_selftest_incidenter_261 16/16 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 25/0/162/1 → 25/0/162/1 |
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
  "verified_at": "2026-11-21T10:17:08Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "e3c2622fbec742bfbc3591974435ae687ed35384",
  "migration_ledger": [
    {
      "version": "20261121101708",
      "name": "348_nattprov_fixturer_335_261",
      "checksum_md5": "234b90b689ccfd598718ab953d5ea6c4",
      "sha256": "42d171c96596404375c153fdbc65d512bbb7229b97ec2550b6fd39ab07e9cf9f",
      "checksum_avser": "markörraden plus supabase/migrations/348_nattprov_fixturer_335_261.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kontrollprov_335 18/18 zeus_selftest_incidenter_261 16/16"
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
      "utfall": "25/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 44893501209",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-21: \"drift ja 348\"",
    "supabase_migrations.schema_migrations 20261121101708"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
