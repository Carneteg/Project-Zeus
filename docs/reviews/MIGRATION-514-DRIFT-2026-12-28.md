# Kvitto: 514 i drift (2026-12-28)

**Beslut:** Tobias ja för 514 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "Ja, installera avstängd"). GitHub Actions run 52242172889 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/514_provarloop.sql` |
| Filens sha256 (godkänd) | `7ef107203fee11b0f090e5fbf9f02a2b149c18a61220c93ef4f28da794beef8f` |
| main | `9fa6b9f63283fa7b7bf76b5422c43a4adcbab220` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261228064730` |
| Namn | `514_provarloop` |
| Installationstid | 2026-12-28 06:47:30 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '514 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52242172889', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_provarloop_514 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`58f9a982d7784e63699bda2d379af38d`), en sats | lika |
| Självtest i drift | zeus_selftest_provarloop_514 5/5 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-28T06:47:30Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9fa6b9f63283fa7b7bf76b5422c43a4adcbab220",
  "migration_ledger": [
    {
      "version": "20261228064730",
      "name": "514_provarloop",
      "checksum_md5": "58f9a982d7784e63699bda2d379af38d",
      "sha256": "01c39d8bfdc83eb50fc627e0ba022f8f6e8f463b73a699d6d512f2fda749897f",
      "checksum_avser": "markörraden plus supabase/migrations/514_provarloop.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_provarloop_514 5/5"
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
    "GitHub Actions run 52242172889",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"Ja, installera avstängd\"",
    "supabase_migrations.schema_migrations 20261228064730"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
