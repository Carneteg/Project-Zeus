# Kvitto: 499 i drift (2026-12-22)

**Beslut:** Tobias ja för 499 står i `supabase/migrations/DRIFT_JA.json` (2026-12-22: "Ja, installera alla tre"). GitHub Actions run 51188448502 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/499_beslutsko_forslag.sql` |
| Filens sha256 (godkänd) | `443649c0c22a3b632385cefe425cab4e45664e05b445b6b6728ecf2947900332` |
| main | `2a6c3d2136b4fc7416c8aea69057d78309b14e47` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261222223933` |
| Namn | `499_beslutsko_forslag` |
| Installationstid | 2026-12-22 22:39:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '499 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51188448502', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_beslutsko_forslag_499 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`e8a2b535ced4deec2352ad6a474ba5d5`), en sats | lika |
| Självtest i drift | zeus_selftest_beslutsko_forslag_499 6/6 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 45/0/179/1 → 45/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 14377284 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1730

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-22T22:39:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2a6c3d2136b4fc7416c8aea69057d78309b14e47",
  "migration_ledger": [
    {
      "version": "20261222223933",
      "name": "499_beslutsko_forslag",
      "checksum_md5": "e8a2b535ced4deec2352ad6a474ba5d5",
      "sha256": "7bfd5cbbdc269ad2a590a5fe5ff4992100925180e967628b734b25fded4b2e07",
      "checksum_avser": "markörraden plus supabase/migrations/499_beslutsko_forslag.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_beslutsko_forslag_499 6/6"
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
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-22: \"Ja, installera alla tre\"",
    "supabase_migrations.schema_migrations 20261222223933"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
