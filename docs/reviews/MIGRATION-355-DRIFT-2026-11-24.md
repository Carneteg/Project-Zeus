# Kvitto: 355 i drift (2026-11-24)

**Beslut:** Tobias ja för 355 står i `supabase/migrations/DRIFT_JA.json` (2026-11-24: "ja 355"). GitHub Actions run 45469798546 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/355_sjalvtest_platstak.sql` |
| Filens sha256 (godkänd) | `491d97bba8aa30168a88873aa58a2a5e25e7d0d1ab45000d8ea798fb89a2844f` |
| main | `733abf912cbaed93fa9751792277802b941dd52d` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261124192526` |
| Namn | `355_sjalvtest_platstak` |
| Installationstid | 2026-11-24 19:25:39 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '355 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45469798546', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 114 *** 0 *** *** 11 *** 0 *** *** 20 *** 0 *** *** 3 *** 0 *** *** 145 *** 0 *** *** 2 *** 0 *** *** 1 *** 0 *** *** 7 *** 0 *** *** 6 *** 0 *** *** 12 *** 0 *** *** 45 *** 0 *** *** 66 *** 0 *** *** 3 *** 0 *** *** 4 *** 0 *** *** 3 *** 0 *** *** 42 *** 0 *** *** 1 *** 0 *** *** 67 *** 0 *** *** 135 *** 0 *** *** 4 *** 0 *** *** 7 *** 0 *** *** 2 *** 0 *** *** 29 *** 0 *** *** 7 *** 0 *** / zeus_selftest_rokprov_343 10/10 zeus_selftest_platstak_355 5/5 |
| Lagrad md5 = md5 av körtexten (`f14a4432e3d30f11fa12f274dd108ee5`), en sats | lika |
| Självtest i drift | zeus_selftest_rokprov_343 10/10 zeus_selftest_platstak_355 5/5 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Avläsning efter drift (Claude, 2026-11-24 19:3x UTC)

Läst med SELECT och med självtester i ett DO-block som avslutas med raise, så att inget sparas:

| Kontroll | Utfall |
|---|---|
| `supabase_migrations.schema_migrations` | `20261124192526` / `355_sjalvtest_platstak` finns |
| `zeus_selftest_platstak_355` | 5/5 |
| `zeus_selftest_rokprov_baslinje_350` | 5/5 (var 2/5 före 355; det som stoppade 352) |

352:s installationsvakt kräver att 355 står i `i_drift` i STATUS.json, alltså att det här kvittot är mergat (run 45472185652 stoppade med "352 kräver 355, som inte är i drift").

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026
- ärende b39e8e5e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1040
- ärende 08e2ad4a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1032
- ärende d934763e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1037
- ärende e10d0407 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1044
- ärende 2b9dd43b merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1041
- ärende 3a93c2ca merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1048

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-24T19:25:39Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "733abf912cbaed93fa9751792277802b941dd52d",
  "migration_ledger": [
    {
      "version": "20261124192526",
      "name": "355_sjalvtest_platstak",
      "checksum_md5": "f14a4432e3d30f11fa12f274dd108ee5",
      "sha256": "3b267beb348f835c0bbeb0fd6f69ddec6893f485195ec1e6c6c07b5b9493f221",
      "checksum_avser": "markörraden plus supabase/migrations/355_sjalvtest_platstak.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rokprov_343 10/10 zeus_selftest_platstak_355 5/5"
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
    "GitHub Actions run 45469798546",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-24: \"ja 355\"",
    "supabase_migrations.schema_migrations 20261124192526"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
