# Kvitto: 516 i drift (2026-12-29)

**Beslut:** Tobias ja för 516 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52603862785 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/516_planeringsrad.sql` |
| Filens sha256 (godkänd) | `db305d26820fdfc4bbee78e9ee4fac6b276b0f1b9c4deed5345275e29862ab6c` |
| main | `b7c65c8abe80afa1dfae8e29de606b5cd49816c8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229201056` |
| Namn | `516_planeringsrad` |
| Installationstid | 2026-12-29 20:10:56 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '516 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52603862785', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_planeringsrad_516 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`29160397a665ca3e04d7a25b39195388`), en sats | lika |
| Självtest i drift | zeus_selftest_planeringsrad_516 4/4 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 7116bd14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1872
- ärende f8e8cbe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1873

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T20:10:56Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b7c65c8abe80afa1dfae8e29de606b5cd49816c8",
  "migration_ledger": [
    {
      "version": "20261229201056",
      "name": "516_planeringsrad",
      "checksum_md5": "29160397a665ca3e04d7a25b39195388",
      "sha256": "5b492b7b37115be6217cffafbdd45393be145c8a84519d55745ce3dc047b623c",
      "checksum_avser": "markörraden plus supabase/migrations/516_planeringsrad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planeringsrad_516 4/4"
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
    "GitHub Actions run 52603862785",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229201056"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
