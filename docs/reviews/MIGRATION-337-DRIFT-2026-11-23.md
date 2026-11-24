# Kvitto: 337 i drift (2026-11-23)

**Beslut:** Tobias ja för 337 står i `supabase/migrations/DRIFT_JA.json` (2026-11-22: "337 drift ja"). GitHub Actions run 45237949707 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/337_baslinjehinder_arende.sql` |
| Filens sha256 (godkänd) | `b3d4c5d85ec29cb705e7d3f7412a2f6c5cf8c2552849551fa1964b276d8ad92b` |
| main | `9621bfb26d686bee4063568d777d66272796880a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261123182443` |
| Namn | `337_baslinjehinder_arende` |
| Installationstid | 2026-11-23 18:24:43 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '337 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45237949707', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 1 *** 0 *** / zeus_selftest_baslinjehinder_337 4/4 |
| Lagrad md5 = md5 av körtexten (`a4bbd4d487a28c90a18d30c311fdf174`), en sats | lika |
| Självtest i drift | zeus_selftest_baslinjehinder_337 4/4 |
| DDL-vakt | 9 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 26/0/162/1 → 26/0/162/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende a3f8d3f0 merge_vakt (1 gånger): Push till main utan PR: c305723
- ärende 4f8e5310 ddl_vakt (2 gånger): Schemaändring utanför driftflödet
- ärende 8d232335 ddl_vakt (1 gånger): Schemaändring utanför driftflödet
- ärende e0d1be3a merge_vakt (1 gånger): Merge utan leveranskvitto: PR #901
- ärende ca4a37d6 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #961
- ärende 51797ea7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1027

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-11-23T18:24:43Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9621bfb26d686bee4063568d777d66272796880a",
  "migration_ledger": [
    {
      "version": "20261123182443",
      "name": "337_baslinjehinder_arende",
      "checksum_md5": "a4bbd4d487a28c90a18d30c311fdf174",
      "sha256": "ca8a2267dd36112f3f534c650c74564b0f42ab3d7e3d206c1acbb73697a0c28d",
      "checksum_avser": "markörraden plus supabase/migrations/337_baslinjehinder_arende.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_baslinjehinder_337 4/4"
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
    "GitHub Actions run 45237949707",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-22: \"337 drift ja\"",
    "supabase_migrations.schema_migrations 20261123182443"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
