# Kvitto: 500 i drift (2026-12-22)

**Beslut:** Tobias ja för 500 står i `supabase/migrations/DRIFT_JA.json` (2026-12-22: "Ja, driftsätt båda"). GitHub Actions run 51188448502 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/500_planregler.sql` |
| Filens sha256 (godkänd) | `72a238ee445762b985b5b0ae8c9284d9d2043b56c568d6999780351bbb25bd43` |
| main | `2a6c3d2136b4fc7416c8aea69057d78309b14e47` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261222223950` |
| Namn | `500_planregler` |
| Installationstid | 2026-12-22 22:39:51 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '500 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51188448502', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_planregler_500 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`1a95be4770471e6ddf98ba54a6bd7102`), en sats | lika |
| Självtest i drift | zeus_selftest_planregler_500 6/6 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 45/0/179/1 → 45/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 14377284 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1730

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-22T22:39:51Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2a6c3d2136b4fc7416c8aea69057d78309b14e47",
  "migration_ledger": [
    {
      "version": "20261222223950",
      "name": "500_planregler",
      "checksum_md5": "1a95be4770471e6ddf98ba54a6bd7102",
      "sha256": "0acb8b2bf010e62625516356d7dfe21d205ed5bda55cb856d8a1e1c818f566ac",
      "checksum_avser": "markörraden plus supabase/migrations/500_planregler.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planregler_500 6/6"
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
      "utfall": "45/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51188448502",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-22: \"Ja, driftsätt båda\"",
    "supabase_migrations.schema_migrations 20261222223950"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
