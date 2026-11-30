# Kvitto: 372 i drift (2026-11-30)

**Beslut:** Tobias ja för 372 står i `supabase/migrations/DRIFT_JA.json` (2026-11-30: "372 drift-ja ***"). GitHub Actions run 46478161207 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/372_tva_statusar_per_steg.sql` |
| Filens sha256 (godkänd) | `24b970741ee55728e4567732a5bb6c899f59f50e529847c71bbbdb17454d8803` |
| main | `bb587fb3e2532dd0a1a19becbbd7574a84d97167` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261130175339` |
| Namn | `372_tva_statusar_per_steg` |
| Installationstid | 2026-11-30 17:53:39 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '372 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46478161207', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_tva_statusar_372 2/2 |
| Lagrad md5 = md5 av körtexten (`5d868ab2b2684d3172e84ba5d9c7acdd`), en sats | lika |
| Självtest i drift | zeus_selftest_tva_statusar_372 2/2 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-30T17:53:39Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "bb587fb3e2532dd0a1a19becbbd7574a84d97167",
  "migration_ledger": [
    {
      "version": "20261130175339",
      "name": "372_tva_statusar_per_steg",
      "checksum_md5": "5d868ab2b2684d3172e84ba5d9c7acdd",
      "sha256": "604e4c639b6acfcb5592980244dd54dc06d85c5433ee23acb62de89157a90d97",
      "checksum_avser": "markörraden plus supabase/migrations/372_tva_statusar_per_steg.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_tva_statusar_372 2/2"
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
    "GitHub Actions run 46478161207",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-30: \"372 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261130175339"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
