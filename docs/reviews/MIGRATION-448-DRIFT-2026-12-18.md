# Kvitto: 448 i drift (2026-12-18)

**Beslut:** Tobias ja för 448 står i `supabase/migrations/DRIFT_JA.json` (2026-12-18: "Följ rekommendationen"). GitHub Actions run 50260199557 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/448_forslagsstopp.sql` |
| Filens sha256 (godkänd) | `7f6858409ec9513083a848f2f9b8dc151743699300a7a7ed28e10a83df42263a` |
| main | `4ce8000a44bf5d8ee78551c8f6d09df9b17fb5e9` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261218084959` |
| Namn | `448_forslagsstopp` |
| Installationstid | 2026-12-18 08:49:59 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '448 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50260199557', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_forslagsstopp_448 2/2 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`b60e1b014e5f518b2534a5945dad58dc`), en sats | lika |
| Självtest i drift | zeus_selftest_forslagsstopp_448 2/2 |
| DDL-vakt | 9 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 40/0/176/1 → 40/0/176/1 |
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
  "verified_at": "2026-12-18T08:49:59Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4ce8000a44bf5d8ee78551c8f6d09df9b17fb5e9",
  "migration_ledger": [
    {
      "version": "20261218084959",
      "name": "448_forslagsstopp",
      "checksum_md5": "b60e1b014e5f518b2534a5945dad58dc",
      "sha256": "7d49e521df2bb29cce7e884ea6685331e936ba41030134f4e1736af4a8612c7a",
      "checksum_avser": "markörraden plus supabase/migrations/448_forslagsstopp.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslagsstopp_448 2/2"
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
      "utfall": "40/0/176/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50260199557",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-18: \"Följ rekommendationen\"",
    "supabase_migrations.schema_migrations 20261218084959"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```

## Efterkontroll (Claude, 2026-12-18 08:56 UTC, SELECT i G0)

- `select * from zeus_selftest_forslagsstopp_448()`: 2/2 ok.
- Samma läsning: `zeus_selftest_planens_repokvitto_383()` 2/2 och `zeus_selftest_gap_steg_446()` 9/9, alltså är 383 och 446 fortfarande gröna efter 448.
