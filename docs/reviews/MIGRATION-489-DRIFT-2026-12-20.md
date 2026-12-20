# Kvitto: 489 i drift (2026-12-20)

**Beslut:** Tobias ja för 489 står i `supabase/migrations/DRIFT_JA.json` (2026-12-20: "gör steg 1 och 2"). GitHub Actions run 50624739082 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/489_flodesprov_planerare.sql` |
| Filens sha256 (godkänd) | `47360b07fea8c24d9fbcdc6463f75837e7b462006a6f1fd2e8db6c9f3f889e17` |
| main | `ff91f3ea5e5d0a4ef6e751514ec9bded13eaf73f` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261220122509` |
| Namn | `489_flodesprov_planerare` |
| Installationstid | 2026-12-20 12:25:09 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '489 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50624739082', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_flodesprov_planerare_489 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`ad116c637f3b7a65529be6c3e2c506d4`), en sats | lika |
| Självtest i drift | zeus_selftest_flodesprov_planerare_489 6/6 |
| DDL-vakt | 6 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 43/0/178/1 → 43/0/178/1 |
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
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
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
  "verified_at": "2026-12-20T12:25:09Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ff91f3ea5e5d0a4ef6e751514ec9bded13eaf73f",
  "migration_ledger": [
    {
      "version": "20261220122509",
      "name": "489_flodesprov_planerare",
      "checksum_md5": "ad116c637f3b7a65529be6c3e2c506d4",
      "sha256": "8e064997bedb02662971f23e25d22685be6022fad28afea3814b0e7f5f30ada4",
      "checksum_avser": "markörraden plus supabase/migrations/489_flodesprov_planerare.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_flodesprov_planerare_489 6/6"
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
      "utfall": "43/0/178/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50624739082",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-20: \"gör steg 1 och 2\"",
    "supabase_migrations.schema_migrations 20261220122509"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
