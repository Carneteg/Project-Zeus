# Kvitto: 527 i drift (2026-12-29)

**Beslut:** Tobias ja för 527 står i `supabase/migrations/DRIFT_JA.json` (2026-12-29: "ja"). GitHub Actions run 52516494005 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/527_planja_bara_agaren.sql` |
| Filens sha256 (godkänd) | `2cafda44420a43f49df9c9f363bca49cab05e0826e9eaeae2b1af8be45a71d6a` |
| main | `63412ac6d407f58e20ed0b2096dc761862f1b2be` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229120440` |
| Namn | `527_planja_bara_agaren` |
| Installationstid | 2026-12-29 12:04:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '527 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52516494005', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_planja_bara_agaren_527 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`dbfd3bb602fe3770583d768f3accbe9a`), en sats | lika |
| Självtest i drift | zeus_selftest_planja_bara_agaren_527 2/2 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende d9d11caf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1870
- ärende 7116bd14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1872
- ärende f8e8cbe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1873
- ärende ee9847d7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1861
- ärende 13f8dae5 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1862
- ärende de207cf9 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1859
- ärende cd95bdd4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1875

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T12:04:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "63412ac6d407f58e20ed0b2096dc761862f1b2be",
  "migration_ledger": [
    {
      "version": "20261229120440",
      "name": "527_planja_bara_agaren",
      "checksum_md5": "dbfd3bb602fe3770583d768f3accbe9a",
      "sha256": "2edeaca1aafe46887f7bb01e384aad6b26e75c4698ddf8648f518b26dc091a65",
      "checksum_avser": "markörraden plus supabase/migrations/527_planja_bara_agaren.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planja_bara_agaren_527 2/2"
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
    "GitHub Actions run 52516494005",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-29: \"ja\"",
    "supabase_migrations.schema_migrations 20261229120440"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
