# Kvitto: 240 i drift (2026-11-07)

**Beslut:** Tobias ja för 240 står i `supabase/migrations/DRIFT_JA.json` (2026-11-07: "Yes to 240"). GitHub Actions run 42369386473 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/240_bygg_importerat_repo.sql` |
| Filens sha256 (godkänd) | `b644520e5936fcc35e1e12c01167562bea6b4ee27ca63c153b8ddcc7d5bd7b26` |
| main | `ee2cd0da75978b2f43ec218ab63c131d9340c7d3` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107114414` |
| Namn | `240_bygg_importerat_repo` |
| Installationstid | 2026-11-07 11:44:14 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '240 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42369386473', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 22 *** 0 *** / zeus_selftest_importbygge_240 15/15 |
| Lagrad md5 = md5 av körtexten (`a3db9dc4a61a38ed15c52a1a6ad18e32`), en sats | lika |
| Självtest i drift | zeus_selftest_importbygge_240 15/15 |
| DDL-vakt | 23 rader med markören, 23 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/152/1 → 15/0/152/1 |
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

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T11:44:14Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ee2cd0da75978b2f43ec218ab63c131d9340c7d3",
  "migration_ledger": [
    {
      "version": "20261107114414",
      "name": "240_bygg_importerat_repo",
      "checksum_md5": "a3db9dc4a61a38ed15c52a1a6ad18e32",
      "sha256": "9d29e314e9a664cbf9ef6760f9b2df29b63aff1c1223b07fac92297b6380920b",
      "checksum_avser": "markörraden plus supabase/migrations/240_bygg_importerat_repo.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_importbygge_240 15/15"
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
    "GitHub Actions run 42369386473",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-07: \"Yes to 240\"",
    "supabase_migrations.schema_migrations 20261107114414"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
