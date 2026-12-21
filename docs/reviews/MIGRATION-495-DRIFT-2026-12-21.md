# Kvitto: 495 i drift (2026-12-21)

**Beslut:** Tobias ja för 495 står i `supabase/migrations/DRIFT_JA.json` (2026-12-21: "Ja, bygg och driftsätt"). GitHub Actions run 50904296221 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/495_forslag_granser.sql` |
| Filens sha256 (godkänd) | `6179d4ffa5bb67d12106f444cfd8a0357ae73589986ae5f1516cd09791a6e273` |
| main | `cbc8c12f427beed7115dbf6d7ebcd7237bba78bb` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261221213418` |
| Namn | `495_forslag_granser` |
| Installationstid | 2026-12-21 21:34:18 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '495 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50904296221', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_forslag_granser_495 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`9166a0310b4d2cbfb740ef8b8ea2c9a9`), en sats | lika |
| Självtest i drift | zeus_selftest_forslag_granser_495 4/4 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 44/0/179/1 → 44/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende add75db4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1595
- ärende f0a6f913 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1596
- ärende e7b44217 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1597
- ärende 03d6ed40 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1598
- ärende f20247fb merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1599
- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende b3a0da2f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1702
- ärende 8fc93663 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1707
- ärende e8af3773 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1710
- ärende 4cdc776a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1709

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-21T21:34:18Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cbc8c12f427beed7115dbf6d7ebcd7237bba78bb",
  "migration_ledger": [
    {
      "version": "20261221213418",
      "name": "495_forslag_granser",
      "checksum_md5": "9166a0310b4d2cbfb740ef8b8ea2c9a9",
      "sha256": "e9f3840c24bc9bea6b8729a7cc4e8331240994816a0a6844944e0b3ef2561fed",
      "checksum_avser": "markörraden plus supabase/migrations/495_forslag_granser.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslag_granser_495 4/4"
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
      "utfall": "44/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50904296221",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-21: \"Ja, bygg och driftsätt\"",
    "supabase_migrations.schema_migrations 20261221213418"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
