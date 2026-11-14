# STOPP: migration 308 installerad men inte godkänd (2026-11-14)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 308 är 20/0/160/1, väntat 20/0/159/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.
- Uppföljning: avsnittet Utredning längst ned. Stoppet gällde körningen 09:01 UTC. Med Tobias ja 2026-11-14 ("Ja till 808, 806, 801, 805") flyttar PR #808 308 till `i_drift` med baslinjen 20/0/160/1; det maskinläsbara kvittot nedan beskriver den ursprungliga körningen och står kvar oförändrat.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/308_projekt_lage.sql` |
| Filens sha256 (godkänd) | `180561dae9a5e2b6e5153268d49c4eb016bd5494e4ee441601e226cef519029f` |
| main | `24423205d0d4e0cc7cd64ad47dc610e822e03e4a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261114090121` |
| Namn | `308_projekt_lage` |
| Installationstid | 2026-11-14 09:01:21 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '308 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43578453007', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** / zeus_selftest_projekt_lage_308 11/11 |
| Lagrad md5 = md5 av körtexten (`916d09a1bbf652c7e5bfc1c5fafc9d34`), en sats | lika |
| Självtest i drift | zeus_selftest_projekt_lage_308 11/11 |
| DDL-vakt | 3 rader med markören, 3 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/159/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Känt brus: incidentärende

253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan (docs/zeus/DRIFT.md).

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-14T09:01:21Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "24423205d0d4e0cc7cd64ad47dc610e822e03e4a",
  "migration_ledger": [
    {
      "version": "20261114090121",
      "name": "308_projekt_lage",
      "checksum_md5": "916d09a1bbf652c7e5bfc1c5fafc9d34",
      "sha256": "212a7d89c3df53db04ea1ff521d898f6c95a8eb1799aa85825d25ecd466a49a7",
      "checksum_avser": "markörraden plus supabase/migrations/308_projekt_lage.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_projekt_lage_308 11/11"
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
    "GitHub Actions run 43578453007",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-14: \"#804 ja, #797 ja, 308 drift ja\"",
    "supabase_migrations.schema_migrations 20261114090121"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Utredning (Claude, 2026-11-14)

Avläst i drift med select och `get_advisors`:

- Den nya varningen är `authenticated_security_definer_function_executable` för `zeus_projektens_lage()`. Övriga varningar är oförändrade.
- `zeus_projektens_lage()` är security definer med EXECUTE för postgres, authenticated och service_role, som `zeus_projekt_puls`.
- Funktionen prövar `is_admin()` först och läser bara; Kommandobryggan (etapp 1b) anropar den som ägaren.
- `zeus_selftest_projekt_lage_308()` har EXECUTE bara för postgres.
- `supabase_migrations.schema_migrations` har 20261114090121 / 308_projekt_lage.

Den +1 är alltså en avsedd ägar-RPC (samma klass som 300:s `zeus_ide_underlag_arkivera`). STATUS.json saknade raden "Advisors väntas bli 20/0/160/1", så flödet stoppade som det ska.

Beslut: 308 godtas som i drift med baslinjen 20/0/160/1 (Tobias ja 2026-11-14, PR #808 flyttar 308 sist i `i_drift`). Kartan står kvar på 309, som är det högsta numret i drift. Ingen rättning eller återställning behövs.
