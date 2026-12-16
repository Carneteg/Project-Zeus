# STOPP: migration 472 installerad men inte godkänd (2026-12-16)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 472 är 31/0/173/1, väntat 27/0/173/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/472_grundstabilitet.sql` |
| Filens sha256 (godkänd) | `1d9cf879e373d8aef6f0ecb59647748a71e252eb4dfee08b1a797fe7230a0762` |
| main | `217cddd5743ade19d0fbf4ccc13f458d1863253e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261216092628` |
| Namn | `472_grundstabilitet` |
| Installationstid | 2026-12-16 09:26:28 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '472 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49763626781', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** / zeus_selftest_grundstabilitet_472 20/20 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`79df4009ddc004a52a8c2aa44461a072`), en sats | lika |
| Självtest i drift | zeus_selftest_grundstabilitet_472 20/20 |
| DDL-vakt | 45 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 27/0/173/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Senare nummer i samma körning

- Kördes inte: 473, 474, 466, 475.

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-16T09:26:28Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "217cddd5743ade19d0fbf4ccc13f458d1863253e",
  "migration_ledger": [
    {
      "version": "20261216092628",
      "name": "472_grundstabilitet",
      "checksum_md5": "79df4009ddc004a52a8c2aa44461a072",
      "sha256": "8a01fea634392660e806021dfa05a8367ed4ba582f5a38b7d59a46b40c314341",
      "checksum_avser": "markörraden plus supabase/migrations/472_grundstabilitet.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_grundstabilitet_472 20/20"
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
    "GitHub Actions run 49763626781",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-16: \"Du har mitt mandat att mergade och driftsätta detta 460-466 ooch 472-475\"",
    "supabase_migrations.schema_migrations 20261216092628"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
