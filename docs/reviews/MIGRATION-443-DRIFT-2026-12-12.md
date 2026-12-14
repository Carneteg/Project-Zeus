# Kvitto: 443 i drift (2026-12-12)

**Beslut:** Tobias ja för 443 står i `supabase/migrations/DRIFT_JA.json` (2026-12-12: "Ja, merga och driftsätt 443"). GitHub Actions run 48958896727 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/443_brytare.sql` |
| Filens sha256 (godkänd) | `1b983c63cab9f9d67418759aacf2e5812adcaf5ddb5466dbf5ad7ca5ba99ea40` |
| main | `428bb5acdcdac5adf640509a9523b9b754d0038a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261212094042` |
| Namn | `443_brytare` |
| Installationstid | 2026-12-12 09:40:43 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '443 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48958896727', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 5 *** 0 *** *** 1 *** 0 *** *** 7 *** 0 *** / zeus_selftest_brytare_443 8/8 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`2ed2ca949ea11071fff1a9e5a52950e7`), en sats | lika |
| Självtest i drift | zeus_selftest_brytare_443 8/8 |
| DDL-vakt | 17 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/173/1 → 26/0/173/1 |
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
  "verified_at": "2026-12-12T09:40:43Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "428bb5acdcdac5adf640509a9523b9b754d0038a",
  "migration_ledger": [
    {
      "version": "20261212094042",
      "name": "443_brytare",
      "checksum_md5": "2ed2ca949ea11071fff1a9e5a52950e7",
      "sha256": "b8da3085fad4bdda10d2212e92feba4a612b7d3da7baef2bddf73dc6b9b56475",
      "checksum_avser": "markörraden plus supabase/migrations/443_brytare.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_brytare_443 8/8"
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
      "utfall": "26/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 48958896727",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-12: \"Ja, merga och driftsätt 443\"",
    "supabase_migrations.schema_migrations 20261212094042"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
