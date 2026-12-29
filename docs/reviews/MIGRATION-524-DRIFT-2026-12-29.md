# Kvitto: 524 i drift (2026-12-29)

**Beslut:** Tobias ja för 524 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52480380407 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/524_planerarens_krav.sql` |
| Filens sha256 (godkänd) | `45a410e5c1c6976f211db502d0286a3a7c704ad363d808c9ff3d5e8f04cc3e8e` |
| main | `4622a4ccdd16b7cbeb8108dbed746f620c11f903` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229081956` |
| Namn | `524_planerarens_krav` |
| Installationstid | 2026-12-29 08:19:57 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '524 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52480380407', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: *** 6 *** 0 *** *** 2 *** 0 *** *** 6 *** 0 *** *** 1 *** 0 *** *** 2 *** 0 *** *** 1 *** 0 *** / zeus_selftest_planerarens_krav_524 3/3 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`8d9a7738f23126adc2db51a3157170b4`), en sats | lika |
| Självtest i drift | zeus_selftest_planerarens_krav_524 3/3 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende 84749bb4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1853
- ärende 7a6f900d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1854
- ärende bb51fd77 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1860
- ärende 960068e7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1857

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T08:19:57Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "4622a4ccdd16b7cbeb8108dbed746f620c11f903",
  "migration_ledger": [
    {
      "version": "20261229081956",
      "name": "524_planerarens_krav",
      "checksum_md5": "8d9a7738f23126adc2db51a3157170b4",
      "sha256": "d3f49c01b25d2c70f3f2197bbfde715ed2e213241fc0e7a0f2478aea752bf777",
      "checksum_avser": "markörraden plus supabase/migrations/524_planerarens_krav.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_planerarens_krav_524 3/3"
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
      "utfall": "48/0/180/1, väntat"
    }
  ],
  "drift": "none",
  "evidence_refs": [
    "GitHub Actions run 52480380407",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229081956"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
