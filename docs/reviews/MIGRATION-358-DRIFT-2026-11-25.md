# Kvitto: 358 i drift (2026-11-25)

**Beslut:** Tobias ja för 358 står i `supabase/migrations/DRIFT_JA.json` (2026-11-25: "ja 358 7712d656"). GitHub Actions run 45680457865 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/358_drift_dygn_billig.sql` |
| Filens sha256 (godkänd) | `7712d65640b335f93c5113294ffb489f22a6420db03ae46c6a1b59e539beb2d0` |
| main | `e55bd73ee244671833a7dd53924a86415a2bbf57` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261125185845` |
| Namn | `358_drift_dygn_billig` |
| Installationstid | 2026-11-25 18:58:46 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '358 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45680457865', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_drift_dygn_358 5/5 |
| Lagrad md5 = md5 av körtexten (`c18c5ef50da3ce92a3f2bec245fb6208`), en sats | lika |
| Självtest i drift | zeus_selftest_drift_dygn_358 5/5 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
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
- ärende 36d08bd1 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1079
- ärende edcb427f merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1069
- ärende b72b15b6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1090
- ärende 9a07cb56 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1046
- ärende f584ef7e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1050
- ärende cbce11fc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1066
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-25T18:58:46Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "e55bd73ee244671833a7dd53924a86415a2bbf57",
  "migration_ledger": [
    {
      "version": "20261125185845",
      "name": "358_drift_dygn_billig",
      "checksum_md5": "c18c5ef50da3ce92a3f2bec245fb6208",
      "sha256": "a648b08b7a229799dc6cb48729e52135bb30f6b9faec36c68ee5b3353cc1a3c3",
      "checksum_avser": "markörraden plus supabase/migrations/358_drift_dygn_billig.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_drift_dygn_358 5/5"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45680457865",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-25: \"ja 358 7712d656\"",
    "supabase_migrations.schema_migrations 20261125185845"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
