# Kvitto: 497 i drift (2026-12-22)

**Beslut:** Tobias ja för 497 står i `supabase/migrations/DRIFT_JA.json` (2026-12-22: "Ja, installera alla tre"). GitHub Actions run 51188448502 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/497_tekniskt_hos_zeus.sql` |
| Filens sha256 (godkänd) | `e71ceccf2adf19f2d744bae45ae13778c558041c16646962531c8126515980a0` |
| main | `2a6c3d2136b4fc7416c8aea69057d78309b14e47` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261222224014` |
| Namn | `497_tekniskt_hos_zeus` |
| Installationstid | 2026-12-22 22:40:14 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '497 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51188448502', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 12 *** 0 *** *** 18 *** 0 *** / zeus_selftest_tekniskt_hos_zeus_497 9/9 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`12a3a5c036d3634083100e12e9a8e347`), en sats | lika |
| Självtest i drift | zeus_selftest_tekniskt_hos_zeus_497 9/9 |
| DDL-vakt | 33 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 45/0/179/1 → 46/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 14377284 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1730
- ärende 95e0d7e5 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1732

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-22T22:40:14Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2a6c3d2136b4fc7416c8aea69057d78309b14e47",
  "migration_ledger": [
    {
      "version": "20261222224014",
      "name": "497_tekniskt_hos_zeus",
      "checksum_md5": "12a3a5c036d3634083100e12e9a8e347",
      "sha256": "d7fae34824af397b0f96c1c0dfb518dea3e7eaed5f59ff603d36966dec268ae5",
      "checksum_avser": "markörraden plus supabase/migrations/497_tekniskt_hos_zeus.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_tekniskt_hos_zeus_497 9/9"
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
      "utfall": "46/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51188448502",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-22: \"Ja, installera alla tre\"",
    "supabase_migrations.schema_migrations 20261222224014"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
