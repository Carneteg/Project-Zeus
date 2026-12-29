# Kvitto: 519 i drift (2026-12-29)

**Beslut:** Tobias ja för 519 står i `supabase/migrations/DRIFT_JA.json` (2026-12-28: "allt kan sättas i drift med mitt ja"). GitHub Actions run 52549223691 körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som jobbet `forbered` visade.

## Drift

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/519_nattprov.sql` |
| Filens sha256 (godkänd) | `bebffebdf8759deaac4d296e6d09fd4e08fe18c231f1d416125b06fd89a66735` |
| main | `ebde2514cbc3aee35614f6d383b1e3ff0614ca79` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261229151139` |
| Namn | `519_nattprov` |
| Installationstid | 2026-12-29 15:11:39 UTC |
| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |

Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:

```sql
select set_config('zeus.drift_ja', '519 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 52549223691', true);
```

| Kontroll | Utfall |
|---|---|
| Torrkörning (begin, körtext, självtester, raise, rollback) | rader: inga / zeus_selftest_nattprov_519 7/7 definer: 0/0 |
| Lagrad md5 = md5 av körtexten (`008a64dafd130986b249678071ce612b`), en sats | lika |
| Självtest i drift | zeus_selftest_nattprov_519 7/7 |
| DDL-vakt | 8 rader med markören, 0 räknade som incident, 0 andra |
| Advisors före → efter | 48/0/180/1 → 48/0/180/1 |
| Ja på drift_migration i beslutskön | inget |

## Väntande larm efter körningen

- ärende d9d11caf merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1870
- ärende 7116bd14 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1872
- ärende f8e8cbe4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1873
- ärende ee9847d7 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1861
- ärende 13f8dae5 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1862
- ärende de207cf9 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1859
- ärende cd95bdd4 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1875
- ärende ff32c311 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1876
- ärende 8e82af25 merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1878
- ärende 3f5c590d merge_vakt (1 gånger): Merge utan leveranskvitto: PR #1829

## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)

```json
{
  "verified_at": "2026-12-29T15:11:39Z",
  "repository": "Carneteg/Project-Zeus",
  "main_commit": "ebde2514cbc3aee35614f6d383b1e3ff0614ca79",
  "migration_ledger": [
    {
      "version": "20261229151139",
      "name": "519_nattprov",
      "checksum_md5": "008a64dafd130986b249678071ce612b",
      "sha256": "e8d9cca700a94816c7f47aa0eaddca1fbe84c707cc1bdff6b029fd0430ed724c",
      "checksum_avser": "markörraden plus supabase/migrations/519_nattprov.sql på main_commit utan sista radbrytning"
    }
  ],
  "edge_functions": [],
  "database_checks": [
    {
      "namn": "självtester i drift",
      "utfall": "zeus_selftest_nattprov_519 7/7"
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
    "GitHub Actions run 52549223691",
    "supabase/migrations/DRIFT_JA.json på main_commit: 2026-12-28: \"allt kan sättas i drift med mitt ja\"",
    "supabase_migrations.schema_migrations 20261229151139"
  ],
  "verified_by": "zeus-drift-godkand (körning och kontroll); Carneteg (ja i DRIFT_JA.json)"
}
```
