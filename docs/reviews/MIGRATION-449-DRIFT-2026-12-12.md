# Kvitto: 449 i drift (2026-12-12)

**Beslut:** Tobias ja för 449 står i `supabase/migrations/DRIFT_JA.json` (2026-12-12: "Då gör vi det! Följ din rekommendation"). GitHub Actions run 48996039603 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/449_forslagsprov_klass.sql` |
| Filens sha256 (godkänd) | `e2dee2bfe3c41bd9f5fe3bd4a409a758c9434a98085697a0ddd246a201722fc2` |
| main | `07deb6918dc829e568d69baab4d838d883a80790` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261212161250` |
| Namn | `449_forslagsprov_klass` |
| Installationstid | 2026-12-12 16:12:51 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '449 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48996039603', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** *** 10 *** 0 *** *** 3 *** 0 *** *** 2 *** 0 *** / zeus_selftest_forslagsprov_klass_449 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`7949758b6f5afca809d826bb1c0cb6c4`), en sats | lika |
| Självtest i drift | zeus_selftest_forslagsprov_klass_449 3/3 |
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
  "verified_at": "2026-12-12T16:12:51Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "07deb6918dc829e568d69baab4d838d883a80790",
  "migration_ledger": [
    {
      "version": "20261212161250",
      "name": "449_forslagsprov_klass",
      "checksum_md5": "7949758b6f5afca809d826bb1c0cb6c4",
      "sha256": "0e57ecb843d81403f2919aedec976eca140bd991f37f1630d4d7a9400b63fef1",
      "checksum_avser": "markörraden plus supabase/migrations/449_forslagsprov_klass.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslagsprov_klass_449 3/3"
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
    "GitHub Actions run 48996039603",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-12: \"Då gör vi det! Följ din rekommendation\"",
    "supabase_migrations.schema_migrations 20261212161250"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
