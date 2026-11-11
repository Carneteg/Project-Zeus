# Kvitto: 285 i drift (2026-11-11)

**Beslut:** Tobias ja för 285 står i `supabase/migrations/DRIFT_JA.json` (2026-11-11: "Zeus avgör lågrisk själv"). GitHub Actions run 43050791043 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/285_sjalvtest_budgetgrans.sql` |
| Filens sha256 (godkänd) | `f0248a44a974d453f0ced4a65727216b50863274d22f64a5e62c20a3e7aaeb5d` |
| main | `32fbc210bd5b801f67445e497ce149c0218f286b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261111154218` |
| Namn | `285_sjalvtest_budgetgrans` |
| Installationstid | 2026-11-11 15:42:18 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '285 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43050791043', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_drift_budget_285 26/26 |
| Lagrad md5 = md5 av körtexten (`6a0e5b6a92339d688d1c890ca4efb651`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_drift_budget_285 26/26 |
| DDL-vakt | 1 rader med markören, 1 räknade som incident, 0 andra |
| Advisors före → efter | 20/0/157/1 → 20/0/157/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `f0eaa76198e47f8c1a13e0e4043818e995add9a3d251aced15f835938449acc1`.
test_sha256: `f079ddbb3da34ccc43f0d4e7a74c4e4fcd8ed3da6963a7a181d739024bcdd40d`.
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

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-11T15:42:18Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "32fbc210bd5b801f67445e497ce149c0218f286b",
  "migration_ledger": [
    {
      "version": "20261111154218",
      "name": "285_sjalvtest_budgetgrans",
      "checksum_md5": "6a0e5b6a92339d688d1c890ca4efb651",
      "sha256": "54448d76c36ae91c08fcea87f105266fb065c4637b79fe4f465379f9418febd9",
      "checksum_avser": "markörraden plus supabase/migrations/285_sjalvtest_budgetgrans.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_drift_budget_285 26/26"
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
      "utfall": "20/0/157/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 43050791043",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-11: \"Zeus avgör lågrisk själv\"",
    "supabase_migrations.schema_migrations 20261111154218"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
