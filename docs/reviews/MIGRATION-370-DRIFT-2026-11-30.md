# Kvitto: 370 i drift (2026-11-30)

**Beslut:** Tobias ja för 370 står i `supabase/migrations/DRIFT_JA.json` (2026-11-29: "370 drift-ja ***"). GitHub Actions run 46353035288 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/370_omplanering_utan_syskonlas.sql` |
| Filens sha256 (godkänd) | `ec5931869e0fa9c75e8a50b5f4ecc464a42e9bbf2061079500680c29d6edf13d` |
| main | `b55c841bc3e7a236d66c6326888cedacb952eb96` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261130042456` |
| Namn | `370_omplanering_utan_syskonlas` |
| Installationstid | 2026-11-30 04:24:56 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '370 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46353035288', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_omplanering_utan_syskonlas_370 4/4 |
| Lagrad md5 = md5 av körtexten (`4f9b666d04ae257a6c3a5be6a82a6e88`), en sats | lika |
| Självtest i drift | zeus_selftest_omplanering_utan_syskonlas_370 4/4 |
| DDL-vakt | 12 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/163/1 → 26/0/163/1 |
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
  "verified_at": "2026-11-30T04:24:56Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b55c841bc3e7a236d66c6326888cedacb952eb96",
  "migration_ledger": [
    {
      "version": "20261130042456",
      "name": "370_omplanering_utan_syskonlas",
      "checksum_md5": "4f9b666d04ae257a6c3a5be6a82a6e88",
      "sha256": "de3d5f421c1c3313878ca80ad3eb6419ce40be3688526d4d28380302e4fd9817",
      "checksum_avser": "markörraden plus supabase/migrations/370_omplanering_utan_syskonlas.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_omplanering_utan_syskonlas_370 4/4"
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
      "utfall": "26/0/163/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 46353035288",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-29: \"370 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261130042456"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
