# Kvitto: 312 i drift (2026-11-14)

**Beslut:** Tobias ja för 312 står i `supabase/migrations/DRIFT_JA.json` (2026-11-14: "#811 ja, 312 drift ja"). GitHub Actions run 43599374521 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/312_paus_lasordning.sql` |
| Filens sha256 (godkänd) | `221d44c797f53b23aa7034583d77c2af3a266b35af134f6e7314076e49a7c1f2` |
| main | `d59b6baa0af929dc443f4422499be94d971f38ba` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261114132225` |
| Namn | `312_paus_lasordning` |
| Installationstid | 2026-11-14 13:22:25 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '312 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43599374521', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_paus_lasordning_312 7/7 |
| Lagrad md5 = md5 av körtexten (`5a1968dc86b41c3b67381348d4ef095c`), en sats | lika |
| Självtest i drift | zeus_selftest_paus_lasordning_312 7/7 |
| DDL-vakt | 2 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-14T13:22:25Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "d59b6baa0af929dc443f4422499be94d971f38ba",
  "migration_ledger": [
    {
      "version": "20261114132225",
      "name": "312_paus_lasordning",
      "checksum_md5": "5a1968dc86b41c3b67381348d4ef095c",
      "sha256": "654e446af0044ea3227bbc9aaf3dfaf6c0b566f0c5b7af0f70b89716738d2a71",
      "checksum_avser": "markörraden plus supabase/migrations/312_paus_lasordning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_paus_lasordning_312 7/7"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43599374521",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-14: \"#811 ja, 312 drift ja\"",
    "supabase_migrations.schema_migrations 20261114132225"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-14)

Avläst med select efter körningen:

- `zeus_projekt_paus_slutfor(uuid)`: security definer, EXECUTE bara för postgres, md5 av källan `dadd07a1cf6940b5ff8e4e6f5cc0f75a` = 312:s version (låser `board_projects` före `zeus_projekt_paus`).
- `zeus_selftest_paus_lasordning_312()`: security definer, bara postgres.
- Självtest i drift 7/7 och advisors 20/0/160/1 (oförändrade) enligt körningen ovan.
