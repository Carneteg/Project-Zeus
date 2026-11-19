# STOPP: migration 334 installerad men inte godkänd (2026-11-19)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 334 är 23/0/162/1, väntat 23/0/161/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/334_mandat_tillagg.sql` |
| Filens sha256 (godkänd) | `91233af730e263d3eb9a84e99a8d6f64a7fd51aa3f0b13bd52de9fccebd011ff` |
| main | `68c4899d54c7a7c0bb3aef9cd8e014bd93d5f83b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261119055208` |
| Namn | `334_mandat_tillagg` |
| Installationstid | 2026-11-19 05:52:09 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '334 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44468004113', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 2 *** 0 *** *** 7 *** 0 *** / zeus_selftest_mandat_tillagg_334 10/10 |
| Lagrad md5 = md5 av körtexten (`52693cf297a10aa63284811592a03b27`), en sats | lika |
| Självtest i drift | zeus_selftest_mandat_tillagg_334 10/10 |
| DDL-vakt | 17 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/161/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-19T05:52:09Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "68c4899d54c7a7c0bb3aef9cd8e014bd93d5f83b",
  "migration_ledger": [
    {
      "version": "20261119055208",
      "name": "334_mandat_tillagg",
      "checksum_md5": "52693cf297a10aa63284811592a03b27",
      "sha256": "c8d3901ffd048a6539ae509f6e90c12f09ee4bdd8e50b4e95c3553dac0f41c98",
      "checksum_avser": "markörraden plus supabase/migrations/334_mandat_tillagg.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_mandat_tillagg_334 10/10"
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
    "GitHub Actions run 44468004113",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-18: \"du kan använda en underagent som verifierar 894 och 895 och sedan mergar och driftar dem\"",
    "supabase_migrations.schema_migrations 20261119055208"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
