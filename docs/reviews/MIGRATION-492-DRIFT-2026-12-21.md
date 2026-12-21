# Kvitto: 492 i drift (2026-12-21)

**Beslut:** Tobias ja för 492 står i `supabase/migrations/DRIFT_JA.json` (2026-12-21: "Ja till drift av exakt 492 efter godkända kontroller. Behåll kravet på annan part för merge."). GitHub Actions run 50755048047 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/492_sandlada.sql` |
| Filens sha256 (godkänd) | `5149ae578104d85989b9226835d5f42b0276d3ba4f9eec693ee1f78e2053948e` |
| main | `40826e863b6b77b340352e5f31230feb28f02736` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261221075415` |
| Namn | `492_sandlada` |
| Installationstid | 2026-12-21 07:54:15 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '492 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 50755048047', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_sandlada_492 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`22542cb4853325d8877c8a14eb77de1f`), en sats | lika |
| Självtest i drift | rader: inga / zeus_selftest_sandlada_492 4/4 |
| DDL-vakt | 1 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 43/0/179/1 → 43/0/179/1 |
| Ja på drift_migration i beslutskön | inget |

paket_sha256: `fec2198e80441baddcf14cbe9a0b7995d881f5ab1a35d93d495fb25846e72fb9`.
test_sha256: `dc11fff9d274ff747b296a813b4b01fa7e5947dc703a6c17cc5078eae23254fa`.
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
  "verified_at": "2026-12-21T07:54:15Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "40826e863b6b77b340352e5f31230feb28f02736",
  "migration_ledger": [
    {
      "version": "20261221075415",
      "name": "492_sandlada",
      "checksum_md5": "22542cb4853325d8877c8a14eb77de1f",
      "sha256": "c6804a6df889f713e99c55ed56e10b83e6ecdd1cbe90c6feea29e01dd50641a9",
      "checksum_avser": "markörraden plus supabase/migrations/492_sandlada.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "rader: inga / zeus_selftest_sandlada_492 4/4"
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
      "utfall": "43/0/179/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 50755048047",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-21: \"Ja till drift av exakt 492 efter godkända kontroller. Behåll kravet på annan part för merge.\"",
    "supabase_migrations.schema_migrations 20261221075415"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
