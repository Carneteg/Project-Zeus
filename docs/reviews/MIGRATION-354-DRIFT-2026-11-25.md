# Kvitto: 354 i drift (2026-11-25)

**Beslut:** Tobias ja för 354 står i `supabase/migrations/DRIFT_JA.json` (2026-11-24: "ja 354 0a4bbc60"). GitHub Actions run 45581372488 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/354_baslinje_tidigare_ja.sql` |
| Filens sha256 (godkänd) | `0a4bbc60f5a81e1a215b9ad96ff9cb929706c9a8c63d14919a6cbb276534b7d9` |
| main | `032da69c33f8e45fd176367070773e8bbd11770b` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261125090142` |
| Namn | `354_baslinje_tidigare_ja` |
| Installationstid | 2026-11-25 09:01:42 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '354 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45581372488', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 3 *** 0 *** *** 3 *** 0 *** / zeus_selftest_baslinje_omprov_354 8/8 |
| Lagrad md5 = md5 av körtexten (`a88a35202a166d7ec0ab9825c9726457`), en sats | lika |
| Självtest i drift | zeus_selftest_baslinje_omprov_354 8/8 |
| DDL-vakt | 18 rader med markören, 0 räknade som incident, 0 andra |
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

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-25T09:01:42Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "032da69c33f8e45fd176367070773e8bbd11770b",
  "migration_ledger": [
    {
      "version": "20261125090142",
      "name": "354_baslinje_tidigare_ja",
      "checksum_md5": "a88a35202a166d7ec0ab9825c9726457",
      "sha256": "c9c2badb2d8353f1df48bee08d8110f8a57fccc87d63769c7c5cbb52c7ae1cbf",
      "checksum_avser": "markörraden plus supabase/migrations/354_baslinje_tidigare_ja.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_baslinje_omprov_354 8/8"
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
    "GitHub Actions run 45581372488",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-24: \"ja 354 0a4bbc60\"",
    "supabase_migrations.schema_migrations 20261125090142"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
