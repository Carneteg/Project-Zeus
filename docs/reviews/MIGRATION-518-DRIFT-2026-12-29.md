# Kvitto: 518 i drift (2026-12-29)

**Beslut:** Tobias ja för 518 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52603862785 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/518_insamling.sql` |
| Filens sha256 (godkänd) | `a81a83809280e9aca502c94c8f32deaad4247fccb6e149fd2d49057f589b50ef` |
| main | `b7c65c8abe80afa1dfae8e29de606b5cd49816c8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229201123` |
| Namn | `518_insamling` |
| Installationstid | 2026-12-29 20:11:23 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '518 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52603862785', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_insamling_518 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`e5061f376fe5f496ed23d47e9fc05b73`), en sats | lika |
| Självtest i drift | zeus_selftest_insamling_518 3/3 |
| DDL-vakt | 11 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 49/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 7116bd14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1872
- ärende f8e8cbe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1873

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T20:11:23Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b7c65c8abe80afa1dfae8e29de606b5cd49816c8",
  "migration_ledger": [
    {
      "version": "20261229201123",
      "name": "518_insamling",
      "checksum_md5": "e5061f376fe5f496ed23d47e9fc05b73",
      "sha256": "badf3498aacefc5f629800f92f9c3ff8b5595111d6b2e1c7b74b48b51d05ca6d",
      "checksum_avser": "markörraden plus supabase/migrations/518_insamling.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_insamling_518 3/3"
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
      "utfall": "49/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52603862785",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229201123"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
