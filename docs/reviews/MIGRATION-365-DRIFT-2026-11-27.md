# Kvitto: 365 i drift (2026-11-27)

**Beslut:** Tobias ja för 365 står i `supabase/migrations/DRIFT_JA.json` (2026-11-26: "ja 365 432770c2"). GitHub Actions run 45945727065 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/365_rokprov_inlamning_sha.sql` |
| Filens sha256 (godkänd) | `432770c2f599e83d228643a661aa70dee53364e2c53e0703521f8ede25160022` |
| main | `08e2c9a15d24889a8e122933ff749354a27ee6a9` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261127052626` |
| Namn | `365_rokprov_inlamning_sha` |
| Installationstid | 2026-11-27 05:26:28 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '365 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45945727065', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 10 *** 0 *** *** 1 *** 0 *** *** 28 *** 0 *** *** 3 *** 0 *** *** 0 *** 1 *** *** 11 *** 0 *** *** 1 *** 0 *** *** 5 *** 1 *** *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_rokprov_inlamning_365 8/8 |
| Lagrad md5 = md5 av körtexten (`5d03f6d8fbd5db30dff6c1afa89ce343`), en sats | lika |
| Självtest i drift | zeus_selftest_rokprov_inlamning_365 8/8 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-27T05:26:28Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "08e2c9a15d24889a8e122933ff749354a27ee6a9",
  "migration_ledger": [
    {
      "version": "20261127052626",
      "name": "365_rokprov_inlamning_sha",
      "checksum_md5": "5d03f6d8fbd5db30dff6c1afa89ce343",
      "sha256": "029d1e121f58b3344f598921306e6ea0217c071914c588811cbd46c3e0ad6006",
      "checksum_avser": "markörraden plus supabase/migrations/365_rokprov_inlamning_sha.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rokprov_inlamning_365 8/8"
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
    "GitHub Actions run 45945727065",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-26: \"ja 365 432770c2\"",
    "supabase_migrations.schema_migrations 20261127052626"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
