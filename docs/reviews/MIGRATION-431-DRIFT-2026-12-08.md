# Kvitto: 431 i drift (2026-12-08)

**Beslut:** Tobias ja för 431 står i `supabase/migrations/DRIFT_JA.json` (2026-12-08: "Ja, driftsätt 431"). GitHub Actions run 48087444683 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/431_produktforslag.sql` |
| Filens sha256 (godkänd) | `6f3b878d7dd8e457810a7e12768adaa29740b113b43a43caa9aead31c51011d5` |
| main | `1ac1d6a25f4548fe5ba3aaed98c133c6d08034f0` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261208145742` |
| Namn | `431_produktforslag` |
| Installationstid | 2026-12-08 14:57:42 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '431 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 48087444683', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 4 *** 0 *** *** 4 *** 0 *** *** 14 *** 0 *** *** 1 *** 0 *** / zeus_selftest_produktforslag_431 7/7 definer: 3/3 |
| Lagrad md5 = md5 av körtexten (`b67bf7006087f52eb898d06d4a718e48`), en sats | lika |
| Självtest i drift | zeus_selftest_produktforslag_431 7/7 |
| DDL-vakt | 30 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/169/1 → 26/0/172/1 |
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
  "verified_at": "2026-12-08T14:57:42Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "1ac1d6a25f4548fe5ba3aaed98c133c6d08034f0",
  "migration_ledger": [
    {
      "version": "20261208145742",
      "name": "431_produktforslag",
      "checksum_md5": "b67bf7006087f52eb898d06d4a718e48",
      "sha256": "d7ec654b0615fc6722d7731678dd2b89c213e07012488b723db424591c6a703d",
      "checksum_avser": "markörraden plus supabase/migrations/431_produktforslag.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_produktforslag_431 7/7"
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
      "utfall": "26/0/172/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 48087444683",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-08: \"Ja, driftsätt 431\"",
    "supabase_migrations.schema_migrations 20261208145742"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
