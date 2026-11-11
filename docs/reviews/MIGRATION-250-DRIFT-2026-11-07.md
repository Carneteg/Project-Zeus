# Kvitto: 250 i drift (2026-11-07)

**Beslut:** Tobias ja för 250 står i `supabase/migrations/DRIFT_JA.json` (2026-11-06: "Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)"). GitHub Actions run 42345766521 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/250_kallatkomst.sql` |
| Filens sha256 (godkänd) | `c72937966fc27c4bc9cf8ecf306790516d06fdff0159aab974ee49b8f074eae3` |
| main | `7aabcceb8beb2bb00ad55d98d378e65984339dec` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261107061129` |
| Namn | `250_kallatkomst` |
| Installationstid | 2026-11-07 06:11:29 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '250 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 42345766521', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kallatkomst_250 15/15 |
| Lagrad md5 = md5 av körtexten (`d7b0e184866de3b6fb257cfc12156a2c`), en sats | lika |
| Självtest i drift | zeus_selftest_kallatkomst_250 15/15 |
| DDL-vakt | 37 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 13/0/147/1 → 15/0/147/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- fråga 172cfbc1 merge_vakt: Merge utanför verkställaren: PR #604

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-07T06:11:29Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "7aabcceb8beb2bb00ad55d98d378e65984339dec",
  "migration_ledger": [
    {
      "version": "20261107061129",
      "name": "250_kallatkomst",
      "checksum_md5": "d7b0e184866de3b6fb257cfc12156a2c",
      "sha256": "02ef5d7929555a2dc04688a9e7e8254bb513aa511167442712d02b1074b95fa6",
      "checksum_avser": "markörraden plus supabase/migrations/250_kallatkomst.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kallatkomst_250 15/15"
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
      "utfall": "15/0/147/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 42345766521",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-06: \"Tobias ja i chatten 2026-11-06: drift för 247, 248, 250 och importen (237)\"",
    "supabase_migrations.schema_migrations 20261107061129"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
