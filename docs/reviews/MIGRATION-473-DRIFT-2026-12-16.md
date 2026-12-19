# Kvitto: 473 i drift (2026-12-16)

**Beslut:** Tobias ja för 473 står i `supabase/migrations/DRIFT_JA.json` (2026-12-16: "Du har mitt mandat att mergade och driftsätta detta 460-466 ooch 472-475"). GitHub Actions run 49904669654 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/473_reservgrind.sql` |
| Filens sha256 (godkänd) | `21ffba0a61a37d10167ea1c5f1fa9c4bbe9145515e6049e320f8849d7b048057` |
| main | `dba8935081ba3efd39380edacb3261e8d185d107` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261216210636` |
| Namn | `473_reservgrind` |
| Installationstid | 2026-12-16 21:06:36 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '473 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49904669654', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_reservgrind_473 7/7 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`c1ad034e3af53a62f062eaec40c597fe`), en sats | lika |
| Självtest i drift | zeus_selftest_reservgrind_473 7/7 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 31/0/173/1 → 31/0/173/1 |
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
  "verified_at": "2026-12-16T21:06:36Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "dba8935081ba3efd39380edacb3261e8d185d107",
  "migration_ledger": [
    {
      "version": "20261216210636",
      "name": "473_reservgrind",
      "checksum_md5": "c1ad034e3af53a62f062eaec40c597fe",
      "sha256": "f4de16e017de24469395c44ea018cb81aad39d63b2c004b26b287d6bfcaa913f",
      "checksum_avser": "markörraden plus supabase/migrations/473_reservgrind.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_reservgrind_473 7/7"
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
      "utfall": "31/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49904669654",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-16: \"Du har mitt mandat att mergade och driftsätta detta 460-466 ooch 472-475\"",
    "supabase_migrations.schema_migrations 20261216210636"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
