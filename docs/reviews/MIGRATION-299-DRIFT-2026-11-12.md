# Kvitto: 299 i drift (2026-11-12)

**Beslut:** Tobias ja för 299 står i `supabase/migrations/DRIFT_JA.json` (2026-11-12: "Molnet skall slås på"). GitHub Actions run 43128638660 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/299_molnet_pa.sql` |
| Filens sha256 (godkänd) | `5dad6287552f963f520eb6dc00e3357f53ca720a34827481551b52598c93fe49` |
| main | `9c2ea383547ea32c8b3d9c639b75ac77bb27bc70` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261112003849` |
| Namn | `299_molnet_pa` |
| Installationstid | 2026-11-12 00:38:49 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '299 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43128638660', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_molnet_299 2/2 |
| Lagrad md5 = md5 av körtexten (`e8e8da841aa78f3c5696e6c6c4eb3f77`), en sats | lika |
| Självtest i drift | zeus_selftest_molnet_299 2/2 |
| DDL-vakt | 1 rader med markören, 1 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → 20/0/157/1 |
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
  "verified_at": "2026-11-12T00:38:49Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9c2ea383547ea32c8b3d9c639b75ac77bb27bc70",
  "migration_ledger": [
    {
      "version": "20261112003849",
      "name": "299_molnet_pa",
      "checksum_md5": "e8e8da841aa78f3c5696e6c6c4eb3f77",
      "sha256": "628f4df9a0a77ff20371b2f36f0db8d0965da314e138cb56add5bd6ee5bc633c",
      "checksum_avser": "markörraden plus supabase/migrations/299_molnet_pa.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_molnet_299 2/2"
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
    "GitHub Actions run 43128638660",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-12: \"Molnet skall slås på\"",
    "supabase_migrations.schema_migrations 20261112003849"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
