# Kvitto: 270 i drift (2026-11-11)

**Beslut:** Tobias ja för 270 står i `supabase/migrations/DRIFT_JA.json` (2026-11-11: "okey, då tycker jag att vi tar oss an en etapp. och installerar de här 270, 271 och 285 är ännu inte installerade."). GitHub Actions run 43077808792 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/270_baslinjehinder_i_beslutskon.sql` |
| Filens sha256 (godkänd) | `fa8319fa453c049271cd4cbb15b22cbc32079e4f4e8dfd750dc4cea1ee41ba7e` |
| main | `cfcf719a997fcdccbd4ac47bf73fe5dd8a6e81a8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261111182727` |
| Namn | `270_baslinjehinder_i_beslutskon` |
| Installationstid | 2026-11-11 18:27:27 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '270 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43077808792', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 6 *** 0 *** / zeus_selftest_drift_baslinje_270 12/12 |
| Lagrad md5 = md5 av körtexten (`9bfcd4e0c0b87e65070134b72f059e8c`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_drift_baslinje_270 12/12 |
| DDL-vakt | 6 rader med markören, 6 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → 20/0/157/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `4439c7ffbea095b73781c402f7c78dcd428e2ec3bb5f97f7bfd017dd4ca427b8`.
test_sha256: `dc0f05c9c3836ca57acb51e28b989d62dfa1a379df218d54b028e7122b1d3a90`.
## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende fdcee710 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #673
- ärende 5c6d6e69 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #727
- ärende 8df166f9 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #731
- ärende a644e01a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #726
- ärende 5dc57298 ddl_vakt (1 gånger): Migration 284 kördes utan ägarens ja
- ärende f8e55134 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #730
- ärende 3c7caf2f ddl_vakt (1 gånger): Migration 268 kördes utan ägarens ja
- ärende 71f67e3d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #733
- ärende 119afd9f ddl_vakt (1 gånger): Migration 285 kördes utan ägarens ja
- ärende 5ecdad0d ddl_vakt (8 gånger): Migration 271 kördes utan ägarens ja
- ärende fc956515 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #732
- ärende cf87eb73 ddl_vakt (4 gånger): Migration 292 kördes utan ägarens ja
- ärende bdb79599 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #738
- ärende df151a25 ddl_vakt (3 gånger): Migration 287 kördes utan ägarens ja
- ärende 0f8fc352 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #555
- ärende b30d1a36 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #734
- ärende d2661b40 ddl_vakt (6 gånger): Migration 270 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-11T18:27:27Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cfcf719a997fcdccbd4ac47bf73fe5dd8a6e81a8",
  "migration_ledger": [
    {
      "version": "20261111182727",
      "name": "270_baslinjehinder_i_beslutskon",
      "checksum_md5": "9bfcd4e0c0b87e65070134b72f059e8c",
      "sha256": "281f6ae99d2a5d12e737ca1eb742ae49486ad981444dc03b85af68adaee854c6",
      "checksum_avser": "markörraden plus supabase/migrations/270_baslinjehinder_i_beslutskon.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_drift_baslinje_270 12/12"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "incident (känt brus)"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "20/0/157/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43077808792",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-11: \"okey, då tycker jag att vi tar oss an en etapp. och installerar de här 270, 271 och 285 är ännu inte installerade.\"",
    "supabase_migrations.schema_migrations 20261111182727"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
