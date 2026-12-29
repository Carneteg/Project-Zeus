# Kvitto: 525 i drift (2026-12-29)

**Beslut:** Tobias ja för 525 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52482136711 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/525_routning_utan_agentrader.sql` |
| Filens sha256 (godkänd) | `e8900cff1c44bdffa935ca1615ec770872541ff37e50f0b4712354cd35ca3424` |
| main | `570d1ec73a2d85c1ecb8d2dab8df6729e46666c8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229083133` |
| Namn | `525_routning_utan_agentrader` |
| Installationstid | 2026-12-29 08:31:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '525 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52482136711', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 14 *** 3 *** / zeus_selftest_routning_agentrader_525 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`c5cb9bbf5dfc0d1bfb8e7fc0a3973b71`), en sats | lika |
| Självtest i drift | zeus_selftest_routning_agentrader_525 2/2 |
| DDL-vakt | 1 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 84749bb4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1853
- ärende 7a6f900d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1854
- ärende bb51fd77 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1860
- ärende 960068e7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1857
- ärende ad562a88 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1858

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T08:31:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "570d1ec73a2d85c1ecb8d2dab8df6729e46666c8",
  "migration_ledger": [
    {
      "version": "20261229083133",
      "name": "525_routning_utan_agentrader",
      "checksum_md5": "c5cb9bbf5dfc0d1bfb8e7fc0a3973b71",
      "sha256": "26b5358ad1793bff35a161d70d5f5d052f19027b5560818970f46d93297169e7",
      "checksum_avser": "markörraden plus supabase/migrations/525_routning_utan_agentrader.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_routning_agentrader_525 2/2"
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
    "GitHub Actions run 52482136711",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229083133"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
