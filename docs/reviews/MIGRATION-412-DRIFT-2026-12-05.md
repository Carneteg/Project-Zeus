# Kvitto: 412 i drift (2026-12-05)

**Beslut:** Tobias ja för 412 står i `supabase/migrations/DRIFT_JA.json` (2026-12-05: "Ja, med grindar (Recommended)"). GitHub Actions run 47550563304 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/412_avstamd_anslutning_provas.sql` |
| Filens sha256 (godkänd) | `036f4645771b3abe16c1f9e568f44b6328eef9fd292f9e4a6e961d557cf0781f` |
| main | `b680a9bf61ec6d3217f349a9960c49eeb64b8be8` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261205175541` |
| Namn | `412_avstamd_anslutning_provas` |
| Installationstid | 2026-12-05 17:55:42 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '412 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 47550563304', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_avstamd_anslutning_412 5/5 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`f22c99a6d303bacf49cc87d5df779135`), en sats | lika |
| Självtest i drift | zeus_selftest_avstamd_anslutning_412 5/5 |
| DDL-vakt | 2 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/166/1 → 26/0/166/1 |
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
- ärende 16ed7957 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1239

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-05T17:55:42Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "b680a9bf61ec6d3217f349a9960c49eeb64b8be8",
  "migration_ledger": [
    {
      "version": "20261205175541",
      "name": "412_avstamd_anslutning_provas",
      "checksum_md5": "f22c99a6d303bacf49cc87d5df779135",
      "sha256": "d057ce65b32e8ec625fa2bb2f69ffc9261a9cf5b1b130a2e0d0e78eca2d53529",
      "checksum_avser": "markörraden plus supabase/migrations/412_avstamd_anslutning_provas.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_avstamd_anslutning_412 5/5"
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
      "utfall": "26/0/166/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 47550563304",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-05: \"Ja, med grindar (Recommended)\"",
    "supabase_migrations.schema_migrations 20261205175541"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
