# Kvitto: 507 i drift (2026-12-24)

**Beslut:** Tobias ja för 507 står i `supabase/migrations/DRIFT_JA.json` (2026-12-24: "Ja, när allt är grönt"). GitHub Actions run 51670274853 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/507_githubvakt_tolv_timmar.sql` |
| Filens sha256 (godkänd) | `afb0e947e9eb78f47912209eb1c7e2bdfb0013f7be4d555e61d5a13f50ccab53` |
| main | `cb10c5ad960177ad6c2994414ccc43f5c70d0a8b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261224213039` |
| Namn | `507_githubvakt_tolv_timmar` |
| Installationstid | 2026-12-24 21:30:40 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '507 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 51670274853', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_githubvakt_507 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`d81e0d743c7da09bdf408bcbb28206bc`), en sats | lika |
| Självtest i drift | zeus_selftest_githubvakt_507 4/4 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 47/0/180/1 → 47/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 1b016e9f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1758
- ärende ad523e74 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1767
- ärende 81989ab4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1731
- ärende 2847956c merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1762
- ärende 1b919898 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1772
- ärende ba9c418b merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1763
- ärende f17e8a85 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1759

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-24T21:30:40Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cb10c5ad960177ad6c2994414ccc43f5c70d0a8b",
  "migration_ledger": [
    {
      "version": "20261224213039",
      "name": "507_githubvakt_tolv_timmar",
      "checksum_md5": "d81e0d743c7da09bdf408bcbb28206bc",
      "sha256": "dc84f69503d72ca1c7542cd1dfc1c1a55474b5ca26d39c94fdce193297148873",
      "checksum_avser": "markörraden plus supabase/migrations/507_githubvakt_tolv_timmar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_githubvakt_507 4/4"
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
    "GitHub Actions run 51670274853",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-24: \"Ja, när allt är grönt\"",
    "supabase_migrations.schema_migrations 20261224213039"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
