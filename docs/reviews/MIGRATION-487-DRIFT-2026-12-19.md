# Kvitto: 487 i drift (2026-12-19)

**Beslut:** Tobias ja för 487 står i `supabase/migrations/DRIFT_JA.json` (2026-12-19: "gör detta åt mig"). GitHub Actions run 50528421974 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/487_besok_utan_prov.sql` |
| Filens sha256 (godkänd) | `ec57d673777b9fb58b41f754c3807622696408fefdc36c453a36bc564747a0e3` |
| main | `09a38f34ca4d5fad3cad3bbf411a6579902ffbb2` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261219191458` |
| Namn | `487_besok_utan_prov` |
| Installationstid | 2026-12-19 19:14:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '487 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50528421974', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_rapport_487 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`e271c707fec26628087d1d14269d4648`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_rapport_487 4/4 |
| DDL-vakt | 1 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 43/0/178/1 → 43/0/178/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `7932ba1b106321291f8d29f36f82f70093fc3f7065f7a2c2aa690eddaf8c5d3f`.
test_sha256: `c4ab407f0ac64c033fdacd422a59cdba2d1072cbfbddb9f12ea6b9015608d585`.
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
  "verified_at": "2026-12-19T19:14:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "09a38f34ca4d5fad3cad3bbf411a6579902ffbb2",
  "migration_ledger": [
    {
      "version": "20261219191458",
      "name": "487_besok_utan_prov",
      "checksum_md5": "e271c707fec26628087d1d14269d4648",
      "sha256": "1314266dbd835364c80bab0b5b3184f4199ee61df1e3ff0fa33284c58e36a393",
      "checksum_avser": "markörraden plus supabase/migrations/487_besok_utan_prov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_rapport_487 4/4"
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
      "utfall": "43/0/178/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50528421974",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-19: \"gör detta åt mig\"",
    "supabase_migrations.schema_migrations 20261219191458"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
