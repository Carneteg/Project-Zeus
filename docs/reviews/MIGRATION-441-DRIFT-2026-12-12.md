# Kvitto: 441 i drift (2026-12-12)

**Beslut:** Tobias ja för 441 står i `supabase/migrations/DRIFT_JA.json` (2026-12-12: "Då gör vi det! Följ din rekommendation"). GitHub Actions run 48943002216 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/441_kravprov_olast.sql` |
| Filens sha256 (godkänd) | `730ca6d78c9681391d550f5f187ea7360c675cc308370a7d47ca2e09fe69dab7` |
| main | `dc721d3531cb32f22c639fc772dae01ed9bdb3f7` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261212064312` |
| Namn | `441_kravprov_olast` |
| Installationstid | 2026-12-12 06:43:12 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '441 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48943002216', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kravprov_olast_441 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`e9baf24e52d6a3886d0311a94ebd7b47`), en sats | lika |
| Självtest i drift | zeus_selftest_kravprov_olast_441 6/6 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-12T06:43:12Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "dc721d3531cb32f22c639fc772dae01ed9bdb3f7",
  "migration_ledger": [
    {
      "version": "20261212064312",
      "name": "441_kravprov_olast",
      "checksum_md5": "e9baf24e52d6a3886d0311a94ebd7b47",
      "sha256": "72e49d90e34ce516a7375332a483979963e48c74927f7a431d7046037f7964c2",
      "checksum_avser": "markörraden plus supabase/migrations/441_kravprov_olast.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kravprov_olast_441 6/6"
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
    "GitHub Actions run 48943002216",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-12: \"Då gör vi det! Följ din rekommendation\"",
    "supabase_migrations.schema_migrations 20261212064312"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
