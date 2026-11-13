# Kvitto: 282 i drift (2026-11-13)

**Beslut:** Tobias ja för 282 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "godkänt"). GitHub Actions run 43434131019 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/282_projektimport_isolerad_fixtur.sql` |
| Filens sha256 (godkänd) | `e1056c18974119d7575ddb2b357350f319f0a49956cc7f657c2e530412d2badf` |
| main | `a1b5b8c6d576dd67d983664e8ceae1faedf9aa93` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261113133101` |
| Namn | `282_projektimport_isolerad_fixtur` |
| Installationstid | 2026-11-13 13:31:02 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '282 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43434131019', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** / zeus_selftest_projektimport_237 22/22 |
| Lagrad md5 = md5 av körtexten (`09a9bd05870fa2250c482440daff04f9`), en sats | lika |
| Självtest i drift | zeus_selftest_projektimport_237 22/22 |
| DDL-vakt | 3 rader med markören, 3 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/159/1 → 20/0/159/1 |
| Ja på drift_migration i beslutskön | inget |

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
- ärende b30d1a36 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #734
- ärende 0f8fc352 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #555
- ärende d2661b40 ddl_vakt (6 gånger): Migration 270 kördes utan ägarens ja
- ärende 7af66a9c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #737
- ärende fa21d066 ddl_vakt (1 gånger): Migration 294 kördes utan ägarens ja
- ärende ab895bde ddl_vakt (5 gånger): Migration 295 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-13T13:31:02Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "a1b5b8c6d576dd67d983664e8ceae1faedf9aa93",
  "migration_ledger": [
    {
      "version": "20261113133101",
      "name": "282_projektimport_isolerad_fixtur",
      "checksum_md5": "09a9bd05870fa2250c482440daff04f9",
      "sha256": "9b94cfb247377e1b6f2e3ef1371434f760e309e7d2a77f1fc0cc7c99bef7dd1f",
      "checksum_avser": "markörraden plus supabase/migrations/282_projektimport_isolerad_fixtur.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektimport_237 22/22"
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
      "utfall": "20/0/159/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43434131019",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"godkänt\"",
    "supabase_migrations.schema_migrations 20261113133101"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
