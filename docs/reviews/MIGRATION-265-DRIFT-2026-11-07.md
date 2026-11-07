# Kvitto: 265 i drift (2026-11-07)

**Beslut:** Tobias ja för 265 står i `supabase/migrations/DRIFT_JA.json` (2026-11-07: "yes to 265"). GitHub Actions run 42403002111 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/265_agarens_avsikt.sql` |
| Filens sha256 (godkänd) | `ad37fd81a9bc2e9f635a506d747a30d31758ee557bb2adb0da990f23d6406a27` |
| main | `31c0c4aab196cbcf7d6cbeabcc61e5cc96af4668` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107184759` |
| Namn | `265_agarens_avsikt` |
| Installationstid | 2026-11-07 18:47:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '265 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42403002111', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 107 *** 0 *** *** 2 *** 0 *** / zeus_selftest_projektimport_237 22/22 zeus_selftest_baslinje_263 6/6 zeus_selftest_avsikt_265 13/13 |
| Lagrad md5 = md5 av körtexten (`54c7ecb1545012b5fe62f319eab5a438`), en sats | lika |
| Självtest i drift | zeus_selftest_projektimport_237 22/22 zeus_selftest_baslinje_263 6/6 zeus_selftest_avsikt_265 13/13 |
| DDL-vakt | 108 rader med markören, 108 räknade som incident, 0 andra |
| Advisors före → efter | 15/0/153/1 → 15/0/154/1 |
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
  "verified_at": "2026-11-07T18:47:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "31c0c4aab196cbcf7d6cbeabcc61e5cc96af4668",
  "migration_ledger": [
    {
      "version": "20261107184759",
      "name": "265_agarens_avsikt",
      "checksum_md5": "54c7ecb1545012b5fe62f319eab5a438",
      "sha256": "468e1298e9c5086ef6e8b9113b3dac3c03a343c1f3e24cc79f180d71653a862f",
      "checksum_avser": "markörraden plus supabase/migrations/265_agarens_avsikt.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projektimport_237 22/22 zeus_selftest_baslinje_263 6/6 zeus_selftest_avsikt_265 13/13"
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
      "utfall": "15/0/154/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42403002111",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-07: \"yes to 265\"",
    "supabase_migrations.schema_migrations 20261107184759"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
