# Kvitto: 384 i drift (2026-12-01)

**Beslut:** Tobias ja för 384 står i `supabase/migrations/DRIFT_JA.json` (2026-12-01: "384 drift-ja ***"). GitHub Actions run 46567431898 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/384_styrstopp_omplanering.sql` |
| Filens sha256 (godkänd) | `a3e617ccda46ca9ecd0d01af9d96cbfe262023054d7da1e18c3a5edb60044a68` |
| main | `ead9bf21e5ca518dbc765fd1b8fbb9e7207336de` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261201031827` |
| Namn | `384_styrstopp_omplanering` |
| Installationstid | 2026-12-01 03:18:27 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '384 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46567431898', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_styrstopp_384 8/8 |
| Lagrad md5 = md5 av körtexten (`bf75ff42e987ba40a6c4432bc0ea17b2`), en sats | lika |
| Självtest i drift | zeus_selftest_styrstopp_384 8/8 |
| DDL-vakt | 10 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 0cf72db2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1068
- ärende 0bf49788 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1093
- ärende 8076e085 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1099
- ärende eae9b895 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1086
- ärende 01af0674 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1049
- ärende 22dc1da0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1098
- ärende 1912dae6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1106
- ärende ca7838d2 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1102
- ärende f91b6c14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1200

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-01T03:18:27Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ead9bf21e5ca518dbc765fd1b8fbb9e7207336de",
  "migration_ledger": [
    {
      "version": "20261201031827",
      "name": "384_styrstopp_omplanering",
      "checksum_md5": "bf75ff42e987ba40a6c4432bc0ea17b2",
      "sha256": "4855bcb071a1466e7b6408a18ddaa058d2784c490900f7333ae863afac0681b2",
      "checksum_avser": "markörraden plus supabase/migrations/384_styrstopp_omplanering.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_styrstopp_384 8/8"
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
    "GitHub Actions run 46567431898",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-01: \"384 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261201031827"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
