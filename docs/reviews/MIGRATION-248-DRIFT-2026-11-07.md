# Kvitto: 248 i drift (2026-11-07)

**Beslut:** Tobias ja för 248 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)"). GitHub Actions run 42343226897 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/248_nyckel_till_arbetsyta.sql` |
| Filens sha256 (godkänd) | `a4b1e56cbeffa30264a7fbae10218e09a57856ea029bd65d780d84bc46aa11d7` |
| main | `0df0fa02fd0eb39654a3ece74b8f418cc4472674` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107053354` |
| Namn | `248_nyckel_till_arbetsyta` |
| Installationstid | 2026-11-07 05:33:55 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '248 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42343226897', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_nyckel_till_arbetsyta_248 17/17 |
| Lagrad md5 = md5 av körtexten (`7b38fca042b7f93ed7c8926ce9e9c768`), en sats | lika |
| Självtest i drift | zeus_selftest_nyckel_till_arbetsyta_248 17/17 |
| DDL-vakt | 15 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 13/0/145/1 → 13/0/147/1 |
| Ja på drift_migration i beslutskön | inget |

## Senare nummer i samma körning

- 249 stoppades före apply och är inte installerat: torrkörningen av 249 misslyckades: rader: *** 14 *** 0 *** *** 3 *** 0 *** / zeus_selftest_tidslinje 6/6 zeus_selftest_kostnad_miljo_249 11/13 / zeus_selftest_kostnad_miljo_249: 2 av 13 rader inte ok; inget ändrat.
- Kördes inte: 251, 250, 252.

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T05:33:55Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "0df0fa02fd0eb39654a3ece74b8f418cc4472674",
  "migration_ledger": [
    {
      "version": "20261107053354",
      "name": "248_nyckel_till_arbetsyta",
      "checksum_md5": "7b38fca042b7f93ed7c8926ce9e9c768",
      "sha256": "6d0f6b0b672c106c7fd12148a1a880825b5fc2cb3fd075caecabb03270d45a4e",
      "checksum_avser": "markörraden plus supabase/migrations/248_nyckel_till_arbetsyta.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nyckel_till_arbetsyta_248 17/17"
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
      "utfall": "13/0/147/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42343226897",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)\"",
    "supabase_migrations.schema_migrations 20261107053354"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
