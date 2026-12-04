# Kvitto: 405 i drift (2026-12-04)

**Beslut:** Tobias ja för 405 står i `supabase/migrations/DRIFT_JA.json` (2026-12-04: "Drift-ja för 405 med summan ***"). GitHub Actions run 47330930840 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/405_infra_start.sql` |
| Filens sha256 (godkänd) | `48ca3df22fb5453a2814f7b2a0c26ecd9546f66b038c89cf0d1ec9bb7a57ab5a` |
| main | `92eadcf18969659a43162d9a828c7ac18eb7eea4` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261204120542` |
| Namn | `405_infra_start` |
| Installationstid | 2026-12-04 12:05:42 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '405 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47330930840', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_infra_start_405 9/9 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`136d74cdfa4119f88b6fcceb3766a51a`), en sats | lika |
| Självtest i drift | zeus_selftest_infra_start_405 9/9 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/165/1 → 26/0/165/1 |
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
  "verified_at": "2026-12-04T12:05:42Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "92eadcf18969659a43162d9a828c7ac18eb7eea4",
  "migration_ledger": [
    {
      "version": "20261204120542",
      "name": "405_infra_start",
      "checksum_md5": "136d74cdfa4119f88b6fcceb3766a51a",
      "sha256": "ae74c153b1e412c34ab9739209340993b56d6f7122371e6190f800600c31b863",
      "checksum_avser": "markörraden plus supabase/migrations/405_infra_start.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_infra_start_405 9/9"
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
      "utfall": "26/0/165/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 47330930840",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-04: \"Drift-ja för 405 med summan ***\"",
    "supabase_migrations.schema_migrations 20261204120542"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
