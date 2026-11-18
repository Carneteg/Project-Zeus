# STOPP: migration 332 installerad men inte godkänd (2026-11-18)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 332 är 23/0/161/1, väntat 23/0/160/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/332_kort_startunderlag.sql` |
| Filens sha256 (godkänd) | `4d0232f7a9c464818c06d326adff8073a90a896dcfe7216a754c83c5ec5e972e` |
| main | `b086d3b17c558fa8f9626076af85d26510b5b55a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261118203458` |
| Namn | `332_kort_startunderlag` |
| Installationstid | 2026-11-18 20:34:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '332 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44392364630', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_avsikt_265 13/13 zeus_selftest_fortsattning_nekad_328 3/3 zeus_selftest_rapport_loppande_318 19/19 zeus_selftest_rapport_uppfoljning_319 11/11 zeus_selftest_kort_startunderlag_332 53/53 |
| Lagrad md5 = md5 av körtexten (`ef8fcfca84a4de4cd82af9b7158c571e`), en sats | lika |
| Självtest i drift | zeus_selftest_avsikt_265 13/13 zeus_selftest_fortsattning_nekad_328 3/3 zeus_selftest_rapport_loppande_318 19/19 zeus_selftest_rapport_uppfoljning_319 11/11 zeus_selftest_kort_startunderlag_332 53/53 |
| DDL-vakt | 34 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/160/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-18T20:34:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b086d3b17c558fa8f9626076af85d26510b5b55a",
  "migration_ledger": [
    {
      "version": "20261118203458",
      "name": "332_kort_startunderlag",
      "checksum_md5": "ef8fcfca84a4de4cd82af9b7158c571e",
      "sha256": "de1eacfceef8a43299feaf132b97115a51ba70b6e5c81214f1c32398ef15f70c",
      "checksum_avser": "markörraden plus supabase/migrations/332_kort_startunderlag.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_avsikt_265 13/13 zeus_selftest_fortsattning_nekad_328 3/3 zeus_selftest_rapport_loppande_318 19/19 zeus_selftest_rapport_uppfoljning_319 11/11 zeus_selftest_kort_startunderlag_332 53/53"
    },
    {
      "namn": "lagrad md5 = körtexten",
      "utfall": "pass"
    },
    {
      "namn": "DDL-vakt",
      "utfall": "pass"
    }
  ],
  "security_checks": [
    {
      "namn": "Supabase advisors (security)",
      "utfall": "fail"
    }
  ],
  "drift": "unexpected",
  "evidence_refs": [
    "GitHub Actions run 44392364630",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-18: \"godkänt på budgetregel och därefter drift ja\"",
    "supabase_migrations.schema_migrations 20261118203458"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
