# Kvitto: 447 i drift (2026-12-15)

**Beslut:** Tobias ja för 447 står i `supabase/migrations/DRIFT_JA.json` (2026-12-14: "2. Ja"). GitHub Actions run 49468154129 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/447_baslinje_nekad.sql` |
| Filens sha256 (godkänd) | `279c3ba75687c09e8c63e2b535d747a1999553a5478627f5304ecb328cdcd3db` |
| main | `162119cc97d7a48593e7a02c3c7601cdcc7484a3` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261215050609` |
| Namn | `447_baslinje_nekad` |
| Installationstid | 2026-12-15 05:06:10 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '447 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 49468154129', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_baslinje_nekad_447 4/4 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`040c420c57c9088eb00dd9bc75cbf263`), en sats | lika |
| Självtest i drift | zeus_selftest_baslinje_nekad_447 4/4 |
| DDL-vakt | 12 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 27/0/173/1 → 27/0/173/1 |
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
  "verified_at": "2026-12-15T05:06:10Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "162119cc97d7a48593e7a02c3c7601cdcc7484a3",
  "migration_ledger": [
    {
      "version": "20261215050609",
      "name": "447_baslinje_nekad",
      "checksum_md5": "040c420c57c9088eb00dd9bc75cbf263",
      "sha256": "44274b18d72bf438d7ecb05f1dfc684e84da593a2d3440087052827654cb4736",
      "checksum_avser": "markörraden plus supabase/migrations/447_baslinje_nekad.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_baslinje_nekad_447 4/4"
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
      "utfall": "27/0/173/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 49468154129",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-14: \"2. Ja\"",
    "supabase_migrations.schema_migrations 20261215050609"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
