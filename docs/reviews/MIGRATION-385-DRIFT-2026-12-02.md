# Kvitto: 385 i drift (2026-12-02)

**Beslut:** Tobias ja för 385 står i `supabase/migrations/DRIFT_JA.json` (2026-12-02: "drift-ja på 385 *** och 388 ***. du mergar DRIFT_JA för 385 och 388."). GitHub Actions run 46814806357 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/385_agaruppdrag_utan_belagg.sql` |
| Filens sha256 (godkänd) | `1e97f2e19d7ba3f3bd69113e8d91f9c91f05528bd19d04517c8f7e07cb2f689f` |
| main | `99fcd0b8a5652cf596b1b9231855658a26ef5d92` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261202050828` |
| Namn | `385_agaruppdrag_utan_belagg` |
| Installationstid | 2026-12-02 05:08:28 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '385 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46814806357', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_agaruppdrag_385 8/8 |
| Lagrad md5 = md5 av körtexten (`df030d50d11ba3f496a5186fb1537948`), en sats | lika |
| Självtest i drift | zeus_selftest_agaruppdrag_385 8/8 |
| DDL-vakt | 7 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-02T05:08:28Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "99fcd0b8a5652cf596b1b9231855658a26ef5d92",
  "migration_ledger": [
    {
      "version": "20261202050828",
      "name": "385_agaruppdrag_utan_belagg",
      "checksum_md5": "df030d50d11ba3f496a5186fb1537948",
      "sha256": "529e210c56f123f01175797b954b0f297b810035ce5dd86d19f5e4d4ffa1917a",
      "checksum_avser": "markörraden plus supabase/migrations/385_agaruppdrag_utan_belagg.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_agaruppdrag_385 8/8"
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
    "GitHub Actions run 46814806357",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-02: \"drift-ja på 385 *** och 388 ***. du mergar DRIFT_JA för 385 och 388.\"",
    "supabase_migrations.schema_migrations 20261202050828"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
