# STOPP: migration 373 installerad men inte godkänd (2026-11-28)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 373 är 26/0/163/1, väntat 26/0/162/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/373_granskarprov.sql` |
| Filens sha256 (godkänd) | `02251183dfd18bf8a9ea4555f46747d4548da552643c5c3fec61060f16e5e692` |
| main | `56f48681cd7f9ad72520d471c6a0fd20ef41c0a0` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261128174115` |
| Namn | `373_granskarprov` |
| Installationstid | 2026-11-28 17:41:16 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '373 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46171720668', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 2 *** 0 *** *** 5 *** 0 *** *** 0 *** 1 *** *** 6 *** 0 *** *** 14 *** 0 *** *** 29 *** 0 *** *** 7 *** 0 *** / zeus_selftest_granskarprov_368 9/9 |
| Lagrad md5 = md5 av körtexten (`44c3be2ed0a1c31cec290689b3b4849a`), en sats | lika |
| Självtest i drift | zeus_selftest_granskarprov_368 9/9 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-28T17:41:16Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "56f48681cd7f9ad72520d471c6a0fd20ef41c0a0",
  "migration_ledger": [
    {
      "version": "20261128174115",
      "name": "373_granskarprov",
      "checksum_md5": "44c3be2ed0a1c31cec290689b3b4849a",
      "sha256": "16b0b1c057d8c427249539fd7219b2e9b04aa34b0d9690bee373407f72b0418c",
      "checksum_avser": "markörraden plus supabase/migrations/373_granskarprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_granskarprov_368 9/9"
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
    "GitHub Actions run 46171720668",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-28: \"drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261128174115"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
