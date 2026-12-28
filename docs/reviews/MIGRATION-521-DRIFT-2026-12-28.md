# Kvitto: 521 i drift (2026-12-28)

**Beslut:** Tobias ja för 521 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "du har mit tja"). GitHub Actions run 52294093457 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/521_sjalvstart.sql` |
| Filens sha256 (godkänd) | `753f4c6cebe853ad6475ee4249aa23636596eb9da7effd5223472ad262543c6a` |
| main | `66f29e3ffee3c5669c988398cf8df8df6e8a9672` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261228122345` |
| Namn | `521_sjalvstart` |
| Installationstid | 2026-12-28 12:23:45 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '521 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52294093457', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_sjalvstart_521 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`2e8bdbe585aad2c391ebd048f641a41c`), en sats | lika |
| Självtest i drift | zeus_selftest_sjalvstart_521 4/4 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende f80af062 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1838
- ärende 6e68b9ef merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1839
- ärende 542660e3 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1840
- ärende 5849fade merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1843
- ärende eb0d329f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1844

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-28T12:23:45Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "66f29e3ffee3c5669c988398cf8df8df6e8a9672",
  "migration_ledger": [
    {
      "version": "20261228122345",
      "name": "521_sjalvstart",
      "checksum_md5": "2e8bdbe585aad2c391ebd048f641a41c",
      "sha256": "339f762f27306b08efc17132b1ec7bb5c2b588b24d02e034c2159164a83c57e2",
      "checksum_avser": "markörraden plus supabase/migrations/521_sjalvstart.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_sjalvstart_521 4/4"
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
      "utfall": "48/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52294093457",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"du har mit tja\"",
    "supabase_migrations.schema_migrations 20261228122345"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
