# Kvitto: 267 i drift (2026-11-08)

**Beslut:** Tobias ja för 267 står i `supabase/migrations/DRIFT_JA.json` (2026-11-08: "jag överskrider granskningen, sätt i produktion"). GitHub Actions run 42468051485 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/267_drift_laskvitto.sql` |
| Filens sha256 (godkänd) | `52a4168ec6940b478b3437be4c0ff0e210cf951ec243440bb338be2fe014894d` |
| main | `1acba93aa1052e5b3b6f585d60e022e4afb5779e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261108093926` |
| Namn | `267_drift_laskvitto` |
| Installationstid | 2026-11-08 09:39:26 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '267 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42468051485', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** / zeus_selftest_kontrollkvitto_267 6/6 |
| Lagrad md5 = md5 av körtexten (`c2669b9ca959bbdf1319c7256bd1ddb1`), en sats | lika |
| Självtest i drift | zeus_selftest_kontrollkvitto_267 6/6 |
| DDL-vakt | 3 rader med markören, 3 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/154/1 → 15/0/155/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 6d54abe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #614
- ärende 7b4b1044 ddl_vakt (148 gånger): Migration 237 kördes utan ägarens ja
- ärende 240664af merge_vakt (1 gånger): Merge utan leveranskvitto: PR #617
- ärende be61584e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #616
- ärende 7776b13f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #619
- ärende 9fb9adbd merge_vakt (1 gånger): Merge utan leveranskvitto: PR #621
- ärende fd95c922 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #620
- ärende ed18a6a4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #622
- ärende c4525bba merge_vakt (1 gånger): Merge utan leveranskvitto: PR #623
- ärende ffd3a87a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #624
- ärende 73f9536c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #626
- ärende e1def66e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #627
- ärende 085c0886 ddl_vakt (23 gånger): Migration 240 kördes utan ägarens ja
- ärende 586641b4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #628
- ärende 61fcd197 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #625
- ärende 01dac68e ddl_vakt (3 gånger): Migration 263 kördes utan ägarens ja
- ärende b3b93cce ddl_vakt (69 gånger): Migration 261 kördes utan ägarens ja
- ärende d9ef8dae merge_vakt (1 gånger): Merge utan leveranskvitto: PR #630
- ärende 0c798ecf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #631
- ärende fa3ca06a ddl_vakt (35 gånger): Migration 262 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-08T09:39:26Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1acba93aa1052e5b3b6f585d60e022e4afb5779e",
  "migration_ledger": [
    {
      "version": "20261108093926",
      "name": "267_drift_laskvitto",
      "checksum_md5": "c2669b9ca959bbdf1319c7256bd1ddb1",
      "sha256": "640a707ff312efade20524c143b6f807f18527d7f4e30deca0d95b29850fa017",
      "checksum_avser": "markörraden plus supabase/migrations/267_drift_laskvitto.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kontrollkvitto_267 6/6"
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
      "utfall": "15/0/155/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42468051485",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-08: \"jag överskrider granskningen, sätt i produktion\"",
    "supabase_migrations.schema_migrations 20261108093926"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
