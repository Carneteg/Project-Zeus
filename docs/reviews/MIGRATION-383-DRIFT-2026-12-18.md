# Kvitto: 383 i drift (2026-12-18)

**Beslut:** Tobias ja för 383 står i `supabase/migrations/DRIFT_JA.json` (2026-12-18: "Följ rekommendationen"). GitHub Actions run 50254035768 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/383_planens_repokvitto.sql` |
| Filens sha256 (godkänd) | `a52080de0546dc6762738cdd0747a13c94cae5ecc76ad59048442837036981f0` |
| main | `5a8648a315bc11b5861dcf62ab3e70ca2dfc62e7` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261218081014` |
| Namn | `383_planens_repokvitto` |
| Installationstid | 2026-12-18 08:10:14 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '383 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50254035768', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_planens_repokvitto_383 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`75a44a6d151663196d5123491683bdc2`), en sats | lika |
| Självtest i drift | zeus_selftest_planens_repokvitto_383 2/2 |
| DDL-vakt | 16 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 39/0/176/1 → 40/0/176/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende fae6a07f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1026
- ärende 3a93c2ca merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1048
- ärende 5957a170 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1055
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende f91b6c14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1200
- ärende 16ed7957 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1239

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-18T08:10:14Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "5a8648a315bc11b5861dcf62ab3e70ca2dfc62e7",
  "migration_ledger": [
    {
      "version": "20261218081014",
      "name": "383_planens_repokvitto",
      "checksum_md5": "75a44a6d151663196d5123491683bdc2",
      "sha256": "0b8451207393da00e049e007bc6b3de73df56bb8f4eea372005062f22f88c46b",
      "checksum_avser": "markörraden plus supabase/migrations/383_planens_repokvitto.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planens_repokvitto_383 2/2"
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
      "utfall": "40/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50254035768",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-18: \"Följ rekommendationen\"",
    "supabase_migrations.schema_migrations 20261218081014"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
