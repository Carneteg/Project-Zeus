# Kvitto: 451 i drift (2026-12-13)

**Beslut:** Tobias ja för 451 står i `supabase/migrations/DRIFT_JA.json` (2026-12-13: "gör steg 1 och 2"). GitHub Actions run 49145401611 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/451_kostnad_per_godkand.sql` |
| Filens sha256 (godkänd) | `a9f120ad3658df6424ab13effc78a943fa4914e7c27e1d9a6e8183a11af319a0` |
| main | `431089cb8e809f465330c0c1a8cebaad958ab856` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261213181421` |
| Namn | `451_kostnad_per_godkand` |
| Installationstid | 2026-12-13 18:14:21 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '451 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49145401611', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kostnad_451 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`b341d294eeb8ca0c056effa8bd7ccc3a`), en sats | lika |
| Självtest i drift | zeus_selftest_kostnad_451 5/5 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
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
  "verified_at": "2026-12-13T18:14:21Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "431089cb8e809f465330c0c1a8cebaad958ab856",
  "migration_ledger": [
    {
      "version": "20261213181421",
      "name": "451_kostnad_per_godkand",
      "checksum_md5": "b341d294eeb8ca0c056effa8bd7ccc3a",
      "sha256": "a7716f8fdee92bc4c50ab074b48fa542ad0f1c2fb43e731feae1e6a444816aed",
      "checksum_avser": "markörraden plus supabase/migrations/451_kostnad_per_godkand.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kostnad_451 5/5"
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
    "GitHub Actions run 49145401611",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-13: \"gör steg 1 och 2\"",
    "supabase_migrations.schema_migrations 20261213181421"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
