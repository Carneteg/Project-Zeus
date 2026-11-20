# STOPP: migration 341 installerad men inte godkänd (2026-11-20)

**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** `zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: advisors efter 341 är 25/0/162/1 (+2 övriga), väntat 23/0/162/1.

- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.
- Claude utreder och föreslår rättning eller återställning i en egen PR.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/341_halsa_utan_modell.sql` |
| Filens sha256 (godkänd) | `e7e029c8742d11f04b2afb51a06f42fef2447f38ea08a0afe56c33e7f31fb49d` |
| main | `ac1fbb815635979b895f27115fba033ed75714d2` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261120145254` |
| Namn | `341_halsa_utan_modell` |
| Installationstid | 2026-11-20 14:53:39 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '341 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44757362614', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 86 *** 0 *** *** 85 *** 0 *** *** 1 *** 0 *** *** 1 *** 0 *** *** 13 *** 0 *** *** 1 *** 0 *** *** 24 *** 0 *** *** 35 *** 0 *** *** 1 *** 0 *** / zeus_selftest_halsa_341 15/15 |
| Lagrad md5 = md5 av körtexten (`d605fbef7a30e7934e134a04e5028953`), en sats | lika |
| Självtest i drift | zeus_selftest_halsa_341 15/15 |
| DDL-vakt | 29 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 23/0/162/1 → **inte godkänd** |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-20T14:53:39Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ac1fbb815635979b895f27115fba033ed75714d2",
  "migration_ledger": [
    {
      "version": "20261120145254",
      "name": "341_halsa_utan_modell",
      "checksum_md5": "d605fbef7a30e7934e134a04e5028953",
      "sha256": "3f5a7c99fb5454ee62e39b407f092314462b2f8525fa9d80697820fe340964d2",
      "checksum_avser": "markörraden plus supabase/migrations/341_halsa_utan_modell.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_halsa_341 15/15"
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
    "GitHub Actions run 44757362614",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-20: \"ja 341 e7e029c8\"",
    "supabase_migrations.schema_migrations 20261120145254"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avstämning efter stoppet (Claude, 2026-11-20)

Läst i drift med SELECT och get_advisors efter körningen:
- 341 står i `supabase_migrations.schema_migrations` som 20261120145254 / 341_halsa_utan_modell. `zeus_fraga_giltighet` och `zeus_halsa_logg` finns, och cron-jobbet `zeus-halsa-svep` (minut 53) är registrerat.
- Avvikelsen i advisors är 23/0/162/1 → 25/0/162/1, med +2 övriga:
  - **+2 rls_enabled_no_policy (INFO):** `zeus_fraga_giltighet` och `zeus_halsa_logg`. Det är privata tabeller utan API-rättigheter, samma mönster som de 23 befintliga. Prognosen i STATUS.json missade dem.
  - **+2 unsupported_reg_types (WARN, övriga):** `zeus_fraga_giltighet.funktion` och `.efter` har typen regprocedure. Sådana kolumner kan stoppa en framtida pg_upgrade. Inget är trasigt i drift.
- Tobias beslut 2026-11-20 cirka 16:20 (frågeformulär), ordagrant: "Behåll 341, rätta med 344 (Rekommenderas)". 341 ligger kvar i drift. Det här kvittot registrerar 341 under `i_drift` med advisors 25/0/162/1, så att baslinjen för nästa körning stämmer med drift. Migration 344 (`claude/giltighet-text-344`) byter de två kolumnerna till text och tar bort de två varningarna. Den kräver granskning och ett eget drift-ja.
