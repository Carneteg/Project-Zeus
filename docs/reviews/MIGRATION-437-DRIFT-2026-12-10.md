# Kvitto: 437 i drift (2026-12-10)

**Beslut:** Tobias ja för 437 står i `supabase/migrations/DRIFT_JA.json` (2026-12-10: "Ja, båda, efter 430"). GitHub Actions run 48502777648 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/437_flodesprov.sql` |
| Filens sha256 (godkänd) | `057337d888e3e0f47cd1e1a7788438701383603d779724c8d48bc61e61c16156` |
| main | `df445380059ee9378bf4e93dc66251e196731fce` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261210081533` |
| Namn | `437_flodesprov` |
| Installationstid | 2026-12-10 08:15:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '437 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48502777648', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_flodesprov_437 7/7 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`120682b7ade2ea2cd3e98fdc441aa6fb`), en sats | lika |
| Självtest i drift | zeus_selftest_flodesprov_437 7/7 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/172/1 → 26/0/172/1 |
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
  "verified_at": "2026-12-10T08:15:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "df445380059ee9378bf4e93dc66251e196731fce",
  "migration_ledger": [
    {
      "version": "20261210081533",
      "name": "437_flodesprov",
      "checksum_md5": "120682b7ade2ea2cd3e98fdc441aa6fb",
      "sha256": "700ec5dc18060ea00d6117d77c4473102f8c89b1ba8651f0eb1182d848919534",
      "checksum_avser": "markörraden plus supabase/migrations/437_flodesprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_flodesprov_437 7/7"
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
      "utfall": "26/0/172/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 48502777648",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-10: \"Ja, båda, efter 430\"",
    "supabase_migrations.schema_migrations 20261210081533"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
