# Kvitto: 388 i drift (2026-12-02)

**Beslut:** Tobias ja för 388 står i `supabase/migrations/DRIFT_JA.json` (2026-12-02: "drift-ja på 385 *** och 388 ***. du mergar DRIFT_JA för 385 och 388."). GitHub Actions run 46816986023 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/388_g0_intag_och_status.sql` |
| Filens sha256 (godkänd) | `64fec6c4be3cd6149df68a476c921d79dd0ffcc4e82408e76e3abc31f98274d7` |
| main | `1068609c70dc95eb4ca11024738613adeb72288b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261202052604` |
| Namn | `388_g0_intag_och_status` |
| Installationstid | 2026-12-02 05:26:04 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '388 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46816986023', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_g0_388 7/7 |
| Lagrad md5 = md5 av körtexten (`5af34545c2eeb42307912eaa2f35875b`), en sats | lika |
| Självtest i drift | zeus_selftest_g0_388 7/7 |
| DDL-vakt | 17 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-02T05:26:04Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1068609c70dc95eb4ca11024738613adeb72288b",
  "migration_ledger": [
    {
      "version": "20261202052604",
      "name": "388_g0_intag_och_status",
      "checksum_md5": "5af34545c2eeb42307912eaa2f35875b",
      "sha256": "acdf1c49f46ed0c682ae38472cd4859850282eeded7940dd26a71f435f92f48d",
      "checksum_avser": "markörraden plus supabase/migrations/388_g0_intag_och_status.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_g0_388 7/7"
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
    "GitHub Actions run 46816986023",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-02: \"drift-ja på 385 *** och 388 ***. du mergar DRIFT_JA för 385 och 388.\"",
    "supabase_migrations.schema_migrations 20261202052604"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
