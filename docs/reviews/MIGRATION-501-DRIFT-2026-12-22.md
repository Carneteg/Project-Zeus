# Kvitto: 501 i drift (2026-12-22)

**Beslut:** Tobias ja för 501 står i `supabase/migrations/DRIFT_JA.json` (2026-12-22: "Ja, installera alla tre"). GitHub Actions run 51191710237 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/501_byggorder_utan_kort.sql` |
| Filens sha256 (godkänd) | `fb3b1912eda1731c8bde3ced244aa9536f889dfc50776184df6a0a509085b5e7` |
| main | `2e5e3612b7ffc0bf08dfd145079a184fc2b9bbaf` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261222225618` |
| Namn | `501_byggorder_utan_kort` |
| Installationstid | 2026-12-22 22:56:19 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '501 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51191710237', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** / zeus_selftest_byggorder_utan_kort_501 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`5706c2785416a249f8429882ab983d2f`), en sats | lika |
| Självtest i drift | zeus_selftest_byggorder_utan_kort_501 6/6 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 46/0/179/1 → 47/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 14377284 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1730
- ärende 95e0d7e5 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1732

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-22T22:56:19Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2e5e3612b7ffc0bf08dfd145079a184fc2b9bbaf",
  "migration_ledger": [
    {
      "version": "20261222225618",
      "name": "501_byggorder_utan_kort",
      "checksum_md5": "5706c2785416a249f8429882ab983d2f",
      "sha256": "23cf6564d60c2bde72dd092035a3e1ff203333e182cc15b3c92d0b17be72e171",
      "checksum_avser": "markörraden plus supabase/migrations/501_byggorder_utan_kort.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_byggorder_utan_kort_501 6/6"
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
    "GitHub Actions run 51191710237",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-22: \"Ja, installera alla tre\"",
    "supabase_migrations.schema_migrations 20261222225618"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
