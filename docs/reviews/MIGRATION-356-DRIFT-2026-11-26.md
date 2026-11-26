# Kvitto: 356 i drift (2026-11-26)

**Beslut:** Tobias ja för 356 står i `supabase/migrations/DRIFT_JA.json` (2026-11-25: "ja 356 d4659304"). GitHub Actions run 45744616929 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/356_plan_omforsok.sql` |
| Filens sha256 (godkänd) | `d4659304383c0cbd12dcd331cad0bb2ee62818cecb5204127f3722a4d9bba045` |
| main | `04469b76415304e91bc2ae43040bd3ea97af5251` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261126024802` |
| Namn | `356_plan_omforsok` |
| Installationstid | 2026-11-26 02:48:14 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '356 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45744616929', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 0 *** 2095 *** *** 11 *** 0 *** *** 3 *** 0 *** *** 13 *** 0 *** *** 1 *** 0 *** *** 12 *** 0 *** / zeus_selftest_rokprov_343 10/10 zeus_selftest_platstak_355 5/5 zeus_selftest_plan_omforsok_356 11/11 |
| Lagrad md5 = md5 av körtexten (`23f560e8a975770d3b633df7a125bdb1`), en sats | lika |
| Självtest i drift | zeus_selftest_rokprov_343 10/10 zeus_selftest_platstak_355 5/5 zeus_selftest_plan_omforsok_356 11/11 |
| DDL-vakt | 15 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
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
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende db5a2ef7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1101
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-26T02:48:14Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "04469b76415304e91bc2ae43040bd3ea97af5251",
  "migration_ledger": [
    {
      "version": "20261126024802",
      "name": "356_plan_omforsok",
      "checksum_md5": "23f560e8a975770d3b633df7a125bdb1",
      "sha256": "3f45c33faf12f92702afc0d9b13053b6df57651c4fef537060c4c8688e3bd9f8",
      "checksum_avser": "markörraden plus supabase/migrations/356_plan_omforsok.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rokprov_343 10/10 zeus_selftest_platstak_355 5/5 zeus_selftest_plan_omforsok_356 11/11"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45744616929",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-25: \"ja 356 d4659304\"",
    "supabase_migrations.schema_migrations 20261126024802"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Avläsning efter drift (Claude, 2026-11-26 03:55 CET)

Läst i drift i ett DO-block som slutar med `raise`, så att ingenting sparas:

- `supabase_migrations.schema_migrations`: `20261126024802 / 356_plan_omforsok`.
- `zeus_selftest_plan_omforsok_356()`: 11/11.

Driften startades 03:46 CET, efter nattpassets fönster (03:00–03:45).
