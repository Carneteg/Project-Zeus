# Kvitto: 363 i drift (2026-11-26)

**Beslut:** Tobias ja för 363 står i `supabase/migrations/DRIFT_JA.json` (2026-11-26: "ja 363 c41e320e"). GitHub Actions run 45900572003 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/363_kritisk_planering.sql` |
| Filens sha256 (godkänd) | `c41e320e5db0fd877f72b1a5bf3d92c8eedca1da2f9f60d9e413d475e0d3966d` |
| main | `1789be6a0ed157bdaa7d939614498858493caf7e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261126214913` |
| Namn | `363_kritisk_planering` |
| Installationstid | 2026-11-26 21:49:13 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '363 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45900572003', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 3 *** 0 *** / zeus_selftest_byggplan_repo_327 4/4 zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_utredning_markering_340 6/6 zeus_selftest_kontrollprov_335 18/18 zeus_selftest_routning_skriva_353 8/8 zeus_selftest_kritisk_planering_363 17/17 |
| Lagrad md5 = md5 av körtexten (`44bea0fe44d6953e5baf8f000ff0d050`), en sats | lika |
| Självtest i drift | zeus_selftest_byggplan_repo_327 4/4 zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_utredning_markering_340 6/6 zeus_selftest_kontrollprov_335 18/18 zeus_selftest_routning_skriva_353 8/8 zeus_selftest_kritisk_planering_363 17/17 |
| DDL-vakt | 19 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende d17f106b merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1108
- ärende 00083c9e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1107

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-26T21:49:13Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1789be6a0ed157bdaa7d939614498858493caf7e",
  "migration_ledger": [
    {
      "version": "20261126214913",
      "name": "363_kritisk_planering",
      "checksum_md5": "44bea0fe44d6953e5baf8f000ff0d050",
      "sha256": "cbd86987925bc84df25e54b579b714d836de8b6ac2f77902bc1e943e1f706d2b",
      "checksum_avser": "markörraden plus supabase/migrations/363_kritisk_planering.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_byggplan_repo_327 4/4 zeus_selftest_kallrepo_import_330 5/5 zeus_selftest_utredning_markering_340 6/6 zeus_selftest_kontrollprov_335 18/18 zeus_selftest_routning_skriva_353 8/8 zeus_selftest_kritisk_planering_363 17/17"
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
    "GitHub Actions run 45900572003",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-26: \"ja 363 c41e320e\"",
    "supabase_migrations.schema_migrations 20261126214913"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
