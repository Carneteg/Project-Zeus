# Kvitto: 494 i drift (2026-12-21)

**Beslut:** Tobias ja för 494 står i `supabase/migrations/DRIFT_JA.json` (2026-12-21: "Ja, driftsätt när grönt"). GitHub Actions run 50813092041 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/494_forslag_underlag.sql` |
| Filens sha256 (godkänd) | `7e22683495ce7b9230f7ee75573963932c8b6fd5abbb0982a6f554cc70d5cc68` |
| main | `3916163d0a56ea63ac41a149f596ee18e3274992` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261221133947` |
| Namn | `494_forslag_underlag` |
| Installationstid | 2026-12-21 13:39:47 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '494 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50813092041', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_forslag_underlag_494 8/8 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`542012c059489c39f0f2eb59d83b9847`), en sats | lika |
| Självtest i drift | zeus_selftest_forslag_underlag_494 8/8 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 43/0/179/1 → 44/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende add75db4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1595
- ärende f0a6f913 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1596
- ärende e7b44217 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1597
- ärende 03d6ed40 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1598
- ärende f20247fb merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1599
- ärende ca945505 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1627
- ärende 59b3b665 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1686
- ärende 341b1105 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1695
- ärende 7f1f0480 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1700
- ärende e89dca15 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1704

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-21T13:39:47Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "3916163d0a56ea63ac41a149f596ee18e3274992",
  "migration_ledger": [
    {
      "version": "20261221133947",
      "name": "494_forslag_underlag",
      "checksum_md5": "542012c059489c39f0f2eb59d83b9847",
      "sha256": "62557d016e795744e4fdec9bbf7a37048fac985e4a967d61470384c1d92a7ad5",
      "checksum_avser": "markörraden plus supabase/migrations/494_forslag_underlag.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslag_underlag_494 8/8"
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
    "GitHub Actions run 50813092041",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-21: \"Ja, driftsätt när grönt\"",
    "supabase_migrations.schema_migrations 20261221133947"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
