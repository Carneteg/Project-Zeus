# Kvitto: 455 i drift (2026-12-13)

**Beslut:** Tobias ja för 455 står i `supabase/migrations/DRIFT_JA.json` (2026-12-13: "gör steg 1 och 2"). GitHub Actions run 49175453453 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/455_agarlage_inom_tidsgransen.sql` |
| Filens sha256 (godkänd) | `0f49b736746e840e537d74114a003d927c5dca464690405f0531abb5a7250294` |
| main | `4f73f9fa126cb8dcb6bc9e347c97609733401fd8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261213225630` |
| Namn | `455_agarlage_inom_tidsgransen` |
| Installationstid | 2026-12-13 22:56:37 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '455 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49175453453', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_agarlage_tid_455 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`9bae5059e99c8ab80acf46ecc6c943e5`), en sats | lika |
| Självtest i drift | zeus_selftest_agarlage_tid_455 3/3 |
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
  "verified_at": "2026-12-13T22:56:37Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4f73f9fa126cb8dcb6bc9e347c97609733401fd8",
  "migration_ledger": [
    {
      "version": "20261213225630",
      "name": "455_agarlage_inom_tidsgransen",
      "checksum_md5": "9bae5059e99c8ab80acf46ecc6c943e5",
      "sha256": "a5e04e1ef6f90ea53b6fc18dd796354d51a45e58b75654300064e40b35bdab55",
      "checksum_avser": "markörraden plus supabase/migrations/455_agarlage_inom_tidsgransen.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_agarlage_tid_455 3/3"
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
    "GitHub Actions run 49175453453",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-13: \"gör steg 1 och 2\"",
    "supabase_migrations.schema_migrations 20261213225630"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
