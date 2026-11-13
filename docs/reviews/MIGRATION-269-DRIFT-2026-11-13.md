# Kvitto: 269 i drift (2026-11-13)

**Beslut:** Tobias ja för 269 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "#786 ja, 269 drift ja"). GitHub Actions run 43428131013 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/269_utredning_till_beslut.sql` |
| Filens sha256 (godkänd) | `50eeaf9914ffea13db5659e2175d83be0c6263552c5990944086ce714865652e` |
| main | `6e28ce631200b495ccc19281070de6fa8a91240b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261113124843` |
| Namn | `269_utredning_till_beslut` |
| Installationstid | 2026-11-13 12:48:43 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '269 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43428131013', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 7 *** 0 *** / zeus_selftest_utredning_till_beslut_269 5/5 |
| Lagrad md5 = md5 av körtexten (`3f07d282872576fad4bdc28d7cd56b5e`), en sats | lika |
| Självtest i drift | zeus_selftest_utredning_till_beslut_269 5/5 |
| DDL-vakt | 8 rader med markören, 8 räknade som incident, 0 andra |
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

## Avläsning i drift (Claude Code, 2026-11-13 13:55 CET, bara SELECT)

- `supabase_migrations.schema_migrations`: `20261113124843` / `269_utredning_till_beslut`.
- `zeus_selftest_utredning_till_beslut_269()`: 5 av 5 delar ok (rad 4 och 5 kör 261:s och 284:s självtester efter omskrivningen).
- `zeus_utredning_starta(uuid,text)` har 284:s tillägg exakt en gång; `zeus_selftest_incidenter_261()` har 269:s kontrakt (`utredning269:`).
- Supabase advisors (security): 20 INFO / 0 ERROR / 159 WARN (authenticated_security_definer_function_executable) / 1 WARN (auth_leaked_password_protection), oförändrat; ingen träff på 269:s funktioner.

Föregående försök (run 43422347132, 13:05 CET) stannade i torrkörningen med 269:s självtest 4/5 och ändrade ingenting. Orsaken var inte 269: 261:s del 2 var röd i drift eftersom Zeus Sonnet-anslutning (skriva) stod i `reconcile` efter ett osäkert anrop (HTTP 503, 10:46 CET). Tobias stämde av anropet till 0 kr (`zeus_vaxel_avstam`) och tryckte "Stäm av och pröva nu"; kontrollprovet lyckades 13:46 CET, 261 blev 16/16 i drift, och den här körningen startades med samma fil och samma hash.

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-13T12:48:43Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "6e28ce631200b495ccc19281070de6fa8a91240b",
  "migration_ledger": [
    {
      "version": "20261113124843",
      "name": "269_utredning_till_beslut",
      "checksum_md5": "3f07d282872576fad4bdc28d7cd56b5e",
      "sha256": "73ef3342466c4dc1982ac9e7ae6e890fc291e25c2c120b9b7b677d807b579309",
      "checksum_avser": "markörraden plus supabase/migrations/269_utredning_till_beslut.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_utredning_till_beslut_269 5/5"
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
    "GitHub Actions run 43428131013",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"#786 ja, 269 drift ja\"",
    "supabase_migrations.schema_migrations 20261113124843"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
