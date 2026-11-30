# Kvitto: 371 i drift (2026-11-30)

**Beslut:** Tobias ja för 371 står i `supabase/migrations/DRIFT_JA.json` (2026-11-30: "drift ja för 371"). GitHub Actions run 46444436993 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/371_granskas_aterhamtning.sql` |
| Filens sha256 (godkänd) | `2ff1f2a5efcd860766124a016f2ef818c42de0606b3974e06865575de3df82a0` |
| main | `fc3678283d4815868837f4e90f26c682d9be33b4` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261130145653` |
| Namn | `371_granskas_aterhamtning` |
| Installationstid | 2026-11-30 14:56:53 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '371 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46444436993', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_granskas_aterhamtning_371 4/4 |
| Lagrad md5 = md5 av körtexten (`25221affaefc0e60a16f74b7d38638df`), en sats | lika |
| Självtest i drift | zeus_selftest_granskas_aterhamtning_371 4/4 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende e26c6681 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1186
- ärende a73ed7cd merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1189

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-30T14:56:53Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "fc3678283d4815868837f4e90f26c682d9be33b4",
  "migration_ledger": [
    {
      "version": "20261130145653",
      "name": "371_granskas_aterhamtning",
      "checksum_md5": "25221affaefc0e60a16f74b7d38638df",
      "sha256": "02559c63497005eda3d13e9e247432176c3994d83c3a9bbd570808c7fb11ab03",
      "checksum_avser": "markörraden plus supabase/migrations/371_granskas_aterhamtning.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_granskas_aterhamtning_371 4/4"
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
    "GitHub Actions run 46444436993",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-30: \"drift ja för 371\"",
    "supabase_migrations.schema_migrations 20261130145653"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
