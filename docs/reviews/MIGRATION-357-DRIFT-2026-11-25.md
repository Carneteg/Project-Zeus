# Kvitto: 357 i drift (2026-11-25)

**Beslut:** Tobias ja för 357 står i `supabase/migrations/DRIFT_JA.json` (2026-11-25: "ja 357 2b0b0330"). GitHub Actions run 45631362308 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/357_fasgrind_agaren_avgor.sql` |
| Filens sha256 (godkänd) | `2b0b0330c769a6c8c3703bc89c99ba3f20c1413f0ee5b25059f40d93bb0b30a4` |
| main | `f66e5216ad5942271a1c1870ab223500c60784b6` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261125141232` |
| Namn | `357_fasgrind_agaren_avgor` |
| Installationstid | 2026-11-25 14:12:32 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '357 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45631362308', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 0 *** 2 *** / zeus_selftest_moduler 10/10 zeus_selftest_nasta_steg_230 9/9 zeus_selftest_fasgrind 4/4 zeus_selftest_beteende_262 19/19 zeus_selftest_fasgrind_357 11/11 |
| Lagrad md5 = md5 av körtexten (`b87ec2f75e9f0e19dac101f39c3924a2`), en sats | lika |
| Självtest i drift | zeus_selftest_moduler 10/10 zeus_selftest_nasta_steg_230 9/9 zeus_selftest_fasgrind 4/4 zeus_selftest_beteende_262 19/19 zeus_selftest_fasgrind_357 11/11 |
| DDL-vakt | 13 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-25T14:12:32Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "f66e5216ad5942271a1c1870ab223500c60784b6",
  "migration_ledger": [
    {
      "version": "20261125141232",
      "name": "357_fasgrind_agaren_avgor",
      "checksum_md5": "b87ec2f75e9f0e19dac101f39c3924a2",
      "sha256": "689980a5c3e3bf9c64456f543d8f58ef69a400803df3997095dd57d06edac826",
      "checksum_avser": "markörraden plus supabase/migrations/357_fasgrind_agaren_avgor.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_moduler 10/10 zeus_selftest_nasta_steg_230 9/9 zeus_selftest_fasgrind 4/4 zeus_selftest_beteende_262 19/19 zeus_selftest_fasgrind_357 11/11"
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
    "GitHub Actions run 45631362308",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-25: \"ja 357 2b0b0330\"",
    "supabase_migrations.schema_migrations 20261125141232"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
