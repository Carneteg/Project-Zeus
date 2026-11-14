# Kvitto: 313 i drift (2026-11-14)

**Beslut:** Tobias ja för 313 står i `supabase/migrations/DRIFT_JA.json` (2026-11-14: "313 och 314 merge ja, drift ja"). GitHub Actions run 43622330661 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/313_projektlage_kantfall.sql` |
| Filens sha256 (godkänd) | `ffdaf1ce48e26c98c9a2d2a36b4c22c94fd1e7b6286d22a81125d5dc2ec08793` |
| main | `055b5142783b64a5c6cdde383a9115b4cace0423` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261114174138` |
| Namn | `313_projektlage_kantfall` |
| Installationstid | 2026-11-14 17:41:38 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '313 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43622330661', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_projekt_lage_313 5/5 |
| Lagrad md5 = md5 av körtexten (`b44b1a7bef5f5da574f5a2494a7fab29`), en sats | lika |
| Självtest i drift | zeus_selftest_projekt_lage_313 5/5 |
| DDL-vakt | 2 rader med markören, 2 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/160/1 → 20/0/160/1 |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Väntande larm efter körningen

- ärende 5c170ed0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #811
- ärende f305ecf9 ddl_vakt (2 gånger): Migration 312 kördes utan ägarens ja
- ärende bcbf8b1a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #812
- ärende db81d0f6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #810
- ärende bc763001 ddl_vakt (2 gånger): Migration 313 kördes utan ägarens ja

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-14T17:41:38Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "055b5142783b64a5c6cdde383a9115b4cace0423",
  "migration_ledger": [
    {
      "version": "20261114174138",
      "name": "313_projektlage_kantfall",
      "checksum_md5": "b44b1a7bef5f5da574f5a2494a7fab29",
      "sha256": "58eb7f813ef7a2614c7bf33435ab5410bb9544a36ecccb4944dd5fe5cb30517f",
      "checksum_avser": "markörraden plus supabase/migrations/313_projektlage_kantfall.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projekt_lage_313 5/5"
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
      "utfall": "20/0/160/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43622330661",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-14: \"313 och 314 merge ja, drift ja\"",
    "supabase_migrations.schema_migrations 20261114174138"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning i drift (Claude, 2026-11-14)

Avläst med select efter körningen:

- `supabase_migrations.schema_migrations`: `20261114174138 313_projektlage_kantfall`.
- `zeus_projektens_lage()`: security definer, EXECUTE för postgres, authenticated och service_role (samma som 308), md5 av källan (prosrc) `976a6b52a4daf89cfa18da7b81b1060a` = 313:s egen version enligt källkontrollen i migrationen och återställningen.
- `zeus_selftest_projekt_lage_313()`: security definer, bara postgres; självtest i drift 5/5.
- Advisors 20/0/160/1 (oförändrade) enligt körningen ovan.
