# Kvitto: 450 i drift (2026-12-13)

**Beslut:** Tobias ja för 450 står i `supabase/migrations/DRIFT_JA.json` (2026-12-13: "Ja, merga och driftsätt 450"). GitHub Actions run 49075224163 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/450_forslagspanel_skugga.sql` |
| Filens sha256 (godkänd) | `eb2b0470a184a5ca1b3312bae8d6414d50b5071300e8f11309550882d065b031` |
| main | `2ab511725f4348f51db7f314abf36b7c7338c16c` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261213061032` |
| Namn | `450_forslagspanel_skugga` |
| Installationstid | 2026-12-13 06:10:34 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '450 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49075224163', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 8 *** 0 *** *** 1 *** 0 *** *** 2 *** 0 *** / zeus_selftest_forslagspanel_450 6/6 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`9b234d35f7dd19d2ef8188c2d0196ee0`), en sats | lika |
| Självtest i drift | zeus_selftest_forslagspanel_450 6/6 |
| DDL-vakt | 14 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/173/1 → 26/0/173/1 |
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
  "verified_at": "2026-12-13T06:10:34Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "2ab511725f4348f51db7f314abf36b7c7338c16c",
  "migration_ledger": [
    {
      "version": "20261213061032",
      "name": "450_forslagspanel_skugga",
      "checksum_md5": "9b234d35f7dd19d2ef8188c2d0196ee0",
      "sha256": "10a7dc10bff507379d8161c7a55fe45ad914842c17088529f450d0ce6d2adf35",
      "checksum_avser": "markörraden plus supabase/migrations/450_forslagspanel_skugga.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_forslagspanel_450 6/6"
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
      "utfall": "26/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49075224163",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-13: \"Ja, merga och driftsätt 450\"",
    "supabase_migrations.schema_migrations 20261213061032"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
