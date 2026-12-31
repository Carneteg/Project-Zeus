# Kvitto: 511 i drift (2026-12-25)

**Beslut:** Tobias ja för 511 står i `supabase/migrations/DRIFT_JA.json` (2026-12-25: "Ja, när allt är grönt"). GitHub Actions run 51742320934 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/511_stillestand_larmar.sql` |
| Filens sha256 (godkänd) | `31a052c10303d1f109278130b98558ca61679d10dd4ac3dbea2342e27e48fb2e` |
| main | `c181d643c3ef057b5e387bc0eb5acfeddb928ee7` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261225064923` |
| Namn | `511_stillestand_larmar` |
| Installationstid | 2026-12-25 06:49:24 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '511 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51742320934', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_stillestand_511 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`823c0cd12ca8ca7aa0ddc882880b4d15`), en sats | lika |
| Självtest i drift | zeus_selftest_stillestand_511 5/5 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 88a93211 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1779
- ärende a5e736bf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1780

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-25T06:49:24Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "c181d643c3ef057b5e387bc0eb5acfeddb928ee7",
  "migration_ledger": [
    {
      "version": "20261225064923",
      "name": "511_stillestand_larmar",
      "checksum_md5": "823c0cd12ca8ca7aa0ddc882880b4d15",
      "sha256": "e58efeed415dd672d77f5c8bca90d6e9c24e8f9e6d5c22547e66d54930220fa0",
      "checksum_avser": "markörraden plus supabase/migrations/511_stillestand_larmar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_stillestand_511 5/5"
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
      "utfall": "47/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 51742320934",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-25: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261225064923"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
