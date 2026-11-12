# Kvitto: 302 i drift (2026-11-12)

**Beslut:** Tobias ja för 302 står i `supabase/migrations/DRIFT_JA.json` (2026-11-12: "302 kör"). GitHub Actions run 43276283786 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/302_las_vantar_kort.sql` |
| Filens sha256 (godkänd) | `2621def9b991f7c8032a785717c9522ff48f392a3069cbffcdda48e607450c69` |
| main | `d3ccb332f39d33cb9957b55ae9b40194e29269cd` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261112180640` |
| Namn | `302_las_vantar_kort` |
| Installationstid | 2026-11-12 18:06:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '302 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43276283786', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** / zeus_selftest_las_vantar_kort_302 5/5 |
| Lagrad md5 = md5 av körtexten (`7df21466ca6ef84fa689f74745b67cdc`), en sats | lika |
| Självtest i drift | zeus_selftest_las_vantar_kort_302 5/5 |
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
- ärende 0f8fc352 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #555
- ärende b30d1a36 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #734
- ärende d2661b40 ddl_vakt (6 gånger): Migration 270 kördes utan ägarens ja
- ärende 7af66a9c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #737
- ärende fa21d066 ddl_vakt (1 gånger): Migration 294 kördes utan ägarens ja
- ärende ab895bde ddl_vakt (5 gånger): Migration 295 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-12T18:06:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "d3ccb332f39d33cb9957b55ae9b40194e29269cd",
  "migration_ledger": [
    {
      "version": "20261112180640",
      "name": "302_las_vantar_kort",
      "checksum_md5": "7df21466ca6ef84fa689f74745b67cdc",
      "sha256": "05a4c56fdd89700aa12f2330f95eeb4db1d4065fb22cfecfe603e3607a551b7b",
      "checksum_avser": "markörraden plus supabase/migrations/302_las_vantar_kort.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_las_vantar_kort_302 5/5"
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
    "GitHub Actions run 43276283786",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-12: \"302 kör\"",
    "supabase_migrations.schema_migrations 20261112180640"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-12 19:14 CET, bara SELECT)

- Ledger: `supabase_migrations.schema_migrations` har version `20261112180640` / `302_las_vantar_kort`.
- `zeus_selftest_las_vantar_kort_302()`: 5/5 ok. Väntan högst 3 s i självtestet 226 och i nyckelläsningen, där anroparens kortare gräns gäller och `lock_timeout` återställs. Radlåsen har kvar NOWAIT, `deadlock_timeout` är 1s och rättigheterna är oförändrade.
- Definitionerna i drift: både `zeus_selftest_utforska_226` och `zeus_edge_read_secret_bunden` innehåller den nya väntan, och ingen av dem har kvar `in share mode nowait`.
- Tobias ja: "302 kör" (DRIFT_JA.json, #769), bundet till sha256 `2621def9b991f7c8032a785717c9522ff48f392a3069cbffcdda48e607450c69`.
