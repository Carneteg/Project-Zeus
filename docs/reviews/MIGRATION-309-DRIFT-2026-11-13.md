# Kvitto: 309 i drift (2026-11-13)

**Beslut:** Tobias ja för 309 står i `supabase/migrations/DRIFT_JA.json` (2026-11-13: "#798 ja, 309 drift ja"). GitHub Actions run 43463954583 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/309_gamla_larm_fragas_inte.sql` |
| Filens sha256 (godkänd) | `965741346c0e66b297aa9f3dfba2b6c93ff60697bd4d0f4995db5742b189ec9d` |
| main | `1a84207707411632af08fc57897d674ff25f0137` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261113163431` |
| Namn | `309_gamla_larm_fragas_inte` |
| Installationstid | 2026-11-13 16:34:31 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '309 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43463954583', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** / zeus_selftest_gamla_larm_309 6/6 |
| Lagrad md5 = md5 av körtexten (`9c4377b4bff4184b1a25a0620f9b2c98`), en sats | lika |
| Självtest i drift | zeus_selftest_gamla_larm_309 6/6 |
| DDL-vakt | 4 rader med markören, 4 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/159/1 → 20/0/159/1 |
| Ja på drift_migration i beslutskön | inget |

## Avläsning i drift (2026-11-14 ca 07:40 UTC, Claude, bara SELECT och självtest som rullas tillbaka)

| Kontroll | Utfall |
|---|---|
| `supabase_migrations.schema_migrations` | `20261113163431 309_gamla_larm_fragas_inte` |
| 309:s funktioner (`zeus_beteende_fraga_inaktuell_309`, `zeus_selftest_gamla_larm_309`) | båda finns |
| Tillägget i `zeus_beteendevakt_kor` och `zeus_utredning_agarfraga_269` | finns i båda |
| `zeus_selftest_gamla_larm_309()` | 6/6 |
| Advisors (security) | 20/0/159/1, oförändrade |
| Beteendevaktens senaste körning | 2026-11-14 06:41 UTC |
| 269-frågor (bunt `utredning269:`) | 8 väntar, 5 inaktuella; 309 har gjort 5 av de 13 inaktuella själv |
| Öppna beteendeärenden | 1 |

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
  "verified_at": "2026-11-13T16:34:31Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1a84207707411632af08fc57897d674ff25f0137",
  "migration_ledger": [
    {
      "version": "20261113163431",
      "name": "309_gamla_larm_fragas_inte",
      "checksum_md5": "9c4377b4bff4184b1a25a0620f9b2c98",
      "sha256": "137d52e778ab8c7fd817050eda74341f161179c366b4b9df830afbd2f2ad6ef9",
      "checksum_avser": "markörraden plus supabase/migrations/309_gamla_larm_fragas_inte.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_gamla_larm_309 6/6"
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
    "GitHub Actions run 43463954583",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-13: \"#798 ja, 309 drift ja\"",
    "supabase_migrations.schema_migrations 20261113163431"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
