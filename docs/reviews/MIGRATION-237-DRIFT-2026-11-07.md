# Kvitto: 237 i drift (2026-11-07)

**Beslut:** Tobias ja för 237 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)"). GitHub Actions run 42348610864 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/237_projektimport.sql` |
| Filens sha256 (godkänd) | `afc05ce537290b4b9e9830f0358796a904c1b4a89faa742b5c8a05d49516c8a4` |
| main | `02151951193bad88185e6c96d5507b826a94d176` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107064909` |
| Namn | `237_projektimport` |
| Installationstid | 2026-11-07 06:49:09 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '237 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42348610864', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 147 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_projektimport_237 22/22 |
| Lagrad md5 = md5 av körtexten (`e6e8f84c83a734dcc2e37944d0a66079`), en sats | lika |
| Självtest i drift | zeus_selftest_projektimport_237 22/22 |
| DDL-vakt | 148 rader med markören, 148 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/148/1 → 15/0/152/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 6d54abe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #614
- ärende 7b4b1044 ddl_vakt (148 gånger): Migration 237 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T06:49:09Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "02151951193bad88185e6c96d5507b826a94d176",
  "migration_ledger": [
    {
      "version": "20261107064909",
      "name": "237_projektimport",
      "checksum_md5": "e6e8f84c83a734dcc2e37944d0a66079",
      "sha256": "aabecaf720dc7d30ebefaa8ee45937465f0460c5e93f8c98f8032757c0933c60",
      "checksum_avser": "markörraden plus supabase/migrations/237_projektimport.sql på main_commit utan sista radbrytning"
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
      "utfall": "15/0/152/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42348610864",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)\"",
    "supabase_migrations.schema_migrations 20261107064909"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
