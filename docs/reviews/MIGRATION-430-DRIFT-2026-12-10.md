# Kvitto: 430 i drift (2026-12-10)

**Beslut:** Tobias ja för 430 står i `supabase/migrations/DRIFT_JA.json` (2026-12-09: "Ja, drift-ja och kedja-extra"). GitHub Actions run 48501404842 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/430_granska_roller.sql` |
| Filens sha256 (godkänd) | `94c8a7f27061df711aa8656f507a7ca5cff0f27d5704566000f76a219e9c2242` |
| main | `2a5167c17fb3201a33503e0bcdd0993ffcd708e4` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261210080646` |
| Namn | `430_granska_roller` |
| Installationstid | 2026-12-10 08:06:47 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '430 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48501404842', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 2 *** 0 *** *** 5 *** 0 *** *** 0 *** 1 *** *** 6 *** 1 *** *** 14 *** 1 *** *** 30 *** 0 *** *** 1 *** 0 *** *** 7 *** 0 *** / zeus_selftest_granska_roller_430 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`20bb1c661d5849a54598bb58073c4b70`), en sats | lika |
| Självtest i drift | zeus_selftest_granska_roller_430 4/4 |
| DDL-vakt | 4 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/172/1 → 26/0/172/1 |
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
  "verified_at": "2026-12-10T08:06:47Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2a5167c17fb3201a33503e0bcdd0993ffcd708e4",
  "migration_ledger": [
    {
      "version": "20261210080646",
      "name": "430_granska_roller",
      "checksum_md5": "20bb1c661d5849a54598bb58073c4b70",
      "sha256": "c70ee10709a85ddaf050aa84b77e3a154e0918a3806a77d15ea0b083da4af18e",
      "checksum_avser": "markörraden plus supabase/migrations/430_granska_roller.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_granska_roller_430 4/4"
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
      "utfall": "26/0/172/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 48501404842",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-09: \"Ja, drift-ja och kedja-extra\"",
    "supabase_migrations.schema_migrations 20261210080646"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
