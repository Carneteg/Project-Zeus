# Kvitto: 505 i drift (2026-12-23)

**Beslut:** Tobias ja för 505 står i `supabase/migrations/DRIFT_JA.json` (2026-12-23: "Ja, när proven är gröna"). GitHub Actions run 51436609812 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/505_nytt_forslag_efter_byggt.sql` |
| Filens sha256 (godkänd) | `826b8b2dbefaed7fef5e9eecbfe3540ca780b81360fd55d00e21849080311750` |
| main | `bd46d1f1890d124252353b7cd8709c6a668d5d11` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261223205931` |
| Namn | `505_nytt_forslag_efter_byggt` |
| Installationstid | 2026-12-23 20:59:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '505 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51436609812', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_nytt_forslag_505 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`3aecd5ff1f4f53448bf1d18ef07fa2de`), en sats | lika |
| Självtest i drift | zeus_selftest_nytt_forslag_505 6/6 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/179/1 → 47/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 0628a781 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1751

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-23T20:59:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "bd46d1f1890d124252353b7cd8709c6a668d5d11",
  "migration_ledger": [
    {
      "version": "20261223205931",
      "name": "505_nytt_forslag_efter_byggt",
      "checksum_md5": "3aecd5ff1f4f53448bf1d18ef07fa2de",
      "sha256": "dd1f186658931841e83b9c315a626908d1088441e4d9437745567ada8430b82a",
      "checksum_avser": "markörraden plus supabase/migrations/505_nytt_forslag_efter_byggt.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nytt_forslag_505 6/6"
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
      "utfall": "47/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51436609812",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-23: \"Ja, när proven är gröna\"",
    "supabase_migrations.schema_migrations 20261223205931"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
