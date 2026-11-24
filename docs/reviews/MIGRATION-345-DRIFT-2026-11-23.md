# Kvitto: 345 i drift (2026-11-23)

**Beslut:** Tobias ja för 345 står i `supabase/migrations/DRIFT_JA.json` (2026-11-22: "du kan ge dem mitt drift ja redan nu"). GitHub Actions run 45237949707 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/345_startunderlag_gapkrav.sql` |
| Filens sha256 (godkänd) | `7f04002e69023ea667ecbbaf6ba4f260ddafcaeb97fe265d2a3d3dfe00f25163` |
| main | `9621bfb26d686bee4063568d777d66272796880a` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261123182501` |
| Namn | `345_startunderlag_gapkrav` |
| Installationstid | 2026-11-23 18:25:01 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '345 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 45237949707', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_k2_345 1/1 |
| Lagrad md5 = md5 av körtexten (`f41c9e18ed106713881a3ade2aa358ec`), en sats | lika |
| Självtest i drift | zeus_selftest_k2_345 1/1 |
| DDL-vakt | 3 rader med markören, 0 räknade som incident, 0 andra |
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
  "verified_at": "2026-11-23T18:25:01Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "9621bfb26d686bee4063568d777d66272796880a",
  "migration_ledger": [
    {
      "version": "20261123182501",
      "name": "345_startunderlag_gapkrav",
      "checksum_md5": "f41c9e18ed106713881a3ade2aa358ec",
      "sha256": "efca4af53cabf9c6cac76a2ed9567a17122ea2f339de2cdcf812724639dbf454",
      "checksum_avser": "markörraden plus supabase/migrations/345_startunderlag_gapkrav.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_k2_345 1/1"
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
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-11-22: \"du kan ge dem mitt drift ja redan nu\"",
    "supabase_migrations.schema_migrations 20261123182501"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
