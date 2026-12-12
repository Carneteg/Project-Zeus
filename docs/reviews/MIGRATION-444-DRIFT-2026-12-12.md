# Kvitto: 444 i drift (2026-12-12)

**Beslut:** Tobias ja för 444 står i `supabase/migrations/DRIFT_JA.json` (2026-12-12: "Då gör vi det! Följ din rekommendation"). GitHub Actions run 48972153963 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/444_forslagsprov.sql` |
| Filens sha256 (godkänd) | `be7986108470d502d5bc6329815f92adc1e3451f109c72bee323cef2dda6eb76` |
| main | `68267ad64c2d50261211611dd7e1f178430f20c0` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261212120632` |
| Namn | `444_forslagsprov` |
| Installationstid | 2026-12-12 12:06:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '444 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48972153963', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 6 *** 0 *** *** 1 *** 0 *** / zeus_selftest_forslagsprov_444 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`700ed0d825fe6381fdba8bd1bdc2fcec`), en sats | lika |
| Självtest i drift | zeus_selftest_forslagsprov_444 6/6 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-12T12:06:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "68267ad64c2d50261211611dd7e1f178430f20c0",
  "migration_ledger": [
    {
      "version": "20261212120632",
      "name": "444_forslagsprov",
      "checksum_md5": "700ed0d825fe6381fdba8bd1bdc2fcec",
      "sha256": "ac907c45ec9ecee84d689706acd7777eba5668663641319dd9d12f9f99db2e3a",
      "checksum_avser": "markörraden plus supabase/migrations/444_forslagsprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslagsprov_444 6/6"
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
    "GitHub Actions run 48972153963",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-12: \"Då gör vi det! Följ din rekommendation\"",
    "supabase_migrations.schema_migrations 20261212120632"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
