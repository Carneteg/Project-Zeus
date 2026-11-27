# Kvitto: 366 i drift (2026-11-26)

**Beslut:** Tobias ja för 366 står i `supabase/migrations/DRIFT_JA.json` (2026-11-26: "ja 366 17d9f664"). GitHub Actions run 45892038088 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/366_avsikt_tolka_punkt.sql` |
| Filens sha256 (godkänd) | `17d9f664cdfbf93743af3cdcc26273d40c2391294d28c52f8071bd1438fc34f0` |
| main | `62ffce21752782d955a21c2a0618ea774c218197` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261126203529` |
| Namn | `366_avsikt_tolka_punkt` |
| Installationstid | 2026-11-26 20:35:29 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '366 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45892038088', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_avsikt_tolka_366 10/10 |
| Lagrad md5 = md5 av körtexten (`c13543d14bb6e5065854b44003064512`), en sats | lika |
| Självtest i drift | zeus_selftest_avsikt_tolka_366 10/10 |
| DDL-vakt | 9 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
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
- ärende d17f106b merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1108
- ärende 00083c9e merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1107

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-26T20:35:29Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "62ffce21752782d955a21c2a0618ea774c218197",
  "migration_ledger": [
    {
      "version": "20261126203529",
      "name": "366_avsikt_tolka_punkt",
      "checksum_md5": "c13543d14bb6e5065854b44003064512",
      "sha256": "7c29ff9b97db5209bd2a7220e42f9112153bc677fea3d82f7792830ae260b00b",
      "checksum_avser": "markörraden plus supabase/migrations/366_avsikt_tolka_punkt.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_avsikt_tolka_366 10/10"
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
      "utfall": "26/0/162/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 45892038088",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-26: \"ja 366 17d9f664\"",
    "supabase_migrations.schema_migrations 20261126203529"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
