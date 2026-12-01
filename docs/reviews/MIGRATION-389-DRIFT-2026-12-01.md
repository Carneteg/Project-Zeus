# Kvitto: 389 i drift (2026-12-01)

**Beslut:** Tobias ja för 389 står i `supabase/migrations/DRIFT_JA.json` (2026-12-01: "389 drift-ja ***"). GitHub Actions run 46618651389 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/389_projektstyrning_rapportgrindar.sql` |
| Filens sha256 (godkänd) | `983bcfdcf8e640cc12017a3810f9ee0f803fc6cdaacebc4f51dd8a33aa4f1ec7` |
| main | `e1c91903596a98b4ef828ee7cd317238ca8d216e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261201094033` |
| Namn | `389_projektstyrning_rapportgrindar` |
| Installationstid | 2026-12-01 09:40:33 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '389 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 46618651389', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_rapportgrindar_389 2/2 |
| Lagrad md5 = md5 av körtexten (`fd1d9b6caf929aea9a932270c979080b`), en sats | lika |
| Självtest i drift | zeus_selftest_rapportgrindar_389 2/2 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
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
- ärende 591b90dc merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1204

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-01T09:40:33Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "e1c91903596a98b4ef828ee7cd317238ca8d216e",
  "migration_ledger": [
    {
      "version": "20261201094033",
      "name": "389_projektstyrning_rapportgrindar",
      "checksum_md5": "fd1d9b6caf929aea9a932270c979080b",
      "sha256": "00a1576c78a32bf1c2331c49bb1ff52560ad6fb409ecfe79ce1b77ce36ad452e",
      "checksum_avser": "markörraden plus supabase/migrations/389_projektstyrning_rapportgrindar.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rapportgrindar_389 2/2"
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
    "GitHub Actions run 46618651389",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-01: \"389 drift-ja ***\"",
    "supabase_migrations.schema_migrations 20261201094033"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
