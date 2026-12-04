# Kvitto: 399 i drift (2026-12-03)

**Beslut:** Tobias ja för 399 står i `supabase/migrations/DRIFT_JA.json` (2026-12-03: "drift-ja 399 ***, 400 ***, 401 9b0f367f9acc119d76a0b0f56921f2eb939335f6554dcc1"). GitHub Actions run 47143872935 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/399_avstamning_klingar_av.sql` |
| Filens sha256 (godkänd) | `df88483830810deb0bc6611a107f4fcf8685155832377b52ef3ab53f764e313e` |
| main | `c098a832829fbd4f65ecf2d26e33c016792c8f50` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261203155414` |
| Namn | `399_avstamning_klingar_av` |
| Installationstid | 2026-12-03 15:54:14 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '399 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47143872935', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kontrollprov_335 18/18 zeus_selftest_avstamning_399 5/5 |
| Lagrad md5 = md5 av körtexten (`34523bbcbd351bb44dabd050501107ec`), en sats | lika |
| Självtest i drift | zeus_selftest_kontrollprov_335 18/18 zeus_selftest_avstamning_399 5/5 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende a5eb9236 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1074
- ärende 0c872b66 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1071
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
  "verified_at": "2026-12-03T15:54:14Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "c098a832829fbd4f65ecf2d26e33c016792c8f50",
  "migration_ledger": [
    {
      "version": "20261203155414",
      "name": "399_avstamning_klingar_av",
      "checksum_md5": "34523bbcbd351bb44dabd050501107ec",
      "sha256": "4d3b18b02f407958af8b417e7897fe57032f1facba28b76f2d98286ab7d3724c",
      "checksum_avser": "markörraden plus supabase/migrations/399_avstamning_klingar_av.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kontrollprov_335 18/18 zeus_selftest_avstamning_399 5/5"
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
    "GitHub Actions run 47143872935",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-03: \"drift-ja 399 ***, 400 ***, 401 9b0f367f9acc119d76a0b0f56921f2eb939335f6554dcc1\"",
    "supabase_migrations.schema_migrations 20261203155414"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
