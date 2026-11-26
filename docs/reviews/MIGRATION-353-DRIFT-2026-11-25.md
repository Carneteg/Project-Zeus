# Kvitto: 353 i drift (2026-11-25)

**Beslut:** Tobias ja för 353 står i `supabase/migrations/DRIFT_JA.json` (2026-11-25: "ja 353 3f6d995e"). GitHub Actions run 45659163806 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/353_routning_skriva_fordelning.sql` |
| Filens sha256 (godkänd) | `3f6d995e98706abf997c16af2f8dab1d2b08369234b8ec270bac19ffd4399478` |
| main | `3abdd49e44329f753c020c9c879a8812e5b9057f` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261125165627` |
| Namn | `353_routning_skriva_fordelning` |
| Installationstid | 2026-11-25 16:56:28 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '353 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45659163806', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_nya_leverantorer_225 7/7 zeus_selftest_utan_sparr_241 7/7 zeus_selftest_kontrollprov_335 18/18 zeus_selftest_routning_skriva_353 8/8 |
| Lagrad md5 = md5 av körtexten (`9affa6246fbb52c2cdc14030805007ed`), en sats | lika |
| Självtest i drift | zeus_selftest_nya_leverantorer_225 7/7 zeus_selftest_utan_sparr_241 7/7 zeus_selftest_kontrollprov_335 18/18 zeus_selftest_routning_skriva_353 8/8 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026
- ärende 3a93c2ca merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1048
- ärende 5957a170 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1055
- ärende 36d08bd1 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1079
- ärende edcb427f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1069
- ärende b72b15b6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1090
- ärende 9a07cb56 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1046

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-25T16:56:28Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3abdd49e44329f753c020c9c879a8812e5b9057f",
  "migration_ledger": [
    {
      "version": "20261125165627",
      "name": "353_routning_skriva_fordelning",
      "checksum_md5": "9affa6246fbb52c2cdc14030805007ed",
      "sha256": "31bd270744317a477f6ee1132e4267a4fb31257d369c1149b305540873d2fa44",
      "checksum_avser": "markörraden plus supabase/migrations/353_routning_skriva_fordelning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nya_leverantorer_225 7/7 zeus_selftest_utan_sparr_241 7/7 zeus_selftest_kontrollprov_335 18/18 zeus_selftest_routning_skriva_353 8/8"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45659163806",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-25: \"ja 353 3f6d995e\"",
    "supabase_migrations.schema_migrations 20261125165627"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
