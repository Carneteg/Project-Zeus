# Kvitto: 335 i drift (2026-11-20)

**Beslut:** Tobias ja för 335 står i `supabase/migrations/DRIFT_JA.json` (2026-11-20: "ja 335"). GitHub Actions run 44692743009 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/335_kontrollprov_skriva.sql` |
| Filens sha256 (godkänd) | `49fad728c154803167b92881d90f894f9ef1f40d079601e6e82cc340b75a4a86` |
| main | `a32d57b4e1e5441f47618d85dfcd9ff766849bc4` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261120070935` |
| Namn | `335_kontrollprov_skriva` |
| Installationstid | 2026-11-20 07:10:06 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '335 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44692743009', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 30 *** 0 *** *** 1 *** 0 *** *** 205 *** 0 *** *** 39 *** 0 *** *** 1 *** 0 *** *** 6 *** 0 *** *** 2 *** 0 *** *** 128 *** 0 *** *** 8 *** 2 *** *** 2 *** 0 *** *** 1 *** 0 *** *** 12 *** 0 *** *** 6 *** 0 *** *** 14 *** 0 *** *** 12 *** 0 *** *** 63 *** 0 *** *** 13 *** 0 *** / zeus_selftest_larm_utreds_inte_284 6/6 zeus_selftest_kontrollprov_335 18/18 |
| Lagrad md5 = md5 av körtexten (`966dcc496823e49af95684b944443466`), en sats | lika |
| Självtest i drift | zeus_selftest_larm_utreds_inte_284 6/6 zeus_selftest_kontrollprov_335 18/18 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-20T07:10:06Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "a32d57b4e1e5441f47618d85dfcd9ff766849bc4",
  "migration_ledger": [
    {
      "version": "20261120070935",
      "name": "335_kontrollprov_skriva",
      "checksum_md5": "966dcc496823e49af95684b944443466",
      "sha256": "ccd341dac2eec9a090b2c9bdb57e25cf78c4766a69ee3a0916045837441b0058",
      "checksum_avser": "markörraden plus supabase/migrations/335_kontrollprov_skriva.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_larm_utreds_inte_284 6/6 zeus_selftest_kontrollprov_335 18/18"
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
    "GitHub Actions run 44692743009",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-20: \"ja 335\"",
    "supabase_migrations.schema_migrations 20261120070935"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
