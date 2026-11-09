# Kvitto: 262 i drift (2026-11-07)

**Beslut:** Tobias ja för 262 står i `supabase/migrations/DRIFT_JA.json` (2026-11-07: "merge 630, yes to 263, merge 629 and yes to 262"). GitHub Actions run 42373329539 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/262_beteende.sql` |
| Filens sha256 (godkänd) | `89864f36559d72e0e7b06232f6712e4c10386a014435d5f657245f1411cd3d04` |
| main | `5ac64a24f5eac0c412730b40383c07f622a4b6af` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107123826` |
| Namn | `262_beteende` |
| Installationstid | 2026-11-07 12:38:26 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '262 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42373329539', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 34 *** 0 *** / zeus_selftest_nasta_steg_230 9/9 zeus_selftest_beteende_262 19/19 |
| Lagrad md5 = md5 av körtexten (`1c4bac1464e72c7cf66657db67005367`), en sats | lika |
| Självtest i drift | zeus_selftest_nasta_steg_230 9/9 zeus_selftest_beteende_262 19/19 |
| DDL-vakt | 35 rader med markören, 35 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-07T12:38:26Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "5ac64a24f5eac0c412730b40383c07f622a4b6af",
  "migration_ledger": [
    {
      "version": "20261107123826",
      "name": "262_beteende",
      "checksum_md5": "1c4bac1464e72c7cf66657db67005367",
      "sha256": "f6dfc090cd23965842b49a5ea0200232028e0d9d44c977e1852315cd0f668f94",
      "checksum_avser": "markörraden plus supabase/migrations/262_beteende.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nasta_steg_230 9/9 zeus_selftest_beteende_262 19/19"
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
    "GitHub Actions run 42373329539",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-07: \"merge 630, yes to 263, merge 629 and yes to 262\"",
    "supabase_migrations.schema_migrations 20261107123826"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
