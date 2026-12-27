# Kvitto: 520 i drift (2026-12-27)

**Beslut:** Tobias ja för 520 står i `supabase/migrations/DRIFT_JA.json` (2026-12-27: "Ja, samma ja gäller 520"). GitHub Actions run 52132024633 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/520_planering_med_fable.sql` |
| Filens sha256 (godkänd) | `253c4735bb51aa5c8ee9468b9278da2a8108e9f0be0544f3b9982b55fa2f8795` |
| main | `8a35ca61c9f70f93c6a6222b7133578560b233d8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261227154329` |
| Namn | `520_planering_med_fable` |
| Installationstid | 2026-12-27 15:43:30 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '520 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52132024633', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 10 *** 0 *** / zeus_selftest_planering_fable_520 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`a83a310ffb552c8d8ebd70131bbedccd`), en sats | lika |
| Självtest i drift | zeus_selftest_planering_fable_520 5/5 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-27T15:43:30Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "8a35ca61c9f70f93c6a6222b7133578560b233d8",
  "migration_ledger": [
    {
      "version": "20261227154329",
      "name": "520_planering_med_fable",
      "checksum_md5": "a83a310ffb552c8d8ebd70131bbedccd",
      "sha256": "1f1766dec7ab604ed77287b537b39285846a40701d162645b655ed7f2e62bf05",
      "checksum_avser": "markörraden plus supabase/migrations/520_planering_med_fable.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planering_fable_520 5/5"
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
    "GitHub Actions run 52132024633",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-27: \"Ja, samma ja gäller 520\"",
    "supabase_migrations.schema_migrations 20261227154329"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
