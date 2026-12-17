# Kvitto: 466 i drift (2026-12-17)

**Beslut:** Tobias ja för 466 står i `supabase/migrations/DRIFT_JA.json` (2026-12-17: "Drift ja till 466"). GitHub Actions run 50015854767 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/466_k1.sql` |
| Filens sha256 (godkänd) | `b5436b6c4868552703dcf5b4635abb505e7dde504a069e4f00dcba10c6d7e97b` |
| main | `27866536d74d0cca856277a7e1e544ba7b1bf6fc` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261217090140` |
| Namn | `466_k1` |
| Installationstid | 2026-12-17 09:01:41 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '466 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50015854767', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** *** 1 *** 0 *** / zeus_selftest_k1_466 10/10 definer: 3/3 |
| Lagrad md5 = md5 av körtexten (`4e63c8eff51e76a7238ea07031160589`), en sats | lika |
| Självtest i drift | zeus_selftest_k1_466 10/10 |
| DDL-vakt | 71 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 31/0/173/1 → 35/0/176/1 |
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
  "verified_at": "2026-12-17T09:01:41Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "27866536d74d0cca856277a7e1e544ba7b1bf6fc",
  "migration_ledger": [
    {
      "version": "20261217090140",
      "name": "466_k1",
      "checksum_md5": "4e63c8eff51e76a7238ea07031160589",
      "sha256": "0ae606e99aae2cdc01de0c6feb4b78d46575ce5fecfd7446192c486fe107e5f2",
      "checksum_avser": "markörraden plus supabase/migrations/466_k1.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_k1_466 10/10"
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
      "utfall": "35/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50015854767",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-17: \"Drift ja till 466\"",
    "supabase_migrations.schema_migrations 20261217090140"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
