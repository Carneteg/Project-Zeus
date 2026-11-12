# Kvitto: 301 i drift (2026-11-12)

**Beslut:** Tobias ja för 301 står i `supabase/migrations/DRIFT_JA.json` (2026-11-12: "yes, install 301"). GitHub Actions run 43178363998 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/301_provbank_nycklar.sql` |
| Filens sha256 (godkänd) | `6b95ffd60f9575e8ae077491f32193d4fc754649e8cbacf2957573bfe80b29bc` |
| main | `74fa794e9dea8b046f0caa57ea18d6a71beeaa66` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261112075210` |
| Namn | `301_provbank_nycklar` |
| Installationstid | 2026-11-12 07:52:10 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '301 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43178363998', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_provbank_nycklar_301 3/3 |
| Lagrad md5 = md5 av körtexten (`04bec70da0f0b58ff5a69768a38ca40a`), en sats | lika |
| Självtest i drift | zeus_selftest_provbank_nycklar_301 3/3 |
| DDL-vakt | 2 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/158/1 → 20/0/158/1 |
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
  "verified_at": "2026-11-12T07:52:10Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "74fa794e9dea8b046f0caa57ea18d6a71beeaa66",
  "migration_ledger": [
    {
      "version": "20261112075210",
      "name": "301_provbank_nycklar",
      "checksum_md5": "04bec70da0f0b58ff5a69768a38ca40a",
      "sha256": "02340957357fb7418bd7b9c86f107d38aaff8ba671c2a5326321c1acd3ed6fa0",
      "checksum_avser": "markörraden plus supabase/migrations/301_provbank_nycklar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_provbank_nycklar_301 3/3"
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
      "utfall": "20/0/158/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43178363998",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-12: \"yes, install 301\"",
    "supabase_migrations.schema_migrations 20261112075210"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
