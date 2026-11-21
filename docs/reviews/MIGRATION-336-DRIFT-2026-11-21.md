# Kvitto: 336 i drift (2026-11-21)

**Beslut:** Tobias ja för 336 står i `supabase/migrations/DRIFT_JA.json` (2026-11-20: "ja 336 c9b498e2"). GitHub Actions run 44862164616 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/336_routning_skriva_luna.sql` |
| Filens sha256 (godkänd) | `c9b498e2344f6dca557b2e713cd26f0664943a364a9ca7265bec67a3e7bea362` |
| main | `3adfda0130461394417f1bbefd71461e92fa00db` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261121033925` |
| Namn | `336_routning_skriva_luna` |
| Installationstid | 2026-11-21 03:39:26 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '336 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44862164616', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 4 *** 1 *** / zeus_selftest_nya_leverantorer_225 7/7 zeus_selftest_openai_aistudio_244 7/7 zeus_selftest_utan_sparr_241 7/7 zeus_selftest_routning_skriva_336 6/6 |
| Lagrad md5 = md5 av körtexten (`68911411d93084d4599ca3302d87430b`), en sats | lika |
| Självtest i drift | zeus_selftest_nya_leverantorer_225 7/7 zeus_selftest_openai_aistudio_244 7/7 zeus_selftest_utan_sparr_241 7/7 zeus_selftest_routning_skriva_336 6/6 |
| DDL-vakt | 9 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-21T03:39:26Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3adfda0130461394417f1bbefd71461e92fa00db",
  "migration_ledger": [
    {
      "version": "20261121033925",
      "name": "336_routning_skriva_luna",
      "checksum_md5": "68911411d93084d4599ca3302d87430b",
      "sha256": "47fd3c3ceafdcfd24ac155ccce3a4709c242eac991d614fbe70f65f1de4bae2e",
      "checksum_avser": "markörraden plus supabase/migrations/336_routning_skriva_luna.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nya_leverantorer_225 7/7 zeus_selftest_openai_aistudio_244 7/7 zeus_selftest_utan_sparr_241 7/7 zeus_selftest_routning_skriva_336 6/6"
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
    "GitHub Actions run 44862164616",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-20: \"ja 336 c9b498e2\"",
    "supabase_migrations.schema_migrations 20261121033925"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
