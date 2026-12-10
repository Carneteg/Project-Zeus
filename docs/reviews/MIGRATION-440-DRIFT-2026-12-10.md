# Kvitto: 440 i drift (2026-12-10)

**Beslut:** Tobias ja för 440 står i `supabase/migrations/DRIFT_JA.json` (2026-12-10: "Ja, databaskörningen i CI får användas för rättningen. Repot är publikt nu, så Actions-budgeten är inte längre ett hinder. Kör."). GitHub Actions run 48543994723 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/440_beslut_utfall.sql` |
| Filens sha256 (godkänd) | `fcb7b00569a040dffde7c3f7a559044ea075d249028852e2076433f8ce4496be` |
| main | `93ddea2a0d9883c5a02b434eed36212a75f54ea8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261210121814` |
| Namn | `440_beslut_utfall` |
| Installationstid | 2026-12-10 12:18:22 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '440 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48543994723', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** *** 4 *** 0 *** *** 6 *** 0 *** *** 1 *** 0 *** *** 10 *** 0 *** *** 2 *** 0 *** *** 6 *** 0 *** *** 1 *** 0 *** / zeus_selftest_beslut_utfall_440 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`2e93439c4405394377f3258d6f69ff57`), en sats | lika |
| Självtest i drift | zeus_selftest_beslut_utfall_440 5/5 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-10T12:18:22Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "93ddea2a0d9883c5a02b434eed36212a75f54ea8",
  "migration_ledger": [
    {
      "version": "20261210121814",
      "name": "440_beslut_utfall",
      "checksum_md5": "2e93439c4405394377f3258d6f69ff57",
      "sha256": "8d1e5f16a145dc10ad3bc1f105e5dc1191cb8fe7c981c65e3391a164e20ae49b",
      "checksum_avser": "markörraden plus supabase/migrations/440_beslut_utfall.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_beslut_utfall_440 5/5"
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
    "GitHub Actions run 48543994723",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-10: \"Ja, databaskörningen i CI får användas för rättningen. Repot är publikt nu, så Actions-budgeten är inte längre ett hinder. Kör.\"",
    "supabase_migrations.schema_migrations 20261210121814"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
