# STOPP: migration 300 installerad men inte godkänd (2026-11-12)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 300 är 20/0/158/1, väntat 20/0/157/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/300_underlag_arkiv.sql` |
| Filens sha256 (godkänd) | `ef0be6a8b33c48cc6f736b6a96de01dd9c6e1c9fd06fe4ebb1a12b7a62a02645` |
| main | `ac318a30a63dc50591d07b61fa3563820d5c5597` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261112055244` |
| Namn | `300_underlag_arkiv` |
| Installationstid | 2026-11-12 05:52:44 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '300 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43164213283', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 5 *** 0 *** *** 5 *** 0 *** / zeus_selftest_underlag_arkiv_300 4/4 |
| Lagrad md5 = md5 av körtexten (`074dcf30ab9ed265b5d9974b10997bbc`), en sats | lika |
| Självtest i drift | zeus_selftest_underlag_arkiv_300 4/4 |
| DDL-vakt | 6 rader med markören, 6 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-12T05:52:44Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ac318a30a63dc50591d07b61fa3563820d5c5597",
  "migration_ledger": [
    {
      "version": "20261112055244",
      "name": "300_underlag_arkiv",
      "checksum_md5": "074dcf30ab9ed265b5d9974b10997bbc",
      "sha256": "de27c5aa663092f268787a5cadab2c4285e0a5c62824266eb075f5fc2e07b6b5",
      "checksum_avser": "markörraden plus supabase/migrations/300_underlag_arkiv.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_underlag_arkiv_300 4/4"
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
      "utfall": "fail"
    }
  ],
  "drift": "unexpected",
  "evidence_refs": [
    "GitHub Actions run 43164213283",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-12: \"3. Ja\"",
    "supabase_migrations.schema_migrations 20261112055244"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
