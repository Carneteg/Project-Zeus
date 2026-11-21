# Kvitto: 343 i drift (2026-11-21)

**Beslut:** Tobias ja för 343 står i `supabase/migrations/DRIFT_JA.json` (2026-11-21: "drift ja för 343"). GitHub Actions run 44928970609 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/343_rokprov_natt.sql` |
| Filens sha256 (godkänd) | `7748d14626c45d32230a2f1c21a1ff723194b538ace528cb892ca1a2ad67a15e` |
| main | `f3af096d535343c685eef623f3dc2f40d3a1f18e` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261121171602` |
| Namn | `343_rokprov_natt` |
| Installationstid | 2026-11-21 17:16:18 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '343 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 44928970609', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 2 *** 0 *** *** 2 *** 0 *** *** 12 *** 0 *** *** 24 *** 0 *** *** 18 *** 0 *** *** 25 *** 0 *** *** 1 *** 0 *** *** 3 *** 0 *** *** 17 *** 0 *** *** 10 *** 0 *** / zeus_selftest_rokprov_343 10/10 |
| Lagrad md5 = md5 av körtexten (`f7ace7bd0d5f51f99c9c2724cfa2ce64`), en sats | lika |
| Självtest i drift | zeus_selftest_rokprov_343 10/10 |
| DDL-vakt | 34 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 25/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende 25782fe3 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #989

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-21T17:16:18Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "f3af096d535343c685eef623f3dc2f40d3a1f18e",
  "migration_ledger": [
    {
      "version": "20261121171602",
      "name": "343_rokprov_natt",
      "checksum_md5": "f7ace7bd0d5f51f99c9c2724cfa2ce64",
      "sha256": "08d276ed7b541b198dadf1e5c388458d35d94b4207fafb0995b5b33518ba4566",
      "checksum_avser": "markörraden plus supabase/migrations/343_rokprov_natt.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_rokprov_343 10/10"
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
    "GitHub Actions run 44928970609",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-21: \"drift ja för 343\"",
    "supabase_migrations.schema_migrations 20261121171602"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
