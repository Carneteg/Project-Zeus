# Kvitto: 350 i drift (2026-11-22)

**Beslut:** Tobias ja för 350 står i `supabase/migrations/DRIFT_JA.json` (2026-11-22: "ja 350 a9a7e8e6"). GitHub Actions run 45011449257 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/350_rokprov_baslinje.sql` |
| Filens sha256 (godkänd) | `a9a7e8e6c7ce1258d774f3af725cb14ad9cefcc43addb1ede1e978d518b6b7c5` |
| main | `ed784e961c777b40bbaf87ef9a7c8412e8689f55` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261122101515` |
| Namn | `350_rokprov_baslinje` |
| Installationstid | 2026-11-22 10:15:17 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '350 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45011449257', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 3 *** 0 *** *** 6 *** 0 *** *** 1 *** 0 *** *** 3 *** 0 *** *** 2 *** 0 *** / zeus_selftest_rokprov_baslinje_350 5/5 |
| Lagrad md5 = md5 av körtexten (`5e01d029eb85636bdfc7b0cd25d8da7b`), en sats | lika |
| Självtest i drift | zeus_selftest_rokprov_baslinje_350 5/5 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende 298b3692 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1000

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-22T10:15:17Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ed784e961c777b40bbaf87ef9a7c8412e8689f55",
  "migration_ledger": [
    {
      "version": "20261122101515",
      "name": "350_rokprov_baslinje",
      "checksum_md5": "5e01d029eb85636bdfc7b0cd25d8da7b",
      "sha256": "6fd8986c927061f55740ffae65e04b214e6dd721e2cbd407e2da17bbcffed965",
      "checksum_avser": "markörraden plus supabase/migrations/350_rokprov_baslinje.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rokprov_baslinje_350 5/5"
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
    "GitHub Actions run 45011449257",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-22: \"ja 350 a9a7e8e6\"",
    "supabase_migrations.schema_migrations 20261122101515"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
