# Kvitto: 498 i drift (2026-12-22)

**Beslut:** Tobias ja för 498 står i `supabase/migrations/DRIFT_JA.json` (2026-12-22: "Ja, driftsätt båda"). GitHub Actions run 51188448502 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/498_planram_text.sql` |
| Filens sha256 (godkänd) | `e1b9c387201c9fadebc37950e66b2216bd8c61eebd87a693a145adc8cc06b719` |
| main | `2a6c3d2136b4fc7416c8aea69057d78309b14e47` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261222223915` |
| Namn | `498_planram_text` |
| Installationstid | 2026-12-22 22:39:15 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '498 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51188448502', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_planram_498 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`33a732ed7023d9c5f578359570a853e1`), en sats | lika |
| Självtest i drift | zeus_selftest_planram_498 5/5 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 45/0/179/1 → 45/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 14377284 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1730

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-22T22:39:15Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2a6c3d2136b4fc7416c8aea69057d78309b14e47",
  "migration_ledger": [
    {
      "version": "20261222223915",
      "name": "498_planram_text",
      "checksum_md5": "33a732ed7023d9c5f578359570a853e1",
      "sha256": "85c656510b8dc071e60b94d312e85fce578c0668c520764f720f23ff577cbd34",
      "checksum_avser": "markörraden plus supabase/migrations/498_planram_text.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planram_498 5/5"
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
    "supabase_migrations.schema_migrations 20261222223915"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
