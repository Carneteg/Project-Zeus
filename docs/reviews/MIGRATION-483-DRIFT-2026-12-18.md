# Kvitto: 483 i drift (2026-12-18)

**Beslut:** Tobias ja för 483 står i `supabase/migrations/DRIFT_JA.json` (2026-12-17: "gör steg 1 och 2"). GitHub Actions run 50227868049 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/483_cockpit_arende_svep.sql` |
| Filens sha256 (godkänd) | `3e19204fdf2c7d507792d1c5b8b80994fde9e554a2e5eb10d60b5bb8b373c8a8` |
| main | `cd799ff37120dae9c8f8d87633baf7b9fd201f41` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261218045303` |
| Namn | `483_cockpit_arende_svep` |
| Installationstid | 2026-12-18 04:53:04 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '483 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50227868049', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_cockpit_svep_483 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`0289e628247ece7c42ef071b6b12982b`), en sats | lika |
| Självtest i drift | zeus_selftest_cockpit_svep_483 6/6 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 35/0/176/1 → 35/0/176/1 |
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
  "verified_at": "2026-12-18T04:53:04Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "cd799ff37120dae9c8f8d87633baf7b9fd201f41",
  "migration_ledger": [
    {
      "version": "20261218045303",
      "name": "483_cockpit_arende_svep",
      "checksum_md5": "0289e628247ece7c42ef071b6b12982b",
      "sha256": "bba8dd58aa9040062a510d2e08c9e47f2dbc1b028f69f7bd5a93bb1e79e9c3be",
      "checksum_avser": "markörraden plus supabase/migrations/483_cockpit_arende_svep.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_cockpit_svep_483 6/6"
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
    "GitHub Actions run 50227868049",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-17: \"gör steg 1 och 2\"",
    "supabase_migrations.schema_migrations 20261218045303"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
