# Kvitto: 361 i drift (2026-11-25)

**Beslut:** Tobias ja för 361 står i `supabase/migrations/DRIFT_JA.json` (2026-11-25: "ja 361 4049fa53"). GitHub Actions run 45631815424 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/361_kodhandelser.sql` |
| Filens sha256 (godkänd) | `4049fa53e7165c5c01c0631a3ac445db194a105b1712e6cf95ea782c379e705a` |
| main | `f66e5216ad5942271a1c1870ab223500c60784b6` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261125141450` |
| Namn | `361_kodhandelser` |
| Installationstid | 2026-11-25 14:14:50 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '361 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45631815424', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_kodhandelse_361 8/8 |
| Lagrad md5 = md5 av körtexten (`e35bb2b5f4b29cc836f38b16be432dbe`), en sats | lika |
| Självtest i drift | zeus_selftest_kodhandelse_361 8/8 |
| DDL-vakt | 20 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende b97f59c3 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1030
- ärende b6914d62 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1062
- ärende 2c8876fa merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1059
- ärende b48b89d0 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1075
- ärende 769371ad merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1058
- ärende 6a75d2c4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1065
- ärende 916c9dfa merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1083

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-25T14:14:50Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "f66e5216ad5942271a1c1870ab223500c60784b6",
  "migration_ledger": [
    {
      "version": "20261125141450",
      "name": "361_kodhandelser",
      "checksum_md5": "e35bb2b5f4b29cc836f38b16be432dbe",
      "sha256": "9debb14ccea6bdab610a8dae65138178e090204ce56007775c08416bd2ca7db6",
      "checksum_avser": "markörraden plus supabase/migrations/361_kodhandelser.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_kodhandelse_361 8/8"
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
    "GitHub Actions run 45631815424",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-25: \"ja 361 4049fa53\"",
    "supabase_migrations.schema_migrations 20261125141450"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
