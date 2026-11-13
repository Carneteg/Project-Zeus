# Kvitto: 306 i drift (2026-11-13)

**Beslut:** Tobias ja för 306 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "#791 ja, 306 drift ja"). GitHub Actions run 43440484887 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/306_underlagshinder_larm.sql` |
| Filens sha256 (godkänd) | `8135b55ff16961e3f338fdc57e89bdf1198404aea58f875ef2a4eefda4b6f520` |
| main | `8a2caf01fa5e27b332face2643c4df5567113785` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261113141259` |
| Namn | `306_underlagshinder_larm` |
| Installationstid | 2026-11-13 14:12:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '306 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43440484887', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** / zeus_selftest_underlagshinder_306 10/10 |
| Lagrad md5 = md5 av körtexten (`81af8de8a89d669713eea58d3426dab8`), en sats | lika |
| Självtest i drift | zeus_selftest_underlagshinder_306 10/10 |
| DDL-vakt | 4 rader med markören, 4 räknade som incident, 0 andra |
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

## Avläsning i drift (Claude Code, 2026-11-13 15:25 CET)

- Driftkörningen 43440484887 (forbered, kor, bygg, kvitto) lyckades: version `20261113141259` / `306_underlagshinder_larm`, självtest `zeus_selftest_underlagshinder_306` 10/10 efter installationen, advisors 20/0/159/1 (oförändrat sedan 269).
- Egen SELECT-avläsning gick inte att göra nu: Supabase MCP-servern svarar 502/503 sedan ca 14:00 CET (projektets API och management-API svarar). Avläsningen ovan bygger på workflowets egna kontroller i drift, inte på en separat läsning; den kompletteras när anslutningen fungerar igen.
- Prov: `tests/test_migration_306.test_status_och_installning` krävde att 306 stod under `ej_i_drift`; efter kvittot står den under `i_drift`. Provet godtar nu båda lägena men aldrig båda listorna (samma rättning som för 269 i #792).

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-13T14:12:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "8a2caf01fa5e27b332face2643c4df5567113785",
  "migration_ledger": [
    {
      "version": "20261113141259",
      "name": "306_underlagshinder_larm",
      "checksum_md5": "81af8de8a89d669713eea58d3426dab8",
      "sha256": "6deae3e11223536ba72c73acfb28a3104f544ae5060bb63713c4a167c1058f50",
      "checksum_avser": "markörraden plus supabase/migrations/306_underlagshinder_larm.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_underlagshinder_306 10/10"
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
    "GitHub Actions run 43440484887",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"#791 ja, 306 drift ja\"",
    "supabase_migrations.schema_migrations 20261113141259"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
