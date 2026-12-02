# Kvitto: 395 i drift (2026-12-02)

**Beslut:** Tobias ja för 395 står i `supabase/migrations/DRIFT_JA.json` (2026-12-02: "du mergar 1247. drift-ja på 395 ***. du mergar DRIFT_JA för 395."). GitHub Actions run 46818640009 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/395_agarkort_godkann.sql` |
| Filens sha256 (godkänd) | `cec9b0b1cbdf0e06b8db6bdd11ad0ab6d29eaa91928b8eec6f42bf5c0f48fca2` |
| main | `ebdbda81ba0430fa68e8d58c71e46445bad8e6df` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261202054206` |
| Namn | `395_agarkort_godkann` |
| Installationstid | 2026-12-02 05:42:06 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '395 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46818640009', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_mergevakt_cockpit_ja_316 25/25 zeus_selftest_cockpit_fraga_320 9/9 zeus_selftest_agarkort_grans_395 7/7 |
| Lagrad md5 = md5 av körtexten (`bf90e4325ae4a2621ac6ba4df6762a99`), en sats | lika |
| Självtest i drift | zeus_selftest_mergevakt_cockpit_ja_316 25/25 zeus_selftest_cockpit_fraga_320 9/9 zeus_selftest_agarkort_grans_395 7/7 |
| DDL-vakt | 5 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-12-02T05:42:06Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ebdbda81ba0430fa68e8d58c71e46445bad8e6df",
  "migration_ledger": [
    {
      "version": "20261202054206",
      "name": "395_agarkort_godkann",
      "checksum_md5": "bf90e4325ae4a2621ac6ba4df6762a99",
      "sha256": "6828ed1dae522c362c268b74e56b59033de833be51b1b7dba84b778e18acd844",
      "checksum_avser": "markörraden plus supabase/migrations/395_agarkort_godkann.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_mergevakt_cockpit_ja_316 25/25 zeus_selftest_cockpit_fraga_320 9/9 zeus_selftest_agarkort_grans_395 7/7"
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
    "GitHub Actions run 46818640009",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-02: \"du mergar 1247. drift-ja på 395 ***. du mergar DRIFT_JA för 395.\"",
    "supabase_migrations.schema_migrations 20261202054206"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
